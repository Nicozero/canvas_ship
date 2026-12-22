extends Control
## Draws a pixel grid over the canvas only when each document pixel is large enough to distinguish.

var document_width: int = 0
var document_height: int = 0
var pixel_scale: float = 1.0
var grid_enabled: bool = false
var _grid_visible: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func configure(width: int, height: int, scale_factor: float, enabled: bool) -> void:
	document_width = maxi(width, 0)
	document_height = maxi(height, 0)
	pixel_scale = maxf(scale_factor, 0.0)
	grid_enabled = enabled
	var next_visible: bool = enabled and pixel_scale >= 8.0 and document_width > 0 and document_height > 0
	if _grid_visible == next_visible:
		if next_visible:
			queue_redraw()
		return
	_grid_visible = next_visible
	visible = _grid_visible
	queue_redraw()


func is_grid_visible() -> bool:
	return _grid_visible


func _draw() -> void:
	if not _grid_visible:
		return
	var grid_color: Color = Color(0.72, 0.82, 0.92, 0.28)
	var extent: Vector2 = Vector2(document_width, document_height) * pixel_scale
	for x in range(1, document_width):
		var position_x: float = float(x) * pixel_scale
		draw_line(Vector2(position_x, 0.0), Vector2(position_x, extent.y), grid_color, 1.0, false)
	for y in range(1, document_height):
		var position_y: float = float(y) * pixel_scale
		draw_line(Vector2(0.0, position_y), Vector2(extent.x, position_y), grid_color, 1.0, false)
