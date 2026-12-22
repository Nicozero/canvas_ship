extends RefCounted
## Composites pixel layers and mounted components into Godot Images.
## StudioState remains the canonical owner of assets and delegates rendering here.

var state: RefCounted

func setup(studio_state: RefCounted) -> void:
	state = studio_state

func make_layer_image(asset: Dictionary, pixel_map: Dictionary) -> Image:
	var width: int = int(asset.get("width", 32))
	var height: int = int(asset.get("height", 32))
	var image: Image = Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	for key in pixel_map.keys():
		var parts: PackedStringArray = str(key).split(",")
		if parts.size() != 2:
			continue
		var px: int = int(parts[0])
		var py: int = int(parts[1])
		if px >= 0 and px < width and py >= 0 and py < height:
			var hex: String = str(pixel_map[key])
			if not hex.is_empty():
				image.set_pixel(px, py, Color(hex))
	return image

func blend_layer_image(target: Image, source: Image, opacity: float, blend_mode: String) -> void:
	var alpha_multiplier: float = clampf(opacity, 0.0, 1.0)
	if alpha_multiplier <= 0.0:
		return
	if blend_mode == "normal":
		var normal_source: Image = source
		if alpha_multiplier < 0.999:
			normal_source = source.duplicate()
			for py in range(source.get_height()):
				for px in range(source.get_width()):
					var source_color: Color = normal_source.get_pixel(px, py)
					source_color.a *= alpha_multiplier
					normal_source.set_pixel(px, py, source_color)
		target.blend_rect(normal_source, Rect2i(Vector2i.ZERO, source.get_size()), Vector2i.ZERO)
		return
	for py in range(source.get_height()):
		for px in range(source.get_width()):
			var source_color: Color = source.get_pixel(px, py)
			var source_alpha: float = source_color.a * alpha_multiplier
			if source_alpha <= 0.0:
				continue
			var destination_color: Color = target.get_pixel(px, py)
			var destination_alpha: float = destination_color.a
			var blended_rgb: Color = source_color
			match blend_mode:
				"multiply":
					blended_rgb = Color(destination_color.r * source_color.r, destination_color.g * source_color.g, destination_color.b * source_color.b, 1.0)
				"screen":
					blended_rgb = Color(
						1.0 - (1.0 - destination_color.r) * (1.0 - source_color.r),
						1.0 - (1.0 - destination_color.g) * (1.0 - source_color.g),
						1.0 - (1.0 - destination_color.b) * (1.0 - source_color.b),
						1.0
					)
				"add":
					blended_rgb = Color(
						minf(1.0, destination_color.r + source_color.r),
						minf(1.0, destination_color.g + source_color.g),
						minf(1.0, destination_color.b + source_color.b),
						1.0
					)
				_:
					blended_rgb = source_color
			var output_alpha: float = source_alpha + destination_alpha * (1.0 - source_alpha)
			if output_alpha <= 0.0:
				continue
			var output_rgb: Color = (
				destination_color * (destination_alpha * (1.0 - source_alpha)) +
				source_color * (source_alpha * (1.0 - destination_alpha)) +
				blended_rgb * (destination_alpha * source_alpha)
			) / output_alpha
			target.set_pixel(px, py, Color(output_rgb.r, output_rgb.g, output_rgb.b, output_alpha))

## Re-composites only supplied coordinates into an existing frame image.
## The caller must include every coordinate whose source cel data changed.
## Layer order, opacity, and blend modes match the full-frame renderer.
func update_frame_pixels(asset: Dictionary, frame_idx: int, target: Image, points: Array) -> void:
	if target == null or target.is_empty() or points.is_empty():
		return
	state.ensure_frame_layers(asset)
	var frames: Array = asset.get("frames", [])
	if frames.is_empty():
		return
	var safe_frame_idx: int = posmod(frame_idx, frames.size())
	var layers: Array = asset.get("layers", [])
	var composite_layers: Array[Dictionary] = []
	for layer_index in range(layers.size() - 1, -1, -1):
		var layer: Dictionary = layers[layer_index]
		if not bool(layer.get("visible", true)):
			continue
		var opacity: float = clampf(float(layer.get("opacity", 1.0)), 0.0, 1.0)
		if opacity <= 0.0:
			continue
		composite_layers.append({
			"pixels": state._resolve_cel_map(asset, safe_frame_idx, str(layer.get("id", ""))),
			"opacity": opacity,
			"blend_mode": str(layer.get("blend_mode", "normal"))
		})
	var width: int = target.get_width()
	var height: int = target.get_height()
	# Reuse 1x1 RGBA8 scratch images. Normal blending delegates to Image.blend_rect
	# so its exact alpha rounding matches the full renderer; non-normal modes write
	# each layer result back through RGBA8 between layers, matching set_pixel().
	var source_pixel: Image = Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	var destination_pixel: Image = Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	for point_variant in points:
		var point: Vector2i = point_variant
		if point.x < 0 or point.y < 0 or point.x >= width or point.y >= height:
			continue
		var pixel_key: String = "%d,%d" % [point.x, point.y]
		destination_pixel.set_pixel(0, 0, Color(0.0, 0.0, 0.0, 0.0))
		for layer_data in composite_layers:
			var pixel_map: Dictionary = layer_data["pixels"]
			var hex_color: String = str(pixel_map.get(pixel_key, ""))
			if hex_color.is_empty():
				continue
			var source: Color = Color(hex_color)
			var opacity: float = float(layer_data["opacity"])
			var blend_mode: String = str(layer_data["blend_mode"])
			if blend_mode == "normal":
				if opacity < 0.999:
					source.a *= opacity
				source_pixel.set_pixel(0, 0, source)
				destination_pixel.blend_rect(source_pixel, Rect2i(0, 0, 1, 1), Vector2i.ZERO)
				continue
			var source_alpha: float = source.a * opacity
			if source_alpha <= 0.0:
				continue
			var destination: Color = destination_pixel.get_pixel(0, 0)
			var destination_alpha: float = destination.a
			var blended_rgb: Color = source
			match blend_mode:
				"multiply":
					blended_rgb = Color(destination.r * source.r, destination.g * source.g, destination.b * source.b, 1.0)
				"screen":
					blended_rgb = Color(
						1.0 - (1.0 - destination.r) * (1.0 - source.r),
						1.0 - (1.0 - destination.g) * (1.0 - source.g),
						1.0 - (1.0 - destination.b) * (1.0 - source.b),
						1.0
					)
				"add":
					blended_rgb = Color(
						minf(1.0, destination.r + source.r),
						minf(1.0, destination.g + source.g),
						minf(1.0, destination.b + source.b),
						1.0
					)
			var output_alpha: float = source_alpha + destination_alpha * (1.0 - source_alpha)
			if output_alpha <= 0.0:
				destination_pixel.set_pixel(0, 0, Color(0.0, 0.0, 0.0, 0.0))
				continue
			var output_rgb: Color = (
				destination * (destination_alpha * (1.0 - source_alpha)) +
				source * (source_alpha * (1.0 - destination_alpha)) +
				blended_rgb * (destination_alpha * source_alpha)
			) / output_alpha
			destination_pixel.set_pixel(0, 0, Color(output_rgb.r, output_rgb.g, output_rgb.b, output_alpha))
		target.set_pixel(point.x, point.y, destination_pixel.get_pixel(0, 0))

func render_asset_frame_image(asset: Dictionary, frame_idx: int, include_slots: bool = true, slot_z_filter: String = "", exclude_placed_id: String = "") -> Image:
	state.ensure_frame_layers(asset)
	var width: int = int(asset.get("width", 32))
	var height: int = int(asset.get("height", 32))
	var output: Image = Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	if include_slots and (slot_z_filter.is_empty() or slot_z_filter == "back"):
		state._blit_placed_slots(output, asset, frame_idx, "back", exclude_placed_id)
	if slot_z_filter.is_empty():
		var layers: Array = asset.get("layers", [])
		for index in range(layers.size() - 1, -1, -1):
			var layer: Dictionary = layers[index]
			if not bool(layer.get("visible", true)):
				continue
			var layer_opacity: float = clampf(float(layer.get("opacity", 1.0)), 0.0, 1.0)
			if layer_opacity <= 0.0:
				continue
			var layer_image: Image = state.make_layer_image(asset, frame_idx, str(layer.get("id", "")))
			state._blend_layer_image(output, layer_image, layer_opacity, str(layer.get("blend_mode", "normal")))
	if include_slots and (slot_z_filter.is_empty() or slot_z_filter == "front"):
		state._blit_placed_slots(output, asset, frame_idx, "front", exclude_placed_id)
	return output

func blit_placed_slots(target: Image, asset: Dictionary, frame_idx: int, z_order: String, exclude_placed_id: String = "") -> void:
	var width: int = target.get_width()
	var height: int = target.get_height()
	for slot_variant in asset.get("placed_slots", []):
		var slot: Dictionary = slot_variant
		if str(slot.get("id", "")) == exclude_placed_id:
			continue
		if not bool(slot.get("visible", true)) or str(slot.get("z_order", "front")) != z_order:
			continue
		var component: Dictionary = state.get_placed_slot_asset(asset, slot)
		if component.is_empty():
			continue
		var component_frames: Array = component.get("frames", [])
		var component_frame: int = state.get_placed_component_frame_index(slot, frame_idx, component_frames.size())
		var source_image: Image = state.render_asset_frame_image(component, component_frame, false)
		var rotation: int = posmod(int(slot.get("rotation", 0)), 4)
		var transformed: Image = state.transform_component_image(source_image, rotation)
		var transformed_width: int = transformed.get_width()
		var transformed_height: int = transformed.get_height()
		var anchor_x: int = int(slot.get("x", 0))
		var anchor_y: int = int(slot.get("y", 0))
		var origin_x: int = anchor_x - int(transformed_width / 2.0)
		var origin_y: int = anchor_y - int(transformed_height / 2.0)
		state._blend_clipped(target, transformed, origin_x, origin_y, width, height)
		if bool(slot.get("mirror_x", false)):
			var mirror_x: int = width - 1 - anchor_x
			var mirrored: Image = state.transform_component_image(source_image, rotation, true)
			var mirror_origin_x: int = mirror_x - int(transformed_width / 2.0)
			state._blend_clipped(target, mirrored, mirror_origin_x, origin_y, width, height)

func blend_clipped(destination: Image, source: Image, origin_x: int, origin_y: int, destination_width: int, destination_height: int) -> void:
	var source_width: int = source.get_width()
	var source_height: int = source.get_height()
	for source_y in range(source_height):
		var destination_y: int = origin_y + source_y
		if destination_y < 0 or destination_y >= destination_height:
			continue
		for source_x in range(source_width):
			var destination_x: int = origin_x + source_x
			if destination_x < 0 or destination_x >= destination_width:
				continue
			var source_color: Color = source.get_pixel(source_x, source_y)
			if source_color.a <= 0.001:
				continue
			var destination_color: Color = destination.get_pixel(destination_x, destination_y)
			destination.set_pixel(destination_x, destination_y, destination_color.blend(source_color))

func get_gun_muzzles(asset: Dictionary) -> Array:
	var output: Array = []
	var width: int = int(asset.get("width", 32))
	for slot_variant in asset.get("placed_slots", []):
		var slot: Dictionary = slot_variant
		if str(slot.get("slot_type", "")) != "gun" or not bool(slot.get("visible", true)):
			continue
		var gun_x: int = int(slot.get("x", 0))
		var gun_y: int = int(slot.get("y", 0))
		var bullet_id: String = state.get_effective_bullet_id(slot)
		output.append({"pos": Vector2(gun_x, gun_y - 4), "bullet_id": bullet_id})
		if bool(slot.get("mirror_x", false)):
			var mirror_x: int = width - 1 - gun_x
			if mirror_x != gun_x:
				output.append({"pos": Vector2(mirror_x, gun_y - 4), "bullet_id": bullet_id})
	return output

func render_spritesheet_image(asset: Dictionary, scale_mult: int = 1) -> Image:
	var frames: Array = asset.get("frames", [])
	var count: int = maxi(1, frames.size())
	var width: int = int(asset.get("width", 32))
	var height: int = int(asset.get("height", 32))
	var sheet: Image = Image.create_empty(width * count, height, false, Image.FORMAT_RGBA8)
	for index in range(count):
		var frame_image: Image = state.render_asset_frame_image(asset, index, true)
		sheet.blit_rect(frame_image, Rect2i(0, 0, width, height), Vector2i(index * width, 0))
	if scale_mult > 1:
		sheet.resize(sheet.get_width() * scale_mult, sheet.get_height() * scale_mult, Image.INTERPOLATE_NEAREST)
	return sheet
