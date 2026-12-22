extends SceneTree
## Verifies zoom/pan transform parity, pointer mapping, hand/middle pan, and pixel-grid thresholds.
## Run: godot --headless --path . --script res://tests/editor_v2_canvas_viewport_smoke.gd

const WorkspaceScene: PackedScene = preload("res://editor_v2/views/editor_workspace.tscn")
const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const ProjectDocumentScript = preload("res://editor_v2/domain/project_document.gd")
const EditorSessionScript = preload("res://editor_v2/application/editor_session.gd")
const CommandHistoryScript = preload("res://editor_v2/commands/command_history.gd")

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	await _verify_canvas_viewport()
	print("Editor v2 canvas viewport smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _verify_canvas_viewport() -> void:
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
	_expect(bool(session.call("bind_project", project)), "viewport session binds project")
	var history: RefCounted = CommandHistoryScript.new()
	_expect(bool(workspace.call("bind", session, history)), "viewport workspace binds session")
	await process_frame

	var canvas: Control = workspace.call("get_canvas_control") as Control
	var canvas_texture: TextureRect = workspace.call("get_canvas_texture") as TextureRect
	_expect(canvas != null and canvas_texture != null, "workspace exposes viewport and image texture separately")
	_expect(canvas.clip_contents, "canvas viewport clips zoomed artwork at its bounds")
	_expect(canvas_texture.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "canvas texture keeps nearest-neighbor sampling")

	var zoom_in: Button = workspace.call("get_zoom_in_button") as Button
	var zoom_out: Button = workspace.call("get_zoom_out_button") as Button
	var zoom_fit: Button = workspace.call("get_zoom_fit_button") as Button
	zoom_in.pressed.emit()
	_expect(is_equal_approx(float(session.get("zoom")), 1.25), "zoom-in button changes session zoom")
	zoom_out.pressed.emit()
	_expect(is_equal_approx(float(session.get("zoom")), 1.0), "zoom-out button reverses zoom")
	session.call("set_view", 2.0, Vector2(24.0, -12.0))
	_expect(canvas_texture.position.is_equal_approx(_expected_origin(canvas.size, 64, 64, 2.0, Vector2(24.0, -12.0))), "rendered image origin matches zoom and pan transform")
	_expect(canvas_texture.size.is_equal_approx(Vector2(64, 64) * _pixel_scale(canvas.size, 64, 64, 2.0)), "rendered image size matches pointer mapping scale")

	var history_before_pan: int = int(history.call("get_history_size"))
	var pan_before: Vector2 = session.get("pan")
	var middle_start: Vector2 = canvas.size * 0.5
	var middle_down: InputEventMouseButton = InputEventMouseButton.new()
	middle_down.button_index = MOUSE_BUTTON_MIDDLE
	middle_down.pressed = true
	middle_down.position = middle_start
	canvas.gui_input.emit(middle_down)
	var middle_motion: InputEventMouseMotion = InputEventMouseMotion.new()
	middle_motion.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	middle_motion.position = middle_start + Vector2(18.0, -10.0)
	canvas.gui_input.emit(middle_motion)
	var middle_up: InputEventMouseButton = InputEventMouseButton.new()
	middle_up.button_index = MOUSE_BUTTON_MIDDLE
	middle_up.pressed = false
	middle_up.position = middle_motion.position
	canvas.gui_input.emit(middle_up)
	_expect(_session_pan(session).is_equal_approx(pan_before + Vector2(18.0, -10.0)), "middle-button drag pans the canvas")
	_expect(history.call("get_history_size") == history_before_pan, "middle-button pan creates no document history")

	var hand_button: Button = workspace.call("get_tool_button", "hand") as Button
	_expect(hand_button != null, "Hand tool is available in the scrollable toolbar")
	hand_button.pressed.emit()
	_expect(str(session.get("active_tool")) == "hand", "Hand tool selection updates the session")
	var touch_start: Vector2 = canvas.size * 0.5
	var touch_down: InputEventScreenTouch = InputEventScreenTouch.new()
	touch_down.index = 0
	touch_down.pressed = true
	touch_down.position = touch_start
	canvas.gui_input.emit(touch_down)
	var touch_drag: InputEventScreenDrag = InputEventScreenDrag.new()
	touch_drag.index = 0
	touch_drag.position = touch_start + Vector2(-12.0, 9.0)
	canvas.gui_input.emit(touch_drag)
	var touch_up: InputEventScreenTouch = InputEventScreenTouch.new()
	touch_up.index = 0
	touch_up.pressed = false
	touch_up.position = touch_drag.position
	canvas.gui_input.emit(touch_up)
	_expect(_session_pan(session).is_equal_approx(pan_before + Vector2(6.0, -1.0)), "Hand tool supports touch panning")
	_expect(history.call("get_history_size") == history_before_pan, "touch panning creates no document history")

	session.call("set_tool", "brush")
	session.call("set_active_color", "#ff00ff")
	var draw_position: Vector2 = _pixel_center(canvas.size, 64, 64, float(session.get("zoom")), session.get("pan"), 5, 6)
	_emit_mouse_click(canvas, draw_position)
	await process_frame
	_expect(document.call("get_pixel", 0, "layer_hull", 5, 6) == "#ff00ff", "drawing maps transformed viewport coordinates to the correct document pixel")
	_expect(history.call("get_history_size") == history_before_pan + 1, "transformed drawing remains one undoable command")

	session.call("set_tool", "pick")
	session.call("set_active_color", "#ffffff")
	_emit_mouse_click(canvas, draw_position)
	_expect(str(session.get("active_color")) == "#ff00ff", "color picking uses the same transformed pixel mapping")

	var wheel_position: Vector2 = canvas.size * 0.5 + Vector2(31.0, -19.0)
	var coordinate_before: Vector2 = _document_coordinate(canvas.size, 64, 64, float(session.get("zoom")), session.get("pan"), wheel_position)
	var wheel_up: InputEventMouseButton = InputEventMouseButton.new()
	wheel_up.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel_up.pressed = true
	wheel_up.position = wheel_position
	canvas.gui_input.emit(wheel_up)
	var coordinate_after: Vector2 = _document_coordinate(canvas.size, 64, 64, float(session.get("zoom")), session.get("pan"), wheel_position)
	_expect(is_equal_approx(float(session.get("zoom")), 2.5), "mouse wheel zooms in")
	_expect(coordinate_before.distance_to(coordinate_after) < 0.001, "wheel zoom keeps the pixel under the pointer anchored")

	var grid_button: Button = workspace.call("get_grid_button") as Button
	grid_button.button_pressed = true
	grid_button.pressed.emit()
	_expect(bool(session.get("grid_enabled")), "Grid button enables transient grid state")
	session.call("set_zoom", 0.5)
	var grid_overlay: Control = workspace.call("get_canvas_grid_overlay") as Control
	_expect(not bool(grid_overlay.call("is_grid_visible")), "pixel grid stays hidden below the eight-pixel threshold")
	session.call("set_zoom", 2.0)
	_expect(bool(grid_overlay.call("is_grid_visible")), "pixel grid appears at readable zoom")
	session.call("set_zoom", 0.5)
	_expect(not bool(grid_overlay.call("is_grid_visible")), "pixel grid hides again when zoomed out")
	grid_button.button_pressed = false
	grid_button.pressed.emit()
	_expect(not bool(session.get("grid_enabled")), "Grid button disables the grid")

	zoom_fit.pressed.emit()
	_expect(is_equal_approx(float(session.get("zoom")), 1.0) and _session_pan(session).is_zero_approx(), "Fit resets zoom and pan together")

	workspace.queue_free()
	viewport.queue_free()
	await process_frame


func _session_pan(session: RefCounted) -> Vector2:
	var pan: Vector2 = session.get("pan")
	return pan


func _pixel_scale(viewport_size: Vector2, document_width: int, document_height: int, zoom: float) -> float:
	return minf(viewport_size.x / float(document_width), viewport_size.y / float(document_height)) * zoom


func _expected_origin(viewport_size: Vector2, document_width: int, document_height: int, zoom: float, pan: Vector2) -> Vector2:
	var rendered_size: Vector2 = Vector2(document_width, document_height) * _pixel_scale(viewport_size, document_width, document_height, zoom)
	return (viewport_size - rendered_size) * 0.5 + pan


func _pixel_center(viewport_size: Vector2, document_width: int, document_height: int, zoom: float, pan: Vector2, pixel_x: int, pixel_y: int) -> Vector2:
	var scale_factor: float = _pixel_scale(viewport_size, document_width, document_height, zoom)
	return _expected_origin(viewport_size, document_width, document_height, zoom, pan) + Vector2(float(pixel_x) + 0.5, float(pixel_y) + 0.5) * scale_factor


func _document_coordinate(viewport_size: Vector2, document_width: int, document_height: int, zoom: float, pan: Vector2, position: Vector2) -> Vector2:
	var scale_factor: float = _pixel_scale(viewport_size, document_width, document_height, zoom)
	return (position - _expected_origin(viewport_size, document_width, document_height, zoom, pan)) / scale_factor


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
		"id": "canvas_viewport_smoke",
		"name": "Canvas Viewport Smoke",
		"width": 64,
		"height": 64,
		"fps": 8,
		"layers": [{"id": "layer_hull", "name": "Hull", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}],
		"frames": [
			{"id": "frame_a", "duration_ticks": 1, "cels": {"layer_hull": "cel_a"}},
			{"id": "frame_b", "duration_ticks": 1, "cels": {"layer_hull": "cel_b"}},
			{"id": "frame_c", "duration_ticks": 1, "cels": {"layer_hull": "cel_c"}}
		],
		"cel_contents": {
			"cel_a": {"5,6": "#ff0000"},
			"cel_b": {"1,1": "#00ff00"},
			"cel_c": {"2,2": "#0000ff"}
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
