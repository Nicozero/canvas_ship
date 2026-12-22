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
