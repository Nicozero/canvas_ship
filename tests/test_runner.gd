extends SceneTree

const StateScript = preload("res://scripts/core/state.gd")

var passed: int = 0
var failed: int = 0
var state

func _initialize() -> void:
	state = StateScript.new()
	state.init_defaults()

	var test_names: Array[String] = [
		"test_default_editor_palette_and_radial",
		"test_legacy_asset_migration",
		"test_legacy_radial_direction_mapping",
		"test_bundle_replacement_resets_transient_state",
		"test_legacy_bundle_does_not_keep_old_custom_libraries",
		"test_invalid_legacy_bundle_is_rejected",
		"test_undo_restores_editor_selection_and_tool",
		"test_active_profile_fallback_skips_deleted_profiles",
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

func test_undo_restores_editor_selection_and_tool() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	asset["placed_slots"] = [{"id": "placed_test", "slot_type": "accessory", "item_id": "test_part", "x": 4, "y": 4}]
	state.selected_placed_id = "placed_test"
	state.active_tool = "rect"
	state.push_undo()
	asset["placed_slots"].clear()
	state.selected_placed_id = ""
	state.active_tool = "erase"
	_expect(state.undo(), "undo succeeds for editor selection snapshot")
	_expect(str(state.selected_placed_id) == "placed_test", "undo restores selected placed slot")
	_expect(str(state.active_tool) == "rect", "undo restores active tool")
	_expect(state.redo(), "redo succeeds for editor selection snapshot")
	_expect(str(state.selected_placed_id) == "", "redo restores cleared slot selection")
	_expect(str(state.active_tool) == "erase", "redo restores changed active tool")
	return true

func test_active_profile_fallback_skips_deleted_profiles() -> bool:
	state.init_defaults()
	var valid_profile: Dictionary = state.profiles["ship"].duplicate(true)
	state.profiles = {"valid_profile": valid_profile}
	state.profile_order = ["deleted_profile", "valid_profile"]
	state.active_profile_id = "deleted_profile"
	var active: Dictionary = state.get_active_asset()
	_expect(not active.is_empty(), "profile fallback returns an existing asset")
	_expect(str(state.active_profile_id) == "valid_profile", "profile fallback skips deleted profile IDs")
	state.profiles = {"malformed_profile": 42}
	state.profile_order = ["missing_profile"]
	state.active_profile_id = "missing_profile"
	active = state.get_active_asset()
	_expect(not active.is_empty(), "profile fallback restores defaults when no valid profiles remain")
	_expect(str(state.active_profile_id) == "ship", "default profile is restored after malformed profile data")
	state.init_defaults()
	return true
