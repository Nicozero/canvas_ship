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

## Returns the current ordered index for a stable frame ID, or -1 when absent.
func find_frame_index(frame_id: String) -> int:
	if frame_id.is_empty():
		return -1
	for index in range(frames.size()):
		if str(frames[index].get("id")) == frame_id:
			return index
	return -1


## Returns the current ordered index for a stable layer ID, or -1 when absent.
func find_layer_index(layer_id: String) -> int:
	if layer_id.is_empty():
		return -1
	for index in range(layers.size()):
		if str(layers[index].get("id")) == layer_id:
			return index
	return -1


## Inserts a blank exposure with one new, empty cel payload per layer.
## IDs are supplied by the command so redo restores the same stable identities.
func insert_blank_frame(index: int, frame_id: String, duration_ticks: int, cel_content_ids: Dictionary) -> bool:
	if index < 0 or index > frames.size() or frame_id.is_empty():
		return false
	if duration_ticks < 1 or duration_ticks > 24 or find_frame_index(frame_id) >= 0:
		return false
	if cel_content_ids.size() != layers.size():
		return false

	var next_contents: Dictionary = cel_contents.duplicate()
	var next_cel_ids: Dictionary = {}
	for layer in layers:
		var layer_id: String = str(layer.get("id"))
		var content_id: String = str(cel_content_ids.get(layer_id, ""))
		if content_id.is_empty() or next_contents.has(content_id) or next_cel_ids.has(layer_id):
			return false
		var content: RefCounted = CelContentScript.new()
		if not bool(content.call("configure", content_id, {})):
			return false
		next_contents[content_id] = content
		next_cel_ids[layer_id] = content_id

	var exposure: RefCounted = FrameExposureScript.new()
	if not bool(exposure.call("load_dto", {
		"id": frame_id,
		"duration_ticks": duration_ticks,
		"cels": next_cel_ids,
	})):
		return false

	var next_frames: Array[RefCounted] = []
	next_frames.append_array(frames)
	if next_frames.insert(index, exposure) != OK:
		return false
	if not _validate_graph(layers, next_frames, next_contents).is_empty():
		return false

	var selected_frame_id: String = str(frames[frame_idx].get("id")) if frame_idx >= 0 and frame_idx < frames.size() else ""
	frames = next_frames
	cel_contents = next_contents
	if not selected_frame_id.is_empty():
		frame_idx = find_frame_index(selected_frame_id)
	elif index <= frame_idx:
		frame_idx += 1
	return true


## Removes a frame and returns a compact undo snapshot containing only content
## payloads that became orphaned. Shared cel content remains in the document.
func remove_frame_at(index: int) -> Dictionary:
	if index < 0 or index >= frames.size() or frames.size() <= 1:
		return {}
	var removed_exposure: RefCounted = frames[index]
	var removed_frame_id: String = str(removed_exposure.get("id"))
	var next_frames: Array[RefCounted] = []
	next_frames.append_array(frames)
	next_frames.remove_at(index)

	var referenced_contents: Dictionary = {}
	for exposure in next_frames:
		var cels: Dictionary = exposure.get("cel_ids")
		for content_id_variant in cels.values():
			referenced_contents[str(content_id_variant)] = true

	var next_contents: Dictionary = cel_contents.duplicate()
	var removed_contents: Dictionary = {}
	for content_id_variant in cel_contents.keys():
		var content_id: String = str(content_id_variant)
		if not referenced_contents.has(content_id):
			var content: RefCounted = cel_contents[content_id] as RefCounted
			removed_contents[content_id] = content.call("to_dto")
			next_contents.erase(content_id)

	if not _validate_graph(layers, next_frames, next_contents).is_empty():
		return {}
	var snapshot: Dictionary = {
		"index": index,
		"frame": removed_exposure.call("to_dto"),
		"removed_contents": removed_contents,
		"frame_idx": frame_idx,
		"removed_frame_id": removed_frame_id,
	}
	frames = next_frames
	cel_contents = next_contents
	if frame_idx > index:
		frame_idx -= 1
	elif frame_idx == index:
		frame_idx = mini(index, frames.size() - 1)
	return snapshot


## Restores a frame snapshot produced by remove_frame_at without copying shared
## content payloads that remained referenced elsewhere.
func restore_removed_frame(snapshot: Dictionary) -> bool:
	if snapshot.is_empty():
		return false
	var index: int = int(snapshot.get("index", -1))
	var raw_frame: Variant = snapshot.get("frame", null)
	var raw_removed_contents: Variant = snapshot.get("removed_contents", null)
	if index < 0 or index > frames.size() or typeof(raw_frame) != TYPE_DICTIONARY:
		return false
	if typeof(raw_removed_contents) != TYPE_DICTIONARY:
		return false

	var exposure: RefCounted = FrameExposureScript.new()
	if not bool(exposure.call("load_dto", raw_frame as Dictionary)):
		return false
	if find_frame_index(str(exposure.get("id"))) >= 0:
		return false

	var next_contents: Dictionary = cel_contents.duplicate()
	for content_id_variant in (raw_removed_contents as Dictionary).keys():
		var content_id: String = str(content_id_variant)
		if content_id.is_empty() or next_contents.has(content_id):
			return false
		var raw_pixels: Variant = (raw_removed_contents as Dictionary)[content_id_variant]
		if typeof(raw_pixels) != TYPE_DICTIONARY:
			return false
		var content: RefCounted = CelContentScript.new()
		if not bool(content.call("configure", content_id, raw_pixels as Dictionary)):
			return false
		next_contents[content_id] = content

	var next_frames: Array[RefCounted] = []
	next_frames.append_array(frames)
	if next_frames.insert(index, exposure) != OK:
		return false
	if not _validate_graph(layers, next_frames, next_contents).is_empty():
		return false

	frames = next_frames
	cel_contents = next_contents
	frame_idx = clampi(int(snapshot.get("frame_idx", index)), 0, frames.size() - 1)
	return true


## Moves a frame by index while retaining its object, frame ID, and cel references.
func reorder_frame(from_index: int, to_index: int) -> bool:
	if from_index < 0 or from_index >= frames.size() or to_index < 0 or to_index >= frames.size():
		return false
	if from_index == to_index:
		return false
	var selected_frame_id: String = ""
	if frame_idx >= 0 and frame_idx < frames.size():
		selected_frame_id = str(frames[frame_idx].get("id"))
	var next_frames: Array[RefCounted] = []
	next_frames.append_array(frames)
	var moved_frame: RefCounted = next_frames.pop_at(from_index) as RefCounted
	if next_frames.insert(to_index, moved_frame) != OK:
		return false
	if not _validate_graph(layers, next_frames, cel_contents).is_empty():
		return false
	frames = next_frames
	if not selected_frame_id.is_empty():
		frame_idx = find_frame_index(selected_frame_id)
	return true


## Changes an exposure duration without changing frame or cel identity.
func set_frame_duration(frame_index: int, duration_ticks: int) -> bool:
	if frame_index < 0 or frame_index >= frames.size() or duration_ticks < 1 or duration_ticks > 24:
		return false
	var exposure: RefCounted = frames[frame_index]
	if int(exposure.get("duration_ticks")) == duration_ticks:
		return false
	var next_exposure: RefCounted = FrameExposureScript.new()
	if not bool(next_exposure.call("load_dto", exposure.call("to_dto"))):
		return false
	next_exposure.set("duration_ticks", duration_ticks)
	var next_frames: Array[RefCounted] = []
	next_frames.append_array(frames)
	next_frames[frame_index] = next_exposure
	if not _validate_graph(layers, next_frames, cel_contents).is_empty():
		return false
	frames = next_frames
	return true


## Repoints one exposure to existing cel content and prunes only newly orphaned data.
func set_cel_reference(frame_index: int, layer_id: String, content_id: String) -> bool:
	if frame_index < 0 or frame_index >= frames.size() or find_layer_index(layer_id) < 0:
		return false
	if content_id.is_empty() or not cel_contents.has(content_id):
		return false
	var current_exposure: RefCounted = frames[frame_index]
	var previous_id: String = str(current_exposure.call("get_cel_id", layer_id))
	if previous_id == content_id:
		return false
	var next_exposure: RefCounted = FrameExposureScript.new()
	if not bool(next_exposure.call("load_dto", current_exposure.call("to_dto"))):
		return false
	if not bool(next_exposure.call("set_cel_id", layer_id, content_id)):
		return false
	var next_frames: Array[RefCounted] = []
	next_frames.append_array(frames)
	next_frames[frame_index] = next_exposure

	var referenced_contents: Dictionary = {}
	for exposure in next_frames:
		var cels: Dictionary = exposure.get("cel_ids")
		for referenced_id in cels.values():
			referenced_contents[str(referenced_id)] = true
	var next_contents: Dictionary = cel_contents.duplicate()
	for existing_id_variant in cel_contents.keys():
		var existing_id: String = str(existing_id_variant)
		if not referenced_contents.has(existing_id):
			next_contents.erase(existing_id)
	if not _validate_graph(layers, next_frames, next_contents).is_empty():
		return false
	frames = next_frames
	cel_contents = next_contents
	return true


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
