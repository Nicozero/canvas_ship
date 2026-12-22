extends SceneTree
## Verifies layer visibility/lock commands, compositor refresh, and canvas edit restrictions.
## Run: godot --headless --path . --script res://tests/editor_v2_layer_flags_smoke.gd

const WorkspaceScene: PackedScene = preload("res://editor_v2/views/editor_workspace.tscn")
const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const ProjectDocumentScript = preload("res://editor_v2/domain/project_document.gd")
const EditorSessionScript = preload("res://editor_v2/application/editor_session.gd")
const CommandHistoryScript = preload("res://editor_v2/commands/command_history.gd")
const AssetCompositorScript = preload("res://editor_v2/services/asset_compositor.gd")

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	await _verify_visibility_lock_and_editing()
	print("Editor v2 layer flags smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _verify_visibility_lock_and_editing() -> void:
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
	_expect(bool(session.call("bind_project", project)), "layer flags session binds project")
	var history: RefCounted = CommandHistoryScript.new()
	_expect(bool(workspace.call("bind", session, history)), "layer flags workspace binds session")
	await process_frame

	var visibility_button: Button = workspace.call("get_layer_visibility_button", "layer_top") as Button
	var lock_button: Button = workspace.call("get_layer_lock_button", "layer_top") as Button
	_expect(visibility_button != null and lock_button != null, "layer rows expose visibility and lock controls")
	_expect(visibility_button.custom_minimum_size.y >= 44.0 and lock_button.custom_minimum_size.y >= 44.0, "layer controls meet touch target minimum")

	var compositor: RefCounted = AssetCompositorScript.new()
	var initial_image: Image = compositor.call("render_frame", document, 0) as Image
	_expect(initial_image.get_pixel(1, 1).is_equal_approx(Color("#ff0000")), "visible top layer composites over the lower layer")
	var top_cel_id: String = str(document.call("get_cel_content_id", 0, "layer_top"))
	visibility_button.pressed.emit()
	_expect(not bool((document.get("layers")[0] as Object).get("visible")), "visibility command hides the selected layer")
	var hidden_image: Image = compositor.call("render_frame", document, 0) as Image
	_expect(hidden_image.get_pixel(1, 1).is_equal_approx(Color("#0000ff")), "hidden layer is omitted from the composite")
	_expect(str(document.call("get_cel_content_id", 0, "layer_top")) == top_cel_id, "visibility does not alter cel references")
	var undo_button: Button = workspace.call("get_undo_button") as Button
	var redo_button: Button = workspace.call("get_redo_button") as Button
	undo_button.pressed.emit()
	_expect(bool((document.get("layers")[0] as Object).get("visible")), "visibility undo restores the layer")
	redo_button.pressed.emit()
	_expect(not bool((document.get("layers")[0] as Object).get("visible")), "visibility redo hides the layer again")
	visibility_button.pressed.emit()
	_expect(bool((document.get("layers")[0] as Object).get("visible")), "visibility can be restored with a new command")

	lock_button.pressed.emit()
	_expect(bool((document.get("layers")[0] as Object).get("locked")), "lock command locks the active layer")
	var canvas: TextureRect = workspace.call("get_canvas_control") as TextureRect
	var locked_history_size: int = int(history.call("get_history_size"))
	session.call("set_active_color", "#00ff00")
	session.call("set_tool", "brush")
	_emit_mouse_click(canvas, _canvas_position(canvas, 3, 3))
	_expect(document.call("get_pixel", 0, "layer_top", 3, 3) == "", "brush cannot edit a locked layer")
	_expect(history.call("get_history_size") == locked_history_size, "rejected locked-layer brush creates no command")

	session.call("set_tool", "pick")
	_emit_mouse_click(canvas, _canvas_position(canvas, 1, 1))
	_expect(str(session.get("active_color")) == "#ff0000", "Pick remains available while the layer is locked")
	session.call("set_active_color", "#00ff00")
	session.call("set_tool", "fill")
	_emit_mouse_click(canvas, _canvas_position(canvas, 1, 1))
	_expect(document.call("get_pixel", 0, "layer_top", 1, 1) == "#ff0000", "Fill cannot edit a locked layer")
	_expect(history.call("get_history_size") == locked_history_size, "rejected locked-layer fill creates no command")

	lock_button.pressed.emit()
	_expect(not bool((document.get("layers")[0] as Object).get("locked")), "unlock command restores layer editability")
	session.call("set_tool", "brush")
	_emit_mouse_click(canvas, _canvas_position(canvas, 3, 3))
	_expect(document.call("get_pixel", 0, "layer_top", 3, 3) == "#00ff00", "brush edits after the layer is unlocked")
	_expect(document.call("validate").is_empty(), "layer visibility and lock changes preserve document invariants")

	workspace.queue_free()
	viewport.queue_free()
	await process_frame


func _emit_mouse_click(canvas: Control, position: Vector2) -> void:
	var down: InputEventMouseButton = InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = position
	canvas.gui_input.emit(down)
	var up: InputEventMouseButton = InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = position
	canvas.gui_input.emit(up)


func _canvas_position(canvas: Control, pixel_x: int, pixel_y: int) -> Vector2:
	var scale_factor: float = minf(canvas.size.x / 8.0, canvas.size.y / 8.0)
	var rendered_size: Vector2 = Vector2(8.0, 8.0) * scale_factor
	var image_origin: Vector2 = (canvas.size - rendered_size) * 0.5
	return image_origin + Vector2(float(pixel_x) + 0.5, float(pixel_y) + 0.5) * scale_factor


func _make_document() -> RefCounted:
	var dto: Dictionary = {
		"format": "dankyanz.editor_v2.asset.v1",
		"id": "layer_flags_smoke",
		"name": "Layer Flags Smoke",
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


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
