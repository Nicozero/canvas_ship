extends "res://editor_v2/commands/editor_command.gd"
## Reversible mounted-instance rotation, mirroring, and draw-order edit.

var instance_id: String = ""
var requested_rotation: int = 0
var requested_mirror_x: bool = false
var requested_z_order: String = "front"
var original_transform: Dictionary = {}
var next_transform: Dictionary = {}
var _captured_original: bool = false
var _is_applied: bool = false


func configure(target_instance_id: String, rotation: int, mirror_x: bool, z_order: String) -> bool:
	if _captured_original or _is_applied or target_instance_id.is_empty():
		return false
	if z_order != "back" and z_order != "front":
		return false
	instance_id = target_instance_id
	requested_rotation = posmod(rotation, 4)
	requested_mirror_x = mirror_x
	requested_z_order = z_order
	label = "Transform Mounted Component"
	return true


func apply(document: RefCounted) -> bool:
	if document == null or _is_applied or not bool(document.call("has_placed_slot", instance_id)):
		return false
	var current: Dictionary = document.call("get_placed_slot_transform", instance_id)
	if current.is_empty():
		return false
	var first_execution: bool = not _captured_original
	if first_execution:
		original_transform = current.duplicate(true)
		next_transform = {
			"rotation": requested_rotation,
			"mirror_x": requested_mirror_x,
			"z_order": requested_z_order,
		}
	elif current != original_transform:
		return false
	if current == next_transform:
		return false
	if not bool(document.call(
		"set_placed_slot_transform",
		instance_id,
		int(next_transform["rotation"]),
		bool(next_transform["mirror_x"]),
		str(next_transform["z_order"])
	)):
		return false
	if first_execution:
		_captured_original = true
	_is_applied = true
	return true


func undo(document: RefCounted) -> bool:
	if document == null or not _is_applied:
		return false
	var current: Dictionary = document.call("get_placed_slot_transform", instance_id)
	if current != next_transform:
		return false
	if not bool(document.call(
		"set_placed_slot_transform",
		instance_id,
		int(original_transform["rotation"]),
		bool(original_transform["mirror_x"]),
		str(original_transform["z_order"])
	)):
		return false
	_is_applied = false
	return true


func affects_rendering() -> bool:
	return true
