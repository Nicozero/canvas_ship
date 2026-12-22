extends SceneTree
## Verifies Make Unique through the workspace and proves subsequent fill edits stay isolated.
## Run: godot --headless --path . --script res://tests/editor_v2_make_unique_smoke.gd

const WorkspaceScene: PackedScene = preload("res://editor_v2/views/editor_workspace.tscn")
const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const ProjectDocumentScript = preload("res://editor_v2/domain/project_document.gd")
const EditorSessionScript = preload("res://editor_v2/application/editor_session.gd")
const CommandHistoryScript = preload("res://editor_v2/commands/command_history.gd")

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	await _verify_make_unique_command_and_workspace_action()
	print("Editor v2 Make Unique smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _verify_make_unique_command_and_workspace_action() -> void:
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
	var project: RefCounted = ProjectDocumentScript.new()
	project.set("profiles", {"ship": document})
	var profile_order: Array[String] = ["ship"]
	project.set("profile_order", profile_order)
	project.set("active_profile_id", "ship")
	var session: RefCounted = EditorSessionScript.new()
	_expect(bool(session.call("bind_project", project)), "Make Unique session binds project")
	var history: RefCounted = CommandHistoryScript.new()
	_expect(bool(workspace.call("bind", session, history)), "Make Unique workspace binds session")
	await process_frame

	var unique_button: Button = workspace.call("get_make_unique_button") as Button
	_expect(unique_button != null and not unique_button.disabled, "Make Unique is enabled for a shared exposure")
	unique_button.pressed.emit()
	var unique_id: String = str(document.call("get_cel_content_id", 0, "layer_hull"))
	_expect(unique_id != "cel_shared" and not unique_id.is_empty(), "Make Unique assigns a new stable cel ID")
	_expect(str(document.call("get_cel_content_id", 1, "layer_hull")) == "cel_shared", "other exposure retains the shared cel ID")
	_expect(document.call("get_pixel", 0, "layer_hull", 3, 3) == "#ff0000", "Make Unique copies the original pixel payload")
	_expect(document.call("get_cel_reference_count", 0, "layer_hull") == 1, "detached cel has one exposure reference")
	_expect(unique_button.disabled, "Make Unique disables after the selected cel is detached")
	_expect(history.call("get_history_size") == 1, "Make Unique is one undo command")

	session.call("set_active_color", "#00ff00")
	session.call("set_tool", "fill")
	var canvas: TextureRect = workspace.call("get_canvas_control") as TextureRect
	var fill_position: Vector2 = _canvas_position(canvas, 3, 3)
	var fill_down: InputEventMouseButton = InputEventMouseButton.new()
	fill_down.button_index = MOUSE_BUTTON_LEFT
	fill_down.pressed = true
	fill_down.position = fill_position
	canvas.gui_input.emit(fill_down)
	_expect(document.call("get_pixel", 0, "layer_hull", 3, 3) == "#00ff00", "Fill edits the detached exposure")
	_expect(document.call("get_pixel", 1, "layer_hull", 3, 3) == "#ff0000", "Fill leaves the linked exposure unchanged")
	_expect(history.call("get_history_size") == 2, "post-detach Fill is a separate undo command")

	var undo_button: Button = workspace.call("get_undo_button") as Button
	var redo_button: Button = workspace.call("get_redo_button") as Button
	undo_button.pressed.emit()
	_expect(document.call("get_pixel", 0, "layer_hull", 3, 3) == "#ff0000", "undo Fill restores detached source pixels")
	_expect(document.call("get_pixel", 1, "layer_hull", 3, 3) == "#ff0000", "undo Fill does not alter the linked exposure")
	undo_button.pressed.emit()
	_expect(str(document.call("get_cel_content_id", 0, "layer_hull")) == "cel_shared", "undo Make Unique restores the original reference")
	_expect(not (document.get("cel_contents") as Dictionary).has(unique_id), "undo Make Unique prunes the now-orphaned copy")
	_expect(not unique_button.disabled, "undo re-enables Make Unique for the shared exposure")

	redo_button.pressed.emit()
	_expect(str(document.call("get_cel_content_id", 0, "layer_hull")) == unique_id, "redo Make Unique restores the same stable cel ID")
	_expect(unique_button.disabled, "redo disables Make Unique for the detached exposure")
	redo_button.pressed.emit()
	_expect(document.call("get_pixel", 0, "layer_hull", 3, 3) == "#00ff00", "redo Fill restores the detached edit")
	_expect(document.call("get_pixel", 1, "layer_hull", 3, 3) == "#ff0000", "redo Fill keeps the other exposure isolated")
	_expect(document.call("validate").is_empty(), "Make Unique and Fill preserve document invariants")

	workspace.queue_free()
	viewport.queue_free()
	await process_frame


func _canvas_position(canvas: Control, pixel_x: int, pixel_y: int) -> Vector2:
	var scale_factor: float = minf(canvas.size.x / 8.0, canvas.size.y / 8.0)
	var rendered_size: Vector2 = Vector2(8.0, 8.0) * scale_factor
	var image_origin: Vector2 = (canvas.size - rendered_size) * 0.5
	return image_origin + Vector2(float(pixel_x) + 0.5, float(pixel_y) + 0.5) * scale_factor


func _make_document() -> RefCounted:
	var pixels: Dictionary = {}
	for y in range(8):
		for x in range(8):
			pixels["%d,%d" % [x, y]] = "#ff0000"
	var dto: Dictionary = {
		"format": "dankyanz.editor_v2.asset.v1",
		"id": "make_unique_smoke",
		"name": "Make Unique Smoke",
		"width": 8,
		"height": 8,
		"fps": 8,
		"layers": [{"id": "layer_hull", "name": "Hull", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}],
		"frames": [
			{"id": "frame_a", "duration_ticks": 1, "cels": {"layer_hull": "cel_shared"}},
			{"id": "frame_b", "duration_ticks": 1, "cels": {"layer_hull": "cel_shared"}}
		],
		"cel_contents": {"cel_shared": pixels},
		"placed_slots": []
	}
	var document: RefCounted = AssetDocumentScript.new()
	if not bool(document.call("load_dto", dto)):
		return null
	return document


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
