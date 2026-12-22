extends SceneTree

const StateScript = preload("res://scripts/core/state.gd")
const PixelCanvasScript = preload("res://scripts/ui/pixel_canvas.gd")

var passed: int = 0
var failed: int = 0
var state

func _initialize() -> void:
	state = StateScript.new()
	state.init_defaults()

	var test_names: Array[String] = [
		"test_default_editor_palette_and_radial",
		"test_mounted_component_in_canvas_edit_context",
		"test_mounted_component_canvas_hit_testing",
		"test_legacy_asset_migration",
		"test_legacy_radial_direction_mapping",
		"test_bundle_replacement_resets_transient_state",
		"test_legacy_bundle_does_not_keep_old_custom_libraries",
		"test_invalid_legacy_bundle_is_rejected",
		"test_linked_cels_share_pixels_and_make_unique_preserves_art",
		"test_linked_cels_can_reference_any_frame_without_cycles",
		"test_malformed_link_cycles_recover_local_pixels",
		"test_layer_ids_are_repaired_without_losing_cel_data",
		"test_duplicate_frame_ids_are_repaired_without_retargeting_links",
		"test_malformed_animation_collections_are_normalized",
		"test_deleting_link_source_preserves_linked_cel",
		"test_frame_exposure_defaults_clamps_and_undoes",
		"test_frame_reordering_preserves_selection_and_links",
		"test_layer_operations_materialize_linked_cels",
		"test_deletion_preserves_selected_frame_and_layer",
		"test_snapshot_restore_clamps_selection_indices",
		"test_animation_metadata_survives_asset_json_roundtrip",
		"test_duplicating_linked_frame_creates_independent_cels",
		"test_duplicating_linked_frame_materializes_every_layer",
		"test_link_chain_deletion_undo_redo_and_roundtrip",
		"test_layer_reorder_preserves_linked_cels_and_selection_history",
		"test_mounted_component_instance_edit_is_isolated_and_undoable",
		"test_mounted_component_shared_source_edit_updates_library",
	]
	for test_name in test_names:
		var result: Variant = call(test_name)
		if result != true:
			failed += 1
			push_error("FAIL: %s did not complete." % test_name)

	print("Godot regression tests: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)

func test_default_editor_palette_and_radial() -> bool:
	var palette: Array = state.palette
	var radial: Dictionary = state.radial_config
	var tools: Dictionary = radial.get("tools", {})
	var shortcuts: Dictionary = radial.get("palette", {})

	_expect(palette.size() == 12, "default palette contains the 12 prototype colors")
	_expect(not palette.is_empty() and str(palette[0]) == "#22d3ee", "default palette starts with cyan")
	_expect(is_equal_approx(float(radial.get("swipe_distance", 0.0)), 28.0), "default radial sensitivity is 28")
	_expect(str(tools.get("right", "")) == "erase", "default right tool shortcut is erase")
	_expect(str(shortcuts.get("right", "")) == "action:erase", "default right palette shortcut is erase")
	return true

func test_legacy_asset_migration() -> bool:
	var legacy: Dictionary = {
		"id": "legacy_ship",
		"name": "Legacy Fighter",
		"width": 32,
		"height": 32,
		"fps": 8,
		"frameIdx": 1,
		"bulletId": null,
		"layers": [{"id": "layer_1", "name": "Layer 1", "visible": true}],
		"frames": [
			{"id": "f1", "layers": {"layer_1": {}}},
			{"id": "f2", "layers": {"layer_1": {}}},
		],
		"attachments": [{
			"id": "att_1",
			"slotType": "gun",
			"assetId": "pre_rail_lance",
			"name": "Rail Lance",
			"x": 10,
			"y": 7,
			"mirrorX": true,
			"zOrder": "behind",
			"visible": false,
			"bulletOverrideId": "pre_b_slug",
		}],
	}
	var migrated: Dictionary = state._migrate_v3_asset(legacy)
	_expect(int(migrated.get("frame_idx", -1)) == 1, "legacy frameIdx is preserved")
	_expect(not migrated.has("bullet_id"), "null legacy bulletId is not imported")
	var slots: Array = migrated.get("placed_slots", [])
	_expect(slots.size() == 1, "legacy attachment is migrated")
	if slots.size() == 1:
		var slot: Dictionary = slots[0]
		_expect(str(slot.get("item_id", "")) == "rail_lance", "legacy gun ID is aliased")
		_expect(str(slot.get("bullet_override_id", "")) == "rail_slug", "per-gun bullet override is aliased")
		_expect(str(slot.get("name", "")) == "Rail Lance", "placed slot name is preserved")
		_expect(not bool(slot.get("visible", true)), "hidden attachment state is preserved")
		_expect(bool(slot.get("mirror_x", false)), "attachment mirror state is preserved")
		_expect(str(slot.get("z_order", "")) == "back", "attachment z-order is preserved")
	return true

func test_legacy_radial_direction_mapping() -> bool:
	var legacy: Dictionary = {
		"sensitivity": 28,
		"showLabels": true,
		"tools": [
			{"action": "brush"},
			{"action": "erase"},
			{"action": "fill"},
			{"action": "pan"},
		],
		"palette": [
			{"kind": "color", "value": "#22d3ee"},
			{"kind": "color", "value": "#f59e0b"},
			{"kind": "action", "value": "pick"},
			{"kind": "action", "value": "erase"},
		],
	}
	var migrated: Dictionary = state._migrate_v3_radial_config(legacy)
	var tools: Dictionary = migrated.get("tools", {})
	var palette: Dictionary = migrated.get("palette", {})
	_expect(str(tools.get("up", "")) == "brush", "legacy tool fan maps up")
	_expect(str(tools.get("right", "")) == "erase", "legacy tool fan maps clockwise")
	_expect(str(tools.get("left", "")) == "pan", "legacy tool fan maps left")
	_expect(str(palette.get("up", "")) == "#22d3ee", "legacy palette fan maps up")
	_expect(str(palette.get("left", "")) == "#f59e0b", "legacy palette fan maps counter-clockwise")
	_expect(str(palette.get("down", "")) == "action:pick", "legacy eyedropper shortcut remains an action")
	_expect(str(palette.get("right", "")) == "action:erase", "legacy eraser shortcut remains an action")
	return true

func test_bundle_replacement_resets_transient_state() -> bool:
	var ship: Dictionary = state.profiles["ship"].duplicate(true)
	var frame_layers: Dictionary = {}
	for raw_layer in ship.get("layers", []):
		var layer: Dictionary = raw_layer
		frame_layers[str(layer.get("id", ""))] = {}
	ship["frames"] = [
		{"id": "test_f1", "layers": frame_layers.duplicate(true)},
		{"id": "test_f2", "layers": frame_layers.duplicate(true)},
	]
	ship["frame_idx"] = 1

	state.undo_stack.append({"old_project": true})
	state.redo_stack.append({"old_project": true})
	state.clipboard_frame = {"layers": {"old_layer": {}}}
	var bundle: Dictionary = {
		"profiles": {"test_ship": ship},
		"profile_order": ["test_ship"],
		"active_profile_id": "test_ship",
		"libraries": {
			"thruster": [],
			"gun": [],
			"accessory": [],
			"bullet": [],
		},
	}
	state._apply_bundle(bundle)
	var libraries: Dictionary = state.libraries
	var profiles: Dictionary = state.profiles
	_expect(str(state.active_profile_id) == "test_ship", "bundle restores active profile")
	_expect(int(state.active_frame_idx) == 1, "bundle restores selected frame")
	_expect(int((profiles["test_ship"] as Dictionary).get("frame_idx", -1)) == 1, "asset retains selected frame")
	_expect(state.undo_stack.is_empty(), "bundle clears old undo history")
	_expect(state.redo_stack.is_empty(), "bundle clears old redo history")
	_expect(state.clipboard_frame.is_empty(), "bundle clears old frame clipboard")
	_expect((libraries["gun"] as Array).is_empty(), "empty imported gun library replaces stale items")
	_expect(state.profile_order.size() == 1 and str(state.profile_order[0]) == "test_ship", "bundle restores profile order")
	return true

func test_legacy_bundle_does_not_keep_old_custom_libraries() -> bool:
	var original_libraries: Dictionary = state.libraries.duplicate(true)
	state.libraries["gun"].append({"id": "stale_project_gun", "name": "Stale Gun"})
	var ship: Dictionary = state.get_active_asset().duplicate(true)
	var migrated: Dictionary = state._migrate_v3_bundle({
		"profiles": {"ship": ship},
		"customSlots": {},
	})
	var imported_libraries: Dictionary = migrated.get("libraries", {})
	var imported_guns: Array = imported_libraries.get("gun", [])
	var has_stale_gun: bool = false
	for raw_gun in imported_guns:
		var gun: Dictionary = raw_gun
		if str(gun.get("id", "")) == "stale_project_gun":
			has_stale_gun = true
	state.libraries = original_libraries
	_expect(not has_stale_gun, "legacy import excludes custom guns from the previous project")
	return true

func test_invalid_legacy_bundle_is_rejected() -> bool:
	var invalid_bundle: Dictionary = state._migrate_v3_bundle({"profiles": {"invalid": 42}})
	_expect(invalid_bundle.is_empty(), "legacy bundle with no valid profiles is rejected")
	var legacy_result: String = state.import_json_text(JSON.stringify({
		"schema": "starforge.bundle.v3",
		"profiles": {"invalid": 42},
	}))
	var native_result: String = state.import_json_text(JSON.stringify({
		"format": "starforge.bundle.v2",
		"profiles": {},
	}))
	_expect(legacy_result.begins_with("ERROR:"), "legacy importer rejects bundles without valid profiles")
	_expect(native_result.begins_with("ERROR:"), "native importer rejects bundles without profiles")

	var active_asset: Dictionary = state.get_active_asset().duplicate(true)
	var malformed_optional_fields: Dictionary = state._migrate_v3_bundle({
		"profiles": {"valid_profile": active_asset},
		"customSlots": "not a dictionary",
		"customTemplates": 42,
	})
	_expect(not malformed_optional_fields.is_empty(), "valid bundle survives malformed optional fields")
	_expect((malformed_optional_fields.get("custom_templates", []) as Array).is_empty(), "malformed custom templates are ignored")
	return true

func test_malformed_animation_collections_are_normalized() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	asset.erase("placed_slots")
	state.ensure_frame_layers(asset)
	_expect(typeof(asset.get("placed_slots")) == TYPE_ARRAY, "missing placed-slot collection receives an empty array")
	asset["layers"] = "not an array"
	asset["frames"] = {"not": "an array"}
	asset["placed_slots"] = 42
	state.ensure_frame_layers(asset)
	_expect(typeof(asset.get("layers")) == TYPE_ARRAY and not (asset["layers"] as Array).is_empty(), "malformed layer collection falls back to a valid layer")
	_expect(typeof(asset.get("frames")) == TYPE_ARRAY and not (asset["frames"] as Array).is_empty(), "malformed frame collection falls back to a valid frame")
	_expect(typeof(asset.get("placed_slots")) == TYPE_ARRAY, "malformed placed-slot collection becomes an empty array")
	var valid_slot: Dictionary = {"id": "valid_slot"}
	var slot_collection: Array = [valid_slot, "invalid slot", 23, null]
	asset["placed_slots"] = slot_collection
	state.ensure_frame_layers(asset)
	_expect(asset["placed_slots"] == slot_collection and slot_collection.size() == 1, "malformed placed slots are removed without replacing the collection")
	_expect(slot_collection[0] == valid_slot and bool(valid_slot.get("visible", false)), "valid placed slots survive normalization and receive visibility defaults")
	var duplicate_slot: Dictionary = {"id": "valid_slot"}
	var missing_id_slot: Dictionary = {}
	slot_collection.append(duplicate_slot)
	slot_collection.append(missing_id_slot)
	state.ensure_frame_layers(asset)
	var repaired_slot_id: String = str(duplicate_slot.get("id", ""))
	var repaired_missing_id: String = str(missing_id_slot.get("id", ""))
	_expect(repaired_slot_id != "valid_slot" and not repaired_slot_id.is_empty(), "duplicate placed-slot ID receives a fresh ID")
	_expect(not repaired_missing_id.is_empty() and repaired_missing_id != repaired_slot_id, "missing placed-slot ID receives a unique ID")
	_expect(str(valid_slot.get("id", "")) == "valid_slot", "first placed-slot ID remains stable")

	asset["layers"] = [{"id": "kept_layer"}, "invalid layer"]
	asset["frames"] = [{"id": "kept_frame", "layers": {}}, 17]
	state.ensure_frame_layers(asset)
	_expect((asset["layers"] as Array).size() == 1 and str((asset["layers"][0] as Dictionary).get("id", "")) == "kept_layer", "normalization retains valid layers and skips malformed entries")
	_expect((asset["frames"] as Array).size() == 1 and str((asset["frames"][0] as Dictionary).get("id", "")) == "kept_frame", "normalization retains valid frames and skips malformed entries")
	state.init_defaults()
	return true

func test_layer_ids_are_repaired_without_losing_cel_data() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	state.ensure_frame_layers(asset)
	var layers: Array = asset["layers"]
	var frames: Array = asset["frames"]
	var original_layer: Dictionary = layers[0]
	var original_id: String = str(original_layer.get("id", ""))
	var source_frame: Dictionary = frames[0]
	var target_frame: Dictionary = frames[1]
	var target_id: String = str(target_frame.get("id", ""))
	var target_layers: Dictionary = target_frame.get("layers", {})
	target_layers[original_id] = {"2,3": "#abcdef"}
	target_frame["layers"] = target_layers
	var source_links: Dictionary = source_frame.get("links", {})
	source_links[original_id] = target_id
	source_frame["links"] = source_links
	var duplicate_index: int = layers.size()
	var missing_index: int = duplicate_index + 1
	layers.append({"id": original_id, "name": "Duplicate"})
	layers.append({"name": "Missing ID"})
	state.ensure_frame_layers(asset)
	var duplicate_layer: Dictionary = layers[duplicate_index]
	var missing_layer: Dictionary = layers[missing_index]
	var duplicate_id: String = str(duplicate_layer.get("id", ""))
	var missing_id: String = str(missing_layer.get("id", ""))
	_expect(not duplicate_id.is_empty() and duplicate_id != original_id, "duplicate layer ID receives a fresh ID")
	_expect(not missing_id.is_empty() and missing_id != original_id and missing_id != duplicate_id, "missing layer ID receives a fresh ID")
	var repaired_source: Dictionary = (asset["frames"] as Array)[0]
	var repaired_target: Dictionary = (asset["frames"] as Array)[1]
	var repaired_source_links: Dictionary = repaired_source.get("links", {})
	var repaired_target_layers: Dictionary = repaired_target.get("layers", {})
	_expect(str(repaired_source_links.get(duplicate_id, "")) == target_id, "duplicate layer retains its original cel link")
	_expect(str((repaired_target_layers.get(duplicate_id, {}) as Dictionary).get("2,3", "")) == "#abcdef", "duplicate layer keeps a copy of its original cel pixels")
	_expect(str(state._resolve_cel_map(asset, 0, duplicate_id).get("2,3", "")) == "#abcdef", "repaired duplicate layer resolves copied linked pixels")
	state.init_defaults()
	return true

func test_duplicate_frame_ids_are_repaired_without_retargeting_links() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	state.ensure_frame_layers(asset)
	var layer: Dictionary = state.get_active_layer_dict(asset)
	var layer_id: String = str(layer.get("id", ""))
	var frames: Array = asset.get("frames", [])
	var first: Dictionary = frames[0]
	var first_id: String = str(first.get("id", ""))
	var duplicate_index: int = frames.size()
	frames.append({"id": first_id, "links": {layer_id: first_id}, "layers": {layer_id: {}}})
	state.ensure_frame_layers(asset)
	var second: Dictionary = frames[duplicate_index]
	var second_id: String = str(second.get("id", ""))
	_expect(not second_id.is_empty() and second_id != first_id, "duplicate frame ID receives a fresh stable ID")
	_expect(state._find_frame_index(asset, first_id) == 0, "existing links keep targeting the first frame with the original ID")
	var normalized_first: Dictionary = (asset["frames"] as Array)[0]
	var normalized_first_layers: Dictionary = normalized_first.get("layers", {})
	var source_pixels: Dictionary = normalized_first_layers.get(layer_id, {})
	source_pixels["1,2"] = "#123456"
	normalized_first_layers[layer_id] = source_pixels
	normalized_first["layers"] = normalized_first_layers
	_expect(str(state._resolve_cel_map(asset, duplicate_index, layer_id).get("1,2", "")) == "#123456", "repaired duplicate frame link resolves the original cel")
	_expect(str(second.get("id", "")) == second_id, "repeated normalization keeps the repaired frame ID stable")
	state.init_defaults()
	return true

func test_malformed_link_cycles_recover_local_pixels() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	state.ensure_frame_layers(asset)
	var layer: Dictionary = state.get_active_layer_dict(asset)
	var layer_id: String = str(layer.get("id", ""))
	var frames: Array = asset.get("frames", [])
	state.add_frame(false)
	frames = asset.get("frames", [])
	var first_id: String = str((frames[0] as Dictionary).get("id", ""))
	var second_id: String = str((frames[1] as Dictionary).get("id", ""))
	var first: Dictionary = frames[0]
	var second: Dictionary = frames[1]
	var second_layers: Dictionary = second.get("layers", {})
	second_layers[layer_id] = {"3,4": "#abcdef"}
	second["layers"] = second_layers
	first["links"] = {layer_id: second_id}
	second["links"] = {layer_id: first_id}
	var recovered: Dictionary = state._resolve_cel_map(asset, 0, layer_id)
	_expect(str(recovered.get("3,4", "")) == "#abcdef", "cycle recovery preserves the local cel at the broken edge")
	_expect(not (second.get("links", {}) as Dictionary).has(layer_id), "cycle recovery removes the edge that closed the cycle")
	_expect(str(state._resolve_cel_map(asset, 0, layer_id).get("3,4", "")) == "#abcdef", "cycle recovery remains stable on subsequent resolution")
	state.init_defaults()
	return true

func test_linked_cels_share_pixels_and_make_unique_preserves_art() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	state.ensure_frame_layers(asset)
	var layer: Dictionary = state.get_active_layer_dict(asset)
	var layer_id: String = str(layer.get("id", ""))
	state.set_active_frame(0, false)
	var first_map: Dictionary = state.get_active_pixel_map(asset)
	first_map["2,3"] = "#ff0000"
	state.set_active_frame(1, false)
	_expect(state.link_active_cel_to_frame(0), "second frame links its active cel to first frame")
	_expect(state.is_cel_linked(asset, 1, layer_id), "linked cel is reported as linked")
	var linked_map: Dictionary = state.get_active_pixel_map(asset)
	_expect(str(linked_map.get("2,3", "")) == "#ff0000", "linked cel resolves source pixels")
	linked_map["4,5"] = "#00ff00"
	state.set_active_frame(0, false)
	_expect(str(state.get_active_pixel_map(asset).get("4,5", "")) == "#00ff00", "edits to linked cel update source frame")
	state.set_active_frame(1, false)
	_expect(state.make_active_cel_unique(), "linked cel can be made unique")
	var independent: Dictionary = state.get_active_pixel_map(asset)
	_expect(not state.is_cel_linked(asset, 1, layer_id), "Make Unique removes the shared reference")
	_expect(str(independent.get("2,3", "")) == "#ff0000" and str(independent.get("4,5", "")) == "#00ff00", "Make Unique preserves all visible pixels")
	independent["6,7"] = "#0000ff"
	state.set_active_frame(0, false)
	_expect(not state.get_active_pixel_map(asset).has("6,7"), "editing a unique cel no longer affects its former source")
	state.set_active_frame(1, false)
	_expect(state.undo(), "Make Unique can be undone")
	_expect(state.is_cel_linked(state.get_active_asset(), 1, layer_id), "undo restores shared cel relationship")
	_expect(state.redo(), "Make Unique can be redone")
	_expect(not state.is_cel_linked(state.get_active_asset(), 1, layer_id), "redo restores independent cel")
	state.init_defaults()
	return true

func test_linked_cels_can_reference_any_frame_without_cycles() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	state.ensure_frame_layers(asset)
	var original_frames: Array = asset.get("frames", [])
	var original_frame: Dictionary = (original_frames[0] as Dictionary).duplicate(true)
	asset["frames"] = [original_frame]
	asset["frame_idx"] = 0
	state.set_active_frame(0, false)
	state.get_active_pixel_map(asset)["5,6"] = "#abcdef"
	state.add_frame(false)
	state.add_frame(false)
	var layer: Dictionary = state.get_active_layer_dict(asset)
	var layer_id: String = str(layer.get("id", ""))
	state.set_active_frame(2, false)
	state.get_active_pixel_map(asset)["5,6"] = "#abcdef"
	state.set_active_frame(1, false)
	_expect(state.link_active_cel_to_frame(2), "middle frame can link directly to a later source frame")
	asset = state.get_active_asset()
	_expect(state.is_cel_linked(asset, 1, layer_id), "later-frame link is stored")
	_expect(str(state._resolve_cel_map(asset, 1, layer_id).get("5,6", "")) == "#abcdef", "later-frame link resolves the source pixels")
	state.set_active_frame(2, false)
	_expect(not state.link_active_cel_to_frame(1), "reverse link is rejected because it would create a cycle")
	_expect(state.undo(), "arbitrary source-frame link can be undone")
	asset = state.get_active_asset()
	_expect(not state.is_cel_linked(asset, 1, layer_id), "undo removes the arbitrary source-frame link")
	state.init_defaults()
	return true


func test_deleting_link_source_preserves_linked_cel() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	state.ensure_frame_layers(asset)
	var layer: Dictionary = state.get_active_layer_dict(asset)
	var layer_id: String = str(layer.get("id", ""))
	state.set_active_frame(0, false)
	state.get_active_pixel_map(asset)["1,1"] = "#abcdef"
	state.set_active_frame(1, false)
	_expect(state.link_active_cel_to_frame(0), "cel links before source deletion")
	_expect(state.delete_frame(0), "source frame can be deleted")
	state.set_active_frame(0, false)
	_expect(not state.is_cel_linked(asset, 0, layer_id), "deleted source link is materialized")
	_expect(str(state.get_active_pixel_map(asset).get("1,1", "")) == "#abcdef", "linked pixels survive source frame deletion")
	state.init_defaults()
	return true

func test_snapshot_restore_clamps_selection_indices() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	state.ensure_frame_layers(asset)
	var layer_count: int = (asset.get("layers", []) as Array).size()
	var frame_count: int = (asset.get("frames", []) as Array).size()
	var snapshot: Dictionary = {
		"is_slot": false,
		"profile_id": state.active_profile_id,
		"layer_idx": 999,
		"frame_idx": 999,
		"data": asset.duplicate(true),
	}
	state._apply_snapshot(snapshot)
	_expect(state.active_layer_idx == maxi(0, layer_count - 1), "snapshot restore clamps active layer to restored layer range")
	_expect(state.active_frame_idx == frame_count - 1, "snapshot restore clamps active frame to restored frame range")
	state.init_defaults()
	return true

func test_deletion_preserves_selected_frame_and_layer() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	state.ensure_frame_layers(asset)
	var frames: Array = asset.get("frames", [])
	state.set_active_frame(1, false)
	var selected_frame_id: String = str((frames[1] as Dictionary).get("id", ""))
	_expect(state.delete_frame(0), "frame before the selection can be deleted")
	_expect(state.active_frame_idx == 0, "selected frame index shifts after an earlier frame is deleted")
	_expect(str((asset["frames"][0] as Dictionary).get("id", "")) == selected_frame_id, "same frame remains selected after earlier-frame deletion")
	_expect(state.undo(), "frame deletion can be undone")
	_expect(state.active_frame_idx == 1, "undo restores selected frame index")
	asset = state.get_active_asset()
	state.add_layer()
	asset = state.get_active_asset()
	var layers: Array = asset.get("layers", [])
	var selected_layer_id: String = str((layers[1] as Dictionary).get("id", ""))
	state.active_layer_idx = 1
	_expect(state.delete_layer(0), "layer before the selection can be deleted")
	_expect(state.active_layer_idx == 0, "selected layer index shifts after an earlier layer is deleted")
	_expect(str((asset["layers"][0] as Dictionary).get("id", "")) == selected_layer_id, "same layer remains selected after earlier-layer deletion")
	_expect(state.undo(), "layer deletion can be undone")
	_expect(state.active_layer_idx == 1, "undo restores selected layer index")
	state.init_defaults()
	return true

func test_layer_operations_materialize_linked_cels() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	state.ensure_frame_layers(asset)
	var layers: Array = asset.get("layers", [])
	var base_layer: Dictionary = layers[0]
	var base_id: String = str(base_layer.get("id", ""))
	state.get_active_pixel_map(asset)["1,1"] = "#AABBCC"
	state.set_active_frame(1, false)
	_expect(state.link_active_cel_to_frame(0), "layer test links second-frame cel to first")
	state.duplicate_layer(0)
	var duplicated_layer: Dictionary = asset["layers"][0]
	var duplicated_id: String = str(duplicated_layer.get("id", ""))
	_expect(duplicated_id != base_id, "duplicated layer gets a new stable ID")
	_expect(str(state._resolve_cel_map(asset, 1, duplicated_id).get("1,1", "")) == "#AABBCC", "duplicated linked layer contains resolved pixels")
	_expect(not state.is_cel_linked(asset, 1, duplicated_id), "duplicated layer is independent")
	var layer_count_before_merge: int = (asset.get("layers", []) as Array).size()
	state.merge_layer_down(0)
	_expect((asset["layers"] as Array).size() == layer_count_before_merge - 1, "merge removes the upper layer")
	_expect(str(state._resolve_cel_map(asset, 1, base_id).get("1,1", "")) == "#AABBCC", "merge preserves linked pixels")
	_expect(not state.is_cel_linked(asset, 1, base_id), "merge materializes the destination cel")
	_expect(state.undo(), "layer merge can be undone")
	_expect(state.undo(), "layer duplication can be undone")
	var layer_count_before: int = (asset.get("layers", []) as Array).size()
	state.move_layer(-1, 1)
	_expect((asset.get("layers", []) as Array).size() == layer_count_before, "invalid layer move is ignored")
	state.init_defaults()
	return true

func test_frame_reordering_preserves_selection_and_links() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	state.ensure_frame_layers(asset)
	var layer: Dictionary = state.get_active_layer_dict(asset)
	var layer_id: String = str(layer.get("id", ""))
	var frames: Array = asset.get("frames", [])
	state.set_active_frame(0, false)
	state.get_active_pixel_map(asset)["0,0"] = "#123456"
	state.set_active_frame(1, false)
	_expect(state.link_active_cel_to_frame(0), "reorder test creates a linked cel")
	var linked_frame_id: String = str((frames[1] as Dictionary).get("id", ""))
	_expect(state.move_frame(0, 1), "first frame can move one position later")
	_expect(str((asset["frames"][1] as Dictionary).get("id", "")) != linked_frame_id, "frame order changes")
	_expect(state.active_frame_idx == 0, "selected frame identity stays selected when another frame moves")
	_expect(state.is_cel_linked(asset, 0, layer_id), "linked cel remains linked after source reorder")
	_expect(str(state.get_active_pixel_map(asset).get("0,0", "")) == "#123456", "linked pixels resolve after source reorder")
	_expect(state.undo(), "frame reorder can be undone")
	_expect(state.active_frame_idx == 1, "undo restores selected frame index")
	_expect(state.redo(), "frame reorder can be redone")
	_expect(state.active_frame_idx == 0, "redo restores selected frame index")
	_expect(not state.move_frame(-1, 1), "invalid frame index is rejected")
	state.init_defaults()
	return true

func test_frame_exposure_defaults_clamps_and_undoes() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	state.ensure_frame_layers(asset)
	var frames: Array = asset.get("frames", [])
	_expect(frames.size() >= 2, "default asset has multiple animation frames")
	if frames.size() < 2:
		return true
	_expect(state.get_frame_exposure_ticks(frames[0]) == 1, "legacy/default frame exposure is one tick")
	state.set_active_frame(0, false)
	_expect(state.set_active_frame_exposure_ticks(3), "active frame exposure can be increased")
	_expect(state.get_frame_exposure_ticks(frames[0]) == 3, "exposure change is stored on active frame")
	_expect(not state.set_active_frame_exposure_ticks(3), "unchanged exposure does not create another edit")
	_expect(state.undo(), "exposure change can be undone")
	_expect(state.get_frame_exposure_ticks((state.get_active_asset().get("frames", []) as Array)[0]) == 1, "undo restores previous exposure")
	_expect(state.redo(), "exposure change can be redone")
	_expect(state.get_frame_exposure_ticks((state.get_active_asset().get("frames", []) as Array)[0]) == 3, "redo restores exposure")
	state.set_active_frame_exposure_ticks(999)
	_expect(state.get_frame_exposure_ticks((state.get_active_asset().get("frames", []) as Array)[0]) == 24, "exposure is clamped to a safe maximum")
	state.set_active_frame(0, false)
	state.add_frame(true)
	var duplicated_frames: Array = state.get_active_asset().get("frames", [])
	_expect(state.get_frame_exposure_ticks(duplicated_frames[1]) == 24, "duplicating a frame preserves its exposure")
	state.init_defaults()
	return true

func test_animation_metadata_survives_asset_json_roundtrip() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	state.ensure_frame_layers(asset)
	var layer: Dictionary = state.get_active_layer_dict(asset)
	var layer_id: String = str(layer.get("id", ""))
	state.set_active_frame(0, false)
	state.get_active_pixel_map(asset)["3,4"] = "#c0ffee"
	_expect(state.set_active_frame_exposure_ticks(5), "source frame exposure is set before export")
	state.set_active_frame(1, false)
	_expect(state.link_active_cel_to_frame(0), "second frame links before asset export")
	var exported: String = state.export_asset_json(asset)

	state.init_defaults()
	var import_result: String = state.import_json_text(exported)
	_expect(import_result == "Imported asset (v2).", "animation asset JSON imports successfully")
	var restored_asset: Dictionary = state.get_active_asset()
	var restored_frames: Array = restored_asset.get("frames", [])
	_expect(state.get_frame_exposure_ticks(restored_frames[0]) == 5, "frame exposure survives asset JSON roundtrip")
	_expect(state.is_cel_linked(restored_asset, 1, layer_id), "linked cel relationship survives asset JSON roundtrip")
	state.set_active_frame(1, false)
	_expect(str(state.get_active_pixel_map(restored_asset).get("3,4", "")) == "#c0ffee", "linked pixel data resolves after asset JSON roundtrip")
	state.init_defaults()
	return true

func test_duplicating_linked_frame_creates_independent_cels() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	state.ensure_frame_layers(asset)
	var layer: Dictionary = state.get_active_layer_dict(asset)
	var layer_id: String = str(layer.get("id", ""))
	state.set_active_frame(0, false)
	state.get_active_pixel_map(asset)["2,2"] = "#abcdef"
	state.set_active_frame(1, false)
	_expect(state.link_active_cel_to_frame(0), "source frame for duplication is linked")
	_expect(state.set_active_frame_exposure_ticks(4), "linked frame exposure is configured")
	state.add_frame(true)
	var duplicated_asset: Dictionary = state.get_active_asset()
	_expect(state.active_frame_idx == 2, "duplicate frame is selected after insertion")
	_expect(not state.is_cel_linked(duplicated_asset, 2, layer_id), "duplicated linked cel becomes independent")
	_expect(str(state.get_active_pixel_map(duplicated_asset).get("2,2", "")) == "#abcdef", "duplicate receives resolved source pixels")
	_expect(state.get_frame_exposure_ticks((duplicated_asset["frames"] as Array)[2]) == 4, "duplicate preserves source exposure")
	state.get_active_pixel_map(duplicated_asset)["5,5"] = "#123456"
	state.set_active_frame(0, false)
	_expect(not state.get_active_pixel_map(duplicated_asset).has("5,5"), "editing duplicate does not modify original source")
	state.init_defaults()
	return true

func test_layer_reorder_preserves_linked_cels_and_selection_history() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	state.ensure_frame_layers(asset)
	var layers: Array = asset.get("layers", [])
	var original_id: String = str((layers[0] as Dictionary).get("id", ""))
	# Isolate the test from any extra layers in the starter project.
	asset["layers"] = [(layers[0] as Dictionary).duplicate(true)]
	state.ensure_frame_layers(asset)
	state.set_active_frame(0, false)
	state.active_layer_idx = 0
	state.get_active_pixel_map(asset)["1,1"] = "#111111"
	state.add_layer()
	asset = state.get_active_asset()
	layers = asset.get("layers", [])
	var first_id: String = str((layers[0] as Dictionary).get("id", ""))
	var second_id: String = original_id
	state.get_active_pixel_map(asset)["2,2"] = "#222222"
	state.set_active_frame(1, false)
	state.active_layer_idx = 0
	_expect(state.link_active_cel_to_frame(0), "first layer links to its source cel")
	state.active_layer_idx = 1
	_expect(state.link_active_cel_to_frame(0), "second layer links to its source cel")
	state.active_layer_idx = 0
	state.move_layer(0, 1)
	asset = state.get_active_asset()
	layers = asset.get("layers", [])
	_expect(str((layers[1] as Dictionary).get("id", "")) == first_id, "reorder moves the first layer below the second")
	_expect(str((layers[state.active_layer_idx] as Dictionary).get("id", "")) == first_id, "selected layer identity follows its reordered position")
	_expect(state.is_cel_linked(asset, 1, first_id), "first layer link remains attached to its stable ID")
	_expect(state.is_cel_linked(asset, 1, second_id), "second layer link remains attached to its stable ID")
	_expect(str(state._resolve_cel_map(asset, 1, first_id).get("2,2", "")) == "#222222", "first layer pixels resolve after reorder")
	_expect(str(state._resolve_cel_map(asset, 1, second_id).get("1,1", "")) == "#111111", "second layer pixels resolve after reorder")
	_expect(state.undo(), "layer reorder can be undone")
	asset = state.get_active_asset()
	layers = asset.get("layers", [])
	_expect(str((layers[0] as Dictionary).get("id", "")) == first_id, "undo restores original layer order")
	_expect(state.active_layer_idx == 0, "undo restores selected layer position")
	_expect(state.redo(), "layer reorder can be redone")
	asset = state.get_active_asset()
	layers = asset.get("layers", [])
	_expect(str((layers[1] as Dictionary).get("id", "")) == first_id, "redo reapplies layer order")
	_expect(str((layers[state.active_layer_idx] as Dictionary).get("id", "")) == first_id, "redo preserves selected layer identity")
	_expect(str(state._resolve_cel_map(asset, 1, first_id).get("2,2", "")) == "#222222", "redo retains first layer linked pixels")
	state.init_defaults()
	return true

func test_link_chain_deletion_undo_redo_and_roundtrip() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	state.ensure_frame_layers(asset)
	var layer: Dictionary = state.get_active_layer_dict(asset)
	var layer_id: String = str(layer.get("id", ""))
	# Isolate the dependency chain from starter-project frame count.
	var starter_frames: Array = asset.get("frames", [])
	asset["frames"] = [(starter_frames[0] as Dictionary).duplicate(true)]
	asset["frame_idx"] = 0
	state.set_active_frame(0, false)
	state.get_active_pixel_map(asset)["7,9"] = "#abcdef"
	state.add_frame(false)
	state.set_active_frame(1, false)
	_expect(state.link_active_cel_to_frame(0), "middle frame links to the original source")
	state.add_frame(false)
	state.set_active_frame(2, false)
	_expect(state.link_active_cel_to_frame(1), "last frame links through the middle frame")
	var frames: Array = asset.get("frames", [])
	var original_ids: Array[String] = []
	for frame_variant in frames:
		original_ids.append(str((frame_variant as Dictionary).get("id", "")))
	state.set_active_frame(2, false)
	_expect(state.delete_frame(0), "source frame in a multi-hop chain can be deleted")
	frames = asset.get("frames", [])
	_expect(state.active_frame_idx == 1, "deletion keeps the previously selected last frame active")
	_expect(not state.is_cel_linked(asset, 0, layer_id), "direct dependent is materialized when its source is deleted")
	_expect(state.is_cel_linked(asset, 1, layer_id), "downstream dependent remains linked to the materialized frame")
	_expect(str(state._resolve_cel_map(asset, 1, layer_id).get("7,9", "")) == "#abcdef", "multi-hop pixels survive source deletion")
	_expect(state.undo(), "multi-hop source deletion can be undone")
	asset = state.get_active_asset()
	frames = asset.get("frames", [])
	_expect(frames.size() == 3, "undo restores all frames in the chain")
	_expect(str((frames[0] as Dictionary).get("id", "")) == original_ids[0], "undo restores original source identity")
	_expect(state.is_cel_linked(asset, 1, layer_id) and state.is_cel_linked(asset, 2, layer_id), "undo restores both links")
	_expect(state.redo(), "multi-hop source deletion can be redone")
	asset = state.get_active_asset()
	frames = asset.get("frames", [])
	_expect(frames.size() == 2, "redo reapplies frame deletion")
	_expect(str(state._resolve_cel_map(asset, 1, layer_id).get("7,9", "")) == "#abcdef", "redo retains downstream linked pixels")
	var exported: String = state.export_asset_json(asset)
	state.init_defaults()
	_expect(state.import_json_text(exported) == "Imported asset (v2).", "post-redo linked animation exports and imports")
	asset = state.get_active_asset()
	frames = asset.get("frames", [])
	_expect(str(state._resolve_cel_map(asset, 1, layer_id).get("7,9", "")) == "#abcdef", "roundtrip retains downstream pixels after deletion")
	state.init_defaults()
	return true

func test_duplicating_linked_frame_materializes_every_layer() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	state.ensure_frame_layers(asset)
	var original_layer: Dictionary = state.get_active_layer_dict(asset)
	var original_layer_id: String = str(original_layer.get("id", ""))
	state.set_active_frame(0, false)
	state.get_active_pixel_map(asset)["1,1"] = "#111111"
	state.add_layer()
	var added_layer: Dictionary = state.get_active_layer_dict(asset)
	var added_layer_id: String = str(added_layer.get("id", ""))
	state.get_active_pixel_map(asset)["2,2"] = "#222222"
	state.set_active_frame(1, false)
	_expect(state.link_active_cel_to_frame(0), "new layer links to its source cel")
	state.active_layer_idx = 1
	_expect(state.link_active_cel_to_frame(0), "original layer links to its source cel")
	state.add_frame(true)
	var duplicated_asset: Dictionary = state.get_active_asset()
	_expect(not state.is_cel_linked(duplicated_asset, 2, original_layer_id), "duplicate materializes original layer cel")
	_expect(not state.is_cel_linked(duplicated_asset, 2, added_layer_id), "duplicate materializes added layer cel")
	state.active_layer_idx = 0
	_expect(str(state.get_active_pixel_map(duplicated_asset).get("2,2", "")) == "#222222", "duplicate retains added layer pixels")
	state.active_layer_idx = 1
	_expect(str(state.get_active_pixel_map(duplicated_asset).get("1,1", "")) == "#111111", "duplicate retains original layer pixels")
	state.init_defaults()
	return true

func test_mounted_component_instance_edit_is_isolated_and_undoable() -> bool:
	state.init_defaults()
	var ship: Dictionary = state.get_active_asset()
	var source_gun: Dictionary = state.libraries["gun"][0]
	var source_id: String = str(source_gun.get("id", ""))
	var placed: Dictionary = state.place_slot_on_active_asset("gun", source_id)
	var placed_id: String = str(placed.get("id", ""))
	var edited: Dictionary = state.begin_edit_placed_slot(placed_id, true)
	_expect(not edited.is_empty(), "mounted component can enter instance editing")
	_expect(str(state.editing_slot.get("edit_mode", "")) == "instance", "instance edit mode is explicit")
	var component_layer: Dictionary = state.get_active_layer_dict(edited)
	var component_layer_id: String = str(component_layer.get("id", ""))
	state.get_active_pixel_map(edited)["3,3"] = "#12AB34"
	state.finish_edit_slot()
	ship = state.get_active_asset()
	var restored_slot: Dictionary = state.get_placed_slot(ship, placed_id)
	_expect(restored_slot.has("asset_override"), "unique edit stores artwork on the mounted instance")
	var shared_source: Dictionary = state.find_library_item("gun", source_id)
	_expect(not state._resolve_cel_map(shared_source, 0, component_layer_id).has("3,3"), "instance editing does not alter the shared library source")
	var instance_asset: Dictionary = state.get_placed_slot_asset(ship, restored_slot)
	var instance_layer_id: String = str(((instance_asset.get("layers", []) as Array)[0] as Dictionary).get("id", ""))
	_expect(str(state._resolve_cel_map(instance_asset, 0, instance_layer_id).get("3,3", "")) == "#12AB34", "mounted instance retains its edited pixels")
	_expect(state.selected_placed_id == placed_id, "returning from component edit reselects the mounted instance")
	_expect(state.undo(), "making a mounted component unique can be undone")
	ship = state.get_active_asset()
	_expect(not state.get_placed_slot(ship, placed_id).has("asset_override"), "undo removes the instance override")
	_expect(state.redo(), "making a mounted component unique can be redone")
	ship = state.get_active_asset()
	_expect(state.get_placed_slot(ship, placed_id).has("asset_override"), "redo restores the instance override")
	return true

func test_mounted_component_shared_source_edit_updates_library() -> bool:
	state.init_defaults()
	var custom_gun: Dictionary = state.create_new_library_item("gun", "Shared Test Gun")
	var gun_id: String = str(custom_gun.get("id", ""))
	var placed: Dictionary = state.place_slot_on_active_asset("gun", gun_id)
	var placed_id: String = str(placed.get("id", ""))
	var edited: Dictionary = state.begin_edit_placed_slot(placed_id, false)
	_expect(not edited.is_empty(), "mounted component can enter shared-source editing")
	_expect(str(state.editing_slot.get("edit_mode", "")) == "library", "shared-source edit mode is explicit")
	var layer: Dictionary = state.get_active_layer_dict(edited)
	var layer_id: String = str(layer.get("id", ""))
	state.get_active_pixel_map(edited)["5,6"] = "#C0FFEE"
	state.finish_edit_slot()
	var ship: Dictionary = state.get_active_asset()
	var slot: Dictionary = state.get_placed_slot(ship, placed_id)
	_expect(not slot.has("asset_override"), "shared-source editing does not create an instance override")
	var library_gun: Dictionary = state.find_library_item("gun", gun_id)
	_expect(str(state._resolve_cel_map(library_gun, 0, layer_id).get("5,6", "")) == "#C0FFEE", "shared-source edit updates the library component")
	var rendered_component: Dictionary = state.get_placed_slot_asset(ship, slot)
	_expect(str(state._resolve_cel_map(rendered_component, 0, layer_id).get("5,6", "")) == "#C0FFEE", "mounted ship resolves the updated shared component")
	return true


func test_mounted_component_canvas_hit_testing() -> bool:
	state.init_defaults()
	var ship: Dictionary = state.get_active_asset()
	var source_gun: Dictionary = state.libraries["gun"][0]
	var placed: Dictionary = state.place_slot_on_active_asset("gun", str(source_gun.get("id", "")))
	var placed_id: String = str(placed.get("id", ""))
	var component: Dictionary = state.get_placed_slot_asset(ship, placed)
	var component_w: int = int(component.get("width", 16))
	var component_h: int = int(component.get("height", 16))
	var anchor_x: int = int(placed.get("x", 0))
	var anchor_y: int = int(placed.get("y", 0))
	var test_pixel: Vector2i = Vector2i(anchor_x - int(component_w / 2.0) + 1, anchor_y - int(component_h / 2.0) + 1)
	var canvas = PixelCanvasScript.new()
	canvas.setup(state)
	_expect(canvas._find_placed_slot_at_pixel(ship, test_pixel) == placed_id, "canvas hit testing finds a mounted component body")
	if bool(placed.get("mirror_x", false)):
		var mirrored_pixel: Vector2i = Vector2i(int(ship.get("width", 32)) - 1 - anchor_x - int(component_w / 2.0) + 1, anchor_y - int(component_h / 2.0) + 1)
		_expect(canvas._find_placed_slot_at_pixel(ship, mirrored_pixel) == placed_id, "canvas hit testing finds the mirrored component copy")
	canvas.free()
	return true


func test_mounted_component_in_canvas_edit_context() -> bool:
	state.init_defaults()
	var ship: Dictionary = state.get_active_asset()
	var source_gun: Dictionary = state.libraries["gun"][0]
	var placed: Dictionary = state.place_slot_on_active_asset("gun", str(source_gun.get("id", "")))
	var placed_id: String = str(placed.get("id", ""))
	placed["mirror_x"] = true
	var component: Dictionary = state.begin_edit_placed_slot(placed_id, true)
	_expect(not component.is_empty(), "mounted component enters instance edit context")
	var context: Dictionary = state.get_editing_slot_context()
	_expect(not context.is_empty(), "state exposes ship and component edit context")
	_expect(state.get_canvas_display_asset() == ship, "canvas display asset remains the assembled ship")
	_expect(state.get_active_asset() == component, "drawing data remains the selected component asset")
	var canvas = PixelCanvasScript.new()
	canvas.setup(state)
	var component_w: int = int(component.get("width", 16))
	var component_h: int = int(component.get("height", 16))
	var local_pixel: Vector2i = Vector2i(2, 3)
	var normal_bounds: Rect2i = canvas._component_bounds(context, false)
	var normal_display_pixel: Vector2i = normal_bounds.position + local_pixel
	var normal_mapping: Dictionary = canvas._map_display_pixel_to_component(normal_display_pixel)
	_expect(normal_mapping.get("pixel", Vector2i(-1, -1)) == local_pixel and not bool(normal_mapping.get("mirrored", true)), "normal mounted copy maps ship pixels into component-local coordinates")
	canvas._stamp_pixel(normal_mapping["pixel"], "#12AB34")
	if bool(placed.get("mirror_x", false)):
		var mirror_bounds: Rect2i = canvas._component_bounds(context, true)
		var mirror_display_pixel: Vector2i = mirror_bounds.position + Vector2i(component_w - 1 - local_pixel.x, local_pixel.y)
		var mirror_mapping: Dictionary = canvas._map_display_pixel_to_component(mirror_display_pixel)
		_expect(mirror_mapping.get("pixel", Vector2i(-1, -1)) == local_pixel and bool(mirror_mapping.get("mirrored", false)), "mirrored mounted copy maps back to the same component pixel")
		_expect(canvas._component_local_to_display(local_pixel, true) == mirror_display_pixel, "component-local pixels map back to mirrored ship coordinates")
	var component_layer: Dictionary = state.get_active_layer_dict(component)
	var layer_id: String = str(component_layer.get("id", ""))
	_expect(str(state._resolve_cel_map(component, 0, layer_id).get("2,3", "")) == "#12AB34", "canvas-mapped drawing changes component artwork")
	var ship_preview: Image = state.render_asset_frame_image(ship, 0, true, str(placed.get("z_order", "front")))
	_expect(ship_preview.get_pixel(normal_display_pixel.x, normal_display_pixel.y).is_equal_approx(Color("#12AB34")), "assembled ship component render shows the edited pixel")
	canvas.free()
	state.finish_edit_slot()
	return true

