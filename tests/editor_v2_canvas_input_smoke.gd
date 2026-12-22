extends SceneTree
## Exercises actual TextureRect.gui_input wiring for mouse/touch drawing and stroke history.
## Run: godot --headless --path . --script res://tests/editor_v2_canvas_input_smoke.gd

const WorkspaceScene: PackedScene = preload("res://editor_v2/views/editor_workspace.tscn")
const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const ProjectDocumentScript = preload("res://editor_v2/domain/project_document.gd")
const EditorSessionScript = preload("res://editor_v2/application/editor_session.gd")
const CommandHistoryScript = preload("res://editor_v2/commands/command_history.gd")

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	await _verify_canvas_input(Vector2i(720, 1280))
	await _verify_canvas_input(Vector2i(1280, 720))
	print("Editor v2 canvas input smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _verify_canvas_input(viewport_size: Vector2i) -> void:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = viewport_size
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
	_expect(project.call("validate").is_empty(), "input fixture is a valid project")
	var session: RefCounted = EditorSessionScript.new()
	_expect(bool(session.call("bind_project", project)), "input session binds project")
	var history: RefCounted = CommandHistoryScript.new()
	_expect(bool(workspace.call("bind", session, history)), "workspace binds drawing controller")
	await process_frame

	var canvas: TextureRect = workspace.call("get_canvas_control") as TextureRect
	_expect(canvas != null and canvas.size.x > 0.0 and canvas.size.y > 0.0, "canvas input surface has a laid-out size")
	if canvas == null or canvas.size.x <= 0.0 or canvas.size.y <= 0.0:
		workspace.queue_free()
		viewport.queue_free()
		await process_frame
		return

	# A pointer-down in the TextureRect letterbox must not retain gesture ownership.
	var outside_down: InputEventMouseButton = InputEventMouseButton.new()
	outside_down.button_index = MOUSE_BUTTON_LEFT
	outside_down.pressed = true
	outside_down.position = Vector2(-2.0, -2.0)
	canvas.gui_input.emit(outside_down)
	var initial_metrics: Dictionary = workspace.call("get_canvas_input_metrics")
	_expect(not bool(initial_metrics["gesture_active"]), "out-of-bounds pointer-down is rejected without retaining the gesture")

	# Mouse down + motion + up must create one continuous, single-history stroke.
	var mouse_start: Vector2 = _canvas_position(canvas, 2, 3)
	var mouse_end: Vector2 = _canvas_position(canvas, 10, 3)
	var mouse_down: InputEventMouseButton = InputEventMouseButton.new()
	mouse_down.button_index = MOUSE_BUTTON_LEFT
	mouse_down.pressed = true
	mouse_down.position = mouse_start
	canvas.gui_input.emit(mouse_down)
	var mouse_motion: InputEventMouseMotion = InputEventMouseMotion.new()
	mouse_motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	mouse_motion.position = mouse_end
	canvas.gui_input.emit(mouse_motion)
	var mouse_up: InputEventMouseButton = InputEventMouseButton.new()
	mouse_up.button_index = MOUSE_BUTTON_LEFT
	mouse_up.pressed = false
	mouse_up.position = canvas.size + Vector2(32.0, 32.0)
	workspace.call("_input", mouse_up)
	await process_frame

	_expect(history.call("get_history_size") == 1, "mouse drag commits exactly one undoable stroke")
	for pixel_x in range(2, 11):
		_expect(document.call("get_pixel", 0, "layer_hull", pixel_x, 3) == "#ffffff", "mouse interpolation fills pixel %d" % pixel_x)

	var undo_button: Button = workspace.call("get_undo_button") as Button
	var redo_button: Button = workspace.call("get_redo_button") as Button
	undo_button.pressed.emit()
	_expect(document.call("get_pixel", 0, "layer_hull", 2, 3) == "", "workspace undo reverses the mouse stroke")
	redo_button.pressed.emit()
	_expect(document.call("get_pixel", 0, "layer_hull", 10, 3) == "#ffffff", "workspace redo restores the mouse stroke")

	# Color selection is transient session state; Pick samples the visible composite.
	var color_picker: ColorPickerButton = workspace.call("get_color_picker_button") as ColorPickerButton
	color_picker.color_changed.emit(Color("#123456"))
	_expect(str(session.get("active_color")) == "#123456", "color picker updates the active drawing color")
	session.call("set_tool", "pick")
	var pick_position: Vector2 = _canvas_position(canvas, 6, 6)
	var pick_down: InputEventMouseButton = InputEventMouseButton.new()
	pick_down.button_index = MOUSE_BUTTON_LEFT
	pick_down.pressed = true
	pick_down.position = pick_position
	canvas.gui_input.emit(pick_down)
	_expect(str(session.get("active_color")) == "#abcdef", "Pick samples the composite pixel color")
	_expect(color_picker.color.is_equal_approx(Color("#abcdef")), "picked color is reflected in the toolbar swatch")
	var pick_up: InputEventMouseButton = InputEventMouseButton.new()
	pick_up.button_index = MOUSE_BUTTON_LEFT
	pick_up.pressed = false
	pick_up.position = pick_position
	canvas.gui_input.emit(pick_up)

	# Brush uses the selected color, then Fill creates one reversible region command.
	session.call("set_tool", "brush")
	var brush_position: Vector2 = _canvas_position(canvas, 12, 12)
	var brush_down: InputEventMouseButton = InputEventMouseButton.new()
	brush_down.button_index = MOUSE_BUTTON_LEFT
	brush_down.pressed = true
	brush_down.position = brush_position
	canvas.gui_input.emit(brush_down)
	var brush_up: InputEventMouseButton = InputEventMouseButton.new()
	brush_up.button_index = MOUSE_BUTTON_LEFT
	brush_up.pressed = false
	brush_up.position = brush_position
	canvas.gui_input.emit(brush_up)
	await process_frame
	_expect(document.call("get_pixel", 0, "layer_hull", 12, 12) == "#abcdef", "brush uses the current active color")

	# A canceled touch discards its uncommitted pixels and releases the gesture owner.
	session.call("set_tool", "brush")
	var canceled_position: Vector2 = _canvas_position(canvas, 4, 4)
	var canceled_down: InputEventScreenTouch = InputEventScreenTouch.new()
	canceled_down.index = 1
	canceled_down.pressed = true
	canceled_down.position = canceled_position
	canvas.gui_input.emit(canceled_down)
	var canceled_up: InputEventScreenTouch = InputEventScreenTouch.new()
	canceled_up.index = 1
	canceled_up.pressed = false
	canceled_up.canceled = true
	canceled_up.position = canceled_position
	workspace.call("_input", canceled_up)
	var canceled_metrics: Dictionary = workspace.call("get_canvas_input_metrics")
	_expect(not bool(canceled_metrics["gesture_active"]), "canceled touch releases gesture ownership")
	_expect(document.call("get_pixel", 0, "layer_hull", 4, 4) == "", "canceled touch does not mutate the document")
	_expect(history.call("get_history_size") == 2, "canceled touch does not create history")

	# Touch follows the same command path and erase writes an empty pixel value.
	session.call("set_tool", "erase")
	var touch_position: Vector2 = _canvas_position(canvas, 5, 3)
	var touch_down: InputEventScreenTouch = InputEventScreenTouch.new()
	touch_down.index = 0
	touch_down.pressed = true
	touch_down.position = touch_position
	canvas.gui_input.emit(touch_down)
	var touch_up: InputEventScreenTouch = InputEventScreenTouch.new()
	touch_up.index = 0
	touch_up.pressed = false
	touch_up.position = touch_position
	canvas.gui_input.emit(touch_up)
	await process_frame
	await process_frame
	_expect(document.call("get_pixel", 0, "layer_hull", 5, 3) == "", "touch erase gesture commits through the canvas")
	_expect(history.call("get_history_size") == 3, "touch gesture is one additional history entry")

	session.call("set_tool", "fill")
	var fill_position: Vector2 = _canvas_position(canvas, 0, 0)
	var fill_down: InputEventMouseButton = InputEventMouseButton.new()
	fill_down.button_index = MOUSE_BUTTON_LEFT
	fill_down.pressed = true
	fill_down.position = fill_position
	canvas.gui_input.emit(fill_down)
	_expect(document.call("get_pixel", 0, "layer_hull", 0, 0) == "#abcdef", "Fill changes the active connected region")
	_expect(history.call("get_history_size") == 4, "Fill commits one reversible command")
	undo_button.pressed.emit()
	_expect(document.call("get_pixel", 0, "layer_hull", 0, 0) == "", "workspace undo reverses Fill")
	redo_button.pressed.emit()
	_expect(document.call("get_pixel", 0, "layer_hull", 0, 0) == "#abcdef", "workspace redo restores Fill")

	var metrics: Dictionary = workspace.call("get_canvas_input_metrics")
	_expect(metrics.has("input_callback_usec") and int(metrics["input_callback_usec"]) >= 0, "input callback duration is exposed")
	_expect(metrics.has("command_usec") and int(metrics["command_usec"]) >= 0, "command duration is exposed")
	_expect(int(metrics.get("stroke_started_usec", 0)) > 0, "stroke input start timestamp is captured")
	_expect(metrics.has("input_to_frame_post_draw_usec") and metrics.has("frame_measurement_pending"), "rendered-frame timing state is exposed")
	_expect(int(metrics["input_to_frame_post_draw_usec"]) >= 0 or bool(metrics["frame_measurement_pending"]), "rendered-frame timing is completed or awaiting a real render callback")
	_expect(not bool(metrics["gesture_active"]), "completed pointer gesture releases canvas ownership")

	workspace.queue_free()
	viewport.queue_free()
	await process_frame


func _canvas_position(canvas: Control, pixel_x: int, pixel_y: int) -> Vector2:
	var scale_factor: float = minf(canvas.size.x / 16.0, canvas.size.y / 16.0)
	var rendered_size: Vector2 = Vector2(16.0, 16.0) * scale_factor
	var image_origin: Vector2 = (canvas.size - rendered_size) * 0.5
	return image_origin + Vector2(float(pixel_x) + 0.5, float(pixel_y) + 0.5) * scale_factor


func _make_document() -> RefCounted:
	var dto: Dictionary = {
		"format": "dankyanz.editor_v2.asset.v1",
		"id": "canvas_input_smoke",
		"name": "Canvas Input Smoke",
		"width": 16,
		"height": 16,
		"fps": 8,
		"layers": [{"id": "layer_hull", "name": "Hull", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}],
		"frames": [{"id": "frame_a", "duration_ticks": 1, "cels": {"layer_hull": "cel_a"}}],
		"cel_contents": {"cel_a": {"6,6": "#abcdef"}},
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
