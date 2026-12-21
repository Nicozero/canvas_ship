extends SceneTree

const StateScript = preload("res://scripts/core/state.gd")
const PixelCanvas = preload("res://scripts/ui/pixel_canvas.gd")

func _initialize() -> void:
	var state: RefCounted = StateScript.new()
	state.init_defaults()
	state.active_tool = "brush"

	var asset: Dictionary = state.get_active_asset()
	state.get_active_pixel_map(asset).clear()

	var canvas: Control = PixelCanvas.new()
	root.add_child(canvas)
	canvas.size = Vector2(420, 420)
	canvas.setup(state)
	canvas.call("_update_grid_rect")

	var grid_rect: Rect2 = canvas.get("_grid_rect")
	var cell_size: float = float(canvas.get("_cell_size"))
	var touch_pos: Vector2 = grid_rect.position + Vector2(cell_size * 4.5, cell_size * 4.5)
	canvas.call("_pointer_down", touch_pos)

	var pixels_after_touch: Dictionary = state.get_active_pixel_map(state.get_active_asset()).duplicate(true)
	if pixels_after_touch.is_empty():
		push_error("Touch smoke: first finger did not begin a brush stroke.")
		canvas.queue_free()
		quit(1)
		return

	var touches: Dictionary = canvas.get("_touches")
	touches[0] = touch_pos
	touches[1] = touch_pos + Vector2(48, 0)
	canvas.call("_begin_pinch")

	var pixels_after_pinch: Dictionary = state.get_active_pixel_map(state.get_active_asset())
	var undo_stack: Array = state.get("undo_stack")
	var failed: bool = false
	if not pixels_after_pinch.is_empty():
		push_error("Touch smoke: pinch start left a stray brush mark on the canvas.")
		failed = true
	if not undo_stack.is_empty():
		push_error("Touch smoke: cancelled partial stroke remained in undo history.")
		failed = true

	# Releasing one pinch finger must not commit the original one-finger stroke.
	var first_up := InputEventScreenTouch.new()
	first_up.index = 0
	first_up.pressed = false
	first_up.position = touch_pos
	canvas.call("_gui_input", first_up)
	if not bool(canvas.get("_suppress_until_all_released")):
		push_error("Touch smoke: first pinch release cleared suppression too early.")
		failed = true
	var second_up := InputEventScreenTouch.new()
	second_up.index = 1
	second_up.pressed = false
	second_up.position = touch_pos + Vector2(48, 0)
	canvas.call("_gui_input", second_up)
	if bool(canvas.get("_suppress_until_all_released")):
		push_error("Touch smoke: suppression remained after all fingers were released.")
		failed = true
	if bool(canvas.get("_drawing")):
		push_error("Touch smoke: pinch release left a drawing gesture active.")
		failed = true

	canvas.queue_free()
	await process_frame
	print("Touch smoke: %s" % ("1 failed" if failed else "0 failed"))
	quit(1 if failed else 0)
