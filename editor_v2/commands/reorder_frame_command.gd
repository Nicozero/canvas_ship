extends "res://editor_v2/commands/editor_command.gd"
## Reorders a frame by stable ID. No frame or cel object is copied.

var frame_id: String = ""
var target_index: int = -1
var _before_index: int = -1
var _is_applied: bool = false


func configure(target_frame_id: String, destination_index: int) -> bool:
	if _is_applied or target_frame_id.is_empty() or destination_index < 0:
		return false
	frame_id = target_frame_id
	target_index = destination_index
	return true


func apply(document: RefCounted) -> bool:
	if document == null or _is_applied:
		return false
	var current_index: int = int(document.call("find_frame_index", frame_id))
	if current_index < 0:
		return false
	if _before_index < 0:
		_before_index = current_index
	elif current_index != _before_index:
		return false
	if not bool(document.call("reorder_frame", current_index, target_index)):
		return false
	_is_applied = true
	return true


func undo(document: RefCounted) -> bool:
	if document == null or not _is_applied:
		return false
	var current_index: int = int(document.call("find_frame_index", frame_id))
	if current_index != target_index:
		return false
	if not bool(document.call("reorder_frame", current_index, _before_index)):
		return false
	_is_applied = false
	return true
