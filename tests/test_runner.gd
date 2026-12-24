extends SceneTree

const StateScript = preload("res://scripts/core/state.gd")
const ProjectPersistenceScript = preload("res://scripts/core/project_persistence.gd")
const PixelCanvasScript = preload("res://scripts/ui/pixel_canvas.gd")
const TimelineViewScript = preload("res://scripts/ui/timeline_view.gd")
const SlotPickerModalScript = preload("res://scripts/ui/slot_picker_modal.gd")
const ThemeFactory = preload("res://scripts/core/theme_factory.gd")
const PixelSelectionScript = preload("res://scripts/core/pixel_selection.gd")

var passed: int = 0
var failed: int = 0
var state

func _initialize() -> void:
	state = StateScript.new()
	state.init_defaults()

	var test_names: Array[String] = [
		"test_pixel_selection_rect_and_bounds",
		"test_pixel_selection_combine_modes_and_invert",
		"test_pixel_canvas_rectangular_selection_gesture",
		"test_android_buttons_activate_on_press",
		"test_save_scheduler_coalesces_and_flushes",
		"test_scoped_ui_invalidation_domains",
		"test_default_editor_palette_and_radial",
		"test_asset_browser_search_matches_name_and_id",
		"test_library_usage_protects_mounted_and_referenced_assets",
		"test_premade_template_clone_is_independent_and_custom",
		"test_layer_lock_blocks_pixel_and_cel_mutations",
		"test_public_cel_pixel_query",
		"test_frame_clipboard_state_api",
		"test_layer_opacity_compositing_and_merge_safety",
		"test_undo_restores_editor_selection_and_tool",
		"test_pixel_stroke_uses_sparse_undo_history",
		"test_timeline_pixel_refresh_preserves_existing_controls",
		"test_profile_switch_is_undoable",
		"test_profile_switch_preserves_pixel_after_save_reload",
		"test_state_queries_do_not_mutate_editor_selection",
		"test_state_snapshot_rejects_malformed_payloads",
		"test_id_counter_restores_from_project_data",
		"test_pixel_canvas_slot_drag_rejects_out_of_bounds_axes",
		"test_layer_blend_modes_composite_and_persist",
		"test_incremental_frame_pixel_composite_matches_full_render",
		"test_pixel_canvas_rapid_taps_keep_incremental_composite_current",
		"test_pixel_canvas_flood_fill_region_and_boundaries",
		"test_pixel_canvas_line_and_shape_stamping",
		"test_pixel_canvas_rect_preview_bounds",
		"test_pixel_canvas_texture_refresh_signature",
		"test_pixel_canvas_rejects_brush_strokes_on_locked_layers",
		"test_animation_metadata_exports_shared_cels_and_component_transforms",
		"test_mounted_component_in_canvas_edit_context",
		"test_mounted_component_canvas_hit_testing",
		"test_component_rotation_transform_and_bake",
		"test_component_animation_frame_mapping_modes",
		"test_multi_frame_onion_skin_range_and_fade",
		"test_animation_playback_loop_once_and_pingpong_modes",
		"test_legacy_asset_migration",
		"test_legacy_radial_direction_mapping",
		"test_bundle_replacement_resets_transient_state",
		"test_legacy_bundle_does_not_keep_old_custom_libraries",
		"test_invalid_legacy_bundle_is_rejected",
		"test_linked_cels_share_pixels_and_make_unique_preserves_art",
		"test_batch_share_and_clear_cel_are_frame_local",
		"test_copy_paste_cel_is_independent_and_undoable",
		"test_reverse_frame_order_preserves_active_frame_and_exposure",
		"test_duplicate_frame_sequence_materializes_independent_cels",
		"test_legacy_link_chain_migrates_to_shared_content",
		"test_resize_preserves_shared_content_identity",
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

func test_pixel_selection_rect_and_bounds() -> bool:
	var selection = PixelSelectionScript.new()
	selection.configure(6, 5)
	_expect(selection.is_empty(), "new selection starts empty")
	_expect(selection.select_rect(Rect2i(1, 1, 3, 2)), "rectangle creates a selection")
	_expect(selection.get_selected_count() == 6, "rectangle selects its half-open pixel area")
	_expect(selection.contains(1, 1) and selection.contains(3, 2), "selection includes rectangle corners")
	_expect(not selection.contains(4, 2) and not selection.contains(1, 3), "selection excludes right and bottom edges")
	_expect(selection.get_bounds() == Rect2i(1, 1, 3, 2), "selection bounds match selected pixels")
	_expect(selection.select_rect(Rect2i(-2, -1, 4, 3)), "out-of-bounds rectangle is clipped")
	_expect(selection.get_bounds() == Rect2i(0, 0, 2, 2), "clipped selection reports safe canvas bounds")
	_expect(selection.get_selected_count() == 4, "clipped rectangle selects only in-canvas pixels")
	selection.configure(3, 3)
	_expect(selection.is_empty() and selection.get_selected_count() == 0, "dimension change clears stale selection")
	return true


func test_pixel_selection_combine_modes_and_invert() -> bool:
	var selection = PixelSelectionScript.new()
	selection.configure(5, 4)
	selection.select_rect(Rect2i(0, 0, 3, 3))
	_expect(selection.select_rect(Rect2i(2, 1, 3, 3), PixelSelectionScript.MODE_ADD), "add mode expands the selection")
	_expect(selection.get_selected_count() == 16, "add mode forms the union without duplicate pixels")
	_expect(selection.select_rect(Rect2i(1, 1, 2, 2), PixelSelectionScript.MODE_SUBTRACT), "subtract mode removes selected pixels")
	_expect(selection.get_selected_count() == 12, "subtract mode removes only the overlap")
	_expect(selection.select_rect(Rect2i(0, 0, 2, 2), PixelSelectionScript.MODE_INTERSECT), "intersect mode narrows the selection")
	_expect(selection.get_selected_count() == 3, "intersect mode retains only shared pixels")
	_expect(selection.contains(0, 0) and selection.contains(1, 0) and not selection.contains(1, 1), "intersection retains only selected coordinates")
	_expect(selection.invert(), "selection can be inverted")
	_expect(selection.get_selected_count() == 17, "invert selects every previously unselected canvas pixel")
	_expect(not selection.contains(0, 0) and selection.contains(4, 3), "inversion flips membership within canvas bounds")
	var isolated_mask: PackedByteArray = selection.get_mask_copy()
	isolated_mask.fill(0)
	_expect(selection.get_selected_count() == 17, "returned mask is isolated from internal selection data")
	_expect(selection.clear(), "clear removes a non-empty selection")
	_expect(selection.is_empty() and selection.get_bounds().size == Vector2i.ZERO, "cleared selection has empty bounds")
	return true


func test_pixel_canvas_rectangular_selection_gesture() -> bool:
	state.init_defaults()
	var canvas = PixelCanvasScript.new()
	canvas.state = state
	canvas.size = Vector2(480.0, 480.0)
	canvas._update_grid_rect()
	state.active_tool = "select"

	var start_pos: Vector2 = canvas._grid_rect.position + Vector2(3.5, 4.5) * canvas._cell_size
	var end_pos: Vector2 = canvas._grid_rect.position + Vector2(5.5, 6.5) * canvas._cell_size
	canvas._pointer_down(start_pos)
	canvas._pointer_move(end_pos)
	canvas._pointer_up(end_pos)
	_expect(canvas._selection.get_bounds() == Rect2i(3, 4, 3, 3), "marquee selects inclusive drag endpoints")
	_expect(canvas._selection.get_selected_count() == 9, "marquee selects the complete rectangular pixel area")

	var previous_mask: PackedByteArray = canvas._selection.get_mask_copy()
	var pinch_start: Vector2 = canvas._grid_rect.position + Vector2(1.5, 1.5) * canvas._cell_size
	var pinch_end: Vector2 = canvas._grid_rect.position + Vector2(2.5, 2.5) * canvas._cell_size
	canvas._pointer_down(pinch_start)
	canvas._pointer_move(pinch_end)
	canvas._touches = {0: Vector2(100.0, 100.0), 1: Vector2(140.0, 140.0)}
	canvas._begin_pinch()
	canvas._pointer_up(pinch_end)
	_expect(canvas._selection.get_mask_copy() == previous_mask, "pinch navigation cancels an in-progress marquee")
	canvas._touches.clear()
	canvas._pinch_active = false

	var outside_pos: Vector2 = canvas._grid_rect.position + Vector2(10.5, 10.5) * canvas._cell_size
	canvas._pointer_down(outside_pos)
	canvas._pointer_up(outside_pos)
	_expect(canvas._selection.is_empty(), "tap outside the current marquee deselects")
	canvas.free()
	return true

func test_android_buttons_activate_on_press() -> bool:
	var regular_button: Button = Button.new()
	ThemeFactory.style_button(regular_button)
	_expect(regular_button.action_mode == BaseButton.ACTION_MODE_BUTTON_PRESS, "regular editor buttons activate on touch-down")
	var danger_button: Button = Button.new()
	ThemeFactory.style_danger_button(danger_button)
	_expect(danger_button.action_mode == BaseButton.ACTION_MODE_BUTTON_PRESS, "destructive confirmation buttons activate on touch-down")
	regular_button.free()
	danger_button.free()
	return true

func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)

var _save_schedule_requests: int = 0

func _count_save_schedule_request() -> void:
	_save_schedule_requests += 1

var _last_ui_invalidated_domains: int = 0
var _full_state_change_count: int = 0

func _capture_ui_invalidated_domains(domains: int) -> void:
	_last_ui_invalidated_domains = domains

func _count_full_state_change() -> void:
	_full_state_change_count += 1

func test_scoped_ui_invalidation_domains() -> bool:
	state.init_defaults()
	_last_ui_invalidated_domains = 0
	_full_state_change_count = 0
	state.ui_invalidated.connect(Callable(self, "_capture_ui_invalidated_domains"))
	state.state_changed.connect(Callable(self, "_count_full_state_change"))
	var asset: Dictionary = state.get_active_asset()
	var layer_id: String = str(state.get_active_layer_dict(asset).get("id", ""))
	_expect(state.set_layer_opacity(layer_id, 0.75), "layer opacity mutation succeeds")
	var render_domains: int = StateScript.UI_HEADER | StateScript.UI_FRAME_STRIP | StateScript.UI_INSPECTOR | StateScript.UI_CANVAS | StateScript.UI_PREVIEW
	_expect((_last_ui_invalidated_domains & render_domains) == render_domains, "layer opacity invalidates all affected render and inspector views")
	_expect((_last_ui_invalidated_domains & StateScript.UI_TIMELINE) == 0, "layer opacity does not invalidate timeline structure")
	_expect((_last_ui_invalidated_domains & StateScript.UI_RADIALS) == 0, "layer opacity does not invalidate radial controls")
	state.set_layer_locked(layer_id, true)
	_expect((_last_ui_invalidated_domains & (StateScript.UI_HEADER | StateScript.UI_INSPECTOR)) == (StateScript.UI_HEADER | StateScript.UI_INSPECTOR), "layer lock invalidates header and inspector")
	_expect((_last_ui_invalidated_domains & (StateScript.UI_CANVAS | StateScript.UI_FRAME_STRIP)) == 0, "layer lock avoids canvas and frame-strip refresh")
	state.set_layer_visible(layer_id, false)
	_expect((_last_ui_invalidated_domains & (StateScript.UI_FRAME_STRIP | StateScript.UI_CANVAS | StateScript.UI_PREVIEW)) == (StateScript.UI_FRAME_STRIP | StateScript.UI_CANVAS | StateScript.UI_PREVIEW), "layer visibility invalidates frame strip and composited views")
	state.set_layer_visible(layer_id, true)
	state.set_active_frame_exposure_ticks(2)
	_expect((_last_ui_invalidated_domains & (StateScript.UI_FRAME_STRIP | StateScript.UI_PREVIEW)) == (StateScript.UI_FRAME_STRIP | StateScript.UI_PREVIEW), "exposure timing invalidates frame strip and animation preview")
	_expect((_last_ui_invalidated_domains & StateScript.UI_CANVAS) == 0, "exposure timing avoids canvas texture refresh")
	state.set_layer_locked(layer_id, false)
	_last_ui_invalidated_domains = 0
	state.get_active_pixel_map(asset)["2,2"] = "#abcdef"
	state.shift_active_layer(1, 0)
	_expect((_last_ui_invalidated_domains & StateScript.UI_FRAME_STRIP_PIXELS) != 0, "in-place pixel transforms request thumbnail refresh")
	_expect((_last_ui_invalidated_domains & StateScript.UI_FRAME_STRIP) == 0, "in-place pixel transforms do not request structural frame-strip rebuild")
	_expect(_full_state_change_count == 0, "scoped edits do not trigger the full state_changed fallback")
	state.ui_invalidated.disconnect(Callable(self, "_capture_ui_invalidated_domains"))
	state.state_changed.disconnect(Callable(self, "_count_full_state_change"))
	state.init_defaults()
	return true

func test_save_scheduler_coalesces_and_flushes() -> bool:
	state.init_defaults()
	_save_schedule_requests = 0
	state.set_save_scheduler(Callable(self, "_count_save_schedule_request"))
	state.save_to_disk()
	state.save_to_disk()
	_expect(_save_schedule_requests == 2, "repeated edits restart the debounce scheduler")
	_expect(state._save_pending, "scheduled edits remain pending until flushed")
	state.flush_save_to_disk()
	_expect(not state._save_pending, "successful flush clears the pending-save flag")
	state.set_save_scheduler(Callable())
	return true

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

func test_pixel_stroke_uses_sparse_undo_history() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var layer: Dictionary = state.get_active_layer_dict(asset)
	var layer_id: String = str(layer.get("id", ""))
	state.set_active_frame(0, false)
	var pixel_map: Dictionary = state.get_active_pixel_map(asset)
	pixel_map["1,1"] = "#112233"
	state.push_undo_cel()
	state.record_undo_pixel("2,2", pixel_map)
	pixel_map["2,2"] = "#abcdef"
	state.record_undo_pixel("1,1", pixel_map)
	pixel_map.erase("1,1")
	state.commit_pixel_undo()
	var snapshot: Dictionary = state.undo_stack.back()
	var changes: Dictionary = snapshot.get("changes", {})
	_expect(str(snapshot.get("kind", "")) == "cel_patch", "pixel gesture stores a sparse cel patch")
	_expect(not snapshot.has("data"), "pixel gesture does not deep-copy the complete asset")
	_expect(changes.size() == 2, "pixel history stores only the touched coordinates")
	_expect(state.undo(), "sparse pixel patch can be undone")
	asset = state.get_active_asset()
	pixel_map = state.get_active_pixel_map(asset)
	_expect(not pixel_map.has("2,2"), "undo removes a pixel that did not exist before the stroke")
	_expect(str(pixel_map.get("1,1", "")) == "#112233", "undo restores the original value of an erased pixel")
	_expect(state.redo(), "sparse pixel patch can be redone")
	asset = state.get_active_asset()
	pixel_map = state.get_active_pixel_map(asset)
	_expect(str(pixel_map.get("2,2", "")) == "#abcdef", "redo reapplies a newly drawn pixel")
	_expect(not pixel_map.has("1,1"), "redo reapplies an erase operation")

	# Shared exposures point at the same stable cel content ID. Sparse undo must
	# mutate that content in place so every linked exposure observes the restore.
	state.init_defaults()
	asset = state.get_active_asset()
	layer = state.get_active_layer_dict(asset)
	layer_id = str(layer.get("id", ""))
	state.set_active_frame(0, false)
	state.get_active_pixel_map(asset)["3,3"] = "#334455"
	state.add_frame(false)
	state.set_active_frame(1, false)
	_expect(state.link_active_cel_to_frame(0), "second exposure links to the source cel")
	state.undo_stack.clear()
	state.redo_stack.clear()
	pixel_map = state.get_active_pixel_map(asset)
	state.push_undo_cel()
	state.record_undo_pixel("4,4", pixel_map)
	pixel_map["4,4"] = "#fedcba"
	state.commit_pixel_undo()
	_expect(state.undo(), "sparse patch on a linked cel can be undone")
	asset = state.get_active_asset()
	_expect(not state._resolve_cel_map(asset, 0, layer_id).has("4,4"), "undo restores shared content for the source exposure")
	_expect(not state._resolve_cel_map(asset, 1, layer_id).has("4,4"), "undo restores shared content for the linked exposure")
	_expect(state.redo(), "sparse patch on a linked cel can be redone")
	asset = state.get_active_asset()
	_expect(str(state._resolve_cel_map(asset, 0, layer_id).get("4,4", "")) == "#fedcba", "redo restores shared pixel content")
	_expect(str(state._resolve_cel_map(asset, 1, layer_id).get("4,4", "")) == "#fedcba", "redo keeps linked exposure content synchronized")

	# Exercise the real canvas pixel writer: repeated identical dabs should
	# record only the unique coordinates changed by symmetry.
	state.undo_stack.clear()
	state.redo_stack.clear()
	asset = state.get_active_asset()
	var canvas: Control = PixelCanvasScript.new()
	canvas.set("state", state)
	canvas.call("_begin_stroke_context", asset)
	state.push_undo_cel()
	canvas.call("_stamp_pixel", Vector2i(6, 6), "#cafe00")
	canvas.call("_stamp_pixel", Vector2i(6, 6), "#cafe00")
	state.commit_pixel_undo()
	snapshot = state.undo_stack.back()
	changes = snapshot.get("changes", {})
	_expect(changes.size() == 2, "repeated dabs record each symmetry-mapped pixel only once")
	_expect(state.undo(), "canvas-generated sparse stroke can be undone")
	canvas.free()

	# A tap that writes the same color must not retain an empty history entry.
	state.undo_stack.clear()
	state.redo_stack.clear()
	state.push_undo_cel()
	state.commit_pixel_undo()
	_expect(state.undo_stack.is_empty(), "no-op pixel gesture does not grow undo history")
	state.init_defaults()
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
	_expect(str((asset["layers"][0] as Dictionary).get("blend_mode", "")) == "normal", "normalization materializes the default blend mode")
	_expect((asset["frames"] as Array).size() == 1 and str((asset["frames"][0] as Dictionary).get("id", "")) == "kept_frame", "normalization retains valid frames and skips malformed entries")
	state.init_defaults()
	return true

func test_layer_ids_are_repaired_without_losing_cel_data() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var layers: Array = asset["layers"]
	var original_id: String = str((layers[0] as Dictionary).get("id", ""))
	state.get_active_pixel_map(asset)["2,3"] = "#abcdef"
	var duplicate_index: int = layers.size()
	layers.append({"id": original_id, "name": "Duplicate"})
	layers.append({"name": "Missing ID"})
	state.ensure_frame_layers(asset)
	var duplicate_id: String = str((layers[duplicate_index] as Dictionary).get("id", ""))
	var missing_id: String = str((layers[duplicate_index + 1] as Dictionary).get("id", ""))
	_expect(not duplicate_id.is_empty() and duplicate_id != original_id, "duplicate layer ID receives a fresh ID")
	_expect(not missing_id.is_empty() and missing_id != original_id and missing_id != duplicate_id, "missing layer ID receives a fresh ID")
	_expect(str(state._resolve_cel_map(asset, 0, original_id).get("2,3", "")) == "#abcdef", "original layer artwork remains intact")
	_expect(str(state._resolve_cel_map(asset, 0, duplicate_id).get("2,3", "")) == "#abcdef", "duplicate layer migration preserves a copy of the source cel")
	_expect(state._get_cel_content_id(asset, 0, original_id) != state._get_cel_content_id(asset, 0, duplicate_id), "repaired duplicate layer receives independent content identity")
	state.init_defaults()
	return true

func test_duplicate_frame_ids_are_repaired_without_retargeting_links() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var layer_id: String = str(state.get_active_layer_dict(asset).get("id", ""))
	var frames: Array = asset.get("frames", [])
	var first: Dictionary = frames[0]
	var first_id: String = str(first.get("id", ""))
	state.get_active_pixel_map(asset)["1,2"] = "#123456"
	var duplicate_index: int = frames.size()
	frames.append({"id": first_id, "layers": {layer_id: {}}, "links": {layer_id: first_id}})
	state.ensure_frame_layers(asset)
	var second: Dictionary = frames[duplicate_index]
	var second_id: String = str(second.get("id", ""))
	_expect(not second_id.is_empty() and second_id != first_id, "duplicate frame ID receives a fresh stable ID")
	_expect(state._find_frame_index(asset, first_id) == 0, "first frame keeps its original ID")
	_expect(state._get_cel_content_id(asset, duplicate_index, layer_id) == state._get_cel_content_id(asset, 0, layer_id), "legacy link continues to reference the intended frame's shared content")
	_expect(str(state._resolve_cel_map(asset, duplicate_index, layer_id).get("1,2", "")) == "#123456", "repaired duplicate frame resolves the intended shared pixels")
	_expect(str(second.get("id", "")) == second_id, "repeated normalization keeps repaired frame ID stable")
	state.init_defaults()
	return true

func test_malformed_link_cycles_recover_local_pixels() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var layer_id: String = str(state.get_active_layer_dict(asset).get("id", ""))
	var frames: Array = asset.get("frames", [])
	var first: Dictionary = frames[0]
	var second: Dictionary = frames[1]
	asset.erase("cel_contents")
	for frame in frames:
		(frame as Dictionary).erase("cels")
		(frame as Dictionary).erase("links")
	var first_layers: Dictionary = first.get("layers", {})
	first_layers[layer_id] = {"1,1": "#112233"}
	first["layers"] = first_layers
	var second_layers: Dictionary = second.get("layers", {})
	second_layers[layer_id] = {"3,4": "#abcdef"}
	second["layers"] = second_layers
	first["links"] = {layer_id: str(second.get("id", ""))}
	second["links"] = {layer_id: str(first.get("id", ""))}
	state.ensure_frame_layers(asset)
	var first_id: String = state._get_cel_content_id(asset, 0, layer_id)
	var second_id: String = state._get_cel_content_id(asset, 1, layer_id)
	_expect(not first_id.is_empty() and first_id == second_id, "legacy cyclic exposure migrates to one shared cel identity")
	_expect(str(state._resolve_cel_map(asset, 0, layer_id).get("3,4", "")) == "#abcdef", "cycle recovery preserves the local artwork at the repaired edge")
	_expect(not first.has("links") and not second.has("links"), "legacy link chains are removed after migration")
	state.init_defaults()
	return true

func test_linked_cels_share_pixels_and_make_unique_preserves_art() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var layer_id: String = str(state.get_active_layer_dict(asset).get("id", ""))
	state.set_active_frame(0, false)
	state.get_active_pixel_map(asset)["2,3"] = "#ff0000"
	state.set_active_frame(1, false)
	_expect(state.link_active_cel_to_frame(0), "second frame can share the first frame's cel content")
	asset = state.get_active_asset()
	_expect(state.is_cel_linked(asset, 1, layer_id), "shared cel is detected by content identity")
	_expect(state._get_cel_content_id(asset, 0, layer_id) == state._get_cel_content_id(asset, 1, layer_id), "both frames reference the same content ID")
	state.get_active_pixel_map(asset)["4,5"] = "#00ff00"
	state.set_active_frame(0, false)
	_expect(str(state.get_active_pixel_map(asset).get("4,5", "")) == "#00ff00", "editing shared content updates every frame using it")
	state.set_active_frame(1, false)
	_expect(state.make_active_cel_unique(), "shared cel can be made unique")
	asset = state.get_active_asset()
	_expect(not state.is_cel_linked(asset, 1, layer_id), "Make Unique detaches only the selected frame")
	_expect(str(state.get_active_pixel_map(asset).get("2,3", "")) == "#ff0000" and str(state.get_active_pixel_map(asset).get("4,5", "")) == "#00ff00", "Make Unique preserves visible pixels")
	state.get_active_pixel_map(asset)["6,7"] = "#0000ff"
	state.set_active_frame(0, false)
	_expect(not state.get_active_pixel_map(asset).has("6,7"), "editing unique content no longer affects the other frame")
	state.set_active_frame(1, false)
	_expect(state.undo(), "Make Unique can be undone")
	_expect(state.is_cel_linked(state.get_active_asset(), 1, layer_id), "undo restores shared content identity")
	_expect(state.redo(), "Make Unique can be redone")
	_expect(not state.is_cel_linked(state.get_active_asset(), 1, layer_id), "redo restores independent content identity")
	state.init_defaults()
	return true

func test_linked_cels_can_reference_any_frame_without_cycles() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var layer_id: String = str(state.get_active_layer_dict(asset).get("id", ""))
	state.set_active_frame(0, false)
	state.get_active_pixel_map(asset)["5,6"] = "#abcdef"
	state.add_frame(false)
	state.add_frame(false)
	state.set_active_frame(2, false)
	state.get_active_pixel_map(asset)["5,6"] = "#abcdef"
	state.set_active_frame(1, false)
	_expect(state.link_active_cel_to_frame(2), "middle frame can share content from a later frame")
	asset = state.get_active_asset()
	_expect(state._get_cel_content_id(asset, 1, layer_id) == state._get_cel_content_id(asset, 2, layer_id), "arbitrary frame sharing uses the same content ID")
	state.set_active_frame(2, false)
	_expect(not state.link_active_cel_to_frame(1), "linking already shared content is a no-op")
	state.set_active_frame(0, false)
	_expect(state.link_active_cel_to_frame(2), "first frame can also share the same content resource")
	asset = state.get_active_asset()
	_expect(state.is_cel_linked(asset, 0, layer_id) and state.is_cel_linked(asset, 1, layer_id), "one content resource can be referenced by multiple frames")
	state.init_defaults()
	return true

func test_deleting_link_source_preserves_linked_cel() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var layer_id: String = str(state.get_active_layer_dict(asset).get("id", ""))
	state.set_active_frame(0, false)
	state.get_active_pixel_map(asset)["1,1"] = "#abcdef"
	state.set_active_frame(1, false)
	_expect(state.link_active_cel_to_frame(0), "two frames share the same content before deletion")
	_expect(state.delete_frame(0), "source frame can be deleted")
	asset = state.get_active_asset()
	_expect(not state.is_cel_linked(asset, 0, layer_id), "remaining frame becomes the sole reference without a dangling source")
	_expect(str(state._resolve_cel_map(asset, 0, layer_id).get("1,1", "")) == "#abcdef", "shared pixels survive deletion of the frame that first created them")
	_expect(asset.get("cel_contents", {}).has(state._get_cel_content_id(asset, 0, layer_id)), "content resource remains while a cel references it")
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
	var layers: Array = asset.get("layers", [])
	var base_id: String = str((layers[0] as Dictionary).get("id", ""))
	state.get_active_pixel_map(asset)["1,1"] = "#AABBCC"
	state.set_active_frame(1, false)
	_expect(state.link_active_cel_to_frame(0), "source and target frame share content")
	state.duplicate_layer(0)
	asset = state.get_active_asset()
	var duplicated_id: String = str((asset["layers"][0] as Dictionary).get("id", ""))
	_expect(duplicated_id != base_id, "duplicated layer receives a new stable ID")
	_expect(str(state._resolve_cel_map(asset, 1, duplicated_id).get("1,1", "")) == "#AABBCC", "duplicated layer copies resolved pixels")
	_expect(not state.is_cel_linked(asset, 1, duplicated_id), "duplicated layer receives independent cel content")
	var count_before: int = (asset["layers"] as Array).size()
	state.merge_layer_down(0)
	asset = state.get_active_asset()
	_expect((asset["layers"] as Array).size() == count_before - 1, "merge removes the upper layer")
	_expect(str(state._resolve_cel_map(asset, 1, base_id).get("1,1", "")) == "#AABBCC", "merge retains the visible composite")
	_expect(state.undo(), "layer merge can be undone")
	_expect(state.undo(), "layer duplication can be undone")
	state.init_defaults()
	return true

func test_frame_reordering_preserves_selection_and_links() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var layer_id: String = str(state.get_active_layer_dict(asset).get("id", ""))
	state.set_active_frame(0, false)
	state.get_active_pixel_map(asset)["0,0"] = "#123456"
	state.set_active_frame(1, false)
	_expect(state.link_active_cel_to_frame(0), "two frames share content before reordering")
	var shared_id: String = state._get_cel_content_id(asset, 1, layer_id)
	_expect(state.move_frame(0, 1), "first frame can move one position later")
	asset = state.get_active_asset()
	_expect(state.active_frame_idx == 0, "selected frame identity stays selected when another frame moves")
	_expect(state._get_cel_content_id(asset, 0, layer_id) == shared_id, "frame reordering does not change content identity")
	_expect(str(state.get_active_pixel_map(asset).get("0,0", "")) == "#123456", "shared pixels resolve after frame reordering")
	_expect(state.undo(), "frame reorder can be undone")
	_expect(state.active_frame_idx == 1, "undo restores selected frame index")
	_expect(state.redo(), "frame reorder can be redone")
	_expect(state.active_frame_idx == 0, "redo restores selected frame index")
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
	var layer_id: String = str(state.get_active_layer_dict(asset).get("id", ""))
	state.set_active_frame(0, false)
	state.get_active_pixel_map(asset)["3,4"] = "#c0ffee"
	_expect(state.set_active_frame_exposure_ticks(5), "source frame exposure is set before export")
	state.set_active_frame(1, false)
	_expect(state.link_active_cel_to_frame(0), "second frame shares source content before export")
	var original_content_id: String = state._get_cel_content_id(asset, 0, layer_id)
	var exported: String = state.export_asset_json(asset)
	state.init_defaults()
	_expect(state.import_json_text(exported) == "Imported asset (v2).", "animation asset JSON imports successfully")
	var restored: Dictionary = state.get_active_asset()
	var restored_frames: Array = restored.get("frames", [])
	_expect(state.get_frame_exposure_ticks(restored_frames[0]) == 5, "frame exposure survives asset JSON roundtrip")
	_expect(state._get_cel_content_id(restored, 0, layer_id) == original_content_id, "stable cel content ID survives asset JSON roundtrip")
	_expect(state._get_cel_content_id(restored, 1, layer_id) == original_content_id, "shared cel relationship survives asset JSON roundtrip")
	state.set_active_frame(1, false)
	_expect(str(state.get_active_pixel_map(restored).get("3,4", "")) == "#c0ffee", "shared pixel data resolves after JSON roundtrip")
	state.init_defaults()
	return true

func test_duplicating_linked_frame_creates_independent_cels() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var layer_id: String = str(state.get_active_layer_dict(asset).get("id", ""))
	state.set_active_frame(0, false)
	state.get_active_pixel_map(asset)["2,2"] = "#abcdef"
	state.set_active_frame(1, false)
	_expect(state.link_active_cel_to_frame(0), "source frame for duplication shares content")
	_expect(state.set_active_frame_exposure_ticks(4), "shared frame exposure is configured")
	state.add_frame(true)
	asset = state.get_active_asset()
	_expect(state.active_frame_idx == 2, "duplicate frame is selected after insertion")
	_expect(not state.is_cel_linked(asset, 2, layer_id), "duplicated frame receives independent content")
	_expect(str(state.get_active_pixel_map(asset).get("2,2", "")) == "#abcdef", "duplicate receives a copy of shared pixels")
	_expect(state.get_frame_exposure_ticks(asset["frames"][2]) == 4, "duplicate preserves source exposure")
	state.get_active_pixel_map(asset)["5,5"] = "#123456"
	state.set_active_frame(0, false)
	_expect(not state.get_active_pixel_map(asset).has("5,5"), "editing duplicate does not modify original shared content")
	state.init_defaults()
	return true

func test_layer_reorder_preserves_linked_cels_and_selection_history() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var layers: Array = asset.get("layers", [])
	var original_id: String = str((layers[0] as Dictionary).get("id", ""))
	asset["layers"] = [(layers[0] as Dictionary).duplicate(true)]
	state.ensure_frame_layers(asset)
	state.set_active_frame(0, false)
	state.get_active_pixel_map(asset)["1,1"] = "#111111"
	state.add_layer()
	asset = state.get_active_asset()
	layers = asset.get("layers", [])
	var first_id: String = str((layers[0] as Dictionary).get("id", ""))
	var second_id: String = original_id
	state.get_active_pixel_map(asset)["2,2"] = "#222222"
	state.set_active_frame(1, false)
	state.active_layer_idx = 0
	_expect(state.link_active_cel_to_frame(0), "first layer shares its source content")
	state.active_layer_idx = 1
	_expect(state.link_active_cel_to_frame(0), "second layer shares its source content")
	state.active_layer_idx = 0
	state.move_layer(0, 1)
	asset = state.get_active_asset()
	layers = asset.get("layers", [])
	_expect(str((layers[1] as Dictionary).get("id", "")) == first_id, "reorder moves first layer below second")
	_expect(str((layers[state.active_layer_idx] as Dictionary).get("id", "")) == first_id, "selected layer identity follows reordered position")
	_expect(state.is_cel_linked(asset, 1, first_id), "first layer shared content remains attached to its stable ID")
	_expect(state.is_cel_linked(asset, 1, second_id), "second layer shared content remains attached to its stable ID")
	_expect(str(state._resolve_cel_map(asset, 1, first_id).get("2,2", "")) == "#222222", "first layer pixels resolve after reorder")
	_expect(str(state._resolve_cel_map(asset, 1, second_id).get("1,1", "")) == "#111111", "second layer pixels resolve after reorder")
	_expect(state.undo(), "layer reorder can be undone")
	_expect(state.redo(), "layer reorder can be redone")
	state.init_defaults()
	return true

func test_link_chain_deletion_undo_redo_and_roundtrip() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var layer_id: String = str(state.get_active_layer_dict(asset).get("id", ""))
	asset["frames"] = [(asset["frames"][0] as Dictionary).duplicate(true)]
	asset["cel_contents"] = {}
	(asset["frames"][0] as Dictionary).erase("cels")
	state.ensure_frame_layers(asset)
	state.set_active_frame(0, false)
	state.get_active_pixel_map(asset)["7,9"] = "#abcdef"
	state.add_frame(false)
	state.set_active_frame(1, false)
	_expect(state.link_active_cel_to_frame(0), "second frame shares the original cel")
	state.add_frame(false)
	state.set_active_frame(2, false)
	_expect(state.link_active_cel_to_frame(1), "third frame shares the same cel resource")
	var shared_id: String = state._get_cel_content_id(asset, 2, layer_id)
	state.set_active_frame(2, false)
	_expect(state.delete_frame(0), "first frame in a shared-content group can be deleted")
	asset = state.get_active_asset()
	_expect(state.active_frame_idx == 1, "deletion keeps the previously selected frame active")
	_expect(state._get_cel_content_id(asset, 0, layer_id) == shared_id, "remaining frames retain the shared content ID")
	_expect(state.undo(), "frame deletion can be undone")
	asset = state.get_active_asset()
	_expect((asset["frames"] as Array).size() == 3, "undo restores deleted frame")
	_expect(state._get_cel_content_id(asset, 2, layer_id) == shared_id, "undo restores content references")
	_expect(state.redo(), "frame deletion can be redone")
	asset = state.get_active_asset()
	_expect((asset["frames"] as Array).size() == 2, "redo reapplies frame deletion")
	_expect(state._get_cel_content_id(asset, 1, layer_id) == shared_id, "redo keeps remaining content reference valid")
	var exported: String = state.export_asset_json(asset)
	state.init_defaults()
	_expect(state.import_json_text(exported) == "Imported asset (v2).", "shared animation exports and imports")
	asset = state.get_active_asset()
	_expect(state._get_cel_content_id(asset, 1, layer_id) == shared_id, "roundtrip preserves shared cel identity")
	_expect(str(state._resolve_cel_map(asset, 1, layer_id).get("7,9", "")) == "#abcdef", "roundtrip preserves shared pixels")
	state.init_defaults()
	return true

func test_duplicating_linked_frame_materializes_every_layer() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var original_layer_id: String = str(state.get_active_layer_dict(asset).get("id", ""))
	state.set_active_frame(0, false)
	state.get_active_pixel_map(asset)["1,1"] = "#111111"
	state.add_layer()
	asset = state.get_active_asset()
	var added_layer_id: String = str(state.get_active_layer_dict(asset).get("id", ""))
	state.get_active_pixel_map(asset)["2,2"] = "#222222"
	state.set_active_frame(1, false)
	state.active_layer_idx = 0
	_expect(state.link_active_cel_to_frame(0), "new layer shares its source content")
	state.active_layer_idx = 1
	_expect(state.link_active_cel_to_frame(0), "original layer shares its source content")
	state.add_frame(true)
	asset = state.get_active_asset()
	_expect(not state.is_cel_linked(asset, 2, original_layer_id), "duplicate materializes original layer content")
	_expect(not state.is_cel_linked(asset, 2, added_layer_id), "duplicate materializes added layer content")
	state.active_layer_idx = 0
	_expect(str(state.get_active_pixel_map(asset).get("2,2", "")) == "#222222", "duplicate retains added layer pixels")
	state.active_layer_idx = 1
	_expect(str(state.get_active_pixel_map(asset).get("1,1", "")) == "#111111", "duplicate retains original layer pixels")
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
	placed["rotation"] = 1
	var output_size: Vector2i = state.get_rotated_component_size(component_w, component_h, 1)
	var anchor_x: int = int(placed.get("x", 0))
	var anchor_y: int = int(placed.get("y", 0))
	var test_pixel: Vector2i = Vector2i(anchor_x - int(output_size.x / 2.0) + 1, anchor_y - int(output_size.y / 2.0) + 1)
	var canvas = PixelCanvasScript.new()
	canvas.setup(state)
	var selected_bounds: Rect2i = canvas._placed_component_bounds(ship, placed, false)
	_expect(selected_bounds.size == output_size, "selection outline bounds follow the rotated component footprint")
	_expect(canvas._find_placed_slot_at_pixel(ship, test_pixel) == placed_id, "canvas hit testing finds a mounted component body")
	if bool(placed.get("mirror_x", false)):
		var mirrored_pixel: Vector2i = Vector2i(int(ship.get("width", 32)) - 1 - anchor_x - int(output_size.x / 2.0) + 1, anchor_y - int(output_size.y / 2.0) + 1)
		var mirrored_bounds: Rect2i = canvas._placed_component_bounds(ship, placed, true)
		_expect(mirrored_bounds.size == output_size and mirrored_bounds.position.x != selected_bounds.position.x, "mirrored selection outline follows the mirrored rotated footprint")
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
	placed["rotation"] = 1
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
	var local_pixel: Vector2i = Vector2i(2, 9)
	var normal_bounds: Rect2i = canvas._component_bounds(context, false)
	var normal_display_pixel: Vector2i = normal_bounds.position + state.transform_component_pixel(local_pixel, component_w, component_h, 1)
	var normal_mapping: Dictionary = canvas._map_display_pixel_to_component(normal_display_pixel)
	_expect(normal_mapping.get("pixel", Vector2i(-1, -1)) == local_pixel and not bool(normal_mapping.get("mirrored", true)), "normal mounted copy maps ship pixels into component-local coordinates")
	canvas._stamp_pixel(normal_mapping["pixel"], "#12AB34")
	if bool(placed.get("mirror_x", false)):
		var mirror_bounds: Rect2i = canvas._component_bounds(context, true)
		var mirror_display_pixel: Vector2i = mirror_bounds.position + state.transform_component_pixel(local_pixel, component_w, component_h, 1, true)
		var mirror_mapping: Dictionary = canvas._map_display_pixel_to_component(mirror_display_pixel)
		_expect(mirror_mapping.get("pixel", Vector2i(-1, -1)) == local_pixel and bool(mirror_mapping.get("mirrored", false)), "mirrored mounted copy maps back to the same component pixel")
		_expect(canvas._component_local_to_display(local_pixel, true) == mirror_display_pixel, "component-local pixels map back to mirrored ship coordinates")
	var component_layer: Dictionary = state.get_active_layer_dict(component)
	var layer_id: String = str(component_layer.get("id", ""))
	_expect(str(state._resolve_cel_map(component, 0, layer_id).get("2,9", "")) == "#12AB34", "canvas-mapped drawing changes component artwork")
	var ship_preview: Image = state.render_asset_frame_image(ship, 0, true, str(placed.get("z_order", "front")))
	_expect(ship_preview.get_pixel(normal_display_pixel.x, normal_display_pixel.y).is_equal_approx(Color("#12AB34")), "assembled ship component render shows the edited pixel")
	var component_frames: Array = component.get("frames", [])
	if component_frames.size() > 1:
		state.onion_skin = true
		state.set_active_frame(1, false)
		canvas.refresh_textures()
		var rotated_size: Vector2i = state.get_rotated_component_size(component_w, component_h, 1)
		_expect(canvas._onion_tex != null and canvas._onion_tex.get_width() == rotated_size.x and canvas._onion_tex.get_height() == rotated_size.y, "onion skin uses the rotated component footprint")
		_expect(canvas._mirrored_onion_tex != null and canvas._mirrored_onion_tex.get_width() == rotated_size.x, "mirrored component receives its own rotated onion skin")
	canvas.free()
	state.finish_edit_slot()
	return true


func test_legacy_link_chain_migrates_to_shared_content() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var layer_id: String = str(state.get_active_layer_dict(asset).get("id", ""))
	while (asset["frames"] as Array).size() > 1:
		(asset["frames"] as Array).pop_back()
	asset.erase("cel_contents")
	var base_frame: Dictionary = asset["frames"][0]
	base_frame.erase("cels")
	base_frame["links"] = {}
	state.set_active_frame(0, false)
	state.add_frame(false)
	state.add_frame(false)
	var frames: Array = asset["frames"]
	var first: Dictionary = frames[0]
	var middle: Dictionary = frames[1]
	var last: Dictionary = frames[2]
	for frame in frames:
		(frame as Dictionary).erase("cels")
		(frame as Dictionary)["layers"] = {layer_id: {}}
	last["layers"][layer_id] = {"7,8": "#abcdef"}
	first["links"] = {layer_id: str(middle.get("id", ""))}
	middle["links"] = {layer_id: str(last.get("id", ""))}
	asset.erase("cel_contents")
	state.ensure_frame_layers(asset)
	var shared_id: String = state._get_cel_content_id(asset, 0, layer_id)
	_expect(not shared_id.is_empty(), "legacy link chain receives a stable content ID")
	_expect(shared_id == state._get_cel_content_id(asset, 1, layer_id) and shared_id == state._get_cel_content_id(asset, 2, layer_id), "all legacy chain frames reference the same payload")
	_expect(str(state._resolve_cel_map(asset, 0, layer_id).get("7,8", "")) == "#abcdef", "legacy chain migration preserves the source pixels")
	state.init_defaults()
	return true

func test_resize_preserves_shared_content_identity() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var layer_id: String = str(state.get_active_layer_dict(asset).get("id", ""))
	state.set_active_frame(0, false)
	state.get_active_pixel_map(asset)["2,3"] = "#abcdef"
	state.set_active_frame(1, false)
	_expect(state.link_active_cel_to_frame(0), "frames share content before resize")
	var original_id: String = state._get_cel_content_id(asset, 0, layer_id)
	state.resize_active_asset(40, 40, "center")
	asset = state.get_active_asset()
	_expect(state._get_cel_content_id(asset, 0, layer_id) == original_id and state._get_cel_content_id(asset, 1, layer_id) == original_id, "resize retains shared content identity")
	_expect(str(state._resolve_cel_map(asset, 0, layer_id).get("6,7", "")) == "#abcdef", "resize shifts shared pixels once")
	_expect(str(state._resolve_cel_map(asset, 1, layer_id).get("6,7", "")) == "#abcdef", "all frames still resolve the resized shared pixels")
	state.init_defaults()
	return true


func test_batch_share_and_clear_cel_are_frame_local() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var layer_id: String = str(state.get_active_layer_dict(asset).get("id", ""))
	state.set_active_frame(0, false)
	state.get_active_pixel_map(asset)["4,4"] = "#abcdef"
	state.add_frame(false)
	state.add_frame(false)
	state.set_active_frame(0, false)
	var targets: Array[int] = [1, 2, 1, 0, 99]
	_expect(state.share_active_cel_with_frames(targets) == 2, "batch share applies once to each valid target frame")
	asset = state.get_active_asset()
	var shared_id: String = state._get_cel_content_id(asset, 0, layer_id)
	_expect(state._get_cel_content_id(asset, 1, layer_id) == shared_id and state._get_cel_content_id(asset, 2, layer_id) == shared_id, "all target frames reference the active cel content")
	state.set_active_frame(2, false)
	state.get_active_pixel_map(asset)["5,5"] = "#123456"
	state.set_active_frame(1, false)
	_expect(str(state.get_active_pixel_map(asset).get("5,5", "")) == "#123456", "edits propagate across the whole shared group")
	_expect(state.clear_active_cel(), "clear cel detaches and clears only the active frame")
	asset = state.get_active_asset()
	_expect(state._resolve_cel_map(asset, 1, layer_id).is_empty(), "cleared frame has no pixels")
	_expect(state._get_cel_content_id(asset, 1, layer_id) != shared_id, "clearing creates independent empty content")
	_expect(str(state._resolve_cel_map(asset, 0, layer_id).get("5,5", "")) == "#123456" and str(state._resolve_cel_map(asset, 2, layer_id).get("5,5", "")) == "#123456", "other shared frames keep their artwork")
	_expect(state.undo(), "clear cel can be undone")
	_expect(state._get_cel_content_id(state.get_active_asset(), 1, layer_id) == shared_id, "undo restores the shared content reference")
	state.init_defaults()
	return true


func test_component_rotation_transform_and_bake() -> bool:
	state.init_defaults()
	var ship: Dictionary = state.get_active_asset()
	var source_gun: Dictionary = state.libraries["gun"][0]
	state.ensure_frame_layers(source_gun)
	source_gun["width"] = 3
	source_gun["height"] = 2
	for frame_idx in range((source_gun["frames"] as Array).size()):
		for layer_variant in source_gun["layers"]:
			var source_layer_id: String = str((layer_variant as Dictionary).get("id", ""))
			state._resolve_cel_map(source_gun, frame_idx, source_layer_id).clear()
	var source_layer_id: String = str((source_gun["layers"][0] as Dictionary).get("id", ""))
	state._resolve_cel_map(source_gun, 0, source_layer_id)["0,0"] = "#ff0000"
	var placed: Dictionary = state.place_slot_on_active_asset("gun", str(source_gun.get("id", "")))
	placed["x"] = 16
	placed["y"] = 16
	placed["rotation"] = 1
	placed["mirror_x"] = true
	var rotated: Image = state.render_asset_frame_image(ship, 0, true)
	_expect(rotated.get_width() == 32 and rotated.get_height() == 32, "rotated attachment remains clipped to ship canvas")
	_expect(rotated.get_pixel(16, 15).is_equal_approx(Color("#ff0000")), "90-degree rotation transforms the source pixel clockwise")
	_expect(rotated.get_pixel(14, 15).is_equal_approx(Color("#ff0000")), "mirrored attachment copy uses the rotated footprint")
	var placed_id: String = str(placed.get("id", ""))
	_expect(state.bake_placed_slot(placed_id), "rotated attachment can be baked into the active ship layer")
	var baked: Image = state.render_asset_frame_image(ship, 0, true)
	_expect(baked.get_pixel(16, 15).is_equal_approx(Color("#ff0000")), "bake preserves rotated component pixels")
	_expect(baked.get_pixel(14, 15).is_equal_approx(Color("#ff0000")), "bake preserves mirrored rotated pixels")
	state.init_defaults()
	return true


func test_component_animation_frame_mapping_modes() -> bool:
	state.init_defaults()
	var sync_slot: Dictionary = {"animation_mode": "sync", "frame_offset": 1}
	_expect(state.get_placed_component_frame_index(sync_slot, 0, 3) == 1, "sync mode starts at the configured frame offset")
	_expect(state.get_placed_component_frame_index(sync_slot, 2, 3) == 0, "sync mode wraps with the ship frame index")
	var hold_slot: Dictionary = {"animation_mode": "hold", "frame_offset": 4}
	_expect(state.get_placed_component_frame_index(hold_slot, 0, 3) == 1, "hold mode fixes the component to its offset frame")
	_expect(state.get_placed_component_frame_index(hold_slot, 2, 3) == 1, "hold mode ignores ship frame changes")
	var reverse_slot: Dictionary = {"animation_mode": "reverse", "frame_offset": 1}
	_expect(state.get_placed_component_frame_index(reverse_slot, 0, 3) == 1, "reverse mode begins at its configured offset")
	_expect(state.get_placed_component_frame_index(reverse_slot, 2, 3) == 2, "reverse mode plays against ship frame progression")
	_expect(state.get_placed_component_frame_index({}, 2, 3) == 2, "legacy instances default to synchronized playback")
	var gun: Dictionary = state.libraries["gun"][0]
	var placed: Dictionary = state.place_slot_on_active_asset("gun", str(gun.get("id", "")))
	_expect(str(placed.get("animation_mode", "")) == "sync" and int(placed.get("frame_offset", -1)) == 0, "newly mounted components default to follow-ship animation")
	state.init_defaults()
	return true


func test_copy_paste_cel_is_independent_and_undoable() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var layer_id: String = str(state.get_active_layer_dict(asset).get("id", ""))
	state.set_active_frame(0, false)
	state.get_active_pixel_map(asset)["3,5"] = "#abcdef"
	_expect(state.copy_active_cel(), "active cel can be copied to the cel clipboard")
	var source_content_id: String = state._get_cel_content_id(asset, 0, layer_id)
	state.set_active_frame(1, false)
	var target_before: Dictionary = state._resolve_cel_map(asset, 1, layer_id).duplicate(true)
	_expect(state.paste_active_cel(), "copied cel can be pasted into another frame")
	asset = state.get_active_asset()
	var pasted_content_id: String = state._get_cel_content_id(asset, 1, layer_id)
	_expect(pasted_content_id != source_content_id, "pasted cel receives independent content identity")
	_expect(str(state._resolve_cel_map(asset, 1, layer_id).get("3,5", "")) == "#abcdef", "pasted cel preserves the copied pixels")
	_expect(not state.is_cel_linked(asset, 1, layer_id), "copy/paste does not create a shared cel")
	_expect(state.undo(), "cel paste can be undone")
	_expect(state._resolve_cel_map(state.get_active_asset(), 1, layer_id) == target_before, "undo restores the target frame's previous cel pixels")
	_expect(state.redo(), "cel paste can be redone")
	asset = state.get_active_asset()
	state.get_active_pixel_map(asset)["6,7"] = "#123456"
	state.set_active_frame(0, false)
	_expect(not state.get_active_pixel_map(asset).has("6,7"), "editing pasted cel does not affect the copied source")
	_expect(str(state.get_active_pixel_map(asset).get("3,5", "")) == "#abcdef", "source artwork remains unchanged after independent paste")
	state.init_defaults()
	return true


func test_reverse_frame_order_preserves_active_frame_and_exposure() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	while (asset.get("frames", []) as Array).size() < 3:
		state.add_frame(false)
	asset = state.get_active_asset()
	var frames: Array = asset.get("frames", [])
	var original_ids: Array[String] = []
	for frame_idx in range(frames.size()):
		var frame: Dictionary = frames[frame_idx]
		original_ids.append(str(frame.get("id", "")))
		state.set_active_frame(frame_idx, false)
		state.get_active_pixel_map(asset)["%d,0" % frame_idx] = "#%06x" % (0x110000 + frame_idx * 0x101)
		state.set_active_frame_exposure_ticks(frame_idx + 1)
	state.set_active_frame(0, false)
	var selected_id: String = str((frames[0] as Dictionary).get("id", ""))
	_expect(state.reverse_frames(), "animation frame order can be reversed")
	asset = state.get_active_asset()
	frames = asset.get("frames", [])
	_expect(str((frames[0] as Dictionary).get("id", "")) == original_ids[2] and str((frames[2] as Dictionary).get("id", "")) == original_ids[0], "reverse swaps frame order without rebuilding cels")
	_expect(str((frames[state.active_frame_idx] as Dictionary).get("id", "")) == selected_id and state.active_frame_idx == 2, "reverse keeps the same frame selected")
	_expect(state.get_frame_exposure_ticks(frames[0]) == 3 and state.get_frame_exposure_ticks(frames[2]) == 1, "exposure settings travel with their frames")
	_expect(state.undo(), "reverse operation can be undone")
	asset = state.get_active_asset()
	_expect(str((asset["frames"][0] as Dictionary).get("id", "")) == original_ids[0] and state.active_frame_idx == 0, "undo restores original order and selection")
	_expect(state.redo(), "reverse operation can be redone")
	_expect(str((state.get_active_asset()["frames"][0] as Dictionary).get("id", "")) == original_ids[2], "redo restores reversed order")
	state.init_defaults()
	return true

func test_duplicate_frame_sequence_materializes_independent_cels() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var layer_id: String = str(state.get_active_layer_dict(asset).get("id", ""))
	while (asset.get("frames", []) as Array).size() < 2:
		state.add_frame(false)
	asset = state.get_active_asset()
	var original_count: int = (asset["frames"] as Array).size()
	state.set_active_frame(0, false)
	state.get_active_pixel_map(asset)["1,1"] = "#abcdef"
	state.set_active_frame(1, false)
	_expect(state.link_active_cel_to_frame(0), "source sequence can contain shared cels before duplication")
	_expect(state.set_active_frame_exposure_ticks(5), "source sequence exposure is configured")
	var source_content_id: String = state._get_cel_content_id(asset, 0, layer_id)
	_expect(state.duplicate_frame_sequence(), "entire animation sequence can be duplicated")
	asset = state.get_active_asset()
	var frames: Array = asset.get("frames", [])
	_expect(frames.size() == original_count * 2, "sequence duplication appends one copy of every frame")
	_expect(state.active_frame_idx == original_count, "first duplicated frame becomes active")
	var duplicate_first_id: String = state._get_cel_content_id(asset, original_count, layer_id)
	var duplicate_second_id: String = state._get_cel_content_id(asset, original_count + 1, layer_id)
	_expect(duplicate_first_id != source_content_id and duplicate_second_id != source_content_id, "duplicated sequence does not reuse source content IDs")
	_expect(duplicate_first_id != duplicate_second_id, "each duplicated frame receives independent cel content")
	_expect(str(state._resolve_cel_map(asset, original_count, layer_id).get("1,1", "")) == "#abcdef" and str(state._resolve_cel_map(asset, original_count + 1, layer_id).get("1,1", "")) == "#abcdef", "duplicated frames preserve the visible shared source pixels")
	_expect(state.get_frame_exposure_ticks(frames[original_count + 1]) == 5, "duplicated sequence preserves frame exposure metadata")
	_expect(state.undo(), "sequence duplication can be undone")
	_expect((state.get_active_asset()["frames"] as Array).size() == original_count, "undo removes the duplicated sequence")
	_expect(state.redo(), "sequence duplication can be redone")
	_expect((state.get_active_asset()["frames"] as Array).size() == original_count * 2, "redo restores the duplicated sequence")
	state.init_defaults()
	return true


func test_multi_frame_onion_skin_range_and_fade() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	while (asset.get("frames", []) as Array).size() < 5:
		state.add_frame(false)
	state.set_active_frame(2, false)
	state.onion_skin = true
	state.onion_skin_prev_frames = 2
	state.onion_skin_next_frames = 2
	state.onion_skin_opacity = 0.4
	var canvas = PixelCanvasScript.new()
	canvas.setup(state)
	_expect(canvas._onion_prev_layers.size() == 2, "onion skin can show multiple previous frames")
	_expect(canvas._onion_next_layers.size() == 2, "onion skin can show multiple next frames")
	_expect(is_equal_approx(float((canvas._onion_prev_layers[0] as Dictionary)["alpha"]), 0.4), "nearest previous ghost uses configured opacity")
	_expect(is_equal_approx(float((canvas._onion_prev_layers[1] as Dictionary)["alpha"]), 0.2), "distant previous ghosts fade with frame distance")
	_expect(is_equal_approx(float((canvas._onion_next_layers[0] as Dictionary)["alpha"]), 0.4), "nearest next ghost uses configured opacity")
	_expect(canvas._onion_tex != null and canvas._onion_next_tex != null, "single-frame compatibility textures remain available")
	canvas.free()
	state.init_defaults()
	return true


func test_asset_browser_search_matches_name_and_id() -> bool:
	var browser = SlotPickerModalScript.new()
	var item: Dictionary = {"name": "Pulse Orb", "id": "bullet_pulse_orb"}
	_expect(browser._item_matches_search(item, ""), "empty asset search shows every item")
	_expect(browser._item_matches_search(item, "pulse"), "asset search matches names case-insensitively")
	_expect(browser._item_matches_search(item, "PULSE ORB"), "asset search matches full names")
	_expect(browser._item_matches_search(item, "bullet_pulse"), "asset search can match stable asset IDs")
	_expect(not browser._item_matches_search(item, "thruster"), "asset search excludes non-matching items")
	browser.free()
	return true


func test_animation_playback_loop_once_and_pingpong_modes() -> bool:
	state.init_defaults()
	var loop_step: Dictionary = state.advance_animation_frame(2, 3, 1, "loop")
	_expect(int(loop_step["frame"]) == 0 and not bool(loop_step["finished"]), "loop playback wraps from the last frame to the first")
	var once_middle: Dictionary = state.advance_animation_frame(1, 3, 1, "once")
	_expect(int(once_middle["frame"]) == 2 and not bool(once_middle["finished"]), "once playback advances normally before the final frame")
	var once_end: Dictionary = state.advance_animation_frame(2, 3, 1, "once")
	_expect(int(once_end["frame"]) == 2 and bool(once_end["finished"]), "once playback stops on the final frame")
	var pingpong_end: Dictionary = state.advance_animation_frame(2, 3, 1, "pingpong")
	_expect(int(pingpong_end["frame"]) == 1 and int(pingpong_end["direction"]) == -1, "ping-pong reverses at the last frame without duplicating it")
	var pingpong_start: Dictionary = state.advance_animation_frame(0, 3, -1, "pingpong")
	_expect(int(pingpong_start["frame"]) == 1 and int(pingpong_start["direction"]) == 1, "ping-pong reverses at the first frame")
	var reverse_once: Dictionary = state.advance_animation_frame(0, 3, -1, "once")
	_expect(int(reverse_once["frame"]) == 0 and bool(reverse_once["finished"]), "reverse once playback stops at the first frame")
	state._apply_bundle({"animation_playback_mode": "pingpong"})
	_expect(state.animation_playback_mode == "pingpong", "playback mode persists through settings load")
	state._apply_bundle({"animation_playback_mode": "unknown"})
	_expect(state.animation_playback_mode == "loop", "unknown saved playback modes safely fall back to loop")
	state.init_defaults()
	return true


func test_library_usage_protects_mounted_and_referenced_assets() -> bool:
	state.init_defaults()
	var custom_gun: Dictionary = state.create_new_library_item("gun", "Test Gun")
	var gun_id: String = str(custom_gun.get("id", ""))
	var placed: Dictionary = state.place_slot_on_active_asset("gun", gun_id)
	_expect(state.get_library_item_usage_count("gun", gun_id) == 1, "mounted gun usage is counted across ship profiles")
	_expect(not state.delete_library_item("gun", gun_id), "mounted custom gun cannot be deleted")
	var ship: Dictionary = state.get_active_asset()
	(ship.get("placed_slots", []) as Array).erase(placed)
	_expect(state.get_library_item_usage_count("gun", gun_id) == 0, "unplacing a gun clears its usage count")
	_expect(state.delete_library_item("gun", gun_id), "unused custom gun can be deleted")
	var custom_bullet: Dictionary = state.create_new_library_item("bullet", "Test Bullet")
	var bullet_id: String = str(custom_bullet.get("id", ""))
	var linked_gun: Dictionary = state.create_new_library_item("gun", "Linked Gun")
	linked_gun["bullet_id"] = bullet_id
	_expect(state.get_library_item_usage_count("bullet", bullet_id) == 1, "gun bullet references count as asset usage")
	_expect(not state.delete_library_item("bullet", bullet_id), "bullet referenced by a gun cannot be deleted")
	linked_gun["bullet_id"] = "pulse_orb"
	_expect(state.get_library_item_usage_count("bullet", bullet_id) == 0, "changing the gun's bullet link clears the old usage")
	_expect(state.delete_library_item("bullet", bullet_id), "unreferenced custom bullet can be deleted")
	state.init_defaults()
	return true


func test_animation_metadata_exports_shared_cels_and_component_transforms() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var layer_id: String = str(state.get_active_layer_dict(asset).get("id", ""))
	state.set_active_frame(0, false)
	state.get_active_pixel_map(asset)["2,2"] = "#abcdef"
	var targets: Array[int] = [1]
	_expect(state.share_active_cel_with_frames(targets) == 1, "metadata fixture shares a cel between frames")
	var gun: Dictionary = state.libraries["gun"][0]
	var placed: Dictionary = state.place_slot_on_active_asset("gun", str(gun.get("id", "")))
	asset = state.get_active_asset()
	var placed_id: String = str(placed.get("id", ""))
	asset = state.get_active_asset()
	placed = state.get_placed_slot(asset, placed_id)
	_expect(not placed.is_empty(), "metadata fixture can retrieve its newly mounted component")
	placed["rotation"] = 2
	placed["animation_mode"] = "reverse"
	placed["frame_offset"] = 1
	var metadata: Dictionary = state.export_animation_metadata(asset)
	_expect(str(metadata.get("format", "")) == "starforge.animation.v2", "animation metadata uses the shared-cel schema version")
	var frames: Array = metadata.get("frames", [])
	var first_frame_cels: Array = frames[0].get("cels", [])
	var second_frame_cels: Array = frames[1].get("cels", [])
	_expect(str(first_frame_cels[0].get("content_id", "")) == state._get_cel_content_id(asset, 0, layer_id), "metadata exports stable cel content IDs")
	_expect((first_frame_cels[0].get("shared_with_frames", []) as Array).has(2), "metadata identifies other frames sharing the same cel")
	_expect((second_frame_cels[0].get("shared_with_frames", []) as Array).has(1), "shared frame metadata points back to the first frame")
	var components: Array = metadata.get("placed_components", [])
	var component_metadata: Dictionary = {}
	for component_variant in components:
		if str((component_variant as Dictionary).get("id", "")) == placed_id:
			component_metadata = component_variant
			break
	_expect(not component_metadata.is_empty(), "metadata includes the newly mounted component instance")
	_expect(int(component_metadata.get("rotation", -1)) == 2, "metadata exports component rotation")
	_expect(str(component_metadata.get("animation_mode", "")) == "reverse" and int(component_metadata.get("frame_offset", -1)) == 1, "metadata exports component animation mode and offset")
	state.init_defaults()
	return true



func test_premade_template_clone_is_independent_and_custom() -> bool:
	state.init_defaults()
	var premade: Dictionary = state.libraries["gun"][0]
	state.ensure_frame_layers(premade)
	var source_layer_id: String = str((premade["layers"][0] as Dictionary).get("id", ""))
	state._resolve_cel_map(premade, 0, source_layer_id)["2,2"] = "#abcdef"
	var clone: Dictionary = state.clone_item_to_custom("gun", str(premade.get("id", "")))
	_expect(not clone.is_empty(), "premade asset can be used as a template")
	_expect(str(clone.get("id", "")) != str(premade.get("id", "")) and not bool(clone.get("premade", true)), "template creates a new custom asset identity")
	_expect(str(state._resolve_cel_map(clone, 0, source_layer_id).get("2,2", "")) == "#abcdef", "template copy preserves the source artwork")
	state._resolve_cel_map(clone, 0, source_layer_id)["3,3"] = "#123456"
	_expect(not state._resolve_cel_map(premade, 0, source_layer_id).has("3,3"), "editing the custom template copy does not modify the premade source")
	state.init_defaults()
	return true


func test_frame_clipboard_state_api() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	state.ensure_frame_layers(asset)
	var frames: Array = asset.get("frames", [])
	if frames.size() < 2:
		state.add_frame(false)
		frames = asset.get("frames", [])
	state.set_active_frame(0, false)
	var pixels: Dictionary = state.get_active_pixel_map(asset)
	pixels.clear()
	pixels["1,2"] = "#abcdef"
	_expect(state.set_active_frame_exposure_ticks(4), "frame clipboard source exposure is configured")
	_expect(state.copy_frame_to_clipboard(0), "frame can be copied through the state API")
	state.set_active_frame(1, false)
	var target_pixels: Dictionary = state.get_active_pixel_map(asset)
	target_pixels.clear()
	_expect(state.paste_frame_from_clipboard(1), "frame clipboard can be pasted through the state API")
	_expect(str(state.get_active_pixel_map(asset).get("1,2", "")) == "#abcdef", "frame paste restores pixel content")
	_expect(state.get_frame_exposure_ticks((asset.get("frames", []) as Array)[1]) == 4, "frame paste restores exposure timing")
	_expect(not state.is_cel_linked(asset, 1, str(state.get_active_layer_dict(asset).get("id", ""))), "frame paste creates independent cel content")
	_expect(state.undo(), "frame paste can be undone")
	asset = state.get_active_asset()
	_expect(state.get_active_pixel_map(asset).is_empty(), "undo restores target frame pixels")
	_expect(state.get_frame_exposure_ticks((asset.get("frames", []) as Array)[1]) == 1, "undo restores target exposure")
	return true

func test_public_cel_pixel_query() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	state.ensure_frame_layers(asset)
	var layer: Dictionary = state.get_active_layer_dict(asset)
	var layer_id: String = str(layer.get("id", ""))
	var pixels: Dictionary = state.get_active_pixel_map(asset)
	pixels.clear()
	_expect(not state.has_cel_pixels(asset, 0, layer_id), "public cel query reports an empty cel")
	pixels["2,3"] = "#abcdef"
	_expect(state.has_cel_pixels(asset, 0, layer_id), "public cel query reports populated pixel content")
	var pixels_copy: Dictionary = state.get_cel_pixels_copy(asset, 0, layer_id)
	_expect(pixels_copy == pixels, "public cel copy returns the expected pixel values")
	pixels_copy["4,5"] = "#123456"
	_expect(not pixels.has("4,5"), "mutating a public cel copy cannot change stored pixels")
	pixels.clear()
	return true

func test_layer_lock_blocks_pixel_and_cel_mutations() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var layer: Dictionary = state.get_active_layer_dict(asset)
	var layer_id: String = str(layer.get("id", ""))
	state.get_active_pixel_map(asset)["2,2"] = "#abcdef"
	_expect(state.set_layer_locked(layer_id, true), "layer can be locked")
	_expect(state.is_layer_locked(asset, layer_id) and state.is_active_layer_locked(asset), "layer lock state is queryable")
	var before: Dictionary = state.get_active_pixel_map(asset).duplicate(true)
	_expect(not state.clear_active_cel(), "locked layer cannot clear its active cel")
	var share_targets: Array[int] = [1]
	_expect(state.share_active_cel_with_frames(share_targets) == 0, "locked layer cannot change cel sharing references")
	_expect(not state.link_active_cel_to_frame(1), "legacy share entry point also respects layer locks")
	_expect(state.copy_active_cel(), "locked layer can still be copied")
	_expect(not state.paste_active_cel(), "locked layer cannot paste a cel")
	state.flip_active_layer(true)
	state.shift_active_layer(1, 0)
	_expect(state.get_active_pixel_map(asset) == before, "flip and shift leave locked layer pixels unchanged")
	_expect(state.set_layer_locked(layer_id, false), "layer can be unlocked")
	_expect(not state.is_active_layer_locked(asset), "unlocked layer permits pixel edits")
	state.add_layer()
	var new_layer: Dictionary = state.get_active_layer_dict(asset)
	_expect(not bool(new_layer.get("locked", true)), "new layers start unlocked")
	state.set_layer_locked(layer_id, true)
	state.duplicate_layer(1)
	var duplicated_layer: Dictionary = state.get_active_layer_dict(asset)
	_expect(not bool(duplicated_layer.get("locked", true)), "duplicating a locked layer creates an unlocked editable copy")
	state.init_defaults()
	return true

func test_pixel_canvas_rect_preview_bounds() -> bool:
	var canvas: Control = PixelCanvasScript.new()
	var forward: Rect2i = canvas.call("_get_rect_shape_preview_bounds", Vector2i(2, 3), Vector2i(6, 7), {})
	var reverse: Rect2i = canvas.call("_get_rect_shape_preview_bounds", Vector2i(6, 7), Vector2i(2, 3), {})
	_expect(forward == Rect2i(2, 3, 5, 5), "rectangle preview bounds include both endpoints")
	_expect(reverse == forward, "rectangle preview bounds are direction independent")
	canvas.free()
	return true

func test_pixel_canvas_texture_refresh_signature() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	state.ensure_frame_layers(asset)
	var canvas = PixelCanvasScript.new()
	canvas.state = state
	var initial_signature: String = canvas._get_texture_refresh_signature()
	asset["sym_x"] = not bool(asset.get("sym_x", false))
	_expect(canvas._get_texture_refresh_signature() == initial_signature, "drawing symmetry does not invalidate rendered canvas textures")
	var layer: Dictionary = state.get_active_layer_dict(asset)
	var layer_id: String = str(layer.get("id", ""))
	state.set_layer_opacity(layer_id, 0.75)
	var opacity_signature: String = canvas._get_texture_refresh_signature()
	_expect(opacity_signature != initial_signature, "layer opacity invalidates the composite texture signature")
	state.onion_skin = true
	state.onion_skin_prev_frames = 1
	_expect(canvas._get_texture_refresh_signature() != opacity_signature, "onion-skin settings invalidate overlay texture signatures")
	var frames: Array = asset.get("frames", [])
	if frames.size() < 2:
		state.add_frame(false)
		asset = state.get_active_asset()
		frames = asset.get("frames", [])
	state.set_active_frame(0, false)
	var neighbor_frames: Array[int] = [1]
	_expect(state.share_active_cel_with_frames(neighbor_frames) > 0, "onion signature fixture shares the source cel with a neighbor")
	state.set_active_frame(1, false)
	var shared_onion_signature: String = canvas._get_texture_refresh_signature()
	state.set_active_frame(0, false)
	state.make_active_cel_unique()
	state.set_active_frame(1, false)
	_expect(canvas._get_texture_refresh_signature() != shared_onion_signature, "shared neighbor cel changes invalidate onion-skin textures")
	canvas.invalidate_texture_signature()
	_expect(str(canvas.get("_texture_refresh_signature")) == "", "explicit in-place pixel invalidation clears the render signature")
	return true

func test_pixel_canvas_line_and_shape_stamping() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	state.ensure_frame_layers(asset)
	asset["sym_x"] = false
	asset["sym_y"] = false
	var canvas = PixelCanvasScript.new()
	canvas.state = state
	canvas._begin_stroke_context(asset)
	var pixel_map: Dictionary = state.get_active_pixel_map(asset)
	pixel_map.clear()

	var center: Vector2i = Vector2i(8, 8)
	var endpoints: Array[Vector2i] = [
		Vector2i(12, 10), Vector2i(10, 12), Vector2i(6, 12), Vector2i(4, 10),
		Vector2i(4, 6), Vector2i(6, 4), Vector2i(10, 4), Vector2i(12, 6)
	]
	for endpoint in endpoints:
		var points: Array = canvas._bresenham(center, endpoint)
		_expect(not points.is_empty(), "Bresenham returns points for every octant")
		if not points.is_empty():
			_expect(points[0] == center and points[points.size() - 1] == endpoint, "Bresenham includes both endpoints")
		for point_index in range(1, points.size()):
			var previous: Vector2i = points[point_index - 1]
			var current: Vector2i = points[point_index]
			_expect(maxi(absi(current.x - previous.x), absi(current.y - previous.y)) == 1, "Bresenham points remain adjacent")
	canvas._stamp_line(Vector2i(2, 2), Vector2i(5, 2), "#abcdef")
	_expect(pixel_map.has("2,2") and pixel_map.has("5,2") and pixel_map.has("4,2"), "direct line stamping writes every point and includes its endpoint")
	pixel_map.clear()
	canvas._stamp_shape("rect", Vector2i(2, 2), Vector2i(4, 4), "#123456")
	_expect(pixel_map.size() == 8 and not pixel_map.has("3,3"), "rectangle outline stamps only its perimeter")
	pixel_map.clear()
	canvas._stamp_shape("rect_fill", Vector2i(2, 2), Vector2i(4, 4), "#123456")
	_expect(pixel_map.size() == 9 and pixel_map.has("3,3"), "filled rectangle stamps its complete interior")
	pixel_map.clear()
	canvas._stamp_line(Vector2i(7, 7), Vector2i(7, 7), "#fedcba")
	_expect(pixel_map.size() == 1 and pixel_map.has("7,7"), "zero-length line stamps exactly one pixel")
	canvas._clear_stroke_context()
	return true

func test_pixel_canvas_flood_fill_region_and_boundaries() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var pixels: Dictionary = state.get_active_pixel_map(asset)
	pixels.clear()
	# Enclose a 3x3 empty region with a solid border so the expected fill is exact.
	for x in range(1, 6):
		pixels["%d,1" % x] = "#000000"
		pixels["%d,5" % x] = "#000000"
	for y in range(1, 6):
		pixels["1,%d" % y] = "#000000"
		pixels["5,%d" % y] = "#000000"
	var canvas = PixelCanvasScript.new()
	canvas.setup(state)
	canvas._begin_stroke_context(asset)
	canvas._flood_fill(Vector2i(2, 2), "#00ff00")
	for y in range(2, 5):
		for x in range(2, 5):
			_expect(str(pixels.get("%d,%d" % [x, y], "")) == "#00ff00", "flood fill colors enclosed cell %d,%d" % [x, y])
	_expect(str(pixels.get("0,0", "")) == "", "flood fill does not cross the enclosing border")
	_expect(str(pixels.get("1,2", "")) == "#000000", "flood fill preserves boundary pixels")
	canvas._clear_stroke_context()
	canvas.free()
	state.init_defaults()
	return true


func test_pixel_canvas_rejects_brush_strokes_on_locked_layers() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var layer: Dictionary = state.get_active_layer_dict(asset)
	var layer_id: String = str(layer.get("id", ""))
	var canvas = PixelCanvasScript.new()
	canvas.size = Vector2(320, 320)
	canvas.setup(state)
	var screen_point: Vector2 = canvas._grid_rect.position + Vector2(2.5, 2.5) * canvas._cell_size
	state.set_layer_locked(layer_id, true)
	state.active_tool = "brush"
	canvas._pointer_down(screen_point)
	_expect(not canvas._drawing and not state.get_active_pixel_map(asset).has("2,2"), "locked layer rejects brush input without changing pixels")
	canvas.free()
	state.init_defaults()
	return true


func test_state_queries_do_not_mutate_editor_selection() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var original_frame_idx: int = int(asset.get("frame_idx", 0))
	state.active_layer_idx = 999
	var selected_layer: Dictionary = state.get_active_layer_dict(asset)
	_expect(not selected_layer.is_empty(), "layer query safely resolves an out-of-range selection")
	_expect(state.active_layer_idx == 999, "layer query does not rewrite the stored selection")
	var malformed_asset: Dictionary = {"layers": [], "frames": []}
	_expect(state.get_active_layer_dict(malformed_asset).is_empty(), "empty layer data is rejected without normalization")
	_expect((malformed_asset["layers"] as Array).is_empty(), "layer query leaves malformed source arrays unchanged")
	_expect(state.get_active_frame_dict(malformed_asset).is_empty(), "empty frame data is rejected without normalization")
	_expect((malformed_asset["frames"] as Array).is_empty(), "frame query leaves malformed source arrays unchanged")

	state.active_frame_idx = 999
	var selected_frame: Dictionary = state.get_active_frame_dict(asset)
	_expect(not selected_frame.is_empty(), "frame query safely resolves an out-of-range playhead")
	_expect(state.active_frame_idx == 999, "frame query does not rewrite the stored playhead")
	_expect(int(asset.get("frame_idx", 0)) == original_frame_idx, "frame query does not write frame_idx into the asset")

	state.active_profile_id = "missing_profile"
	_expect(not state.get_active_asset().is_empty(), "invalid active profile has a read-only fallback asset")
	_expect(state.active_profile_id == "missing_profile", "asset query does not rewrite an invalid profile selection")
	state.active_profile_id = "ship"
	state.editing_slot = {"edit_mode": "library", "slot_type": "gun", "item_id": "missing_item"}
	var editing_slot_before: Dictionary = state.editing_slot.duplicate(true)
	_expect(not state.get_active_asset().is_empty(), "unresolved edit target falls back without crashing")
	_expect(state.editing_slot == editing_slot_before, "asset query does not silently clear an unresolved edit session")

	state.init_defaults()
	asset = state.get_active_asset()
	var frame_idx_before_snapshot: int = int(asset.get("frame_idx", 0))
	state.active_frame_idx = mini(1, (asset.get("frames", []) as Array).size() - 1)
	state._make_snapshot()
	_expect(int(asset.get("frame_idx", 0)) == frame_idx_before_snapshot, "snapshot creation does not mutate the live asset frame index")
	state.init_defaults()
	return true


func test_state_snapshot_rejects_malformed_payloads() -> bool:
	state.init_defaults()
	var before: Dictionary = state.get_active_asset().duplicate(true)
	state._apply_snapshot({})
	state._apply_snapshot({"data": []})
	state._apply_snapshot({"data": {}})
	state._apply_snapshot({"data": {"layers": [], "frames": []}})
	state._apply_snapshot({"is_slot": true, "data": before})
	state._apply_snapshot({"profile_id": "missing_profile", "data": before})
	_expect(state.get_active_asset() == before, "malformed or stale snapshots do not mutate the active asset")
	state.init_defaults()
	return true


func test_id_counter_restores_from_project_data() -> bool:
	state.init_defaults()
	state._id_counter = 100
	state._apply_bundle({
		"id_counter": 900,
		"profile_order": state.profile_order.duplicate(),
		"active_profile_id": state.active_profile_id,
	})
	_expect(state._id_counter >= 900, "persisted ID counter is restored from project data")
	var generated_id: String = state.next_id("test")
	var generated_parts: PackedStringArray = generated_id.split("_")
	var generated_suffix: int = generated_parts[generated_parts.size() - 1].to_int()
	_expect(generated_suffix > 900, "next ID advances beyond the restored counter")

	var temp_path: String = "user://state_id_counter_test.json"
	var persistence = ProjectPersistenceScript.new()
	persistence.setup(state, temp_path, [], int(state._project_persistence.schema_version))
	state._id_counter = 1200
	state._save_pending = true
	persistence.flush_save_to_disk()
	var file: FileAccess = FileAccess.open(temp_path, FileAccess.READ)
	_expect(file != null, "ID counter test save file is written")
	if file != null:
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		file.close()
		_expect(typeof(parsed) == TYPE_DICTIONARY and int((parsed as Dictionary).get("id_counter", -1)) == 1200, "project save persists the current ID counter")
		state._id_counter = 100
		state._apply_bundle(parsed)
		_expect(state._id_counter >= 1200, "project reload restores the saved ID counter")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path))

	var legacy_profiles: Dictionary = state.profiles.duplicate(true)
	var legacy_ship: Dictionary = legacy_profiles["ship"]
	var legacy_layers: Array = legacy_ship.get("layers", [])
	var legacy_layer: Dictionary = legacy_layers[0]
	legacy_layer["id"] = "layer_975"
	legacy_layers[0] = legacy_layer
	legacy_ship["layers"] = legacy_layers
	legacy_profiles["ship"] = legacy_ship
	state._id_counter = 100
	state._apply_bundle({
		"profiles": legacy_profiles,
		"profile_order": state.profile_order.duplicate(),
		"active_profile_id": "ship",
	})
	_expect(state._id_counter >= 975, "legacy project IDs advance the counter when no counter field exists")
	state.init_defaults()
	return true


func test_pixel_canvas_slot_drag_rejects_out_of_bounds_axes() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var gun_items: Array = state.libraries.get("gun", [])
	var gun_id: String = str((gun_items[0] as Dictionary).get("id", ""))
	var slot_id: String = state.next_id("pl")
	var placed_slot: Dictionary = {
		"id": slot_id,
		"slot_type": "gun",
		"item_id": gun_id,
		"x": 8,
		"y": 8,
	}
	(asset["placed_slots"] as Array).append(placed_slot)
	state.selected_placed_id = slot_id
	var canvas = PixelCanvasScript.new()
	canvas.size = Vector2(320, 320)
	canvas.setup(state)
	canvas._dragging_slot = true
	canvas._slot_orig_pos = Vector2i(8, 8)
	canvas._slot_drag_start_px = Vector2i(8, 8)
	canvas._update_slot_drag(Vector2i(9, -1))
	_expect(int(placed_slot.get("x", -1)) == 8 and int(placed_slot.get("y", -1)) == 8, "negative Y does not move a dragged slot")
	canvas._update_slot_drag(Vector2i(9, 32))
	_expect(int(placed_slot.get("x", -1)) == 8 and int(placed_slot.get("y", -1)) == 8, "Y at the canvas height does not move a dragged slot")
	canvas._update_slot_drag(Vector2i(-1, 9))
	_expect(int(placed_slot.get("x", -1)) == 8 and int(placed_slot.get("y", -1)) == 8, "negative X does not move a dragged slot")
	canvas.free()
	state.init_defaults()
	return true


func test_layer_blend_modes_composite_and_persist() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var layers: Array = asset.get("layers", [])
	for frame_idx in range((asset.get("frames", []) as Array).size()):
		for layer_variant in layers:
			var layer: Dictionary = layer_variant
			state._resolve_cel_map(asset, frame_idx, str(layer.get("id", ""))).clear()
	var bottom: Dictionary = layers[layers.size() - 1]
	var bottom_id: String = str(bottom.get("id", ""))
	state._resolve_cel_map(asset, 0, bottom_id)["2,2"] = "#0000ff"
	state.add_layer()
	asset = state.get_active_asset()
	var top: Dictionary = state.get_active_layer_dict(asset)
	var top_id: String = str(top.get("id", ""))
	state._resolve_cel_map(asset, 0, top_id)["2,2"] = "#ff0000"
	var expected: Dictionary = {
		"normal": Color("#ff0000"),
		"multiply": Color("#000000"),
		"screen": Color("#ff00ff"),
		"add": Color("#ff00ff"),
	}
	for mode in ["normal", "multiply", "screen", "add"]:
		if mode != "normal":
			_expect(state.set_layer_blend_mode(top_id, mode), "layer blend mode changes to %s" % mode)
		asset = state.get_active_asset()
		var result: Color = state.render_asset_frame_image(asset, 0, false).get_pixel(2, 2)
		_expect(result.is_equal_approx(expected[mode]), "%s blend mode composites expected pixel color" % mode)
	_expect(not state.set_layer_blend_mode(top_id, "unsupported"), "unsupported blend modes are rejected")
	state.set_layer_blend_mode(top_id, "multiply")
	asset = state.get_active_asset()
	var layer_count_before_merge: int = (asset.get("layers", []) as Array).size()
	state.merge_layer_down(0)
	asset = state.get_active_asset()
	_expect((asset.get("layers", []) as Array).size() == layer_count_before_merge, "merge refuses to flatten non-normal blend modes")
	_expect(state.undo(), "blend mode changes participate in undo history")
	state.init_defaults()
	return true


func test_incremental_frame_pixel_composite_matches_full_render() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var layers: Array = asset.get("layers", [])
	for layer_variant in layers:
		var layer: Dictionary = layer_variant
		state._resolve_cel_map(asset, 0, str(layer.get("id", ""))).clear()
	var bottom: Dictionary = layers[layers.size() - 1]
	var bottom_id: String = str(bottom.get("id", ""))
	state._resolve_cel_map(asset, 0, bottom_id)["3,3"] = "#336699"
	state._resolve_cel_map(asset, 0, bottom_id)["4,4"] = "#22aa44"
	state.add_layer()
	asset = state.get_active_asset()
	var top: Dictionary = state.get_active_layer_dict(asset)
	var top_id: String = str(top.get("id", ""))
	var top_pixels: Dictionary = state._resolve_cel_map(asset, 0, top_id)
	top_pixels["3,3"] = "#ff000080"
	top_pixels["4,4"] = "#ffffffff"
	state.set_layer_opacity(top_id, 0.65)
	for blend_mode in ["normal", "multiply", "screen", "add"]:
		state.set_layer_blend_mode(top_id, blend_mode)
		var incremental: Image = state.render_asset_frame_image(asset, 0, false)
		top_pixels["3,3"] = "#ff00ff40"
		top_pixels.erase("4,4")
		var changed_points: Array[Vector2i] = [Vector2i(3, 3), Vector2i(4, 4), Vector2i(-1, 0)]
		state.update_asset_frame_pixels(asset, 0, incremental, changed_points)
		var expected: Image = state.render_asset_frame_image(asset, 0, false)
		for y in range(expected.get_height()):
			for x in range(expected.get_width()):
				_expect(incremental.get_pixel(x, y).is_equal_approx(expected.get_pixel(x, y)), "%s incremental composite at %d,%d: got %s expected %s" % [blend_mode, x, y, str(incremental.get_pixel(x, y)), str(expected.get_pixel(x, y))])
		top_pixels["3,3"] = "#80ff0000"
		top_pixels["4,4"] = "#ffffffff"
	state.init_defaults()
	return true


func test_pixel_canvas_rapid_taps_keep_incremental_composite_current() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var frames: Array = asset.get("frames", [])
	if frames.size() > 1:
		state.set_active_frame(0, false)
		var linked_frames: Array[int] = [1]
		state.share_active_cel_with_frames(linked_frames)
	asset = state.get_active_asset()
	var canvas = PixelCanvasScript.new()
	canvas.state = state
	canvas._active_layers_image = state.render_asset_frame_image(asset, 0, false)
	canvas._active_layers_tex = ImageTexture.create_from_image(canvas._active_layers_image)
	var undo_count_before: int = state.undo_stack.size()
	# Model separate quick tap gestures, each with its own sparse undo transaction.
	for tap_index in range(12):
		canvas._begin_stroke_context(asset)
		state.push_undo_cel()
		canvas._stamp_pixel(Vector2i(tap_index, tap_index), "#abcdef")
		canvas._active_layer_refresh_pending = true
		canvas._flush_active_layer_texture_refresh()
		state.commit_pixel_undo()
		canvas._clear_stroke_context()
	_expect(state.undo_stack.size() == undo_count_before + 12, "rapid taps remain separate undo transactions")
	var render_metrics: Dictionary = canvas.get_render_diagnostics()
	_expect(int(render_metrics.get("incremental_refresh_count", 0)) == 12, "each rapid tap uses an incremental composite refresh")
	var last_dirty_pixel_count: int = int(render_metrics.get("last_dirty_pixel_count", 0))
	_expect(last_dirty_pixel_count >= 1 and last_dirty_pixel_count <= 4, "each tap refreshes only its changed pixel and symmetry copies")
	var expected_active: Image = state.render_asset_frame_image(asset, 0, false)
	var expected_shared: Image = state.render_asset_frame_image(asset, 1, false) if frames.size() > 1 else expected_active
	for y in range(expected_active.get_height()):
		for x in range(expected_active.get_width()):
			_expect(canvas._active_layers_image.get_pixel(x, y).is_equal_approx(expected_active.get_pixel(x, y)), "rapid tap composite matches full render at %d,%d" % [x, y])
			if frames.size() > 1:
				_expect(expected_shared.get_pixel(x, y).is_equal_approx(expected_active.get_pixel(x, y)), "linked exposure reflects rapid tap at %d,%d" % [x, y])
	canvas.free()
	state.init_defaults()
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
	state.init_defaults()
	return true



func test_timeline_pixel_refresh_preserves_existing_controls() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var timeline: ScrollContainer = TimelineViewScript.new()
	root.add_child(timeline)
	timeline.setup(state, Callable(), Callable(), Callable(), Callable(), Callable())
	timeline.rebuild()
	var cells: Array = timeline.get("_cell_buttons")
	var target_button: Button = null
	for cell_variant in cells:
		var cell_data: Dictionary = cell_variant
		if int(cell_data.get("frame", -1)) == 0 and int(cell_data.get("layer", -1)) == state.active_layer_idx:
			target_button = cell_data.get("button") as Button
			break
	_expect(target_button != null, "timeline creates the active cel control")
	if target_button == null:
		timeline.free()
		state.init_defaults()
		return true
	var original_instance_id: int = target_button.get_instance_id()
	var pixel_map: Dictionary = state.get_active_pixel_map(asset)
	pixel_map.clear()
	timeline.refresh_pixel_state()
	_expect(target_button.text == "·", "empty cel starts with an empty indicator")
	pixel_map["0,0"] = "#ffffff"
	timeline.refresh_pixel_state()
	_expect(target_button.text == "●", "pixel refresh updates empty cel indicator")
	_expect(target_button.get_instance_id() == original_instance_id, "pixel refresh preserves existing timeline control")
	pixel_map.erase("0,0")
	timeline.refresh_pixel_state()
	_expect(target_button.text == "·", "pixel refresh clears indicator after last pixel is erased")
	timeline.free()
	state.init_defaults()
	return true

func test_profile_switch_is_undoable() -> bool:
	state.init_defaults()
	state.active_tool = "rect"
	state.selected_placed_id = "selection_before_switch"
	var original_profile_id: String = state.active_profile_id
	_expect(state.activate_profile("bullet"), "switching to another profile succeeds")
	_expect(state.active_profile_id == "bullet", "profile switch activates the requested profile")
	_expect(state.undo(), "profile switch can be undone")
	_expect(state.active_profile_id == original_profile_id, "undo restores the previous profile")
	_expect(state.active_tool == "rect", "undo restores the previous tool")
	_expect(state.selected_placed_id == "selection_before_switch", "undo restores the previous selection")
	var undo_count_before_noop: int = state.undo_stack.size()
	_expect(not state.activate_profile(original_profile_id), "selecting the active profile is a no-op")
	_expect(state.undo_stack.size() == undo_count_before_noop, "no-op profile selection does not add undo history")
	_expect(state.can_redo(), "no-op profile selection preserves redo history")
	_expect(state.redo(), "profile switch can be redone after a no-op selection")
	_expect(state.active_profile_id == "bullet", "redo restores the destination profile")

	# The same profile selection is not a no-op while editing a component:
	# it exits component editing and must remain undoable.
	state.init_defaults()
	var gun_item: Dictionary = state.libraries["gun"][0]
	var gun_id: String = str(gun_item.get("id", ""))
	_expect(not gun_id.is_empty(), "starter gun library item exists")
	_expect(not state.begin_edit_library_item("gun", gun_id).is_empty(), "component editing begins")
	_expect(state.is_editing_slot(), "component edit context is active")
	_expect(state.activate_profile(state.active_profile_id), "selecting the parent profile exits component editing")
	_expect(not state.is_editing_slot(), "profile selection exits component edit context")
	_expect(state.undo(), "leaving component editing can be undone")
	_expect(state.is_editing_slot(), "undo restores component edit context")
	state.init_defaults()
	return true


func test_profile_switch_preserves_pixel_after_save_reload() -> bool:
	state.init_defaults()
	var original_persistence: RefCounted = state._project_persistence
	var test_save_path: String = "user://ki009_profile_switch_regression.json"
	var test_persistence = ProjectPersistenceScript.new()
	test_persistence.setup(state, test_save_path, [], 3)
	state._project_persistence = test_persistence
	var ship_asset: Dictionary = state.get_active_asset()
	var ship_layer: Dictionary = state.get_active_layer_dict(ship_asset)
	var ship_layer_id: String = str(ship_layer.get("id", ""))
	var edited_pixel: String = "11,13"
	state.get_active_pixel_map(ship_asset)[edited_pixel] = "#d14b9a"
	state.save_to_disk()
	_expect(FileAccess.file_exists(test_save_path), "data-bearing ship edit is written before profile switch")
	_expect(state.activate_profile("bullet"), "switch to a second profile after editing ship")
	state.flush_save_to_disk()
	_expect(state.active_profile_id == "bullet", "save records the destination active profile")

	var reloaded = StateScript.new()
	reloaded.init_defaults()
	var reload_persistence = ProjectPersistenceScript.new()
	reload_persistence.setup(reloaded, test_save_path, [], 3)
	reloaded._project_persistence = reload_persistence
	reloaded.load_from_disk()
	_expect(reloaded.active_profile_id == "bullet", "reload restores the active profile selected before saving")
	_expect(reloaded.profiles.has("ship"), "reload retains the edited owning profile")
	if reloaded.profiles.has("ship"):
		var restored_ship: Dictionary = reloaded.profiles["ship"]
		var restored_pixels: Dictionary = reloaded.get_cel_pixels_copy(restored_ship, 0, ship_layer_id)
		_expect(str(restored_pixels.get(edited_pixel, "")) == "#d14b9a", "edited pixel survives profile switch, save, and reload")
	else:
		_expect(false, "edited ship profile is present after reload")
	state._project_persistence = original_persistence
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_save_path))
	state.init_defaults()
	return true

func test_layer_opacity_compositing_and_merge_safety() -> bool:
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	var frames: Array = asset.get("frames", [])
	var original_layers: Array = asset.get("layers", [])
	for frame_idx in range(frames.size()):
		for layer_variant in original_layers:
			var existing_layer: Dictionary = layer_variant
			var existing_id: String = str(existing_layer.get("id", ""))
			state._resolve_cel_map(asset, frame_idx, existing_id).clear()
			existing_layer["opacity"] = 1.0
	state.get_active_pixel_map(asset)["2,2"] = "#0000ff"
	var original_layer_count: int = original_layers.size()
	state.add_layer()
	asset = state.get_active_asset()
	var top_layer: Dictionary = state.get_active_layer_dict(asset)
	var top_id: String = str(top_layer.get("id", ""))
	state.get_active_pixel_map(asset)["2,2"] = "#ff0000"
	_expect(state.set_layer_opacity(top_id, 0.5), "layer opacity can be changed")
	asset = state.get_active_asset()
	var composite: Image = state.render_asset_frame_image(asset, 0, false)
	var blended: Color = composite.get_pixel(2, 2)
	_expect(absf(blended.r - 0.5) < 0.01 and absf(blended.b - 0.5) < 0.01 and is_equal_approx(blended.a, 1.0), "layer opacity alpha-composites top pixels over lower layers")
	state.merge_layer_down(0)
	asset = state.get_active_asset()
	_expect((asset.get("layers", []) as Array).size() == original_layer_count + 1, "merge refuses to flatten layers with non-opaque opacity")
	_expect(state.set_layer_opacity(top_id, 1.0), "layer opacity can return to full strength")
	state.merge_layer_down(0)
	asset = state.get_active_asset()
	_expect((asset.get("layers", []) as Array).size() == original_layer_count, "opaque layers can still merge")
	var merged: Image = state.render_asset_frame_image(asset, 0, false)
	_expect(merged.get_pixel(2, 2).is_equal_approx(Color("#ff0000")), "merge preserves the opaque top layer result")
	state.init_defaults()
	return true

