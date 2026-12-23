extends Control
## Crisp nearest-neighbor pixel editor canvas with Bresenham strokes, shapes,
## symmetry X/Y, onion skin, placed slots, pinch-zoom/pan, and slot drag mode.

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")
const PixelSelectionScript = preload("res://scripts/core/pixel_selection.gd")

signal pixels_modified
signal color_picked(hex: String)
signal context_requested(global_pos: Vector2)
signal status_notice(msg: String)
signal zoom_changed(zoom_val: float)
signal slot_moved(placed_id: String, nx: int, ny: int)
signal slot_selected(placed_id: String)

var state: RefCounted = null
var zoom: float = 1.0
var pan_offset: Vector2 = Vector2.ZERO

# Internal drawing state
var _grid_rect: Rect2 = Rect2(0, 0, 100, 100)
var _cell_size: float = 12.0
var _drawing: bool = false
var _selecting: bool = false
var _selection: Variant = PixelSelectionScript.new()
var _selection_target_signature: String = ""
var _selection_start_px: Vector2i = Vector2i(-1, -1)
var _selection_hover_px: Vector2i = Vector2i(-1, -1)
var _selection_dragged: bool = false
var _selection_start_inside: bool = false
var _selection_mirror_copy: bool = false
var _panning: bool = false
var _dragging_slot: bool = false
var _slot_drag_refresh_pending: bool = false
var _active_layer_refresh_pending: bool = false
var _last_px: Vector2i = Vector2i(-1, -1)
var _start_px: Vector2i = Vector2i(-1, -1)
var _hover_px: Vector2i = Vector2i(-1, -1)
var _last_pan_pos: Vector2 = Vector2.ZERO
var _undo_pushed_for_stroke: bool = false
var _stroke_dirty_pixels: Dictionary = {}

# Stable per-gesture edit context; avoids resolving the active asset/cel per pixel.
var _stroke_pixel_map: Dictionary = {}
var _stroke_width: int = 0
var _stroke_height: int = 0
var _stroke_sym_x: bool = false
var _stroke_sym_y: bool = false
var _stroke_context_active: bool = false
var _slot_drag_start_px: Vector2i = Vector2i.ZERO
var _slot_orig_pos: Vector2i = Vector2i.ZERO
var _editing_mirror_copy: bool = false

# Multi-touch pinch state
var _touches: Dictionary = {}
var _pinch_active: bool = false
var _suppress_until_all_released: bool = false
var _pinch_start_dist: float = 1.0
var _pinch_start_zoom: float = 1.0
var _pinch_last_center: Vector2 = Vector2.ZERO

# Cached textures for crisp rendering
var _checker_tex: ImageTexture = null
var _texture_refresh_signature: String = ""
var _active_layers_image: Image = null
var _last_composite_ms: float = 0.0
var _last_texture_upload_ms: float = 0.0
var _last_dirty_pixel_count: int = 0
var _incremental_refresh_count: int = 0
var _full_refresh_count: int = 0
var _texture_refresh_count: int = 0
var _back_slots_tex: ImageTexture = null
var _active_layers_tex: ImageTexture = null
var _front_slots_tex: ImageTexture = null
var _mirrored_component_tex: ImageTexture = null
var _onion_tex: ImageTexture = null
var _onion_next_tex: ImageTexture = null
var _mirrored_onion_tex: ImageTexture = null
var _mirrored_onion_next_tex: ImageTexture = null
var _onion_prev_layers: Array = []
var _onion_next_layers: Array = []
var _mirrored_onion_prev_layers: Array = []
var _mirrored_onion_next_layers: Array = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	resized.connect(_on_resized)
	_build_checker_texture()

func setup(studio_state: RefCounted, defer_initial_refresh: bool = false) -> void:
	state = studio_state
	_sync_selection_target()
	if not defer_initial_refresh:
		refresh_textures()
	fit_view()

func _on_resized() -> void:
	_update_grid_rect()
	queue_redraw()

func fit_view() -> void:
	zoom = 1.0
	pan_offset = Vector2.ZERO
	_update_grid_rect()
	zoom_changed.emit(zoom)
	queue_redraw()

func set_zoom_factor(z: float) -> void:
	zoom = clampf(z, 0.5, 8.0)
	_update_grid_rect()
	zoom_changed.emit(zoom)
	queue_redraw()

func _component_edit_context() -> Dictionary:
	if state == null:
		return {}
	return state.get_editing_slot_context()

func _is_component_edit_context() -> bool:
	return not _component_edit_context().is_empty()

func _sync_selection_target() -> void:
	if state == null:
		return
	var context: Dictionary = _component_edit_context()
	var target_asset: Dictionary = state.get_active_asset()
	var slot_id: String = ""
	if not context.is_empty():
		target_asset = context["component"]
		slot_id = str(context["slot"].get("id", ""))
	var width: int = int(target_asset.get("width", 32))
	var height: int = int(target_asset.get("height", 32))
	var signature: String = "%s|%s|%s|%d|%d" % [
		str(state.active_profile_id), str(target_asset.get("id", "")), slot_id, width, height
	]
	if signature == _selection_target_signature:
		return
	_selection.configure(width, height)
	_selection_target_signature = signature
	_cancel_selection_drag()

func _cancel_selection_drag() -> void:
	_selecting = false
	_selection_start_px = Vector2i(-1, -1)
	_selection_hover_px = Vector2i(-1, -1)
	_selection_dragged = false
	_selection_start_inside = false

func _update_selection_drag(pos: Vector2) -> void:
	var pixel: Vector2i = _screen_to_pixel(pos)
	var context: Dictionary = _component_edit_context()
	if not context.is_empty():
		var mapped: Dictionary = _map_display_pixel_to_component(pixel, _selection_mirror_copy, true)
		if mapped.is_empty():
			return
		pixel = mapped["pixel"]
	elif pixel.x < 0:
		return
	_selection_hover_px = pixel
	_selection_dragged = _selection_dragged or pixel != _selection_start_px

func _component_bounds(context: Dictionary, mirrored: bool = false) -> Rect2i:
	var ship: Dictionary = context["ship"]
	var slot: Dictionary = context["slot"]
	var component: Dictionary = context["component"]
	var source_w: int = int(component.get("width", 16))
	var source_h: int = int(component.get("height", 16))
	var output_size: Vector2i = state.get_rotated_component_size(source_w, source_h, int(slot.get("rotation", 0)))
	var anchor_x: int = int(slot.get("x", 0))
	var anchor_y: int = int(slot.get("y", 0))
	if mirrored:
		anchor_x = int(ship.get("width", 32)) - 1 - anchor_x
	return Rect2i(anchor_x - int(output_size.x / 2.0), anchor_y - int(output_size.y / 2.0), output_size.x, output_size.y)

func _map_display_pixel_to_component(pixel: Vector2i, preferred_mirror: bool = false, use_preferred: bool = false) -> Dictionary:
	var context: Dictionary = _component_edit_context()
	if context.is_empty():
		return {"pixel": pixel, "mirrored": false}
	var slot: Dictionary = context["slot"]
	var component: Dictionary = context["component"]
	var normal_bounds: Rect2i = _component_bounds(context, false)
	var mirror_bounds: Rect2i = _component_bounds(context, true)
	var normal_hit: bool = normal_bounds.has_point(pixel)
	var mirror_hit: bool = bool(slot.get("mirror_x", false)) and mirror_bounds.has_point(pixel)
	var use_mirror: bool = false
	if use_preferred:
		use_mirror = preferred_mirror
		if (use_mirror and not mirror_hit) or (not use_mirror and not normal_hit):
			return {}
	else:
		if not normal_hit and not mirror_hit:
			return {}
		use_mirror = mirror_hit and not normal_hit
		if normal_hit and mirror_hit:
			var normal_center: Vector2 = Vector2(normal_bounds.position) + Vector2(normal_bounds.size) * 0.5
			var mirror_center: Vector2 = Vector2(mirror_bounds.position) + Vector2(mirror_bounds.size) * 0.5
			use_mirror = Vector2(pixel).distance_squared_to(mirror_center) < Vector2(pixel).distance_squared_to(normal_center)
	var bounds: Rect2i = mirror_bounds if use_mirror else normal_bounds
	var rotated_pixel: Vector2i = pixel - bounds.position
	if use_mirror:
		rotated_pixel.x = bounds.size.x - 1 - rotated_pixel.x
	var source_w: int = int(component.get("width", 16))
	var source_h: int = int(component.get("height", 16))
	var local: Vector2i = rotated_pixel
	match posmod(int(slot.get("rotation", 0)), 4):
		1:
			local = Vector2i(rotated_pixel.y, source_h - 1 - rotated_pixel.x)
		2:
			local = Vector2i(source_w - 1 - rotated_pixel.x, source_h - 1 - rotated_pixel.y)
		3:
			local = Vector2i(source_w - 1 - rotated_pixel.y, rotated_pixel.x)
	return {"pixel": local, "mirrored": use_mirror}

func _component_local_to_display(pixel: Vector2i, mirrored: bool) -> Vector2i:
	var context: Dictionary = _component_edit_context()
	if context.is_empty():
		return pixel
	var component: Dictionary = context["component"]
	var slot: Dictionary = context["slot"]
	var bounds: Rect2i = _component_bounds(context, mirrored)
	var transformed: Vector2i = state.transform_component_pixel(
		pixel,
		int(component.get("width", 16)),
		int(component.get("height", 16)),
		int(slot.get("rotation", 0)),
		mirrored
	)
	return bounds.position + transformed

func _placed_component_bounds(ship: Dictionary, slot: Dictionary, mirrored: bool = false) -> Rect2i:
	var component: Dictionary = state.get_placed_slot_asset(ship, slot)
	var source_w: int = int(component.get("width", 16))
	var source_h: int = int(component.get("height", 16))
	var output_size: Vector2i = state.get_rotated_component_size(source_w, source_h, int(slot.get("rotation", 0)))
	var anchor_x: int = int(slot.get("x", 0))
	var anchor_y: int = int(slot.get("y", 0))
	if mirrored:
		anchor_x = int(ship.get("width", 32)) - 1 - anchor_x
	return Rect2i(anchor_x - int(output_size.x / 2.0), anchor_y - int(output_size.y / 2.0), output_size.x, output_size.y)

func _pixel_bounds_to_canvas_rect(bounds: Rect2i) -> Rect2:
	return Rect2(
		_grid_rect.position + Vector2(bounds.position) * _cell_size,
		Vector2(bounds.size) * _cell_size
	)

func _component_display_rect(mirrored: bool = false) -> Rect2:
	var context: Dictionary = _component_edit_context()
	if context.is_empty():
		return _grid_rect
	var bounds: Rect2i = _component_bounds(context, mirrored)
	return Rect2(
		_grid_rect.position + Vector2(bounds.position) * _cell_size,
		Vector2(bounds.size) * _cell_size
	)

func _refresh_component_context_texture() -> void:
	var context: Dictionary = _component_edit_context()
	if context.is_empty():
		return
	var component: Dictionary = context["component"]
	var slot: Dictionary = context["slot"]
	var composite_started_usec: int = Time.get_ticks_usec()
	var component_image: Image = state.render_asset_frame_image(component, int(state.active_frame_idx), false)
	var rotation: int = int(slot.get("rotation", 0))
	var rotated_image: Image = state.transform_component_image(component_image, rotation)
	var mirrored_image: Image = null
	if bool(slot.get("mirror_x", false)):
		mirrored_image = state.transform_component_image(component_image, rotation, true)
	_last_composite_ms = float(Time.get_ticks_usec() - composite_started_usec) / 1000.0
	var upload_started_usec: int = Time.get_ticks_usec()
	_active_layers_image = rotated_image
	_active_layers_tex = _update_cached_texture(_active_layers_tex, rotated_image)
	if mirrored_image != null:
		_mirrored_component_tex = _update_cached_texture(_mirrored_component_tex, mirrored_image)
	else:
		_mirrored_component_tex = null
	_last_texture_upload_ms = float(Time.get_ticks_usec() - upload_started_usec) / 1000.0
	queue_redraw()

func _get_asset_texture_signature(asset: Dictionary, frame_index: int) -> String:
	var frames: Array = asset.get("frames", [])
	if frames.is_empty():
		return str(hash([str(asset.get("id", "")), int(asset.get("width", 32)), int(asset.get("height", 32))]))
	var safe_index: int = clampi(frame_index, 0, frames.size() - 1)
	var frame: Dictionary = frames[safe_index]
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
		str(frame.get("id", "")),
		hash(frame.get("cels", {})),
		layer_signature,
		slot_signature
	]))

## Invalidates the render signature when a caller mutates pixel payloads in place.
func invalidate_texture_signature() -> void:
	_texture_refresh_signature = ""

func _get_onion_frame_signature(asset: Dictionary, active_index: int) -> Array:
	var frames: Array = asset.get("frames", [])
	var signatures: Array = []
	if not state.onion_skin:
		return signatures
	for distance in range(1, state.onion_skin_prev_frames + 1):
		var previous_index: int = active_index - distance
		if previous_index < 0:
			break
		signatures.append(_get_asset_texture_signature(asset, previous_index))
	for distance in range(1, state.onion_skin_next_frames + 1):
		var next_index: int = active_index + distance
		if next_index >= frames.size():
			break
		signatures.append(_get_asset_texture_signature(asset, next_index))
	return signatures

func _get_texture_refresh_signature() -> String:
	var onion_signature: Array = [
		state.onion_skin,
		state.onion_skin_prev_frames,
		state.onion_skin_next_frames,
		state.onion_skin_opacity
	]
	var context: Dictionary = _component_edit_context()
	if not context.is_empty():
		var ship: Dictionary = context["ship"]
		var slot: Dictionary = context["slot"]
		var component: Dictionary = context["component"]
		var ship_frame: int = int(ship.get("frame_idx", 0))
		return str(hash([
			"component",
			_get_asset_texture_signature(ship, ship_frame),
			_get_asset_texture_signature(component, state.active_frame_idx),
			_get_onion_frame_signature(component, state.active_frame_idx),
			str(slot.get("id", "")),
			int(slot.get("x", 0)),
			int(slot.get("y", 0)),
			int(slot.get("rotation", 0)),
			bool(slot.get("mirror_x", false)),
			bool(slot.get("visible", true)),
			str(slot.get("z_order", "front")),
			onion_signature
		]))
	var asset: Dictionary = state.get_active_asset()
	return str(hash([
		"asset",
		_get_asset_texture_signature(asset, state.active_frame_idx),
		_get_onion_frame_signature(asset, state.active_frame_idx),
		onion_signature
	]))

func refresh_textures() -> void:
	if state == null:
		return
	_sync_selection_target()
	var signature: String = _get_texture_refresh_signature()
	if signature == _texture_refresh_signature:
		_update_grid_rect()
		queue_redraw()
		return
	_texture_refresh_signature = signature
	_texture_refresh_count += 1
	var context: Dictionary = _component_edit_context()
	if not context.is_empty():
		var ship: Dictionary = context["ship"]
		var slot: Dictionary = context["slot"]
		var component: Dictionary = context["component"]
		var ship_frame: int = int(ship.get("frame_idx", 0))
		var background: Image = state.render_asset_frame_image(ship, ship_frame, true, "", str(slot.get("id", "")))
		_back_slots_tex = _update_cached_texture(_back_slots_tex, background)
		_front_slots_tex = null
		var ship_w: int = int(ship.get("width", 32))
		var ship_h: int = int(ship.get("height", 32))
		if _checker_tex == null or _checker_tex.get_width() != ship_w or _checker_tex.get_height() != ship_h:
			_build_checker_texture(ship_w, ship_h)
		_refresh_component_context_texture()
		var component_frames: Array = component.get("frames", [])
		var rotation: int = int(slot.get("rotation", 0))
		var mirror_pair: bool = bool(slot.get("mirror_x", false))
		_onion_prev_layers.clear()
		_onion_next_layers.clear()
		_mirrored_onion_prev_layers.clear()
		_mirrored_onion_next_layers.clear()
		_onion_tex = null
		_onion_next_tex = null
		_mirrored_onion_tex = null
		_mirrored_onion_next_tex = null
		if state.onion_skin and component_frames.size() > 1:
			for distance in range(1, state.onion_skin_prev_frames + 1):
				var previous_idx: int = state.active_frame_idx - distance
				if previous_idx < 0:
					break
				var previous_image: Image = state.render_asset_frame_image(component, previous_idx, false)
				var previous_rotated: Image = state.transform_component_image(previous_image, rotation)
				var previous_texture: ImageTexture = ImageTexture.create_from_image(previous_rotated)
				var previous_alpha: float = state.onion_skin_opacity / float(distance)
				_onion_prev_layers.append({"texture": previous_texture, "alpha": previous_alpha})
				if distance == 1:
					_onion_tex = previous_texture
				if mirror_pair:
					var mirrored_previous: Image = state.transform_component_image(previous_image, rotation, true)
					var mirrored_previous_texture: ImageTexture = ImageTexture.create_from_image(mirrored_previous)
					_mirrored_onion_prev_layers.append({"texture": mirrored_previous_texture, "alpha": previous_alpha})
					if distance == 1:
						_mirrored_onion_tex = mirrored_previous_texture
			for distance in range(1, state.onion_skin_next_frames + 1):
				var next_idx: int = state.active_frame_idx + distance
				if next_idx >= component_frames.size():
					break
				var next_image: Image = state.render_asset_frame_image(component, next_idx, false)
				var next_rotated: Image = state.transform_component_image(next_image, rotation)
				var next_texture: ImageTexture = ImageTexture.create_from_image(next_rotated)
				var next_alpha: float = state.onion_skin_opacity / float(distance)
				_onion_next_layers.append({"texture": next_texture, "alpha": next_alpha})
				if distance == 1:
					_onion_next_tex = next_texture
				if mirror_pair:
					var mirrored_next: Image = state.transform_component_image(next_image, rotation, true)
					var mirrored_next_texture: ImageTexture = ImageTexture.create_from_image(mirrored_next)
					_mirrored_onion_next_layers.append({"texture": mirrored_next_texture, "alpha": next_alpha})
					if distance == 1:
						_mirrored_onion_next_tex = mirrored_next_texture
		_update_grid_rect()
		queue_redraw()
		return

	var asset: Dictionary = state.get_active_asset()
	var w: int = int(asset.get("width", 32))
	var h: int = int(asset.get("height", 32))
	var fi: int = int(state.active_frame_idx)
	var back_img: Image = state.render_asset_frame_image(asset, fi, true, "back")
	_back_slots_tex = _update_cached_texture(_back_slots_tex, back_img)
	var mid_img: Image = state.render_asset_frame_image(asset, fi, false)
	_active_layers_image = mid_img
	_active_layers_tex = _update_cached_texture(_active_layers_tex, mid_img)
	_front_slots_tex = _update_cached_texture(_front_slots_tex, state.render_asset_frame_image(asset, fi, true, "front"))
	_mirrored_component_tex = null
	_mirrored_onion_tex = null
	_mirrored_onion_next_tex = null
	var frames: Array = asset.get("frames", [])
	_onion_prev_layers.clear()
	_onion_next_layers.clear()
	_mirrored_onion_prev_layers.clear()
	_mirrored_onion_next_layers.clear()
	_onion_tex = null
	_onion_next_tex = null
	_mirrored_onion_tex = null
	_mirrored_onion_next_tex = null
	if state.onion_skin and frames.size() > 1:
		for distance in range(1, state.onion_skin_prev_frames + 1):
			var previous_idx: int = fi - distance
			if previous_idx < 0:
				break
			var previous_texture: ImageTexture = ImageTexture.create_from_image(state.render_asset_frame_image(asset, previous_idx, false))
			var previous_alpha: float = state.onion_skin_opacity / float(distance)
			_onion_prev_layers.append({"texture": previous_texture, "alpha": previous_alpha})
			if distance == 1:
				_onion_tex = previous_texture
		for distance in range(1, state.onion_skin_next_frames + 1):
			var next_idx: int = fi + distance
			if next_idx >= frames.size():
				break
			var next_texture: ImageTexture = ImageTexture.create_from_image(state.render_asset_frame_image(asset, next_idx, false))
			var next_alpha: float = state.onion_skin_opacity / float(distance)
			_onion_next_layers.append({"texture": next_texture, "alpha": next_alpha})
			if distance == 1:
				_onion_next_tex = next_texture
	if _checker_tex == null or _checker_tex.get_width() != w or _checker_tex.get_height() != h:
		_build_checker_texture(w, h)
	_update_grid_rect()
	queue_redraw()

func _update_cached_texture(existing: ImageTexture, img: Image) -> ImageTexture:
	if img == null or img.is_empty():
		return existing
	if existing == null or existing.get_width() != img.get_width() or existing.get_height() != img.get_height():
		return ImageTexture.create_from_image(img)
	existing.update(img)
	return existing

func _refresh_active_layer_texture() -> void:
	# Brush input can arrive many times in one frame. Rendering the complete
	# layer composite for every event repeats the same expensive work, so keep
	# pixel edits immediate and coalesce only the visual refresh.
	if state == null or _active_layer_refresh_pending:
		return
	_active_layer_refresh_pending = true
	call_deferred("_flush_active_layer_texture_refresh")

func _flush_active_layer_texture_refresh() -> void:
	if not _active_layer_refresh_pending:
		return
	_active_layer_refresh_pending = false
	if state == null:
		return
	if not _component_edit_context().is_empty():
		_last_dirty_pixel_count = _stroke_dirty_pixels.size()
		_refresh_component_context_texture()
	else:
		var asset: Dictionary = state.get_active_asset()
		var width: int = int(asset.get("width", 32))
		var height: int = int(asset.get("height", 32))
		var dirty_points: Array = _stroke_dirty_pixels.values()
		_last_dirty_pixel_count = dirty_points.size()
		if _active_layers_image != null and _active_layers_image.get_width() == width and _active_layers_image.get_height() == height and not dirty_points.is_empty():
			# Measure CPU recomposition separately from the full-image texture update.
			var composite_started_usec: int = Time.get_ticks_usec()
			state.update_asset_frame_pixels(asset, int(state.active_frame_idx), _active_layers_image, dirty_points)
			_last_composite_ms = float(Time.get_ticks_usec() - composite_started_usec) / 1000.0
			var upload_started_usec: int = Time.get_ticks_usec()
			_active_layers_tex = _update_cached_texture(_active_layers_tex, _active_layers_image)
			_last_texture_upload_ms = float(Time.get_ticks_usec() - upload_started_usec) / 1000.0
			_incremental_refresh_count += 1
		elif not dirty_points.is_empty() or _active_layers_image == null:
			var composite_started_usec: int = Time.get_ticks_usec()
			_active_layers_image = state.render_asset_frame_image(asset, int(state.active_frame_idx), false)
			_last_composite_ms = float(Time.get_ticks_usec() - composite_started_usec) / 1000.0
			var upload_started_usec: int = Time.get_ticks_usec()
			_active_layers_tex = _update_cached_texture(_active_layers_tex, _active_layers_image)
			_last_texture_upload_ms = float(Time.get_ticks_usec() - upload_started_usec) / 1000.0
			_full_refresh_count += 1
	_stroke_dirty_pixels.clear()
	if state.onion_skin:
		# Onion layers may reference frames sharing the edited cel; refresh them
		# after the stroke commits rather than on every pointer event.
		_texture_refresh_signature = ""
	else:
		_texture_refresh_signature = _get_texture_refresh_signature()
	queue_redraw()

## Exposes the latest CPU composite and texture-update timings to the debug overlay.
func get_render_diagnostics() -> Dictionary:
	return {
		"last_composite_ms": _last_composite_ms,
		"last_texture_upload_ms": _last_texture_upload_ms,
		"last_dirty_pixel_count": _last_dirty_pixel_count,
		"incremental_refresh_count": _incremental_refresh_count,
		"full_refresh_count": _full_refresh_count,
		"texture_refresh_count": _texture_refresh_count
	}

func _build_checker_texture(w: int = 32, h: int = 32) -> void:
	var img: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var c1: Color = Color("#131b2b")
	var c2: Color = Color("#1b253a")
	for y in range(h):
		for x in range(w):
			img.set_pixel(x, y, c1 if ((x + y) % 2 == 0) else c2)
	_checker_tex = ImageTexture.create_from_image(img)

func _update_grid_rect() -> void:
	if state == null:
		return
	var asset: Dictionary = state.get_canvas_display_asset()
	var w: float = float(maxi(1, int(asset.get("width", 32))))
	var h: float = float(maxi(1, int(asset.get("height", 32))))
	var pad: float = 28.0
	var avail_w: float = maxf(64.0, size.x - pad * 2.0)
	var avail_h: float = maxf(64.0, size.y - pad * 2.0)
	var base_cell: float = minf(avail_w / w, avail_h / h)
	_cell_size = maxf(2.0, base_cell * zoom)
	var gw: float = w * _cell_size
	var gh: float = h * _cell_size
	var gx: float = (size.x - gw) * 0.5 + pan_offset.x
	var gy: float = (size.y - gh) * 0.5 + pan_offset.y
	_grid_rect = Rect2(gx, gy, gw, gh)

func _screen_to_pixel(pos: Vector2) -> Vector2i:
	if state == null:
		return Vector2i(-1, -1)
	var asset: Dictionary = state.get_canvas_display_asset()
	var w: int = int(asset.get("width", 32))
	var h: int = int(asset.get("height", 32))
	var px: int = int(floor((pos.x - _grid_rect.position.x) / _cell_size))
	var py: int = int(floor((pos.y - _grid_rect.position.y) / _cell_size))
	if px < 0 or px >= w or py < 0 or py >= h:
		return Vector2i(-1, -1)
	return Vector2i(px, py)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#070b13"))
	if state == null:
		return
	var context: Dictionary = _component_edit_context()
	var asset: Dictionary = state.get_canvas_display_asset()
	var w: int = int(asset.get("width", 32))
	var h: int = int(asset.get("height", 32))

	draw_rect(_grid_rect.grow(2.0), Color("#2c3e5e"), false, 2.0)
	if _checker_tex != null:
		draw_texture_rect(_checker_tex, _grid_rect, false)
	if not context.is_empty():
		if _back_slots_tex != null:
			draw_texture_rect(_back_slots_tex, _grid_rect, false, Color(1.0, 1.0, 1.0, 0.42))
		var component_rect: Rect2 = _component_display_rect(false)
		for onion_index in range(_onion_prev_layers.size() - 1, -1, -1):
			var previous_layer: Dictionary = _onion_prev_layers[onion_index]
			draw_texture_rect(previous_layer["texture"], component_rect, false, Color(0.25, 0.85, 1.0, float(previous_layer["alpha"])))
		for onion_index in range(_onion_next_layers.size() - 1, -1, -1):
			var next_layer: Dictionary = _onion_next_layers[onion_index]
			draw_texture_rect(next_layer["texture"], component_rect, false, Color(1.0, 0.45, 0.22, float(next_layer["alpha"])))
		if _active_layers_tex != null:
			draw_texture_rect(_active_layers_tex, component_rect, false)
		var mirrored_rect: Rect2 = _component_display_rect(true)
		for onion_index in range(_mirrored_onion_prev_layers.size() - 1, -1, -1):
			var mirrored_previous: Dictionary = _mirrored_onion_prev_layers[onion_index]
			draw_texture_rect(mirrored_previous["texture"], mirrored_rect, false, Color(0.25, 0.85, 1.0, float(mirrored_previous["alpha"])))
		for onion_index in range(_mirrored_onion_next_layers.size() - 1, -1, -1):
			var mirrored_next: Dictionary = _mirrored_onion_next_layers[onion_index]
			draw_texture_rect(mirrored_next["texture"], mirrored_rect, false, Color(1.0, 0.45, 0.22, float(mirrored_next["alpha"])))
		if _mirrored_component_tex != null:
			draw_texture_rect(_mirrored_component_tex, mirrored_rect, false)
	else:
		for onion_index in range(_onion_prev_layers.size() - 1, -1, -1):
			var previous_layer: Dictionary = _onion_prev_layers[onion_index]
			draw_texture_rect(previous_layer["texture"], _grid_rect, false, Color(0.25, 0.85, 1.0, float(previous_layer["alpha"])))
		for onion_index in range(_onion_next_layers.size() - 1, -1, -1):
			var next_layer: Dictionary = _onion_next_layers[onion_index]
			draw_texture_rect(next_layer["texture"], _grid_rect, false, Color(1.0, 0.45, 0.22, float(next_layer["alpha"])))
		if _back_slots_tex != null:
			draw_texture_rect(_back_slots_tex, _grid_rect, false)
		if _active_layers_tex != null:
			draw_texture_rect(_active_layers_tex, _grid_rect, false)
		if _front_slots_tex != null:
			draw_texture_rect(_front_slots_tex, _grid_rect, false)

	# Shape drag preview uses component-local pixels, mapped back onto the ship.
	if _drawing and state.active_tool in ["line", "rect", "rect_fill"] and _start_px.x >= 0 and _hover_px.x >= 0:
		var col: Color = Color(state.active_color)
		col.a = 0.82
		if state.active_tool == "line":
			var preview_pts: Array = _compute_shape_points("line", _start_px, _hover_px)
			for pt in preview_pts:
				var pv: Vector2i = pt
				if not context.is_empty():
					pv = _component_local_to_display(pv, _editing_mirror_copy)
				var pr: Rect2 = Rect2(
					_grid_rect.position.x + float(pv.x) * _cell_size,
					_grid_rect.position.y + float(pv.y) * _cell_size,
					_cell_size, _cell_size
				)
				draw_rect(pr, col)
		else:
			var preview_bounds: Rect2i = _get_rect_shape_preview_bounds(_start_px, _hover_px, context, _editing_mirror_copy)
			var preview_position: Vector2 = _grid_rect.position + Vector2(preview_bounds.position) * _cell_size
			var preview_size: Vector2 = Vector2(preview_bounds.size) * _cell_size
			if state.active_tool == "rect_fill":
				draw_rect(Rect2(preview_position, preview_size), col)
			else:
				# Four filled strips replace one draw call per border pixel.
				draw_rect(Rect2(preview_position, Vector2(preview_size.x, _cell_size)), col)
				if preview_bounds.size.y > 1:
					draw_rect(Rect2(preview_position + Vector2(0, preview_size.y - _cell_size), Vector2(preview_size.x, _cell_size)), col)
				if preview_bounds.size.y > 2:
					draw_rect(Rect2(preview_position + Vector2(0, _cell_size), Vector2(_cell_size, preview_size.y - 2.0 * _cell_size)), col)
					if preview_bounds.size.x > 1:
						draw_rect(Rect2(preview_position + Vector2(preview_size.x - _cell_size, _cell_size), Vector2(_cell_size, preview_size.y - 2.0 * _cell_size)), col)

	if state.show_grid and _cell_size >= 5.0:
		var grid_col: Color = Color(1.0, 1.0, 1.0, 0.08)
		for gx in range(1, w):
			var lx: float = _grid_rect.position.x + float(gx) * _cell_size
			draw_line(Vector2(lx, _grid_rect.position.y), Vector2(lx, _grid_rect.end.y), grid_col, 1.0)
		for gy in range(1, h):
			var ly: float = _grid_rect.position.y + float(gy) * _cell_size
			draw_line(Vector2(_grid_rect.position.x, ly), Vector2(_grid_rect.end.x, ly), grid_col, 1.0)

	if not context.is_empty():
		var component: Dictionary = context["component"]
		var component_rect: Rect2 = _component_display_rect(false)
		var selected_slot: Dictionary = context["slot"]
		var rotation_quarters: int = posmod(int(selected_slot.get("rotation", 0)), 4)
		var quarter_turned: bool = rotation_quarters % 2 == 1
		if state.get_asset_symmetry(component, "x"):
			if quarter_turned:
				var component_my: float = component_rect.position.y + component_rect.size.y * 0.5
				draw_line(Vector2(component_rect.position.x, component_my), Vector2(component_rect.end.x, component_my), Color(0.0, 0.9, 1.0, 0.45), 1.5)
			else:
				var component_mx: float = component_rect.position.x + component_rect.size.x * 0.5
				draw_line(Vector2(component_mx, component_rect.position.y), Vector2(component_mx, component_rect.end.y), Color(0.0, 0.9, 1.0, 0.45), 1.5)
		if state.get_asset_symmetry(component, "y"):
			if quarter_turned:
				var component_mx_y: float = component_rect.position.x + component_rect.size.x * 0.5
				draw_line(Vector2(component_mx_y, component_rect.position.y), Vector2(component_mx_y, component_rect.end.y), Color(1.0, 0.42, 0.29, 0.45), 1.5)
			else:
				var component_my_y: float = component_rect.position.y + component_rect.size.y * 0.5
				draw_line(Vector2(component_rect.position.x, component_my_y), Vector2(component_rect.end.x, component_my_y), Color(1.0, 0.42, 0.29, 0.45), 1.5)
		_draw_anchor_marker(int(selected_slot.get("x", 0)), int(selected_slot.get("y", 0)), ThemeFactory.WARN)
		if bool(selected_slot.get("mirror_x", false)):
			_draw_anchor_marker(w - 1 - int(selected_slot.get("x", 0)), int(selected_slot.get("y", 0)), ThemeFactory.ACCENT)
	else:
		if state.get_asset_symmetry(asset, "x"):
			var mx: float = _grid_rect.position.x + _grid_rect.size.x * 0.5
			draw_line(Vector2(mx, _grid_rect.position.y), Vector2(mx, _grid_rect.end.y), Color(0.0, 0.9, 1.0, 0.45), 1.5)
		if state.get_asset_symmetry(asset, "y"):
			var my: float = _grid_rect.position.y + _grid_rect.size.y * 0.5
			draw_line(Vector2(_grid_rect.position.x, my), Vector2(_grid_rect.end.x, my), Color(1.0, 0.42, 0.29, 0.45), 1.5)
		var sel_id: String = str(state.selected_placed_id)
		if not sel_id.is_empty():
			var sd: Dictionary = state.get_placed_slot(asset, sel_id)
			if not sd.is_empty():
				var ax: int = int(sd.get("x", 0))
				var ay: int = int(sd.get("y", 0))
				var selected_bounds: Rect2i = _placed_component_bounds(asset, sd, false)
				draw_rect(_pixel_bounds_to_canvas_rect(selected_bounds), ThemeFactory.WARN, false, 1.5)
				_draw_anchor_marker(ax, ay, ThemeFactory.WARN)
				if bool(sd.get("mirror_x", false)):
					var mirrored_bounds: Rect2i = _placed_component_bounds(asset, sd, true)
					draw_rect(_pixel_bounds_to_canvas_rect(mirrored_bounds), ThemeFactory.ACCENT, false, 1.5)
					_draw_anchor_marker(w - 1 - ax, ay, ThemeFactory.ACCENT)

	if not _selection.is_empty():
		_draw_selection_bounds(_selection.get_bounds(), _component_edit_context(), _selection_mirror_copy, false)
	if _selecting and _selection_dragged:
		var selection_preview: Rect2i = _get_rect_shape_preview_bounds(
			_selection_start_px, _selection_hover_px, _component_edit_context(), _selection_mirror_copy
		)
		_draw_selection_bounds(selection_preview, {}, false, true)

func _draw_selection_bounds(bounds: Rect2i, context: Dictionary, mirrored: bool, preview: bool) -> void:
	var display_bounds: Rect2i = bounds
	if not context.is_empty():
		var last_pixel: Vector2i = bounds.position + bounds.size - Vector2i.ONE
		display_bounds = _get_rect_shape_preview_bounds(bounds.position, last_pixel, context, mirrored)
	var canvas_rect: Rect2 = _pixel_bounds_to_canvas_rect(display_bounds)
	if preview:
		draw_rect(canvas_rect, Color(0.18, 0.62, 1.0, 0.16), true)
	draw_rect(canvas_rect, Color(0.02, 0.05, 0.10, 0.95), false, 3.0)
	draw_rect(canvas_rect, Color(0.92, 0.97, 1.0, 0.98), false, 1.0)

func _get_rect_shape_preview_bounds(a: Vector2i, b: Vector2i, context: Dictionary, mirrored: bool = false) -> Rect2i:
	var min_x: int = mini(a.x, b.x)
	var max_x: int = maxi(a.x, b.x)
	var min_y: int = mini(a.y, b.y)
	var max_y: int = maxi(a.y, b.y)
	var top_left: Vector2i = Vector2i(min_x, min_y)
	var top_right: Vector2i = Vector2i(max_x, min_y)
	var bottom_left: Vector2i = Vector2i(min_x, max_y)
	var bottom_right: Vector2i = Vector2i(max_x, max_y)
	if not context.is_empty():
		top_left = _component_local_to_display(top_left, mirrored)
		top_right = _component_local_to_display(top_right, mirrored)
		bottom_left = _component_local_to_display(bottom_left, mirrored)
		bottom_right = _component_local_to_display(bottom_right, mirrored)
	var display_min_x: int = mini(mini(top_left.x, top_right.x), mini(bottom_left.x, bottom_right.x))
	var display_max_x: int = maxi(maxi(top_left.x, top_right.x), maxi(bottom_left.x, bottom_right.x))
	var display_min_y: int = mini(mini(top_left.y, top_right.y), mini(bottom_left.y, bottom_right.y))
	var display_max_y: int = maxi(maxi(top_left.y, top_right.y), maxi(bottom_left.y, bottom_right.y))
	return Rect2i(
		Vector2i(display_min_x, display_min_y),
		Vector2i(display_max_x - display_min_x + 1, display_max_y - display_min_y + 1)
	)

func _draw_anchor_marker(px: int, py: int, color: Color) -> void:
	var c: Vector2 = Vector2(
		_grid_rect.position.x + (float(px) + 0.5) * _cell_size,
		_grid_rect.position.y + (float(py) + 0.5) * _cell_size
	)
	var r: float = maxf(6.0, _cell_size * 0.9)
	draw_arc(c, r, 0.0, TAU, 24, color, 2.0)
	draw_line(c + Vector2(-r - 3, 0), c + Vector2(r + 3, 0), color, 1.2)
	draw_line(c + Vector2(0, -r - 3), c + Vector2(0, r + 3), color, 1.2)

func _gui_input(event: InputEvent) -> void:
	if state == null:
		return

	if event is InputEventKey:
		var key_event: InputEventKey = event
		if key_event.pressed and not key_event.echo and (
			key_event.keycode == KEY_ESCAPE or (key_event.ctrl_pressed and key_event.keycode == KEY_D)
		):
			_cancel_selection_drag()
			if _selection.clear():
				queue_redraw()
			accept_event()
			return

	# Touch events (Android primary)
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			_touches[st.index] = st.position
			if _touches.size() >= 2:
				_suppress_until_all_released = true
				if not _pinch_active:
					_begin_pinch()
			elif _touches.size() == 1 and not _suppress_until_all_released:
				_pointer_down(st.position)
		else:
			_touches.erase(st.index)
			if _suppress_until_all_released:
				# A pinch is navigation, not a stroke. Suppress every release until
				# all fingers are lifted so the final finger cannot commit a stray edit.
				if _touches.is_empty():
					_suppress_until_all_released = false
					_pinch_active = false
					_drawing = false
					_cancel_selection_drag()
					_clear_stroke_context()
					_panning = false
					_dragging_slot = false
					_start_px = Vector2i(-1, -1)
					_hover_px = Vector2i(-1, -1)
					_last_px = Vector2i(-1, -1)
					queue_redraw()
			elif _pinch_active:
				_pinch_active = false
			else:
				_pointer_up(st.position)
		accept_event()
		return

	if event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		_touches[sd.index] = sd.position
		if _touches.size() >= 2:
			_update_pinch()
		elif not _pinch_active:
			_pointer_move(sd.position)
		accept_event()
		return

	# Mouse events (Desktop + non-emulated)
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.device == -1 or _touches.size() > 0:
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			set_zoom_factor(zoom * 1.15)
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			set_zoom_factor(zoom / 1.15)
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			context_requested.emit(get_global_transform() * mb.position)
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = mb.pressed
			_last_pan_pos = mb.position
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_pointer_down(mb.position)
			else:
				_pointer_up(mb.position)
			accept_event()
			return

	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if mm.device == -1 or _touches.size() > 0:
			return
		_pointer_move(mm.position)

func _begin_pinch() -> void:
	var vals: Array = _touches.values()
	if vals.size() < 2:
		return
	# The first finger may already have started a brush stroke or slot drag.
	# A two-finger gesture is navigation, so roll that partial edit back.
	if state != null and _undo_pushed_for_stroke:
		if state.has_pending_pixel_undo() and state.undo():
			refresh_textures()
			pixels_modified.emit()
		else:
			state.commit_pixel_undo()
	elif state != null and _dragging_slot:
		if state.undo():
			refresh_textures()
			pixels_modified.emit()
	_drawing = false
	_cancel_selection_drag()
	_clear_stroke_context()
	_undo_pushed_for_stroke = false
	_dragging_slot = false
	_panning = false
	_start_px = Vector2i(-1, -1)
	_hover_px = Vector2i(-1, -1)
	_last_px = Vector2i(-1, -1)
	_pinch_active = true
	var p0: Vector2 = vals[0]
	var p1: Vector2 = vals[1]
	_pinch_start_dist = maxf(10.0, p0.distance_to(p1))
	_pinch_start_zoom = zoom
	_pinch_last_center = (p0 + p1) * 0.5
	queue_redraw()

func _update_pinch() -> void:
	var vals: Array = _touches.values()
	if vals.size() < 2:
		return
	var p0: Vector2 = vals[0]
	var p1: Vector2 = vals[1]
	var dist: float = maxf(10.0, p0.distance_to(p1))
	var center: Vector2 = (p0 + p1) * 0.5
	var ratio: float = dist / _pinch_start_dist
	# Preserve the canvas coordinate beneath the moving finger midpoint while
	# scaling around the pinch focal point instead of the control's center.
	var focal_pixel: Vector2 = (center - _grid_rect.position) / maxf(0.001, _cell_size)
	set_zoom_factor(_pinch_start_zoom * ratio)
	var desired_grid_position: Vector2 = center - focal_pixel * _cell_size
	pan_offset += desired_grid_position - _grid_rect.position
	_update_grid_rect()
	_pinch_last_center = center

func _find_placed_slot_at_pixel(asset: Dictionary, pixel: Vector2i) -> String:
	var placed: Array = asset.get("placed_slots", [])
	var canvas_w: int = int(asset.get("width", 32))
	for z_order in ["front", "back"]:
		for index in range(placed.size() - 1, -1, -1):
			var slot: Dictionary = placed[index]
			if not bool(slot.get("visible", true)) or str(slot.get("z_order", "front")) != z_order:
				continue
			var component: Dictionary = state.get_placed_slot_asset(asset, slot)
			if component.is_empty():
				continue
			var source_w: int = int(component.get("width", 16))
			var source_h: int = int(component.get("height", 16))
			var output_size: Vector2i = state.get_rotated_component_size(source_w, source_h, int(slot.get("rotation", 0)))
			var anchor_x: int = int(slot.get("x", 0))
			var anchor_y: int = int(slot.get("y", 0))
			var anchors: Array[Vector2i] = [Vector2i(anchor_x, anchor_y)]
			if bool(slot.get("mirror_x", false)):
				anchors.append(Vector2i(canvas_w - 1 - anchor_x, anchor_y))
			for anchor in anchors:
				var bounds: Rect2i = Rect2i(anchor.x - int(output_size.x / 2.0), anchor.y - int(output_size.y / 2.0), output_size.x, output_size.y)
				if bounds.has_point(pixel):
					return str(slot.get("id", ""))
	return ""

func _pointer_down(pos: Vector2) -> void:
	var tool: String = str(state.active_tool)
	if tool == "pan":
		_panning = true
		_last_pan_pos = pos
		return

	var px: Vector2i = _screen_to_pixel(pos)
	if px.x < 0:
		return

	if tool == "slot_move":
		if not _component_edit_context().is_empty():
			status_notice.emit("Finish component editing before moving ship attachments.")
			return
		var asset: Dictionary = state.get_canvas_display_asset()
		var hit_id: String = _find_placed_slot_at_pixel(asset, px)
		if hit_id.is_empty():
			state.selected_placed_id = ""
			slot_selected.emit("")
			status_notice.emit("Tap a mounted component to select it.")
			return
		state.selected_placed_id = hit_id
		slot_selected.emit(hit_id)
		var sd: Dictionary = state.get_placed_slot(asset, hit_id)
		if sd.is_empty():
			return
		state.push_undo()
		_dragging_slot = true
		_slot_drag_start_px = px
		_slot_orig_pos = Vector2i(int(sd.get("x", 0)), int(sd.get("y", 0)))
		return

	var edit_context: Dictionary = _component_edit_context()
	if not edit_context.is_empty():
		var mapped: Dictionary = _map_display_pixel_to_component(px)
		if mapped.is_empty():
			status_notice.emit("Draw inside the selected component bounds.")
			return
		px = mapped["pixel"]
		_editing_mirror_copy = bool(mapped.get("mirrored", false))
	else:
		_editing_mirror_copy = false

	if tool == "select":
		_sync_selection_target()
		_selecting = true
		_selection_start_px = px
		_selection_hover_px = px
		_selection_dragged = false
		_selection_start_inside = _selection.contains(px.x, px.y)
		_selection_mirror_copy = _editing_mirror_copy
		return

	if tool == "pick":
		_sample_color(px)
		return

	var active_asset: Dictionary = state.get_active_asset()
	var active_layer: Dictionary = state.get_active_layer_dict(active_asset)
	if not bool(active_layer.get("visible", true)):
		status_notice.emit("Active layer is hidden. Tap eye icon to unhide.")
		return
	if bool(active_layer.get("locked", false)):
		status_notice.emit("Active layer is locked. Tap the lock icon to unlock it.")
		return

	_begin_stroke_context(active_asset)
	_drawing = true
	_undo_pushed_for_stroke = false
	_start_px = px
	_hover_px = px
	_last_px = px

	if tool == "fill":
		state.push_undo_cel()
		_flood_fill(px, str(state.active_color))
		_drawing = false
		_refresh_active_layer_texture()
		_flush_active_layer_texture_refresh()
		state.commit_pixel_undo()
		state.save_to_disk()
		pixels_modified.emit()
		_clear_stroke_context()
		return

	if tool in ["brush", "erase"]:
		state.push_undo_cel()
		_undo_pushed_for_stroke = true
		_stamp_pixel(px, "" if tool == "erase" else str(state.active_color))
		_refresh_active_layer_texture()

func _pointer_move(pos: Vector2) -> void:
	if _panning:
		pan_offset += (pos - _last_pan_pos)
		_last_pan_pos = pos
		_update_grid_rect()
		queue_redraw()
		return

	var px: Vector2i = _screen_to_pixel(pos)
	if _selecting:
		_update_selection_drag(pos)
		queue_redraw()
		return
	if _dragging_slot:
		_update_slot_drag(px)
		return

	if not _drawing:
		return
	if not _component_edit_context().is_empty():
		var mapped: Dictionary = _map_display_pixel_to_component(px, _editing_mirror_copy, true)
		if mapped.is_empty():
			_last_px = Vector2i(-1, -1)
			_hover_px = Vector2i(-1, -1)
			queue_redraw()
			return
		px = mapped["pixel"]
	elif px.x < 0:
		_last_px = Vector2i(-1, -1)
		return
	_hover_px = px
	var tool: String = str(state.active_tool)
	if tool in ["line", "rect", "rect_fill"]:
		queue_redraw()
		return
	if tool in ["brush", "erase"]:
		var col: String = "" if tool == "erase" else str(state.active_color)
		if _last_px.x < 0:
			_stamp_pixel(px, col)
		else:
			_stamp_line(_last_px, px, col)
		_last_px = px
		_refresh_active_layer_texture()

## Applies a slot drag only when both mapped coordinates are inside the canvas.
## Keeping this guard separate makes each axis independently testable.
func _update_slot_drag(pixel: Vector2i) -> void:
	if pixel.x < 0 or pixel.y < 0:
		return
	var asset: Dictionary = state.get_canvas_display_asset()
	var width: int = int(asset.get("width", 32))
	var height: int = int(asset.get("height", 32))
	if pixel.x >= width or pixel.y >= height:
		return
	var placed_slot: Dictionary = state.get_placed_slot(asset, str(state.selected_placed_id))
	if placed_slot.is_empty():
		return
	var next_x: int = clampi(_slot_orig_pos.x + (pixel.x - _slot_drag_start_px.x), 0, width - 1)
	var next_y: int = clampi(_slot_orig_pos.y + (pixel.y - _slot_drag_start_px.y), 0, height - 1)
	var current_x: int = int(placed_slot.get("x", 0))
	var current_y: int = int(placed_slot.get("y", 0))
	if next_x == current_x and next_y == current_y:
		return
	placed_slot["x"] = next_x
	placed_slot["y"] = next_y
	_queue_slot_drag_preview_refresh()
	slot_moved.emit(str(placed_slot["id"]), next_x, next_y)


func _queue_slot_drag_preview_refresh() -> void:
	# Input can deliver several drag events in one frame. Coalesce their expensive
	# composite renders into one deferred refresh while keeping slot coordinates
	# and lightweight selection signals responsive to every actual pixel change.
	if _slot_drag_refresh_pending:
		return
	_slot_drag_refresh_pending = true
	call_deferred("_flush_slot_drag_preview_refresh")

func _flush_slot_drag_preview_refresh() -> void:
	_slot_drag_refresh_pending = false
	if state != null:
		refresh_textures()

func _pointer_up(_pos: Vector2) -> void:
	if _panning:
		_panning = false
		return
	if _selecting:
		_update_selection_drag(_pos)
		if _selection_dragged:
			var min_x: int = mini(_selection_start_px.x, _selection_hover_px.x)
			var min_y: int = mini(_selection_start_px.y, _selection_hover_px.y)
			var rect_size: Vector2i = Vector2i(
				absi(_selection_hover_px.x - _selection_start_px.x) + 1,
				absi(_selection_hover_px.y - _selection_start_px.y) + 1
			)
			_selection.select_rect(Rect2i(Vector2i(min_x, min_y), rect_size))
		elif not _selection_start_inside:
			_selection.clear()
		_cancel_selection_drag()
		queue_redraw()
		return
	if _dragging_slot:
		_dragging_slot = false
		state.save_to_disk()
		pixels_modified.emit()
		return
	if not _drawing:
		return
	var tool: String = str(state.active_tool)
	if tool in ["line", "rect", "rect_fill"] and _start_px.x >= 0 and _hover_px.x >= 0:
		state.push_undo_cel()
		_stamp_shape(tool, _start_px, _hover_px, str(state.active_color))
		_refresh_active_layer_texture()
		_flush_active_layer_texture_refresh()
		state.commit_pixel_undo()
		state.save_to_disk()
		pixels_modified.emit()
	elif _undo_pushed_for_stroke:
		_flush_active_layer_texture_refresh()
		state.commit_pixel_undo()
		state.save_to_disk()
		pixels_modified.emit()
	_drawing = false
	_clear_stroke_context()
	_undo_pushed_for_stroke = false
	queue_redraw()

## Capture the active cel and symmetry once at gesture start, not once per pixel.
func _begin_stroke_context(asset: Dictionary) -> void:
	_stroke_pixel_map = state.get_active_pixel_map(asset)
	_stroke_dirty_pixels.clear()
	_stroke_width = int(asset.get("width", 32))
	_stroke_height = int(asset.get("height", 32))
	_stroke_sym_x = state.get_asset_symmetry(asset, "x")
	_stroke_sym_y = state.get_asset_symmetry(asset, "y")
	_stroke_context_active = true

func _clear_stroke_context() -> void:
	_stroke_pixel_map = {}
	_stroke_dirty_pixels.clear()
	_stroke_width = 0
	_stroke_height = 0
	_stroke_sym_x = false
	_stroke_sym_y = false
	_stroke_context_active = false

func _write_stroke_pixel(px: int, py: int, hex_color: String) -> void:
	if px < 0 or px >= _stroke_width or py < 0 or py >= _stroke_height:
		return
	var key: String = "%d,%d" % [px, py]
	var has_previous: bool = _stroke_pixel_map.has(key)
	var previous_color: String = str(_stroke_pixel_map.get(key, ""))
	if hex_color.is_empty():
		if not has_previous:
			return
	else:
		if has_previous and previous_color == hex_color:
			return
	state.record_undo_pixel(key, _stroke_pixel_map)
	_stroke_dirty_pixels[key] = Vector2i(px, py)
	if hex_color.is_empty():
		_stroke_pixel_map.erase(key)
	else:
		_stroke_pixel_map[key] = hex_color

## Mutate the cached cel directly; symmetry branches avoid a temporary coordinate array.
func _stamp_pixel(pt: Vector2i, hex_color: String) -> void:
	if not _stroke_context_active:
		_begin_stroke_context(state.get_active_asset())
	_write_stroke_pixel(pt.x, pt.y, hex_color)
	if _stroke_sym_x:
		_write_stroke_pixel(_stroke_width - 1 - pt.x, pt.y, hex_color)
	if _stroke_sym_y:
		_write_stroke_pixel(pt.x, _stroke_height - 1 - pt.y, hex_color)
	if _stroke_sym_x and _stroke_sym_y:
		_write_stroke_pixel(_stroke_width - 1 - pt.x, _stroke_height - 1 - pt.y, hex_color)

func _sample_color(pt: Vector2i) -> void:
	var asset: Dictionary = state.get_active_asset()
	var img: Image = state.render_asset_frame_image(asset, int(state.active_frame_idx), false)
	if img == null or img.is_empty():
		return
	if pt.x < 0 or pt.y < 0 or pt.x >= img.get_width() or pt.y >= img.get_height():
		return
	var col: Color = img.get_pixel(pt.x, pt.y)
	if col.a > 0.05:
		var hex: String = "#" + col.to_html(false)
		state.set_active_color(hex)
		color_picked.emit(hex)
		status_notice.emit("Picked %s" % hex.to_upper())

func _flood_fill(start: Vector2i, hex_color: String) -> void:
	if not _stroke_context_active:
		_begin_stroke_context(state.get_active_asset())
	var w: int = _stroke_width
	var h: int = _stroke_height
	if start.x < 0 or start.x >= w or start.y < 0 or start.y >= h:
		return
	var px_map: Dictionary = _stroke_pixel_map
	var start_index: int = start.y * w + start.x
	var start_key: String = "%d,%d" % [start.x, start.y]
	var target_col: String = str(px_map.get(start_key, ""))
	var target_lower: String = target_col.to_lower()
	if target_lower == hex_color.to_lower():
		return

	# Use linear pixel indices and packed arrays: this avoids allocating a
	# Vector2i queue, visited Dictionary, and four-direction array per fill.
	# Discover the entire source region before applying symmetry so mirrored
	# writes cannot change cells that the traversal has yet to inspect.
	var queue := PackedInt32Array([start_index])
	var region := PackedInt32Array()
	var visited := PackedByteArray()
	visited.resize(w * h)
	visited[start_index] = 1
	var head: int = 0
	while head < queue.size():
		var index: int = queue[head]
		head += 1
		var x: int = index % w
		var y: int = index / w
		var key: String = "%d,%d" % [x, y]
		if str(px_map.get(key, "")).to_lower() != target_lower:
			continue
		region.append(index)
		if x + 1 < w:
			var right: int = index + 1
			if visited[right] == 0:
				visited[right] = 1
				queue.append(right)
		if x > 0:
			var left: int = index - 1
			if visited[left] == 0:
				visited[left] = 1
				queue.append(left)
		if y + 1 < h:
			var down: int = index + w
			if visited[down] == 0:
				visited[down] = 1
				queue.append(down)
		if y > 0:
			var up: int = index - w
			if visited[up] == 0:
				visited[up] = 1
				queue.append(up)
	for index in region:
		_stamp_pixel(Vector2i(index % w, index / w), hex_color)

## Streams a Bresenham segment directly into the cel without allocating a point array.
func _stamp_line(a: Vector2i, b: Vector2i, hex_color: String) -> void:
	var x0: int = a.x
	var y0: int = a.y
	var x1: int = b.x
	var y1: int = b.y
	var dx: int = absi(x1 - x0)
	var dy: int = -absi(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx + dy
	while true:
		_stamp_pixel(Vector2i(x0, y0), hex_color)
		if x0 == x1 and y0 == y1:
			break
		var e2: int = 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy

## Stamps line/rectangle geometry directly; point arrays are reserved for the live preview.
func _stamp_shape(tool: String, a: Vector2i, b: Vector2i, hex_color: String) -> void:
	if tool == "line":
		_stamp_line(a, b, hex_color)
		return
	var min_x: int = mini(a.x, b.x)
	var max_x: int = maxi(a.x, b.x)
	var min_y: int = mini(a.y, b.y)
	var max_y: int = maxi(a.y, b.y)
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			if tool == "rect_fill" or x == min_x or x == max_x or y == min_y or y == max_y:
				_stamp_pixel(Vector2i(x, y), hex_color)

func _bresenham(a: Vector2i, b: Vector2i) -> Array:
	var pts: Array = []
	var x0: int = a.x
	var y0: int = a.y
	var x1: int = b.x
	var y1: int = b.y
	var dx: int = absi(x1 - x0)
	var dy: int = -absi(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx + dy
	while true:
		pts.append(Vector2i(x0, y0))
		if x0 == x1 and y0 == y1:
			break
		var e2: int = 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy
	return pts

func _compute_shape_points(tool: String, a: Vector2i, b: Vector2i) -> Array:
	if tool == "line":
		return _bresenham(a, b)
	var pts: Array = []
	var min_x: int = mini(a.x, b.x)
	var max_x: int = maxi(a.x, b.x)
	var min_y: int = mini(a.y, b.y)
	var max_y: int = maxi(a.y, b.y)
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			if tool == "rect_fill" or x == min_x or x == max_x or y == min_y or y == max_y:
				pts.append(Vector2i(x, y))
	return pts
