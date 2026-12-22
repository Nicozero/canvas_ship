extends "res://editor_v2/commands/editor_command.gd"
## Reversible integer-tick duration change for one stable frame ID.

var frame_id: String = ""
var next_duration_ticks: int = 1
var original_duration_ticks: int = 1
var _captured_original: bool = false
var _is_applied: bool = false


func configure(target_frame_id: String, duration_ticks: int) -> bool:
	if _captured_original or _is_applied or target_frame_id.is_empty():
		return false
	frame_id = target_frame_id
	next_duration_ticks = clampi(duration_ticks, 1, 24)
	label = "Set Frame Duration"
	return true


func apply(document: RefCounted) -> bool:
	if document == null or _is_applied:
		return false
	var current_duration: int = int(document.call("get_frame_duration", frame_id))
	if current_duration <= 0:
		return false
	var first_execution: bool = not _captured_original
	if first_execution:
		if current_duration == next_duration_ticks:
			return false
		original_duration_ticks = current_duration
	elif current_duration != original_duration_ticks:
		return false
	if not bool(document.call("set_frame_duration", frame_id, next_duration_ticks)):
		return false
	if first_execution:
		_captured_original = true
	_is_applied = true
	return true


func undo(document: RefCounted) -> bool:
	if document == null or not _is_applied:
		return false
	if int(document.call("get_frame_duration", frame_id)) != next_duration_ticks:
		return false
	if not bool(document.call("set_frame_duration", frame_id, original_duration_ticks)):
		return false
	_is_applied = false
	return true


## Reports whether undo/redo must invalidate the current composite preview.
func affects_rendering() -> bool:
	return false
