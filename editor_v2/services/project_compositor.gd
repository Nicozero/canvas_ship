extends RefCounted
## Composites a profile's pixel layers and its mounted component instances.
## Component sources resolve through ProjectDocument; nested component attachments are not recursive.

const AssetCompositorScript = preload("res://editor_v2/services/asset_compositor.gd")

var _asset_compositor: RefCounted = AssetCompositorScript.new()

func render_project_frame(project: RefCounted, profile_id: String, frame_index: int) -> Image:
	if project == null:
		return null
	var profile: RefCounted = project.call("get_profile", profile_id) as RefCounted
	if profile == null:
		return null
	var frames: Array = profile.get("frames")
	if frames.is_empty():
		return null
	var safe_frame_index: int = posmod(frame_index, frames.size())
	var width: int = int(profile.get("width"))
	var height: int = int(profile.get("height"))
	var output: Image = Image.create_empty(width, height, false, Image.FORMAT_RGBA8)

	_blit_mounted_instances(output, project, profile, profile_id, safe_frame_index, "back")
	if not bool(_asset_compositor.call("render_layers_into", output, profile, safe_frame_index)):
		return null
	_blit_mounted_instances(output, project, profile, profile_id, safe_frame_index, "front")
	return output


func _blit_mounted_instances(
	target: Image,
	project: RefCounted,
	profile: RefCounted,
	profile_id: String,
	profile_frame_index: int,
	z_order: String
) -> void:
	var width: int = target.get_width()
	var height: int = target.get_height()
	var placed_slots: Array = profile.get("placed_slots")
	for raw_slot in placed_slots:
		if typeof(raw_slot) != TYPE_DICTIONARY:
			continue
		var slot: Dictionary = raw_slot
		if not bool(slot.get("visible", true)) or str(slot.get("z_order", "front")) != z_order:
			continue
		var instance_id: String = str(slot.get("id", ""))
		var component: RefCounted = project.call("resolve_mounted_asset", profile_id, instance_id) as RefCounted
		if component == null:
			continue
		var component_frames: Array = component.get("frames")
		var component_frame_index: int = _component_frame_index(slot, profile_frame_index, component_frames.size())
		var source_image: Image = _asset_compositor.call("render_frame", component, component_frame_index) as Image
		if source_image == null:
			continue
		var rotation: int = posmod(int(slot.get("rotation", 0)), 4)
		var transformed: Image = _transform_component_image(source_image, rotation)
		var transformed_width: int = transformed.get_width()
		var transformed_height: int = transformed.get_height()
		var anchor_x: int = int(slot.get("x", 0))
		var anchor_y: int = int(slot.get("y", 0))
		var origin_x: int = anchor_x - int(transformed_width / 2.0)
		var origin_y: int = anchor_y - int(transformed_height / 2.0)
		_blend_clipped(target, transformed, origin_x, origin_y, width, height)
		if bool(slot.get("mirror_x", false)):
			var mirrored_anchor_x: int = width - 1 - anchor_x
			var mirrored: Image = _transform_component_image(source_image, rotation, true)
			var mirrored_origin_x: int = mirrored_anchor_x - int(transformed_width / 2.0)
			_blend_clipped(target, mirrored, mirrored_origin_x, origin_y, width, height)


func _component_frame_index(slot: Dictionary, profile_frame_index: int, component_frame_count: int) -> int:
	var frame_count: int = maxi(1, component_frame_count)
	var offset: int = int(slot.get("frame_offset", 0))
	match str(slot.get("animation_mode", "sync")):
		"hold":
			return posmod(offset, frame_count)
		"reverse":
			return posmod(offset - profile_frame_index, frame_count)
		_:
			return posmod(profile_frame_index + offset, frame_count)


func _transform_component_image(source: Image, rotation: int, mirror_x: bool = false) -> Image:
	var source_width: int = source.get_width()
	var source_height: int = source.get_height()
	var output_width: int = source_height if posmod(rotation, 2) == 1 else source_width
	var output_height: int = source_width if posmod(rotation, 2) == 1 else source_height
	var output: Image = Image.create_empty(output_width, output_height, false, Image.FORMAT_RGBA8)
	for y in range(source_height):
		for x in range(source_width):
			var destination: Vector2i = _transform_component_pixel(
				Vector2i(x, y),
				source_width,
				source_height,
				rotation,
				mirror_x
			)
			output.set_pixel(destination.x, destination.y, source.get_pixel(x, y))
	return output


func _transform_component_pixel(
	pixel: Vector2i,
	source_width: int,
	source_height: int,
	rotation: int,
	mirror_x: bool
) -> Vector2i:
	var rotated: Vector2i = pixel
	match posmod(rotation, 4):
		1:
			rotated = Vector2i(source_height - 1 - pixel.y, pixel.x)
		2:
			rotated = Vector2i(source_width - 1 - pixel.x, source_height - 1 - pixel.y)
		3:
			rotated = Vector2i(pixel.y, source_width - 1 - pixel.x)
	if mirror_x:
		var output_width: int = source_height if posmod(rotation, 2) == 1 else source_width
		rotated.x = output_width - 1 - rotated.x
	return rotated


func _blend_clipped(
	destination: Image,
	source: Image,
	origin_x: int,
	origin_y: int,
	destination_width: int,
	destination_height: int
) -> void:
	for source_y in range(source.get_height()):
		var destination_y: int = origin_y + source_y
		if destination_y < 0 or destination_y >= destination_height:
			continue
		for source_x in range(source.get_width()):
			var destination_x: int = origin_x + source_x
			if destination_x < 0 or destination_x >= destination_width:
				continue
			var source_color: Color = source.get_pixel(source_x, source_y)
			if source_color.a <= 0.001:
				continue
			var destination_color: Color = destination.get_pixel(destination_x, destination_y)
			destination.set_pixel(destination_x, destination_y, destination_color.blend(source_color))
