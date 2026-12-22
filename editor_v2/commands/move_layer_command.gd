extends "res://editor_v2/commands/editor_command.gd"
## Reorders a layer by stable ID while keeping frame cel maps keyed to the same ID.

var layer_id: String = ""
var target_index: int = -1
var original_index: int = -1
var _captured_original: bool = false
var _is_applied: bool = false


func configure(target_layer_id: String, destination_index: int) -> bool:
	if _captured_original or _is_applied or target_layer_id.is_empty() or destination_index < 0:
		return false
	layer_id = target_layer_id
	target_index = destination_index
	label = "Move Layer"
	return true


func apply(document: RefCounted) -> bool:
	if document == null or _is_applied:
		return false
	var current_index: int = int(document.call("get_layer_index", layer_id))
	if current_index < 0 or target_index >= (document.get("layers") as Array).size():
		return false
	if not _captured_original:
		if current_index == target_index:
			return false
		original_index = current_index
	elif current_index != original_index:
		return false
	if not bool(document.call("move_layer", layer_id, target_index)):
		return false
	_captured_original = true
	_is_applied = true
	return true


func undo(document: RefCounted) -> bool:
	if document == null or not _is_applied:
		return false
	if not bool(document.call("move_layer", layer_id, original_index)):
		return false
	_is_applied = false
	return true
