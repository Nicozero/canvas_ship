extends SceneTree
## Verifies stable-ID layer metadata commands, inspector synchronization, compositor invalidation, and DTO persistence.
## Run: godot --headless --path . --script res://tests/editor_v2_layer_inspector_smoke.gd

const WorkspaceScene: PackedScene = preload("res://editor_v2/views/editor_workspace.tscn")
const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const ProjectDocumentScript = preload("res://editor_v2/domain/project_document.gd")
const EditorSessionScript = preload("res://editor_v2/application/editor_session.gd")
const CommandHistoryScript = preload("res://editor_v2/commands/command_history.gd")
const SetLayerPropertyCommandScript = preload("res://editor_v2/commands/set_layer_property_command.gd")
const AssetCompositorScript = preload("res://editor_v2/services/asset_compositor.gd")
const ProjectDtoAdapterScript = preload("res://editor_v2/services/project_dto_adapter.gd")
const ProjectRepositoryScript = preload("res://editor_v2/services/project_repository.gd")
const StateScript = preload("res://scripts/core/state.gd")

const EXPORT_PATH: String = "user://editor_v2_exports/layer_inspector_smoke.png"
const PROJECT_PATH: String = "user://projects/editor_v2_layer_inspector_smoke.json"

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	_cleanup()
	await _verify_layer_inspector()
	_cleanup()
	print("Editor v2 layer inspector smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _verify_layer_inspector() -> void:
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

	var document: RefCounted = _make_document()
	var project: RefCounted = _make_project(document)
	var session: RefCounted = EditorSessionScript.new()
	_expect(bool(session.call("bind_project", project)), "layer inspector session binds project")
	var history: RefCounted = CommandHistoryScript.new()
	_expect(bool(workspace.call("bind", session, history)), "layer inspector workspace binds session")
	await process_frame

	var name_edit: LineEdit = workspace.call("get_layer_name_edit") as LineEdit
	var opacity_spin: SpinBox = workspace.call("get_layer_opacity_spinbox") as SpinBox
	var blend_option: OptionButton = workspace.call("get_layer_blend_option") as OptionButton
	var layer_button: Button = workspace.call("get_layer_button", "layer_top") as Button
	_expect(name_edit != null and opacity_spin != null and blend_option != null, "inspector exposes name opacity and blend controls")
	_expect(name_edit.text == "Top" and is_equal_approx(opacity_spin.value, 100.0), "inspector starts synchronized to selected layer")
	_expect(blend_option.get_item_metadata(blend_option.selected) == "normal", "inspector selects the stored blend mode")

	var canvas_texture: TextureRect = workspace.call("get_canvas_texture") as TextureRect
	var initial_texture: Texture2D = canvas_texture.texture
	var initial_cache_size: int = (workspace.get("_frame_texture_cache") as Dictionary).size()
	name_edit.text_submitted.emit("  Hull  ")
	_expect(document.call("get_layer_property", "layer_top", "name") == "Hull", "name submission trims and updates the stable layer")
	_expect(layer_button.text == "Hull" and name_edit.text == "Hull", "layer row and inspector refresh after rename")
	_expect(canvas_texture.texture == initial_texture, "name-only edit does not recompose the canvas")
	_expect((workspace.get("_frame_texture_cache") as Dictionary).size() == initial_cache_size, "name-only edit preserves cached frame textures")

	workspace.call("_on_undo_pressed")
	_expect(document.call("get_layer_property", "layer_top", "name") == "Top", "rename undo restores the original name")
	_expect(canvas_texture.texture == initial_texture, "rename undo still avoids compositor work")
	workspace.call("_on_redo_pressed")
	_expect(document.call("get_layer_property", "layer_top", "name") == "Hull", "rename redo reapplies the name")

	opacity_spin.value = 50.0
	_expect(is_equal_approx(float(document.call("get_layer_property", "layer_top", "opacity")), 0.5), "opacity control commits a normalized percentage")
	var compositor: RefCounted = AssetCompositorScript.new()
	var half_opacity_image: Image = compositor.call("render_frame", document, 0) as Image
	var half_opacity_pixel: Color = half_opacity_image.get_pixel(1, 1)
	_expect(
		absf(half_opacity_pixel.r - 0.5) < 0.01 and
		absf(half_opacity_pixel.g) < 0.01 and
		absf(half_opacity_pixel.b - 0.5) < 0.01 and
		absf(half_opacity_pixel.a - 1.0) < 0.01,
		"opacity updates the RGBA8 compositor output within one quantization step"
	)
	_expect(canvas_texture.texture != initial_texture, "opacity change invalidates the cached canvas texture")
	workspace.call("_on_undo_pressed")
	_expect(is_equal_approx(float(document.call("get_layer_property", "layer_top", "opacity")), 1.0), "opacity undo restores full opacity")
	workspace.call("_on_redo_pressed")
	_expect(is_equal_approx(float(document.call("get_layer_property", "layer_top", "opacity")), 0.5), "opacity redo restores half opacity")

	opacity_spin.value = 100.0
	blend_option.select(1)
	blend_option.item_selected.emit(1)
	_expect(document.call("get_layer_property", "layer_top", "blend_mode") == "multiply", "Multiply blend mode commits through a command")
	workspace.call("_on_undo_pressed")
	_expect(document.call("get_layer_property", "layer_top", "blend_mode") == "normal", "blend mode undo restores the previous mode")
	workspace.call("_on_redo_pressed")
	_expect(document.call("get_layer_property", "layer_top", "blend_mode") == "multiply", "blend mode redo reapplies the selected mode")
	var multiply_image: Image = compositor.call("render_frame", document, 0) as Image
	_expect(multiply_image.get_pixel(1, 1).is_equal_approx(Color.BLACK), "Multiply blend mode changes composited pixels")
	blend_option.select(2)
	blend_option.item_selected.emit(2)
	_expect(document.call("get_layer_property", "layer_top", "blend_mode") == "screen", "Screen blend mode is supported")
	var screen_image: Image = compositor.call("render_frame", document, 0) as Image
	_expect(screen_image.get_pixel(1, 1).is_equal_approx(Color(1.0, 0.0, 1.0, 1.0)), "Screen blend mode follows compositor equations")
	blend_option.select(3)
	blend_option.item_selected.emit(3)
	_expect(document.call("get_layer_property", "layer_top", "blend_mode") == "add", "Add blend mode is supported")
	var add_image: Image = compositor.call("render_frame", document, 0) as Image
	_expect(add_image.get_pixel(1, 1).is_equal_approx(Color(1.0, 0.0, 1.0, 1.0)), "Add blend mode follows compositor equations")
	blend_option.select(0)
	blend_option.item_selected.emit(0)
	_expect(document.call("get_layer_property", "layer_top", "blend_mode") == "normal", "Normal blend mode can be restored")

	_expect(session.call("select_layer", "layer_bottom"), "bottom layer can be selected")
	_expect(name_edit.text == "Bottom" and is_equal_approx(opacity_spin.value, 100.0), "inspector follows stable layer selection")
	_expect(blend_option.get_item_metadata(blend_option.selected) == "normal", "blend inspector updates after selection change")
	name_edit.grab_focus()
	await process_frame
	_expect(str(workspace.get("_layer_name_edit_target_id")) == "layer_bottom", "name edit captures the stable ID when focus enters")
	_expect(session.call("select_layer", "layer_top"), "selection can change while name edit retains focus")
	name_edit.text_submitted.emit("Backdrop")
	_expect(document.call("get_layer_property", "layer_bottom", "name") == "Backdrop", "focused rename targets the originally focused stable layer")
	_expect(document.call("get_layer_property", "layer_top", "name") == "Hull", "selection change does not redirect the pending rename")
	name_edit.release_focus()
	await process_frame
	_expect(name_edit.text == "Hull", "inspector resynchronizes after name edit focus exits")

	opacity_spin.value = 75.0
	var clamped_command: RefCounted = SetLayerPropertyCommandScript.new()
	_expect(bool(clamped_command.call("configure", "layer_top", "opacity", 1.5)), "opacity command accepts a finite out-of-range request")
	_expect(bool(history.call("execute", clamped_command, document)), "opacity command applies its normalized value")
	_expect(is_equal_approx(float(document.call("get_layer_property", "layer_top", "opacity")), 1.0), "opacity is clamped to its upper bound")
	var lower_clamp_command: RefCounted = SetLayerPropertyCommandScript.new()
	_expect(bool(lower_clamp_command.call("configure", "layer_top", "opacity", -0.5)), "lower opacity command configures")
	_expect(bool(history.call("execute", lower_clamp_command, document)), "lower opacity command applies")
	_expect(is_equal_approx(float(document.call("get_layer_property", "layer_top", "opacity")), 0.0), "opacity is clamped to its lower bound")
	var invalid_blend_command: RefCounted = SetLayerPropertyCommandScript.new()
	_expect(not bool(invalid_blend_command.call("configure", "layer_top", "blend_mode", "overlay")), "unsupported blend modes are rejected")
	var invalid_name_command: RefCounted = SetLayerPropertyCommandScript.new()
	_expect(not bool(invalid_name_command.call("configure", "layer_top", "name", "")), "empty layer names are rejected")
	_expect(not bool(document.call("set_layer_property", "layer_top", "name", "x".repeat(49))), "layer names enforce the 48-character limit")

	var round_trip: RefCounted = AssetDocumentScript.new()
	_expect(bool(round_trip.call("load_dto", document.call("to_dto"))), "layer properties survive asset DTO reload")
	_expect(round_trip.call("get_layer_property", "layer_top", "blend_mode") == "normal", "blend mode persists in DTO")
	_expect(is_equal_approx(float(round_trip.call("get_layer_property", "layer_top", "opacity")), 0.0), "opacity persists in DTO")
	_expect(round_trip.call("get_layer_property", "layer_bottom", "name") == "Backdrop", "renamed layer persists in DTO")
	_expect(document.call("validate").is_empty(), "layer inspector changes preserve document invariants")

	var state: Variant = StateScript.new()
	state.set_save_scheduler(Callable(self, "_noop"))
	state.init_defaults()
	var repository: RefCounted = ProjectRepositoryScript.new()
	var adapter: RefCounted = ProjectDtoAdapterScript.new()
	var save_result: Dictionary = repository.call("save_project", PROJECT_PATH, project, adapter)
	_expect(bool(save_result.get("ok", false)), "edited layer graph saves through the project repository")
	var load_result: Dictionary = repository.call("load_project", PROJECT_PATH, adapter, Callable(state, "ensure_frame_layers"))
	_expect(bool(load_result.get("ok", false)), "edited layer graph reloads through the project repository")
	if bool(load_result.get("ok", false)):
		var loaded_project: RefCounted = load_result.get("project") as RefCounted
		var loaded_profiles: Dictionary = loaded_project.get("profiles")
		var loaded_document: RefCounted = loaded_profiles.get("ship") as RefCounted
		_expect(loaded_document.call("get_layer_property", "layer_top", "name") == "Hull", "project reload preserves the top layer name")
		_expect(is_equal_approx(float(loaded_document.call("get_layer_property", "layer_top", "opacity")), 0.0), "project reload preserves the top layer opacity")
		_expect(loaded_document.call("get_layer_property", "layer_top", "blend_mode") == "normal", "project reload preserves the top layer blend mode")
		_expect(loaded_document.call("get_layer_property", "layer_bottom", "name") == "Backdrop", "project reload preserves the bottom layer name")
		_expect(loaded_project.call("validate").is_empty(), "reloaded layer project graph validates")

	var expected_export: Image = compositor.call("render_frame", document, 0) as Image
	_expect(workspace.call("export_active_frame", EXPORT_PATH) == OK, "layer inspector state exports through the compositor")
	var exported: Image = Image.load_from_file(EXPORT_PATH)
	_expect(exported.get_data() == expected_export.get_data(), "exported pixels match the edited layer graph")

	workspace.queue_free()
	viewport.queue_free()
	await process_frame


func _make_project(document: RefCounted) -> RefCounted:
	var project: RefCounted = ProjectDocumentScript.new()
	project.set("profiles", {"ship": document})
	var profile_order: Array[String] = ["ship"]
	project.set("profile_order", profile_order)
	project.set("active_profile_id", "ship")
	return project


func _make_document() -> RefCounted:
	var dto: Dictionary = {
		"format": "dankyanz.editor_v2.asset.v1",
		"id": "layer_inspector_smoke",
		"name": "Layer Inspector Smoke",
		"width": 8,
		"height": 8,
		"fps": 8,
		"layers": [
			{"id": "layer_top", "name": "Top", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"},
			{"id": "layer_bottom", "name": "Bottom", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}
		],
		"frames": [{"id": "frame_a", "duration_ticks": 1, "cels": {"layer_top": "cel_top", "layer_bottom": "cel_bottom"}}],
		"cel_contents": {
			"cel_top": {"1,1": "#ff0000"},
			"cel_bottom": {"1,1": "#0000ff"}
		},
		"placed_slots": []
	}
	var document: RefCounted = AssetDocumentScript.new()
	if not bool(document.call("load_dto", dto)):
		return null
	return document


func _cleanup() -> void:
	for path in [EXPORT_PATH, PROJECT_PATH, PROJECT_PATH + ".tmp", PROJECT_PATH + ".bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
