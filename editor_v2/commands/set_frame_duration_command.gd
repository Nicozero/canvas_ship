extends "res://editor_v2/commands/editor_command.gd"
## Changes one frame's exposure duration and records the exact prior value.

var frame_id: String = ""
var duration_ticks: int = 1
var _before_duration: int = -1
var _is_applied: bool = false


func configure(target_frame_id: String, new_duration: int) -> bool:
	if _is_applied or target_frame_id.is_empty() or new_duration < 1 or new_duration > 24:
		return false
	frame_id = target_frame_id
	duration_ticks = new_duration
	return true


func apply(document: RefCounted) -> bool:
	if document == null or _is_applied:
		return false
	var frame_index: int = int(document.call("find_frame_index", frame_id))
	if frame_index < 0:
		return false
	var frames: Array = document.get("frames")
	var exposure: RefCounted = frames[frame_index] as RefCounted
	var current_duration: int = int(exposure.get("duration_ticks"))
	if _before_duration < 0:
		_before_duration = current_duration
	elif current_duration != _before_duration:
		return false
	if not bool(document.call("set_frame_duration", frame_index, duration_ticks)):
		return false
	_is_applied = true
	return true


func undo(document: RefCounted) -> bool:
	if document == null or not _is_applied:
		return false
	var frame_index: int = int(document.call("find_frame_index", frame_id))
	if frame_index < 0:
		return false
	var frames: Array = document.get("frames")
	var exposure: RefCounted = frames[frame_index] as RefCounted
	if int(exposure.get("duration_ticks")) != duration_ticks:
		return false
	if not bool(document.call("set_frame_duration", frame_index, _before_duration)):
		return false
	_is_applied = false
	return true
