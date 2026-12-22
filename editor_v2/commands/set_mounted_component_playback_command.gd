extends "res://editor_v2/commands/editor_command.gd"
## Reversible mounted-instance playback mode and frame-offset edit.

var instance_id: String = ""
var requested_animation_mode: String = "sync"
var requested_frame_offset: int = 0
var original_playback: Dictionary = {}
var next_playback: Dictionary = {}
var _captured_original: bool = false
var _is_applied: bool = false


func configure(target_instance_id: String, animation_mode: String, frame_offset: int) -> bool:
	if _captured_original or _is_applied or target_instance_id.is_empty():
		return false
	if not ["sync", "hold", "reverse"].has(animation_mode):
		return false
	instance_id = target_instance_id
	requested_animation_mode = animation_mode
	requested_frame_offset = clampi(frame_offset, -4096, 4096)
	label = "Change Component Playback"
	return true


func apply(document: RefCounted) -> bool:
	if document == null or _is_applied or not bool(document.call("has_placed_slot", instance_id)):
		return false
	var current: Dictionary = document.call("get_placed_slot_playback", instance_id)
	if current.is_empty():
		return false
	var first_execution: bool = not _captured_original
	if first_execution:
		original_playback = current.duplicate(true)
		next_playback = {
			"animation_mode": requested_animation_mode,
			"frame_offset": requested_frame_offset,
		}
	elif current != original_playback:
		return false
	if current == next_playback:
		return false
	if not bool(document.call(
		"set_placed_slot_playback",
		instance_id,
		str(next_playback["animation_mode"]),
		int(next_playback["frame_offset"])
	)):
		return false
	if first_execution:
		_captured_original = true
	_is_applied = true
	return true


func undo(document: RefCounted) -> bool:
	if document == null or not _is_applied:
		return false
	var current: Dictionary = document.call("get_placed_slot_playback", instance_id)
	if current != next_playback:
		return false
	if not bool(document.call(
		"set_placed_slot_playback",
		instance_id,
		str(original_playback["animation_mode"]),
		int(original_playback["frame_offset"])
	)):
		return false
	_is_applied = false
	return true


func affects_rendering() -> bool:
	return true
