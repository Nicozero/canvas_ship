extends ScrollContainer
## Owns frame-strip controls, thumbnail caching, and frame selection presentation.
## Frame mutations are supplied by the editor; this view only renders the current state.

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")

var state: RefCounted = null
var on_frame_selected: Callable
var get_inspector_tab: Callable
var get_thumbnail_cache_key: Callable

var frame_buttons: Array[Button] = []
var active_marks: Array[Label] = []
var thumbnails: Array[TextureRect] = []
var panel_styles: Array[StyleBoxFlat] = []

var _rows: HBoxContainer
var _structure_signature: String = ""
var _thumbnail_cache: Dictionary = {}

## Keep content width independent from the viewport minimum so the strip can scroll
## horizontally instead of forcing the entire inspector wider than a compact screen.
func _get_minimum_size() -> Vector2:
	return Vector2(0.0, 82.0)


func _init() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	custom_minimum_size = Vector2(0, 82)
	_rows = HBoxContainer.new()
	_rows.add_theme_constant_override("separation", 4)
	_rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_rows)

## Connects the view to state and editor-owned frame-selection/cache-key callbacks.
func setup(
	studio_state: RefCounted,
	frame_selected: Callable,
	inspector_tab_getter: Callable,
	thumbnail_key_getter: Callable
) -> void:
	state = studio_state
	on_frame_selected = frame_selected
	get_inspector_tab = inspector_tab_getter
	get_thumbnail_cache_key = thumbnail_key_getter

func invalidate_structure() -> void:
	_structure_signature = ""

func invalidate_render_cache() -> void:
	_structure_signature = ""
	_thumbnail_cache.clear()

func clear_thumbnail_cache() -> void:
	_thumbnail_cache.clear()

func frame_thumbnail_count() -> int:
	return thumbnails.size()

func _get_structure_signature(asset: Dictionary) -> String:
	var frame_signature: Array = []
	for frame_variant in asset.get("frames", []):
		var frame: Dictionary = frame_variant
		frame_signature.append([
			str(frame.get("id", "")),
			hash(frame.get("cels", {})),
			state.get_frame_exposure_ticks(frame)
		])
	var layer_signature: Array = []
	for layer_variant in asset.get("layers", []):
		var layer: Dictionary = layer_variant
		layer_signature.append([
			str(layer.get("id", "")),
			bool(layer.get("visible", true)),
			float(layer.get("opacity", 1.0)),
			str(layer.get("blend_mode", "normal"))
		])
	var slot_signature: Array = []
	for slot_variant in asset.get("placed_slots", []):
		var slot: Dictionary = slot_variant
		slot_signature.append([
			str(slot.get("id", "")),
			str(slot.get("slot_type", "")),
			str(slot.get("item_id", "")),
			int(slot.get("x", 0)),
			int(slot.get("y", 0)),
			bool(slot.get("visible", true)),
			int(slot.get("rotation", 0)),
			bool(slot.get("mirror_x", false)),
			str(slot.get("z_order", "front")),
			str(slot.get("animation_mode", "sync")),
			int(slot.get("frame_offset", 0))
		])
	return str(hash([
		str(asset.get("id", "")),
		int(asset.get("width", 32)),
		int(asset.get("height", 32)),
		int(asset.get("fps", 8)),
		frame_signature,
		layer_signature,
		slot_signature
	]))

func rebuild() -> void:
	if state == null or _rows == null:
		return
	var asset: Dictionary = state.get_active_asset()
	var frames: Array = asset.get("frames", [])
	var signature: String = _get_structure_signature(asset)
	if signature == _structure_signature and frame_buttons.size() == frames.size():
		update_selection()
		return
	_structure_signature = signature
	for child in _rows.get_children():
		child.queue_free()
	frame_buttons.clear()
	active_marks.clear()
	thumbnails.clear()
	panel_styles.clear()

	var shared_frame_indices: Array[int] = _get_shared_frame_indices(asset)
	for frame_index in range(frames.size()):
		var frame_data: Dictionary = frames[frame_index]
		var exposure_ticks: int = state.get_frame_exposure_ticks(frame_data)
		var is_active: bool = frame_index == state.active_frame_idx
		var is_shared: bool = shared_frame_indices.has(frame_index)

		var frame_panel: PanelContainer = PanelContainer.new()
		frame_panel.custom_minimum_size = Vector2(76, 0)
		var frame_style: StyleBoxFlat = StyleBoxFlat.new()
		frame_style.bg_color = Color(0, 0, 0, 0)
		frame_style.border_color = ThemeFactory.ACCENT if is_shared else Color(0, 0, 0, 0)
		frame_style.set_border_width_all(2 if is_shared else 0)
		frame_style.set_corner_radius_all(5)
		frame_panel.add_theme_stylebox_override("panel", frame_style)
		panel_styles.append(frame_style)
		_rows.add_child(frame_panel)

		var frame_item: VBoxContainer = VBoxContainer.new()
		frame_item.add_theme_constant_override("separation", 2)
		frame_panel.add_child(frame_item)

		var frame_button: Button = Button.new()
		frame_button.text = ""
		frame_button.custom_minimum_size = Vector2(76, 76)
		frame_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		frame_button.tooltip_text = "Select frame"
		var frame_seconds: float = float(exposure_ticks) / maxf(1.0, float(asset.get("fps", 8)))
		frame_button.tooltip_text += " · %.3fs" % frame_seconds
		if exposure_ticks > 1:
			frame_button.tooltip_text += " (%d exposure ticks)" % exposure_ticks
		ThemeFactory.style_button(frame_button, is_active, ThemeFactory.ACCENT, 11, 3, 2)
		frame_button.pressed.connect(func() -> void:
			if on_frame_selected.is_valid():
				on_frame_selected.call(frame_index)
		)
		frame_item.add_child(frame_button)
		frame_buttons.append(frame_button)

		var thumbnail: TextureRect = TextureRect.new()
		thumbnail.set_anchors_preset(Control.PRESET_FULL_RECT)
		thumbnail.offset_left = 3
		thumbnail.offset_top = 3
		thumbnail.offset_right = -3
		thumbnail.offset_bottom = -3
		thumbnail.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumbnail.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		thumbnail.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		thumbnail.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumbnail.texture = _get_cached_frame_thumbnail(asset, frame_data, frame_index)
		frame_button.add_child(thumbnail)
		thumbnails.append(thumbnail)

		var active_mark: Label = ThemeFactory.make_label("▶", 11, ThemeFactory.ACCENT)
		active_mark.position = Vector2(5, 3)
		active_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		active_mark.visible = is_active
		frame_button.add_child(active_mark)
		active_marks.append(active_mark)

	update_selection()
	ensure_active_frame_visible()

func _get_shared_frame_indices(asset: Dictionary) -> Array[int]:
	if get_inspector_tab.is_valid() and str(get_inspector_tab.call()) == "layers":
		var layers: Array = asset.get("layers", [])
		if state.active_layer_idx >= 0 and state.active_layer_idx < layers.size():
			var layer: Dictionary = layers[state.active_layer_idx]
			return state.get_shared_cel_frame_indices(asset, state.active_frame_idx, str(layer.get("id", "")))
	return []

func update_selection() -> void:
	if state == null:
		return
	var shared_frame_indices: Array[int] = _get_shared_frame_indices(state.get_active_asset())
	for frame_index in range(frame_buttons.size()):
		var is_active: bool = frame_index == state.active_frame_idx
		active_marks[frame_index].visible = is_active
		var is_shared: bool = shared_frame_indices.has(frame_index)
		var panel_style: StyleBoxFlat = panel_styles[frame_index]
		panel_style.border_color = ThemeFactory.ACCENT if is_shared else Color(0, 0, 0, 0)
		panel_style.set_border_width_all(2 if is_shared else 0)
		ThemeFactory.style_button(frame_buttons[frame_index], is_active, ThemeFactory.ACCENT, 11, 3, 2)
	ensure_active_frame_visible()

func ensure_active_frame_visible() -> void:
	if state != null and state.active_frame_idx >= 0 and state.active_frame_idx < frame_buttons.size():
		call_deferred("ensure_control_visible", frame_buttons[state.active_frame_idx])

func _get_cached_frame_thumbnail(asset: Dictionary, frame_data: Dictionary, frame_index: int) -> Texture2D:
	var cache_key: String = str(get_thumbnail_cache_key.call(asset, frame_data, true)) if get_thumbnail_cache_key.is_valid() else ""
	if not cache_key.is_empty() and _thumbnail_cache.has(cache_key):
		return _thumbnail_cache[cache_key] as Texture2D
	var frame_image: Image = state.render_asset_frame_image(asset, frame_index)
	if frame_image == null or frame_image.is_empty():
		return null
	var frame_texture: ImageTexture = ImageTexture.create_from_image(frame_image)
	if not cache_key.is_empty():
		_thumbnail_cache[cache_key] = frame_texture
	return frame_texture

## Refreshes cached artwork in existing controls after in-place pixel mutations.
func refresh_all_thumbnails() -> void:
	for frame_index in range(thumbnails.size()):
		refresh_thumbnail(frame_index)

func refresh_thumbnail(frame_index: int) -> void:
	var asset: Dictionary = state.get_active_asset()
	var frames: Array = asset.get("frames", [])
	if frame_index < 0 or frame_index >= frames.size() or frame_index >= thumbnails.size():
		return
	var frame_data: Dictionary = frames[frame_index]
	var thumbnail: Texture2D = _get_cached_frame_thumbnail(asset, frame_data, frame_index)
	if thumbnail != null:
		thumbnails[frame_index].texture = thumbnail
