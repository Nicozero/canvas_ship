extends SceneTree
## Verifies mounted-component selection, placement history, override scope, and project round-trip.
## Run: godot --headless --path . --script res://tests/editor_v2_mounted_component_inspector_smoke.gd

const WorkspaceScene: PackedScene = preload("res://editor_v2/views/editor_workspace.tscn")
const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const ProjectDocumentScript = preload("res://editor_v2/domain/project_document.gd")
const EditorSessionScript = preload("res://editor_v2/application/editor_session.gd")
const CommandHistoryScript = preload("res://editor_v2/commands/command_history.gd")
const SetMountedComponentPositionCommandScript = preload("res://editor_v2/commands/set_mounted_component_position_command.gd")
const StateScript = preload("res://scripts/core/state.gd")
const ProjectDtoAdapterScript = preload("res://editor_v2/services/project_dto_adapter.gd")
const ProjectCompositorScript = preload("res://editor_v2/services/project_compositor.gd")
const ProjectRepositoryScript = preload("res://editor_v2/services/project_repository.gd")

const PROJECT_PATH: String = "user://editor_v2_exports/mounted_component_inspector_smoke.json"

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	_cleanup()
	var completed: Variant = await call("_verify_mounted_component_inspector")
	if completed != true:
		failed += 1
		push_error("FAIL: mounted component inspector scenario did not complete")
	_cleanup()
	print("Editor v2 mounted component inspector smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _verify_mounted_component_inspector() -> bool:
	var ship: RefCounted = _make_asset("ship_asset", "Reference Ship", {
		"id": "mount_gun",
		"slot_type": "gun",
		"item_id": "gun_asset",
		"x": 5,
		"y": 6,
		"rotation": 0,
		"mirror_x": false,
		"visible": true,
		"z_order": "front",
		"animation_mode": "sync",
		"frame_offset": 0,
	}, 16, 16, 2)
	var component: RefCounted = _make_asset("gun_asset", "Reference Gun", {}, 8, 8, 2)
	var project: RefCounted = _make_project(ship, component)
	ship.call("set_pixel", 1, "component_layer", 3, 3, "#ff0000")
	_expect(project.call("validate").is_empty(), "mounted component fixture satisfies project invariants")

	var session: RefCounted = EditorSessionScript.new()
	_expect(bool(session.call("bind_project", project)), "session binds the mounted component project")
	var history: RefCounted = CommandHistoryScript.new()

	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(720, 1280)
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var workspace: Control = WorkspaceScene.instantiate() as Control
	workspace.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(workspace)
	await process_frame
	await process_frame
	_expect(bool(workspace.call("bind", session, history)), "workspace binds session and command history")
	await process_frame

	var instance_button: Button = workspace.call("get_mounted_component_button", "mount_gun") as Button
	_expect(instance_button != null, "mounted component list exposes the stable instance ID")
	if instance_button == null:
		workspace.queue_free()
		viewport.queue_free()
		await process_frame
		return false

	instance_button.pressed.emit()
	await process_frame
	_expect(str(session.get("selected_instance_id")) == "mount_gun", "mounted component button selects by stable instance ID")
	var context_label: Label = workspace.get("_mounted_component_context_label") as Label
	var x_spin: SpinBox = workspace.get("_mounted_component_x_spinbox") as SpinBox
	var y_spin: SpinBox = workspace.get("_mounted_component_y_spinbox") as SpinBox
	var override_button: Button = workspace.get("_mounted_component_override_button") as Button
	var rotation_option: OptionButton = workspace.get("_mounted_component_rotation_option") as OptionButton
	var mirror_button: CheckButton = workspace.get("_mounted_component_mirror_button") as CheckButton
	var z_order_option: OptionButton = workspace.get("_mounted_component_z_order_option") as OptionButton
	var animation_option: OptionButton = workspace.get("_mounted_component_animation_option") as OptionButton
	var frame_offset_spin: SpinBox = workspace.get("_mounted_component_frame_offset_spinbox") as SpinBox
	_expect(context_label != null and context_label.text.contains("SHARED LIBRARY"), "inspector identifies the shared-library source")
	_expect(x_spin != null and is_equal_approx(x_spin.value, 5.0), "X coordinate reflects the selected mounted instance")
	_expect(y_spin != null and is_equal_approx(y_spin.value, 6.0), "Y coordinate reflects the selected mounted instance")
	_expect(override_button != null and override_button.text == "Make Unique", "shared component offers Make Unique")

	if x_spin != null:
		x_spin.value = 9.0
	_expect(ship.call("get_placed_slot_position", "mount_gun") == Vector2i(9, 6), "placement edit updates the selected instance")
	_expect(history.call("get_history_size") == 1, "placement edit creates one reversible command")

	# History now contains commands targeting two different objects: first the
	# profile AssetDocument, then the ProjectDocument. Undo/redo must retain each target.
	if override_button != null:
		override_button.pressed.emit()
	await process_frame
	_expect(bool(project.call("has_mounted_override", "ship", "mount_gun")), "Make Unique creates an instance-local component document")
	_expect(context_label.text.contains("INSTANCE OVERRIDE"), "inspector identifies the instance override context")
	_expect(override_button.text == "Use Shared", "instance override offers Use Shared")
	var override_document: RefCounted = project.call("resolve_mounted_asset", "ship", "mount_gun") as RefCounted
	_expect(override_document != null and override_document != component, "instance override is separate from the shared source")
	if override_document != null:
		override_document.call("set_pixel", 0, "component_layer", 2, 2, "#00ff00")
		_expect(override_document.call("get_pixel", 0, "component_layer", 2, 2) == "#00ff00", "instance override accepts independent pixel edits")
		_expect(component.call("get_pixel", 0, "component_layer", 2, 2) == "", "instance pixel edits do not mutate the shared library source")

	workspace.call("_on_undo_pressed")
	_expect(not bool(project.call("has_mounted_override", "ship", "mount_gun")), "undo targets the project and removes Make Unique")
	workspace.call("_on_redo_pressed")
	_expect(bool(project.call("has_mounted_override", "ship", "mount_gun")), "redo targets the project and restores Make Unique")
	_expect(project.call("resolve_mounted_asset", "ship", "mount_gun") == override_document, "redo restores the same override document identity")

	# Use Shared is also reversible and must not discard the override payload on undo.
	if override_button != null:
		override_button.pressed.emit()
	await process_frame
	_expect(not bool(project.call("has_mounted_override", "ship", "mount_gun")), "Use Shared removes the instance override")
	workspace.call("_on_undo_pressed")
	_expect(bool(project.call("has_mounted_override", "ship", "mount_gun")), "undo of Use Shared restores the instance override")
	workspace.call("_on_redo_pressed")
	_expect(not bool(project.call("has_mounted_override", "ship", "mount_gun")), "redo of Use Shared removes the instance override")
	workspace.call("_on_undo_pressed")
	_expect(bool(project.call("has_mounted_override", "ship", "mount_gun")), "override can be restored before project save")

	workspace.call("_on_undo_pressed")
	_expect(not bool(project.call("has_mounted_override", "ship", "mount_gun")), "mixed-target history undoes the project command before the asset command")
	workspace.call("_on_undo_pressed")
	_expect(ship.call("get_placed_slot_position", "mount_gun") == Vector2i(5, 6), "mixed-target history then undoes the profile placement command")
	workspace.call("_on_redo_pressed")
	_expect(ship.call("get_placed_slot_position", "mount_gun") == Vector2i(9, 6), "mixed-target history redoes the profile placement command")
	workspace.call("_on_redo_pressed")
	_expect(bool(project.call("has_mounted_override", "ship", "mount_gun")), "mixed-target history redoes the project override command")

	# A bounded history must trim command and target together. Then a new edit
	# after undo must truncate the redo command and its matching project target.
	history.call("set_max_entries", 1)
	_expect(history.call("get_history_size") == 1, "history limit trims old mounted edits")
	_expect(bool(history.call("can_redo")), "trimmed history retains its remaining redo command")
	_expect(bool(history.call("redo")), "trimmed redo retains its ProjectDocument target")
	_expect(not bool(project.call("has_mounted_override", "ship", "mount_gun")), "trimmed project command applies to the correct project")
	_expect(bool(history.call("undo")), "trimmed project command remains undoable")
	_expect(bool(project.call("has_mounted_override", "ship", "mount_gun")), "trimmed undo restores the same mounted override")

	var replacement_position_command: RefCounted = SetMountedComponentPositionCommandScript.new()
	_expect(bool(replacement_position_command.call("configure", "mount_gun", Vector2i(7, 6))), "replacement placement command configures")
	_expect(bool(history.call("execute", replacement_position_command, ship)), "new placement command replaces the undone redo branch")
	_expect(history.call("get_redo_count") == 0, "new edit truncates the old project redo branch")
	_expect(ship.call("get_placed_slot_position", "mount_gun") == Vector2i(7, 6), "replacement command updates the placement")
	_expect(bool(history.call("undo")), "truncated history undoes the replacement asset command")
	_expect(ship.call("get_placed_slot_position", "mount_gun") == Vector2i(9, 6), "truncated undo targets the original AssetDocument")
	_expect(bool(history.call("redo")), "truncated history redoes the replacement asset command")
	_expect(ship.call("get_placed_slot_position", "mount_gun") == Vector2i(7, 6), "truncated redo targets the original AssetDocument")

	var final_position_command: RefCounted = SetMountedComponentPositionCommandScript.new()
	_expect(bool(final_position_command.call("configure", "mount_gun", Vector2i(9, 6))), "final placement command configures")
	_expect(bool(history.call("execute", final_position_command, ship)), "bounded history accepts the final placement command")
	_expect(history.call("get_history_size") == 1, "bounded history remains within its configured limit")
	_expect(bool(history.call("undo")), "bounded history retains the final command target after trimming")
	_expect(ship.call("get_placed_slot_position", "mount_gun") == Vector2i(7, 6), "trimmed asset undo restores the previous position")
	_expect(bool(history.call("redo")), "bounded history redoes the final asset command")
	_expect(ship.call("get_placed_slot_position", "mount_gun") == Vector2i(9, 6), "trimmed asset redo restores the final position")

	# Transform controls use the same project compositor contract as the existing renderer.
	_expect(rotation_option != null and mirror_button != null and z_order_option != null, "transform controls exist")
	_expect(animation_option != null and frame_offset_spin != null, "animation mapping controls exist")
	if rotation_option != null:
		rotation_option.select(1)
		rotation_option.item_selected.emit(1)
	_expect(int(ship.call("get_placed_slot_transform", "mount_gun").get("rotation", -1)) == 1, "rotation control writes a quarter-turn")
	workspace.call("_on_undo_pressed")
	_expect(int(ship.call("get_placed_slot_transform", "mount_gun").get("rotation", -1)) == 0, "rotation command is undoable")
	workspace.call("_on_redo_pressed")
	_expect(int(ship.call("get_placed_slot_transform", "mount_gun").get("rotation", -1)) == 1, "rotation command is redoable")

	if mirror_button != null:
		mirror_button.button_pressed = true
		mirror_button.toggled.emit(true)
	_expect(bool(ship.call("get_placed_slot_transform", "mount_gun").get("mirror_x", false)), "mirror control writes the horizontal mirror flag")
	workspace.call("_on_undo_pressed")
	_expect(not bool(ship.call("get_placed_slot_transform", "mount_gun").get("mirror_x", true)), "mirror command is undoable")
	workspace.call("_on_redo_pressed")
	_expect(bool(ship.call("get_placed_slot_transform", "mount_gun").get("mirror_x", false)), "mirror command is redoable")

	var compositor: RefCounted = ProjectCompositorScript.new()
	var rendered: Image = compositor.call("render_project_frame", project, "ship", 1) as Image
	_expect(rendered != null and rendered.get_pixel(3, 3) == Color("#00ff00"), "rotated component and its mirrored counterpart render at their ship-local anchors")
	_expect(rendered != null and rendered.get_pixel(11, 3) == Color("#00ff00"), "mirror-pair mode preserves the original component instance")

	if z_order_option != null:
		z_order_option.select(0)
		z_order_option.item_selected.emit(0)
	_expect(str(ship.call("get_placed_slot_transform", "mount_gun").get("z_order", "")) == "back", "draw-order control moves the component behind ship layers")
	rendered = compositor.call("render_project_frame", project, "ship", 1) as Image
	_expect(rendered != null and rendered.get_pixel(3, 3) == Color("#ff0000"), "back-mounted component is composited below the ship artwork")
	workspace.call("_on_undo_pressed")
	_expect(str(ship.call("get_placed_slot_transform", "mount_gun").get("z_order", "")) == "front", "draw-order command is undoable")
	workspace.call("_on_redo_pressed")
	_expect(str(ship.call("get_placed_slot_transform", "mount_gun").get("z_order", "")) == "back", "draw-order command is redoable")
	if z_order_option != null:
		z_order_option.select(1)
		z_order_option.item_selected.emit(1)
	_expect(str(ship.call("get_placed_slot_transform", "mount_gun").get("z_order", "")) == "front", "front draw order can be restored")

	if animation_option != null:
		animation_option.select(1)
		animation_option.item_selected.emit(1)
	_expect(str(ship.call("get_placed_slot_playback", "mount_gun").get("animation_mode", "")) == "hold", "animation mode control selects Hold")
	rendered = compositor.call("render_project_frame", project, "ship", 1) as Image
	_expect(rendered != null and rendered.get_pixel(3, 3) == Color("#0000ff"), "Hold maps the mounted component to its fixed offset frame")
	if frame_offset_spin != null:
		frame_offset_spin.value = 1.0
	_expect(int(ship.call("get_placed_slot_playback", "mount_gun").get("frame_offset", -1)) == 1, "frame offset control writes the selected offset")
	rendered = compositor.call("render_project_frame", project, "ship", 1) as Image
	_expect(rendered != null and rendered.get_pixel(3, 3) == Color("#00ff00"), "Hold offset selects the requested component exposure")
	workspace.call("_on_undo_pressed")
	_expect(int(ship.call("get_placed_slot_playback", "mount_gun").get("frame_offset", -1)) == 0, "frame offset command is undoable")
	workspace.call("_on_redo_pressed")
	_expect(int(ship.call("get_placed_slot_playback", "mount_gun").get("frame_offset", -1)) == 1, "frame offset command is redoable")
	if animation_option != null:
		animation_option.select(2)
		animation_option.item_selected.emit(2)
	_expect(str(ship.call("get_placed_slot_playback", "mount_gun").get("animation_mode", "")) == "reverse", "animation mode control selects Reverse")
	rendered = compositor.call("render_project_frame", project, "ship", 1) as Image
	_expect(rendered != null and rendered.get_pixel(3, 3) == Color("#0000ff"), "Reverse maps against ship-frame progression")

	_expect(not bool(session.call("select_instance", "missing_instance")), "unknown mounted instance IDs are rejected")
	_expect(str(session.get("selected_instance_id")) == "mount_gun", "invalid selection leaves the current instance selected")
	_expect(project.call("validate").is_empty(), "mounted inspector edits preserve project invariants")

	var state: Variant = StateScript.new()
	state.set_save_scheduler(Callable(self, "_noop"))
	state.init_defaults()
	var repository: RefCounted = ProjectRepositoryScript.new()
	var adapter: RefCounted = ProjectDtoAdapterScript.new()
	var save_result: Dictionary = repository.call("save_project", PROJECT_PATH, project, adapter)
	_expect(bool(save_result.get("ok", false)), "mounted component project saves through the repository")
	var load_result: Dictionary = repository.call(
		"load_project",
		PROJECT_PATH,
		adapter,
		Callable(state, "ensure_frame_layers")
	)
	_expect(bool(load_result.get("ok", false)), "mounted component project reloads through the repository")
	if bool(load_result.get("ok", false)):
		var loaded_project: RefCounted = load_result.get("project") as RefCounted
		var loaded_ship: RefCounted = loaded_project.call("get_profile", "ship") as RefCounted
		var loaded_override: RefCounted = loaded_project.call("resolve_mounted_asset", "ship", "mount_gun") as RefCounted
		_expect(loaded_ship.call("get_placed_slot_position", "mount_gun") == Vector2i(9, 6), "project round-trip preserves mounted coordinates")
		_expect(bool(loaded_project.call("has_mounted_override", "ship", "mount_gun")), "project round-trip preserves override scope")
		_expect(loaded_override.call("get_pixel", 0, "component_layer", 2, 2) == "#00ff00", "project round-trip preserves instance-specific pixels")
		var loaded_transform: Dictionary = loaded_ship.call("get_placed_slot_transform", "mount_gun")
		_expect(int(loaded_transform.get("rotation", -1)) == 1, "project round-trip preserves component rotation")
		_expect(bool(loaded_transform.get("mirror_x", false)), "project round-trip preserves component mirroring")
		_expect(str(loaded_transform.get("z_order", "")) == "front", "project round-trip preserves component draw order")
		var loaded_playback: Dictionary = loaded_ship.call("get_placed_slot_playback", "mount_gun")
		_expect(str(loaded_playback.get("animation_mode", "")) == "reverse", "project round-trip preserves component animation mode")
		_expect(int(loaded_playback.get("frame_offset", -1)) == 1, "project round-trip preserves component frame offset")
		var loaded_compositor: RefCounted = ProjectCompositorScript.new()
		var loaded_render: Image = loaded_compositor.call("render_project_frame", loaded_project, "ship", 1) as Image
		_expect(loaded_render != null and loaded_render.get_pixel(3, 3) == Color("#0000ff"), "reloaded transform and playback settings reproduce the same composite")
		_expect(loaded_project.call("validate").is_empty(), "reloaded mounted component project validates")

	workspace.queue_free()
	viewport.queue_free()
	await process_frame
	return true


func _make_project(ship: RefCounted, component: RefCounted) -> RefCounted:
	var project: RefCounted = ProjectDocumentScript.new()
	project.set("profiles", {"ship": ship})
	var profile_order: Array[String] = ["ship"]
	project.set("profile_order", profile_order)
	project.set("active_profile_id", "ship")
	project.set("libraries", {"gun": {"gun_asset": component}})
	var gun_order: Array[String] = ["gun_asset"]
	project.set("library_order", {"gun": gun_order})
	project.set("mounted_overrides", {})
	project.set("custom_templates", [])
	project.set("project_settings", {})
	return project


func _make_asset(
	asset_id: String,
	asset_name: String,
	placed_slot: Dictionary,
	asset_width: int = 16,
	asset_height: int = 16,
	frame_count: int = 1
) -> RefCounted:
	var slots: Array = []
	if not placed_slot.is_empty():
		slots.append(placed_slot.duplicate(true))
	var frames: Array[Dictionary] = []
	var cel_contents: Dictionary = {}
	for frame_index in range(maxi(1, frame_count)):
		var frame_id: String = "frame_%s_%d" % [asset_id, frame_index]
		var cel_id: String = "cel_%s_%d" % [asset_id, frame_index]
		var color: String = "#0000ff" if frame_index == 0 else "#00ff00"
		frames.append({
			"id": frame_id,
			"duration_ticks": 1,
			"cels": {"component_layer": cel_id},
		})
		cel_contents[cel_id] = {"1,1": color}
	var dto: Dictionary = {
		"format": "dankyanz.editor_v2.asset.v1",
		"id": asset_id,
		"name": asset_name,
		"width": asset_width,
		"height": asset_height,
		"fps": 8,
		"layers": [{
			"id": "component_layer",
			"name": "Artwork",
			"visible": true,
			"locked": false,
			"opacity": 1.0,
			"blend_mode": "normal",
		}],
		"frames": frames,
		"cel_contents": cel_contents,
		"placed_slots": slots,
	}
	var asset: RefCounted = AssetDocumentScript.new()
	if not bool(asset.call("load_dto", dto)):
		return null
	return asset


func _noop() -> void:
	pass


func _cleanup() -> void:
	for suffix in ["", ".tmp", ".bak"]:
		var path: String = PROJECT_PATH + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
