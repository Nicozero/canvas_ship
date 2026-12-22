extends RefCounted
## Pure pixel-layer compositor for Editor v2 asset documents.
## Mounted component resolution is intentionally handled by a later project-level compositor.

func render_frame(document: RefCounted, frame_index: int) -> Image:
	if document == null:
		return null
	var width: int = int(document.get("width"))
	var height: int = int(document.get("height"))
	if width <= 0 or height <= 0:
		return null
	var output: Image = Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	if not render_layers_into(output, document, frame_index):
		return null
	return output


## Composites only the document's pixel layers into an existing target image.
## ProjectCompositor uses this between back and front mounted components.
func render_layers_into(target: Image, document: RefCounted, frame_index: int) -> bool:
	if target == null or document == null:
		return false
	var frames: Array = document.get("frames")
	var layers: Array = document.get("layers")
	if frame_index < 0 or frame_index >= frames.size() or layers.is_empty():
		return false
	var width: int = int(document.get("width"))
	var height: int = int(document.get("height"))
	if target.get_width() != width or target.get_height() != height:
		return false
	var contents: Dictionary = document.get("cel_contents")

	# Layer zero is the top track in the editor, so composite from bottom to top.
	for layer_index in range(layers.size() - 1, -1, -1):
		var layer: Object = layers[layer_index] as Object
		if not bool(layer.get("visible")):
			continue
		var opacity: float = clampf(float(layer.get("opacity")), 0.0, 1.0)
		if opacity <= 0.0:
			continue
		var layer_id: String = str(layer.get("id"))
		var content_id: String = str(document.call("get_cel_content_id", frame_index, layer_id))
		var content: Object = contents.get(content_id) as Object
		if content == null:
			return false
		var pixels: Dictionary = content.get("pixels")
		var source: Image = _make_layer_image(width, height, pixels)
		_blend_layer_image(target, source, opacity, str(layer.get("blend_mode")))
	return true


func export_frame_png(path: String, document: RefCounted, frame_index: int) -> Error:
	if path.is_empty():
		return ERR_INVALID_PARAMETER
	var image: Image = render_frame(document, frame_index)
	if image == null:
		return ERR_INVALID_PARAMETER
	return image.save_png(path)


func _make_layer_image(width: int, height: int, pixel_map: Dictionary) -> Image:
	var image: Image = Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	for key_variant in pixel_map.keys():
		var parts: PackedStringArray = str(key_variant).split(",")
		if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
			continue
		var pixel_x: int = int(parts[0])
		var pixel_y: int = int(parts[1])
		if pixel_x < 0 or pixel_x >= width or pixel_y < 0 or pixel_y >= height:
			continue
		var hex: String = str(pixel_map[key_variant])
		if not hex.is_empty():
			image.set_pixel(pixel_x, pixel_y, Color(hex))
	return image


## Mirrors the production renderer's blend equations so pixel parity can be measured.
func _blend_layer_image(target: Image, source: Image, opacity: float, blend_mode: String) -> void:
	var alpha_multiplier: float = clampf(opacity, 0.0, 1.0)
	if alpha_multiplier <= 0.0:
		return
	if blend_mode == "normal":
		var normal_source: Image = source
		if alpha_multiplier < 0.999:
			normal_source = source.duplicate()
			for pixel_y in range(source.get_height()):
				for pixel_x in range(source.get_width()):
					var source_color: Color = normal_source.get_pixel(pixel_x, pixel_y)
					source_color.a *= alpha_multiplier
					normal_source.set_pixel(pixel_x, pixel_y, source_color)
		target.blend_rect(normal_source, Rect2i(Vector2i.ZERO, source.get_size()), Vector2i.ZERO)
		return

	for pixel_y in range(source.get_height()):
		for pixel_x in range(source.get_width()):
			var source_color: Color = source.get_pixel(pixel_x, pixel_y)
			var source_alpha: float = source_color.a * alpha_multiplier
			if source_alpha <= 0.0:
				continue
			var destination_color: Color = target.get_pixel(pixel_x, pixel_y)
			var destination_alpha: float = destination_color.a
			var blended_rgb: Color = source_color
			match blend_mode:
				"multiply":
					blended_rgb = Color(
						destination_color.r * source_color.r,
						destination_color.g * source_color.g,
						destination_color.b * source_color.b,
						1.0
					)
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
			target.set_pixel(pixel_x, pixel_y, Color(output_rgb.r, output_rgb.g, output_rgb.b, output_alpha))
