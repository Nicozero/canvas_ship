extends "res://editor_v2/commands/editor_command.gd"
## Removes a frame while retaining a snapshot of every referenced cel payload for undo.

var frame_id: String = ""
var original_index: int = -1
var _frame_dto: Dictionary = {}
var _content_dtos: Dictionary = {}
var _captured_snapshot: bool = false
var _is_applied: bool = false


func configure(target_frame_id: String) -> bool:
	if _captured_snapshot or _is_applied or target_frame_id.is_empty():
		return false
	frame_id = target_frame_id
	label = "Remove Frame"
	return true


func apply(document: RefCounted) -> bool:
	if document == null or _is_applied:
		return false
	var frame_index: int = int(document.call("get_frame_index", frame_id))
	if frame_index < 0:
		return false
	if not _captured_snapshot:
		if (document.get("frames") as Array).size() <= 1:
			return false
		var frame: RefCounted = (document.get("frames") as Array)[frame_index] as RefCounted
		var frame_dto: Dictionary = frame.call("to_dto")
		var content_dtos: Dictionary = {}
		var cel_ids: Dictionary = frame.get("cel_ids")
		var cel_contents: Dictionary = document.get("cel_contents")
		for content_id_variant in cel_ids.values():
			var content_id: String = str(content_id_variant)
			if content_dtos.has(content_id):
				continue
			var content: RefCounted = cel_contents.get(content_id) as RefCounted
			if content == null:
				return false
			content_dtos[content_id] = content.call("to_dto")
		if not bool(document.call("remove_frame", frame_id)):
			return false
		original_index = frame_index
		_frame_dto = frame_dto
		_content_dtos = content_dtos
		_captured_snapshot = true
	else:
		if not bool(document.call("remove_frame", frame_id)):
			return false
	_is_applied = true
	return true


func undo(document: RefCounted) -> bool:
	if document == null or not _is_applied:
		return false
	if not bool(document.call("restore_frame_snapshot", _frame_dto, _content_dtos, original_index)):
		return false
	_is_applied = false
	return true
