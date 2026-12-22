extends RefCounted
## UI-independent asset document prototype for Editor v2.
## Layers, exposures, and cel payloads are RefCounted domain objects; stable IDs
## express sharing. This prototype deliberately has no Node, Control, Image, or file I/O.

const CelContentScript = preload("res://editor_v2/domain/cel_content.gd")
const LayerTrackScript = preload("res://editor_v2/domain/layer_track.gd")
const FrameExposureScript = preload("res://editor_v2/domain/frame_exposure.gd")

const DTO_FORMAT: String = "dankyanz.editor_v2.asset.v1"

var id: String = ""
var name: String = "Asset"
var width: int = 32
var height: int = 32
var fps: int = 8
var frame_idx: int = 0
var sym_x: bool = false
var sym_y: bool = false
var layers: Array[RefCounted] = []
var frames: Array[RefCounted] = []
var cel_contents: Dictionary = {}
var placed_slots: Array[Dictionary] = []
var bullet_id: String = ""

## Loads a complete DTO atomically. Invalid references leave the current document untouched.
func load_dto(dto: Dictionary) -> bool:
	if str(dto.get("format", "")) != DTO_FORMAT:
		return false
	var next_id: String = str(dto.get("id", ""))
	var raw_layers: Variant = dto.get("layers", null)
	var raw_frames: Variant = dto.get("frames", null)
	var raw_contents: Variant = dto.get("cel_contents", null)
	var raw_slots: Variant = dto.get("placed_slots", [])
	if next_id.is_empty() or typeof(raw_layers) != TYPE_ARRAY or typeof(raw_frames) != TYPE_ARRAY:
		return false
	if typeof(raw_contents) != TYPE_DICTIONARY or typeof(raw_slots) != TYPE_ARRAY:
		return false
	if (raw_layers as Array).is_empty() or (raw_frames as Array).is_empty():
		return false

	var next_layers: Array[RefCounted] = []
	for raw_layer in raw_layers:
		if typeof(raw_layer) != TYPE_DICTIONARY:
			return false
		var layer: RefCounted = LayerTrackScript.new()
		if not bool(layer.call("load_dto", raw_layer)):
			return false
		next_layers.append(layer)

	var next_contents: Dictionary = {}
	for raw_content_id in (raw_contents as Dictionary).keys():
		var content_id: String = str(raw_content_id)
		var raw_pixels: Variant = (raw_contents as Dictionary)[raw_content_id]
		if content_id.is_empty() or typeof(raw_pixels) != TYPE_DICTIONARY:
			return false
		var content: RefCounted = CelContentScript.new()
		if not bool(content.call("configure", content_id, raw_pixels)):
			return false
		next_contents[content_id] = content

	var next_frames: Array[RefCounted] = []
	for raw_frame in raw_frames:
		if typeof(raw_frame) != TYPE_DICTIONARY:
			return false
		var exposure: RefCounted = FrameExposureScript.new()
		if not bool(exposure.call("load_dto", raw_frame)):
			return false
		next_frames.append(exposure)

	var errors: Array[String] = _validate_graph(next_layers, next_frames, next_contents)
	if not errors.is_empty():
		return false

	var next_width: int = clampi(int(dto.get("width", 32)), 8, 64)
	var next_height: int = clampi(int(dto.get("height", 32)), 8, 64)
	var next_fps: int = clampi(int(dto.get("fps", 8)), 1, 24)
	var next_slots: Array[Dictionary] = []
	for raw_slot in raw_slots:
		if typeof(raw_slot) != TYPE_DICTIONARY:
			return false
		next_slots.append((raw_slot as Dictionary).duplicate(true))

	id = next_id
	name = str(dto.get("name", "Asset"))
	width = next_width
	height = next_height
	fps = next_fps
	frame_idx = clampi(int(dto.get("frame_idx", 0)), 0, next_frames.size() - 1)
	sym_x = bool(dto.get("sym_x", false))
	sym_y = bool(dto.get("sym_y", false))
	layers = next_layers
	frames = next_frames
	cel_contents = next_contents
	placed_slots = next_slots
	bullet_id = str(dto.get("bullet_id", ""))
	return true

## Returns structural errors without changing the document.
func validate() -> Array[String]:
	var errors: Array[String] = []
	if id.is_empty():
		errors.append("Asset ID must be non-empty.")
	if width < 8 or width > 64 or height < 8 or height > 64:
		errors.append("Asset dimensions must be between 8 and 64 pixels.")
	if fps < 1 or fps > 24:
		errors.append("Asset FPS must be between 1 and 24.")
	if layers.is_empty() or frames.is_empty():
		errors.append("An asset must contain at least one layer and one frame.")
	for layer in layers:
		var layer_object: Object = layer as Object
		var layer_name: String = str(layer_object.get("name")).strip_edges()
		var layer_opacity: float = float(layer_object.get("opacity"))
		var layer_blend_mode: String = str(layer_object.get("blend_mode"))
		if layer_name.is_empty() or layer_name.length() > 48:
			errors.append("Layer names must contain between 1 and 48 characters.")
		if not is_finite(layer_opacity) or layer_opacity < 0.0 or layer_opacity > 1.0:
			errors.append("Layer opacity must be finite and between 0 and 1.")
		if layer_blend_mode not in ["normal", "multiply", "screen", "add"]:
			errors.append("Layer blend mode is not supported.")
	errors.append_array(_validate_graph(layers, frames, cel_contents))
	return errors

func _validate_graph(candidate_layers: Array[RefCounted], candidate_frames: Array[RefCounted], candidate_contents: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var layer_ids: Dictionary = {}
	var frame_ids: Dictionary = {}
	var referenced_contents: Dictionary = {}

	for layer in candidate_layers:
		var layer_id: String = str(layer.get("id"))
		if layer_id.is_empty() or layer_ids.has(layer_id):
			errors.append("Layer IDs must be non-empty and unique.")
		layer_ids[layer_id] = true

	for exposure in candidate_frames:
		var frame_id: String = str(exposure.get("id"))
		if frame_id.is_empty() or frame_ids.has(frame_id):
			errors.append("Frame IDs must be non-empty and unique.")
		frame_ids[frame_id] = true
		var cels: Dictionary = exposure.get("cel_ids")
		for layer_id_variant in layer_ids.keys():
			var layer_id: String = str(layer_id_variant)
			var content_id: String = str(cels.get(layer_id, ""))
			if content_id.is_empty() or not candidate_contents.has(content_id):
				errors.append("Every frame must reference valid cel content for every layer.")
			else:
				referenced_contents[content_id] = true
		for referenced_layer_id in cels.keys():
			if not layer_ids.has(str(referenced_layer_id)):
				errors.append("Frame references an unknown layer ID.")

	for content_id_variant in candidate_contents.keys():
		var content_id: String = str(content_id_variant)
		if not referenced_contents.has(content_id):
			errors.append("Orphan cel content is not allowed.")
		var content: Variant = candidate_contents[content_id]
		if not (content is RefCounted):
			errors.append("Cel content entries must be RefCounted domain objects.")
	return errors

func get_cel_content_id(frame_index: int, layer_id: String) -> String:
	if frame_index < 0 or frame_index >= frames.size():
		return ""
	return str((frames[frame_index] as Object).call("get_cel_id", layer_id))

## True when the exposure points to an existing cel payload, even if it is empty.
func has_cel(frame_index: int, layer_id: String) -> bool:
	return _get_cel_content(frame_index, layer_id) != null

func get_pixel(frame_index: int, layer_id: String, x: int, y: int) -> String:
	var content: RefCounted = _get_cel_content(frame_index, layer_id)
	if content == null:
		return ""
	return str(content.call("get_pixel", x, y))

## Pixel edits mutate the referenced content; linked exposures therefore update together.
func set_pixel(frame_index: int, layer_id: String, x: int, y: int, color_hex: String) -> bool:
	if x < 0 or x >= width or y < 0 or y >= height:
		return false
	var content: RefCounted = _get_cel_content(frame_index, layer_id)
	if content == null:
		return false
	content.call("set_pixel", x, y, color_hex)
	return true

## Detaches one exposure while preserving its current pixels and every other reference.
func make_cel_unique(frame_index: int, layer_id: String, new_content_id: String) -> bool:
	if frame_index < 0 or frame_index >= frames.size() or new_content_id.is_empty() or cel_contents.has(new_content_id):
		return false
	var source_id: String = get_cel_content_id(frame_index, layer_id)
	if source_id.is_empty() or _count_content_references(source_id) <= 1:
		return false
	var source: RefCounted = cel_contents.get(source_id) as RefCounted
	var copy: RefCounted = source.call("duplicate_with_id", new_content_id) as RefCounted
	if copy == null:
		return false
	cel_contents[new_content_id] = copy
	frames[frame_index].call("set_cel_id", layer_id, new_content_id)
	return true


## Restores an exposure's cel reference and prunes the replaced payload only when it becomes orphaned.
func set_cel_content_id(frame_index: int, layer_id: String, content_id: String) -> bool:
	if frame_index < 0 or frame_index >= frames.size() or layer_id.is_empty():
		return false
	var layer_exists: bool = false
	for layer in layers:
		if str((layer as Object).get("id")) == layer_id:
			layer_exists = true
			break
	if not layer_exists or not cel_contents.has(content_id):
		return false
	var old_content_id: String = get_cel_content_id(frame_index, layer_id)
	if old_content_id.is_empty():
		return false
	if old_content_id == content_id:
		return true
	if not bool(frames[frame_index].call("set_cel_id", layer_id, content_id)):
		return false
	if _count_content_references(old_content_id) == 0:
		cel_contents.erase(old_content_id)
	return true


## Counts frame/layer references, not object instances, so linked exposures are explicit.
func get_cel_reference_count(frame_index: int, layer_id: String) -> int:
	if frame_index < 0 or frame_index >= frames.size() or layer_id.is_empty():
		return 0
	var content_id: String = get_cel_content_id(frame_index, layer_id)
	if content_id.is_empty():
		return 0
	return _count_content_references(content_id)


## Reads the persistent visibility/lock flags for a stable layer ID.
func get_layer_flag(layer_id: String, flag_name: String) -> bool:
	if flag_name not in ["visible", "locked"]:
		return false
	for layer in layers:
		if str((layer as Object).get("id")) == layer_id:
			return bool((layer as Object).get(flag_name))
	return false


## Changes only visibility or edit-lock state; cel references and pixel payloads remain untouched.
func set_layer_flag(layer_id: String, flag_name: String, value: bool) -> bool:
	if flag_name not in ["visible", "locked"] or layer_id.is_empty():
		return false
	for layer in layers:
		if str((layer as Object).get("id")) == layer_id:
			layer.set(flag_name, value)
			return true
	return false


## Reads persistent layer properties by stable ID; UI selection is not part of the document.
func get_layer_property(layer_id: String, property_name: String) -> Variant:
	if property_name not in ["name", "opacity", "blend_mode"]:
		return null
	for layer in layers:
		if str((layer as Object).get("id")) == layer_id:
			return (layer as Object).get(property_name)
	return null


## Updates only editable layer metadata. Rendering properties are consumed by AssetCompositor.
func set_layer_property(layer_id: String, property_name: String, value: Variant) -> bool:
	if layer_id.is_empty() or property_name not in ["name", "opacity", "blend_mode"]:
		return false
	for layer in layers:
		var layer_object: Object = layer as Object
		if str(layer_object.get("id")) != layer_id:
			continue
		match property_name:
			"name":
				var next_name: String = str(value).strip_edges()
				if next_name.is_empty() or next_name.length() > 48 or str(layer_object.get("name")) == next_name:
					return false
				layer_object.set("name", next_name)
			"opacity":
				if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
					return false
				var requested_opacity: float = float(value)
				if not is_finite(requested_opacity):
					return false
				var next_opacity: float = clampf(requested_opacity, 0.0, 1.0)
				if is_equal_approx(float(layer_object.get("opacity")), next_opacity):
					return false
				layer_object.set("opacity", next_opacity)
			"blend_mode":
				var next_blend_mode: String = str(value)
				if next_blend_mode not in ["normal", "multiply", "screen", "add"] or str(layer_object.get("blend_mode")) == next_blend_mode:
					return false
				layer_object.set("blend_mode", next_blend_mode)
		return true
	return false

## Adds a blank exposure with one new, unique cel payload per layer.
func add_empty_frame(frame_id: String, content_ids_by_layer: Dictionary, insert_index: int = -1, duration_ticks: int = 1) -> bool:
	if frame_id.is_empty() or layers.is_empty() or content_ids_by_layer.size() != layers.size():
		return false
	if insert_index < -1 or (insert_index >= 0 and insert_index > frames.size()):
		return false
	for exposure in frames:
		if str(exposure.get("id")) == frame_id:
			return false

	var next_contents: Dictionary = {}
	var next_cels: Dictionary = {}
	for layer in layers:
		var layer_id: String = str(layer.get("id"))
		var content_id: String = str(content_ids_by_layer.get(layer_id, ""))
		if content_id.is_empty() or cel_contents.has(content_id) or next_contents.has(content_id):
			return false
		var content: RefCounted = CelContentScript.new()
		if not bool(content.call("configure", content_id, {})):
			return false
		next_contents[content_id] = content
		next_cels[layer_id] = content_id
	if next_cels.size() != content_ids_by_layer.size():
		return false

	var exposure: RefCounted = FrameExposureScript.new()
	if not bool(exposure.call("load_dto", {
		"id": frame_id,
		"duration_ticks": clampi(duration_ticks, 1, 24),
		"cels": next_cels,
	})):
		return false

	var target_index: int = frames.size() if insert_index < 0 else insert_index
	for content_id in next_contents.keys():
		cel_contents[content_id] = next_contents[content_id]
	frames.insert(target_index, exposure)
	if frame_idx >= target_index:
		frame_idx += 1
	return true


## Duplicates an exposure while sharing the same stable cel IDs until the user chooses Make Unique.
func duplicate_frame(source_frame_id: String, duplicate_frame_id: String, insert_index: int = -1) -> bool:
	var source_index: int = get_frame_index(source_frame_id)
	if source_index < 0 or duplicate_frame_id.is_empty() or get_frame_index(duplicate_frame_id) >= 0:
		return false
	if insert_index < -1 or (insert_index >= 0 and insert_index > frames.size()):
		return false
	var duplicate_dto: Dictionary = (frames[source_index] as Object).call("to_dto")
	duplicate_dto["id"] = duplicate_frame_id
	var duplicate_exposure: RefCounted = FrameExposureScript.new()
	if not bool(duplicate_exposure.call("load_dto", duplicate_dto)):
		return false
	var target_index: int = source_index + 1 if insert_index < 0 else insert_index
	frames.insert(target_index, duplicate_exposure)
	if frame_idx >= target_index:
		frame_idx += 1
	return true


## Returns the placed-slot dictionary for a stable mounted-instance ID.
## The returned dictionary is the document-owned record; callers should mutate it only
## through explicit commands such as set_placed_slot_position().
func get_placed_slot(instance_id: String) -> Dictionary:
	if instance_id.is_empty():
		return {}
	for slot in placed_slots:
		if str(slot.get("id", "")) == instance_id:
			return slot
	return {}


## Reads the ship-local pixel position of a mounted instance by stable ID.
func has_placed_slot(instance_id: String) -> bool:
	return not get_placed_slot(instance_id).is_empty()


func get_placed_slot_position(instance_id: String) -> Vector2i:
	var slot: Dictionary = get_placed_slot(instance_id)
	if slot.is_empty():
		return Vector2i.ZERO
	return Vector2i(int(slot.get("x", 0)), int(slot.get("y", 0)))


## Updates only the ship-local anchor coordinates; the referenced component asset and override remain untouched.
func set_placed_slot_position(instance_id: String, position: Vector2i) -> bool:
	var slot: Dictionary = get_placed_slot(instance_id)
	if slot.is_empty():
		return false
	# Mounted artwork may intentionally extend beyond the parent ship canvas.
	# Keep a generous safety bound without forcing the component origin on-canvas.
	var next_position: Vector2i = Vector2i(
		clampi(position.x, -4096, 4096),
		clampi(position.y, -4096, 4096)
	)
	var current_position: Vector2i = Vector2i(int(slot.get("x", 0)), int(slot.get("y", 0)))
	if current_position == next_position:
		return false
	slot["x"] = next_position.x
	slot["y"] = next_position.y
	return true


## Returns normalized transform properties for a mounted instance.
func get_placed_slot_transform(instance_id: String) -> Dictionary:
	var slot: Dictionary = get_placed_slot(instance_id)
	if slot.is_empty():
		return {}
	return {
		"rotation": posmod(int(slot.get("rotation", 0)), 4),
		"mirror_x": bool(slot.get("mirror_x", false)),
		"z_order": str(slot.get("z_order", "front")),
	}


## Updates transform properties without touching the referenced component document.
func set_placed_slot_transform(instance_id: String, rotation: int, mirror_x: bool, z_order: String) -> bool:
	var slot: Dictionary = get_placed_slot(instance_id)
	if slot.is_empty() or (z_order != "back" and z_order != "front"):
		return false
	var next_rotation: int = posmod(rotation, 4)
	var current: Dictionary = get_placed_slot_transform(instance_id)
	if (
		int(current.get("rotation", 0)) == next_rotation
		and bool(current.get("mirror_x", false)) == mirror_x
		and str(current.get("z_order", "front")) == z_order
	):
		return false
	slot["rotation"] = next_rotation
	slot["mirror_x"] = mirror_x
	slot["z_order"] = z_order
	return true


## Returns the component's playback mapping relative to the ship exposure.
func get_placed_slot_playback(instance_id: String) -> Dictionary:
	var slot: Dictionary = get_placed_slot(instance_id)
	if slot.is_empty():
		return {}
	return {
		"animation_mode": str(slot.get("animation_mode", "sync")),
		"frame_offset": int(slot.get("frame_offset", 0)),
	}


## Updates playback mapping while keeping the source component independent.
func set_placed_slot_playback(instance_id: String, animation_mode: String, frame_offset: int) -> bool:
	var slot: Dictionary = get_placed_slot(instance_id)
	if slot.is_empty() or not ["sync", "hold", "reverse"].has(animation_mode):
		return false
	var next_offset: int = clampi(frame_offset, -4096, 4096)
	var current: Dictionary = get_placed_slot_playback(instance_id)
	if (
		str(current.get("animation_mode", "sync")) == animation_mode
		and int(current.get("frame_offset", 0)) == next_offset
	):
		return false
	slot["animation_mode"] = animation_mode
	slot["frame_offset"] = next_offset
	return true


func get_frame_duration(frame_id: String) -> int:
	var frame_index: int = get_frame_index(frame_id)
	if frame_index < 0:
		return 0
	return int((frames[frame_index] as Object).get("duration_ticks"))


func set_frame_duration(frame_id: String, duration_ticks: int) -> bool:
	var frame_index: int = get_frame_index(frame_id)
	if frame_index < 0:
		return false
	return bool((frames[frame_index] as Object).call("set_duration_ticks", duration_ticks))


## Removes a frame and prunes only cel payloads that have no remaining exposures.
func remove_frame(frame_id: String) -> bool:
	if frames.size() <= 1 or frame_id.is_empty():
		return false
	var target_index: int = -1
	for index in range(frames.size()):
		if str(frames[index].get("id")) == frame_id:
			target_index = index
			break
	if target_index < 0:
		return false
	frames.remove_at(target_index)
	if frame_idx > target_index:
		frame_idx -= 1
	elif frame_idx == target_index:
		frame_idx = mini(target_index, frames.size() - 1)
	_prune_orphan_cel_contents()
	return true


## Adds a persistent layer and creates one empty cel payload for each existing frame.
func add_layer(layer_dto: Dictionary, content_ids_by_frame: Array, insert_index: int = -1) -> bool:
	if content_ids_by_frame.size() != frames.size() or frames.is_empty():
		return false
	if insert_index < -1 or (insert_index >= 0 and insert_index > layers.size()):
		return false
	var layer: RefCounted = LayerTrackScript.new()
	if not bool(layer.call("load_dto", layer_dto)):
		return false
	var layer_id: String = str(layer.get("id"))
	for existing_layer in layers:
		if str(existing_layer.get("id")) == layer_id:
			return false

	var next_contents: Dictionary = {}
	var seen_content_ids: Dictionary = {}
	var normalized_ids: Array[String] = []
	for raw_content_id in content_ids_by_frame:
		var content_id: String = str(raw_content_id)
		if content_id.is_empty() or cel_contents.has(content_id) or seen_content_ids.has(content_id):
			return false
		var content: RefCounted = CelContentScript.new()
		if not bool(content.call("configure", content_id, {})):
			return false
		next_contents[content_id] = content
		seen_content_ids[content_id] = true
		normalized_ids.append(content_id)
	if normalized_ids.size() != frames.size():
		return false

	var target_index: int = layers.size() if insert_index < 0 else insert_index
	layers.insert(target_index, layer)
	for frame_index in range(frames.size()):
		frames[frame_index].call("set_cel_id", layer_id, normalized_ids[frame_index])
	for content_id in next_contents.keys():
		cel_contents[content_id] = next_contents[content_id]
	return true


## Removes a layer from every exposure and prunes its now-unreferenced cel payloads.
func remove_layer(layer_id: String) -> bool:
	if layers.size() <= 1 or layer_id.is_empty():
		return false
	var target_index: int = -1
	for index in range(layers.size()):
		if str(layers[index].get("id")) == layer_id:
			target_index = index
			break
	if target_index < 0:
		return false
	layers.remove_at(target_index)
	for exposure in frames:
		exposure.call("remove_layer", layer_id)
	_prune_orphan_cel_contents()
	return true


## Stable-ID lookup helpers keep session selection independent of timeline order.
func get_frame_index(frame_id: String) -> int:
	for index in range(frames.size()):
		if str(frames[index].get("id")) == frame_id:
			return index
	return -1


func get_layer_index(layer_id: String) -> int:
	for index in range(layers.size()):
		if str(layers[index].get("id")) == layer_id:
			return index
	return -1


## Reorders a frame without changing its stable ID or any cel references.
func move_frame(frame_id: String, target_index: int) -> bool:
	var source_index: int = get_frame_index(frame_id)
	if source_index < 0 or target_index < 0 or target_index >= frames.size() or source_index == target_index:
		return false
	var exposure: RefCounted = frames.pop_at(source_index) as RefCounted
	frames.insert(target_index, exposure)
	if frame_idx == source_index:
		frame_idx = target_index
	elif source_index < frame_idx and target_index >= frame_idx:
		frame_idx -= 1
	elif source_index > frame_idx and target_index <= frame_idx:
		frame_idx += 1
	return true


## Reorders a layer track; exposures remain keyed by the same stable layer ID.
func move_layer(layer_id: String, target_index: int) -> bool:
	var source_index: int = get_layer_index(layer_id)
	if source_index < 0 or target_index < 0 or target_index >= layers.size() or source_index == target_index:
		return false
	var layer: RefCounted = layers.pop_at(source_index) as RefCounted
	layers.insert(target_index, layer)
	return true


## Restores a removed frame and only recreates cel payloads that became orphaned.
func restore_frame_snapshot(frame_dto: Dictionary, content_dtos: Dictionary, insert_index: int) -> bool:
	if insert_index < 0 or insert_index > frames.size():
		return false
	var frame_id: String = str(frame_dto.get("id", ""))
	if frame_id.is_empty() or get_frame_index(frame_id) >= 0:
		return false
	var exposure: RefCounted = FrameExposureScript.new()
	if not bool(exposure.call("load_dto", frame_dto)):
		return false
	var cels: Dictionary = exposure.get("cel_ids")
	if cels.size() != layers.size():
		return false
	var pending_contents: Dictionary = {}
	for layer in layers:
		var layer_id: String = str(layer.get("id"))
		var content_id: String = str(cels.get(layer_id, ""))
		if content_id.is_empty():
			return false
		if cel_contents.has(content_id) or pending_contents.has(content_id):
			continue
		var content_dto: Dictionary = content_dtos.get(content_id, {})
		if not content_dtos.has(content_id):
			return false
		var content: RefCounted = CelContentScript.new()
		if not bool(content.call("configure", content_id, content_dto)):
			return false
		pending_contents[content_id] = content
	for content_id in pending_contents.keys():
		cel_contents[content_id] = pending_contents[content_id]
	frames.insert(insert_index, exposure)
	if frame_idx >= insert_index:
		frame_idx += 1
	return true


## Restores a removed layer and its per-frame cel references without duplicating shared payloads.
func restore_layer_snapshot(layer_dto: Dictionary, content_ids_by_frame: Array, content_dtos: Dictionary, insert_index: int) -> bool:
	if insert_index < 0 or insert_index > layers.size() or content_ids_by_frame.size() != frames.size():
		return false
	var layer: RefCounted = LayerTrackScript.new()
	if not bool(layer.call("load_dto", layer_dto)):
		return false
	var layer_id: String = str(layer.get("id"))
	if layer_id.is_empty() or get_layer_index(layer_id) >= 0:
		return false
	var pending_contents: Dictionary = {}
	var normalized_ids: Array[String] = []
	for raw_content_id in content_ids_by_frame:
		var content_id: String = str(raw_content_id)
		if content_id.is_empty():
			return false
		normalized_ids.append(content_id)
		if cel_contents.has(content_id) or pending_contents.has(content_id):
			continue
		var content_dto: Dictionary = content_dtos.get(content_id, {})
		if not content_dtos.has(content_id):
			return false
		var content: RefCounted = CelContentScript.new()
		if not bool(content.call("configure", content_id, content_dto)):
			return false
		pending_contents[content_id] = content
	for content_id in pending_contents.keys():
		cel_contents[content_id] = pending_contents[content_id]
	layers.insert(insert_index, layer)
	for frame_index in range(frames.size()):
		frames[frame_index].call("set_cel_id", layer_id, normalized_ids[frame_index])
	return true


func _prune_orphan_cel_contents() -> void:
	var referenced_ids: Dictionary = {}
	for exposure in frames:
		var cels: Dictionary = exposure.get("cel_ids")
		for content_id_variant in cels.values():
			referenced_ids[str(content_id_variant)] = true
	for content_id_variant in cel_contents.keys():
		var content_id: String = str(content_id_variant)
		if not referenced_ids.has(content_id):
			cel_contents.erase(content_id)


func _count_content_references(content_id: String) -> int:
	var count: int = 0
	for exposure in frames:
		var cels: Dictionary = exposure.get("cel_ids")
		for referenced_id in cels.values():
			if str(referenced_id) == content_id:
				count += 1
	return count

func _get_cel_content(frame_index: int, layer_id: String) -> RefCounted:
	if frame_index < 0 or frame_index >= frames.size():
		return null
	var content_id: String = get_cel_content_id(frame_index, layer_id)
	return cel_contents.get(content_id) as RefCounted

## Emits the canonical Editor v2 DTO; frames store IDs only, never duplicate pixel maps.
func to_dto() -> Dictionary:
	var layer_dtos: Array[Dictionary] = []
	for layer in layers:
		layer_dtos.append(layer.call("to_dto"))
	var frame_dtos: Array[Dictionary] = []
	for exposure in frames:
		frame_dtos.append(exposure.call("to_dto"))
	var content_dtos: Dictionary = {}
	for content_id_variant in cel_contents.keys():
		var content_id: String = str(content_id_variant)
		content_dtos[content_id] = (cel_contents[content_id] as Object).call("to_dto")
	var dto: Dictionary = {
		"format": DTO_FORMAT,
		"id": id,
		"name": name,
		"width": width,
		"height": height,
		"fps": fps,
		"frame_idx": frame_idx,
		"sym_x": sym_x,
		"sym_y": sym_y,
		"layers": layer_dtos,
		"frames": frame_dtos,
		"cel_contents": content_dtos,
		"placed_slots": placed_slots.duplicate(true),
	}
	if not bullet_id.is_empty():
		dto["bullet_id"] = bullet_id
	return dto

func duplicate_document() -> RefCounted:
	var copy: Object = get_script().new()
	if not bool(copy.call("load_dto", to_dto())):
		return null
	return copy as RefCounted
