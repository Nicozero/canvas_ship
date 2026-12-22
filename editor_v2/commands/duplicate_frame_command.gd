extends "res://editor_v2/commands/editor_command.gd"
## Duplicates one exposure by stable ID while intentionally sharing its cel IDs.

var source_frame_id: String = ""
var duplicate_frame_id: String = ""
var insert_index: int = -1
var _captured_insert_index: bool = false
var _is_applied: bool = false


func configure(source_id: String, duplicate_id: String, index: int = -1) -> bool:
	if _captured_insert_index or _is_applied or source_id.is_empty() or duplicate_id.is_empty() or index < -1:
		return false
	source_frame_id = source_id
	duplicate_frame_id = duplicate_id
	insert_index = index
	label = "Duplicate Frame"
	return true


func apply(document: RefCounted) -> bool:
	if document == null or _is_applied:
		return false
	var source_index: int = int(document.call("get_frame_index", source_frame_id))
	if source_index < 0:
		return false
	if not _captured_insert_index:
		if insert_index < 0:
			insert_index = source_index + 1
	elif int(document.call("get_frame_index", duplicate_frame_id)) >= 0:
		return false
	if not bool(document.call("duplicate_frame", source_frame_id, duplicate_frame_id, insert_index)):
		return false
	_captured_insert_index = true
	_is_applied = true
	return true


func undo(document: RefCounted) -> bool:
	if document == null or not _is_applied:
		return false
	if not bool(document.call("remove_frame", duplicate_frame_id)):
		return false
	_is_applied = false
	return true


## Reports whether undo/redo must invalidate the current composite preview.
func affects_rendering() -> bool:
	return false
