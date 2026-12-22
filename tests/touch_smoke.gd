extends SceneTree

const StateScript = preload("res://scripts/core/state.gd")
const PixelCanvas = preload("res://scripts/ui/pixel_canvas.gd")

func _initialize() -> void:
	var state: RefCounted = StateScript.new()
	state.init_defaults()
	state.active_tool = "brush"

	var asset: Dictionary = state.get_active_asset()
	state.get_active_pixel_map(asset).clear()
	asset["sym_x"] = true

	var canvas: Control = PixelCanvas.new()
	root.add_child(canvas)
	canvas.size = Vector2(420, 420)
	canvas.setup(state)
	canvas.call("_update_grid_rect")

	var grid_rect: Rect2 = canvas.get("_grid_rect")
	var cell_size: float = float(canvas.get("_cell_size"))
	var touch_pos: Vector2 = grid_rect.position + Vector2(cell_size * 4.5, cell_size * 4.5)
	canvas.call("_pointer_down", touch_pos)

	var failed: bool = false
	var pixels_after_touch: Dictionary = state.get_active_pixel_map(state.get_active_asset()).duplicate(true)
	var stroke_context: Dictionary = canvas.get("_stroke_pixel_map")
	var expected_mirror_key: String = "%d,%d" % [int(asset.get("width", 32)) - 5, 4]
	if pixels_after_touch.is_empty():
		push_error("Touch smoke: first finger did not begin a brush stroke.")
		failed = true
	elif not pixels_after_touch.has(expected_mirror_key):
		push_error("Touch smoke: cached stroke context did not apply horizontal symmetry.")
		failed = true
	if stroke_context != state.get_active_pixel_map(state.get_active_asset()):
		push_error("Touch smoke: stroke context does not reference the active cel.")
		failed = true

	var touches: Dictionary = canvas.get("_touches")
	touches[0] = touch_pos
	touches[1] = touch_pos + Vector2(48, 0)
	canvas.call("_begin_pinch")

	var pixels_after_pinch: Dictionary = state.get_active_pixel_map(state.get_active_asset())
	var undo_stack: Array = state.get("undo_stack")
	if not pixels_after_pinch.is_empty():
		push_error("Touch smoke: pinch start left a stray brush mark on the canvas.")
		failed = true
	if not undo_stack.is_empty():
		push_error("Touch smoke: cancelled partial stroke remained in undo history.")
		failed = true
	if bool(canvas.get("_stroke_context_active")):
		push_error("Touch smoke: cancelled pinch retained the cached stroke context.")
		failed = true

	canvas.queue_free()
	await process_frame
	print("Touch smoke: %s" % ("1 failed" if failed else "0 failed"))
	quit(1 if failed else 0)
