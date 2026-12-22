extends "res://editor_v2/commands/editor_command.gd"
## Inserts one blank frame. Its per-layer cel IDs are fixed at configuration time,
## so redo recreates the same exposure identities without copying pixel payloads.

var frame_index: int = -1
var frame_id: String = ""
var duration_ticks: int = 1
var cel_content_ids: Dictionary = {}
var _is_applied: bool = false


func configure(index: int, new_frame_id: String, duration: int, new_cel_content_ids: Dictionary) -> bool:
	if _is_applied or index < 0 or new_frame_id.is_empty() or duration < 1 or duration > 24:
		return false
	if new_cel_content_ids.is_empty():
		return false
	frame_index = index
	frame_id = new_frame_id
	duration_ticks = duration
	cel_content_ids = new_cel_content_ids.duplicate(true)
	return true


func apply(document: RefCounted) -> bool:
	if document == null or _is_applied:
		return false
	if not bool(document.call("insert_blank_frame", frame_index, frame_id, duration_ticks, cel_content_ids)):
		return false
	_is_applied = true
	return true


func undo(document: RefCounted) -> bool:
	if document == null or not _is_applied:
		return false
	var current_index: int = int(document.call("find_frame_index", frame_id))
	if current_index < 0:
		return false
	var snapshot: Dictionary = document.call("remove_frame_at", current_index)
	if snapshot.is_empty() or str((snapshot.get("frame", {}) as Dictionary).get("id", "")) != frame_id:
		return false
	_is_applied = false
	return true
