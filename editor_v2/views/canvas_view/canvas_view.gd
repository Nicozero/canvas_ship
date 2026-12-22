extends Control
## Read-only ship artwork projection for the first Editor v2 workspace.
## The view renders only the active ship asset; mounted components are intentionally
## outside this workspace slice. Texture data is refreshed only when the frame changes.

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")
const AssetCompositorScript = preload("res://editor_v2/services/asset_compositor.gd")

var session: RefCounted
var _compositor: RefCounted = AssetCompositorScript.new()
var _preview_texture: ImageTexture
var _preview_key: String = ""
var _last_zoom: float = -1.0
var _last_pan: Vector2 = Vector2.INF


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	resized.connect(queue_redraw)


func bind_session(next_session: RefCounted) -> void:
	if session != null and session.changed.is_connected(_on_session_changed):
		session.changed.disconnect(_on_session_changed)
	session = next_session
	if session != null and not session.changed.is_connected(_on_session_changed):
		session.changed.connect(_on_session_changed)
	refresh_preview(true)


## Public invalidation hook for future drawing commands that modify the active frame.
func invalidate_preview() -> void:
	refresh_preview(true)


func get_preview_texture() -> ImageTexture:
	return _preview_texture


func refresh_preview(force: bool = false) -> void:
	if session == null:
		return
	var asset: RefCounted = session.call("get_active_asset") as RefCounted
	if asset == null:
		return
	var frame_index: int = int(session.call("get_active_frame_index"))
	if frame_index < 0:
		return
	var frame_id: String = str(session.get("active_frame_id"))
	var next_key: String = "%s:%s" % [str(asset.get("id")), frame_id]
	if not force and next_key == _preview_key:
		var current_zoom: float = float(session.get("zoom"))
		var current_pan: Vector2 = session.get("pan") as Vector2
		if not is_equal_approx(current_zoom, _last_zoom) or not current_pan.is_equal_approx(_last_pan):
			_last_zoom = current_zoom
			_last_pan = current_pan
			queue_redraw()
		return

	var image: Image = _compositor.call("render_frame", asset, frame_index) as Image
	if image == null or image.is_empty():
		return
	if _preview_texture == null or _preview_texture.get_width() != image.get_width() or _preview_texture.get_height() != image.get_height():
		_preview_texture = ImageTexture.create_from_image(image)
	else:
		_preview_texture.update(image)
	_preview_key = next_key
	_last_zoom = float(session.get("zoom"))
	_last_pan = session.get("pan") as Vector2
	queue_redraw()


func _on_session_changed() -> void:
	refresh_preview(false)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), ThemeFactory.BG_INPUT)
	if _preview_texture == null:
		return

	var pixel_size: Vector2 = Vector2(_preview_texture.get_width(), _preview_texture.get_height())
	var available_size: Vector2 = size - Vector2(32.0, 32.0)
	if available_size.x <= 0.0 or available_size.y <= 0.0:
		return
	var fit_scale: float = minf(available_size.x / pixel_size.x, available_size.y / pixel_size.y)
	var session_zoom: float = float(session.get("zoom")) if session != null else 1.0
	var display_scale: float = maxf(0.1, fit_scale * session_zoom)
	var display_size: Vector2 = pixel_size * display_scale
	var pan: Vector2 = session.get("pan") as Vector2 if session != null else Vector2.ZERO
	var origin: Vector2 = (size - display_size) * 0.5 + pan
	var image_rect: Rect2 = Rect2(origin, display_size)

	draw_rect(image_rect.grow(2.0), ThemeFactory.BG_ELEVATED)
	draw_texture_rect(_preview_texture, image_rect, false)
	if display_scale >= 8.0:
		_draw_pixel_grid(origin, pixel_size, display_scale)
	draw_rect(image_rect, ThemeFactory.BORDER_BRIGHT, false, 1.0)


func _draw_pixel_grid(origin: Vector2, pixel_size: Vector2, scale_factor: float) -> void:
	var grid_color: Color = Color(1.0, 1.0, 1.0, 0.075)
	for x in range(1, int(pixel_size.x)):
		var line_x: float = origin.x + float(x) * scale_factor
		draw_line(Vector2(line_x, origin.y), Vector2(line_x, origin.y + pixel_size.y * scale_factor), grid_color, 1.0)
	for y in range(1, int(pixel_size.y)):
		var line_y: float = origin.y + float(y) * scale_factor
		draw_line(Vector2(origin.x, line_y), Vector2(origin.x + pixel_size.x * scale_factor, line_y), grid_color, 1.0)
