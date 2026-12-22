extends "res://editor_v2/commands/editor_command.gd"
## Reversible ship-local anchor-position edit addressed by a mounted instance's stable ID.

var instance_id: String = ""
var requested_position: Vector2i = Vector2i.ZERO
var original_position: Vector2i = Vector2i(-1, -1)
var next_position: Vector2i = Vector2i(-1, -1)
var _captured_original: bool = false
var _is_applied: bool = false


func configure(target_instance_id: String, position: Vector2i) -> bool:
	if _captured_original or _is_applied or target_instance_id.is_empty():
		return false
	instance_id = target_instance_id
	requested_position = position
	label = "Move Mounted Component"
	return true


func apply(document: RefCounted) -> bool:
	if document == null or _is_applied:
		return false
	if not bool(document.call("has_placed_slot", instance_id)):
		return false
	var current_position: Vector2i = document.call("get_placed_slot_position", instance_id)
	var first_execution: bool = not _captured_original
	if first_execution:
		original_position = current_position
	elif current_position != original_position:
		return false
	if first_execution:
		next_position = Vector2i(
			clampi(requested_position.x, -4096, 4096),
			clampi(requested_position.y, -4096, 4096)
		)
	if current_position == next_position:
		return false
	if not bool(document.call("set_placed_slot_position", instance_id, next_position)):
		return false
	if first_execution:
		_captured_original = true
	_is_applied = true
	return true


func undo(document: RefCounted) -> bool:
	if document == null or not _is_applied:
		return false
	var current_position: Vector2i = document.call("get_placed_slot_position", instance_id)
	if current_position != next_position:
		return false
	if not bool(document.call("set_placed_slot_position", instance_id, original_position)):
		return false
	_is_applied = false
	return true


func affects_rendering() -> bool:
	return true
