extends RefCounted
## Converts canvas pointer/touch input into atomic, undoable pixel-stroke commands.
## Input coordinates are local to the viewport Control; aspect-fit, zoom, and pan are accounted for
## before converting positions to document pixels. A gesture snapshots its target frame/layer.

signal stroke_committed(pixel_count: int, input_callback_usec: int, command_usec: int)

const PixelStrokeCommandScript = preload("res://editor_v2/commands/pixel_stroke_command.gd")
const PixelFillCommandScript = preload("res://editor_v2/commands/pixel_fill_command.gd")
const AssetCompositorScript = preload("res://editor_v2/services/asset_compositor.gd")
const CANVAS_GESTURE_OWNER: String = "canvas"
var _compositor: RefCounted = AssetCompositorScript.new()

var session: RefCounted
var history: RefCounted
var last_input_callback_usec: int = 0
var last_command_usec: int = 0
var last_stroke_started_usec: int = 0
var _gesture_started_usec: int = 0

var _pointer_kind: String = ""
var _touch_index: int = -1
var _target_document: RefCounted
var _frame_index: int = -1
var _layer_id: String = ""
var _tool_id: String = ""
var _document_width: int = 0
var _document_height: int = 0
var _canvas_size: Vector2 = Vector2.ZERO
var _last_pixel: Vector2i = Vector2i(-1, -1)
var _pixel_changes: Array[Dictionary] = []
var _pan_start_position: Vector2 = Vector2.ZERO
var _pan_start_offset: Vector2 = Vector2.ZERO
var _pan_button_index: int = -1


func bind(editor_session: RefCounted, command_history: RefCounted) -> void:
	session = editor_session
	history = command_history
	cancel_gesture()


## Handles events delivered by the canvas Control. Returns true only when the event belongs
## to a supported drawing gesture; callers should accept handled events to stop propagation.
func handle_input(event: InputEvent, canvas_control: Control) -> bool:
	var callback_start: int = Time.get_ticks_usec()
	var handled: bool = false
	if session == null or history == null or canvas_control == null:
		last_input_callback_usec = Time.get_ticks_usec() - callback_start
		return false

	if event is InputEventMouseButton:
		var mouse_button: InputEventMouseButton = event as InputEventMouseButton
		if mouse_button.button_index == MOUSE_BUTTON_MIDDLE:
			if mouse_button.pressed:
				handled = _begin_pan("pan_mouse", -1, mouse_button.position, MOUSE_BUTTON_MIDDLE)
			elif _pointer_kind == "pan_mouse" and _pan_button_index == MOUSE_BUTTON_MIDDLE:
				handled = _finish_pan()
		elif mouse_button.button_index == MOUSE_BUTTON_LEFT:
			if mouse_button.pressed:
				handled = _begin_gesture("mouse", -1, mouse_button.position, canvas_control)
			elif _pointer_kind == "mouse":
				handled = _finish_gesture()
			elif _pointer_kind == "pan_mouse" and _pan_button_index == MOUSE_BUTTON_LEFT:
				handled = _finish_pan()
	elif event is InputEventMouseMotion:
		var mouse_motion: InputEventMouseMotion = event as InputEventMouseMotion
		if _pointer_kind == "mouse" and (mouse_motion.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			handled = _append_position(mouse_motion.position)
		elif _pointer_kind == "pan_mouse":
			var pan_mask: int = MOUSE_BUTTON_MASK_MIDDLE if _pan_button_index == MOUSE_BUTTON_MIDDLE else MOUSE_BUTTON_MASK_LEFT
			if (mouse_motion.button_mask & pan_mask) != 0:
				handled = _update_pan(mouse_motion.position)
	elif event is InputEventScreenTouch:
		var screen_touch: InputEventScreenTouch = event as InputEventScreenTouch
		if screen_touch.canceled and _pointer_kind in ["touch", "pan_touch"] and screen_touch.index == _touch_index:
			cancel_gesture()
			handled = true
		elif screen_touch.pressed:
			handled = _begin_gesture("touch", screen_touch.index, screen_touch.position, canvas_control)
		elif _pointer_kind == "touch" and screen_touch.index == _touch_index:
			handled = _finish_gesture()
		elif _pointer_kind == "pan_touch" and screen_touch.index == _touch_index:
			handled = _finish_pan()
	elif event is InputEventScreenDrag and _pointer_kind in ["touch", "pan_touch"]:
		var screen_drag: InputEventScreenDrag = event as InputEventScreenDrag
		if screen_drag.index == _touch_index:
			handled = _update_pan(screen_drag.position) if _pointer_kind == "pan_touch" else _append_position(screen_drag.position)

	last_input_callback_usec = Time.get_ticks_usec() - callback_start
	return handled


## Cancels an unfinished gesture without changing the document or history.
func cancel_gesture() -> void:
	if _pointer_kind.begins_with("pan_"):
		_reset_gesture()
		return
	if session != null and _pointer_kind != "":
		session.call("end_gesture", CANVAS_GESTURE_OWNER)
	_reset_gesture()


func is_gesture_active() -> bool:
	return not _pointer_kind.is_empty()


func get_metrics() -> Dictionary:
	return {
		"input_callback_usec": last_input_callback_usec,
		"command_usec": last_command_usec,
		"stroke_started_usec": last_stroke_started_usec,
		"gesture_active": is_gesture_active(),
	}


func _begin_gesture(pointer_kind: String, touch_index: int, position: Vector2, canvas_control: Control) -> bool:
	if is_gesture_active() or session == null or history == null:
		return false
	if bool(session.get("is_playing")):
		session.call("set_playing", false)
	var tool: String = str(session.get("active_tool"))
	if tool not in ["brush", "erase", "fill", "pick", "hand"]:
		return false
	var asset: RefCounted = session.call("get_active_asset") as RefCounted
	if asset == null:
		return false
	_frame_index = int(session.call("get_active_frame_index"))
	_layer_id = str(session.get("active_layer_id"))
	_tool_id = tool
	_target_document = asset
	_document_width = int(asset.get("width"))
	_document_height = int(asset.get("height"))
	_canvas_size = canvas_control.size
	if _frame_index < 0 or _document_width <= 0 or _document_height <= 0 or _canvas_size.x <= 0.0 or _canvas_size.y <= 0.0:
		_reset_gesture()
		return false

	if tool == "hand":
		var pan_kind: String = "pan_mouse" if pointer_kind == "mouse" else "pan_touch"
		return _begin_pan(pan_kind, touch_index, position, MOUSE_BUTTON_LEFT if pointer_kind == "mouse" else -1)
	if tool == "pick":
		return _pick_composite_color(asset, position)
	if not _is_active_layer_editable(asset):
		_reset_gesture()
		return false
	if tool == "fill":
		return _apply_fill(asset, position)
	if not bool(session.call("begin_gesture", CANVAS_GESTURE_OWNER)):
		_reset_gesture()
		return false

	_pointer_kind = pointer_kind
	_gesture_started_usec = Time.get_ticks_usec()
	_touch_index = touch_index
	_last_pixel = Vector2i(-1, -1)
	_pixel_changes.clear()
	if not _append_position(position):
		cancel_gesture()
		return false
	return true


func _append_position(position: Vector2) -> bool:
	var pixel: Vector2i = _position_to_pixel(position)
	if pixel.x < 0 or pixel.y < 0:
		return false
	if _last_pixel.x < 0:
		_append_pixel(pixel)
	else:
		var dx: int = pixel.x - _last_pixel.x
		var dy: int = pixel.y - _last_pixel.y
		var steps: int = maxi(absi(dx), absi(dy))
		for step in range(1, steps + 1):
			var amount: float = float(step) / float(steps)
			var sample: Vector2i = Vector2i(
				roundi(float(_last_pixel.x) + float(dx) * amount),
				roundi(float(_last_pixel.y) + float(dy) * amount)
			)
			_append_pixel(sample)
	_last_pixel = pixel
	return true


func _position_to_pixel(position: Vector2) -> Vector2i:
	# Match the viewport transform exactly: centered aspect-fit, session zoom, and screen-space pan.
	var base_scale: float = minf(
		_canvas_size.x / float(_document_width),
		_canvas_size.y / float(_document_height)
	)
	var scale_factor: float = base_scale * maxf(float(session.get("zoom")), 0.0001)
	var rendered_size: Vector2 = Vector2(_document_width, _document_height) * scale_factor
	var pan_offset: Vector2 = session.get("pan")
	var image_origin: Vector2 = (_canvas_size - rendered_size) * 0.5 + pan_offset
	var local_position: Vector2 = position - image_origin
	if local_position.x < 0.0 or local_position.y < 0.0 or local_position.x >= rendered_size.x or local_position.y >= rendered_size.y:
		return Vector2i(-1, -1)
	return Vector2i(
		clampi(int(floor(local_position.x / scale_factor)), 0, _document_width - 1),
		clampi(int(floor(local_position.y / scale_factor)), 0, _document_height - 1)
	)


func _append_pixel(pixel: Vector2i) -> void:
	var color: String = "" if _tool_id == "erase" else str(session.get("active_color"))
	_pixel_changes.append({
		"frame_index": _frame_index,
		"layer_id": _layer_id,
		"x": pixel.x,
		"y": pixel.y,
		"color": color,
	})


func _finish_gesture() -> bool:
	var changes_count: int = _pixel_changes.size()
	var committed: bool = false
	last_command_usec = 0
	if changes_count > 0:
		var command: RefCounted = PixelStrokeCommandScript.new()
		if bool(command.call("configure", _pixel_changes)):
			var command_start: int = Time.get_ticks_usec()
			committed = bool(history.call("execute", command, _target_document))
			last_command_usec = Time.get_ticks_usec() - command_start
	if session != null:
		session.call("end_gesture", CANVAS_GESTURE_OWNER)
	last_stroke_started_usec = _gesture_started_usec if committed else 0
	_reset_gesture()
	if committed:
		call_deferred("_emit_stroke_committed", changes_count)
	return true


func _emit_stroke_committed(pixel_count: int) -> void:
	stroke_committed.emit(pixel_count, last_input_callback_usec, last_command_usec)


func _begin_pan(pointer_kind: String, touch_index: int, position: Vector2, button_index: int) -> bool:
	if is_gesture_active() or session == null:
		return false
	_pointer_kind = pointer_kind
	_touch_index = touch_index
	_pan_button_index = button_index
	_pan_start_position = position
	_pan_start_offset = session.get("pan")
	return true


func _update_pan(position: Vector2) -> bool:
	if not _pointer_kind.begins_with("pan_") or session == null:
		return false
	session.call("set_pan", _pan_start_offset + position - _pan_start_position)
	return true


func _finish_pan() -> bool:
	if not _pointer_kind.begins_with("pan_"):
		return false
	_reset_gesture()
	return true


func _reset_gesture() -> void:
	_pointer_kind = ""
	_pan_start_position = Vector2.ZERO
	_pan_start_offset = Vector2.ZERO
	_pan_button_index = -1
	_gesture_started_usec = 0
	_target_document = null
	_touch_index = -1
	_frame_index = -1
	_layer_id = ""
	_tool_id = ""
	_document_width = 0
	_document_height = 0
	_canvas_size = Vector2.ZERO
	_last_pixel = Vector2i(-1, -1)
	_pixel_changes.clear()



func _is_active_layer_editable(asset: RefCounted) -> bool:
	for layer in (asset.get("layers") as Array):
		if str((layer as Object).get("id")) == _layer_id:
			return bool((layer as Object).get("visible")) and not bool((layer as Object).get("locked"))
	return false


func _pick_composite_color(asset: RefCounted, position: Vector2) -> bool:
	var pixel: Vector2i = _position_to_pixel(position)
	if pixel.x < 0 or pixel.y < 0:
		_reset_gesture()
		return false
	var image: Image = _compositor.call("render_frame", asset, _frame_index) as Image
	if image == null or image.is_empty():
		_reset_gesture()
		return false
	var sampled_color: Color = image.get_pixel(pixel.x, pixel.y)
	if sampled_color.a > 0.05:
		session.call("set_active_color", "#" + sampled_color.to_html(false))
	_reset_gesture()
	return true


func _apply_fill(asset: RefCounted, position: Vector2) -> bool:
	var pixel: Vector2i = _position_to_pixel(position)
	if pixel.x < 0 or pixel.y < 0:
		_reset_gesture()
		return false
	if not bool(session.call("begin_gesture", CANVAS_GESTURE_OWNER)):
		_reset_gesture()
		return false
	var gesture_start: int = Time.get_ticks_usec()
	var command: RefCounted = PixelFillCommandScript.new()
	var configured: bool = bool(command.call(
		"configure",
		_frame_index,
		_layer_id,
		pixel.x,
		pixel.y,
		str(session.get("active_color"))
	))
	var committed: bool = false
	last_command_usec = 0
	var change_count: int = 0
	if configured:
		var command_start: int = Time.get_ticks_usec()
		committed = bool(history.call("execute", command, asset))
		last_command_usec = Time.get_ticks_usec() - command_start
		change_count = int(command.call("get_change_count"))
	session.call("end_gesture", CANVAS_GESTURE_OWNER)
	last_stroke_started_usec = gesture_start if committed else 0
	_reset_gesture()
	if committed:
		call_deferred("_emit_stroke_committed", change_count)
	return true
