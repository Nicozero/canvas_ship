extends "res://editor_v2/commands/editor_command.gd"
## Reversible placement-origin edit addressed by a mounted instance's stable ID.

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
	var current_position: Vector2i = document.call("get_placed_slot_position", instance_id)
	if current_position.x < 0 or current_position.y < 0:
		return false
	var first_execution: bool = not _captured_original
	if first_execution:
		original_position = current_position
	elif current_position != original_position:
		return false
	if first_execution:
		var max_x: int = maxi(0, int(document.get("width")) - 1)
		var max_y: int = maxi(0, int(document.get("height")) - 1)
		next_position = Vector2i(
			clampi(requested_position.x, 0, max_x),
			clampi(requested_position.y, 0, max_y)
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
