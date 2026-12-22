extends "res://editor_v2/commands/editor_command.gd"
## Deletes a frame while retaining only the cel payloads that become orphaned.
## Undo restores those payloads and the original frame position.

var frame_id: String = ""
var _snapshot: Dictionary = {}
var _is_applied: bool = false


func configure(target_frame_id: String) -> bool:
	if _is_applied or target_frame_id.is_empty():
		return false
	frame_id = target_frame_id
	return true


func apply(document: RefCounted) -> bool:
	if document == null or _is_applied:
		return false
	var frame_index: int = int(document.call("find_frame_index", frame_id))
	if frame_index < 0:
		return false
	var next_snapshot: Dictionary = document.call("remove_frame_at", frame_index)
	if next_snapshot.is_empty():
		return false
	_snapshot = next_snapshot
	_is_applied = true
	return true


func undo(document: RefCounted) -> bool:
	if document == null or not _is_applied:
		return false
	if not bool(document.call("restore_removed_frame", _snapshot)):
		return false
	_is_applied = false
	return true
