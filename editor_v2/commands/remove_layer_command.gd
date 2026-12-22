extends "res://editor_v2/commands/editor_command.gd"
## Removes one layer and snapshots its per-frame cel IDs and any payloads that may become orphaned.

var layer_id: String = ""
var original_index: int = -1
var _layer_dto: Dictionary = {}
var _content_ids_by_frame: Array[String] = []
var _content_dtos: Dictionary = {}
var _captured_snapshot: bool = false
var _is_applied: bool = false


func configure(target_layer_id: String) -> bool:
	if _captured_snapshot or _is_applied or target_layer_id.is_empty():
		return false
	layer_id = target_layer_id
	label = "Remove Layer"
	return true


func apply(document: RefCounted) -> bool:
	if document == null or _is_applied:
		return false
	var layer_index: int = int(document.call("get_layer_index", layer_id))
	if layer_index < 0:
		return false
	if not _captured_snapshot:
		if (document.get("layers") as Array).size() <= 1:
			return false
		var layer: RefCounted = (document.get("layers") as Array)[layer_index] as RefCounted
		var layer_dto: Dictionary = layer.call("to_dto")
		var content_ids: Array[String] = []
		var content_dtos: Dictionary = {}
		var cel_contents: Dictionary = document.get("cel_contents")
		for frame_index in range((document.get("frames") as Array).size()):
			var content_id: String = str(document.call("get_cel_content_id", frame_index, layer_id))
			if content_id.is_empty():
				return false
			content_ids.append(content_id)
			if content_dtos.has(content_id):
				continue
			var content: RefCounted = cel_contents.get(content_id) as RefCounted
			if content == null:
				return false
			content_dtos[content_id] = content.call("to_dto")
		if not bool(document.call("remove_layer", layer_id)):
			return false
		original_index = layer_index
		_layer_dto = layer_dto
		_content_ids_by_frame = content_ids
		_content_dtos = content_dtos
		_captured_snapshot = true
	else:
		if not bool(document.call("remove_layer", layer_id)):
			return false
	_is_applied = true
	return true


func undo(document: RefCounted) -> bool:
	if document == null or not _is_applied:
		return false
	if not bool(document.call("restore_layer_snapshot", _layer_dto, _content_ids_by_frame, _content_dtos, original_index)):
		return false
	_is_applied = false
	return true
