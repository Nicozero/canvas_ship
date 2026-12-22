extends "res://editor_v2/commands/editor_command.gd"
## Reversible change to a layer's visibility or edit lock. Cel IDs and pixel data are untouched.

var layer_id: String = ""
var flag_name: String = ""
var next_value: bool = false
var original_value: bool = false
var _captured_original: bool = false
var _is_applied: bool = false


func configure(target_layer_id: String, target_flag: String, value: bool) -> bool:
	if _captured_original or _is_applied:
		return false
	if target_layer_id.is_empty() or target_flag not in ["visible", "locked"]:
		return false
	layer_id = target_layer_id
	flag_name = target_flag
	next_value = value
	label = "Set Layer Visible" if flag_name == "visible" else "Set Layer Lock"
	return true


func apply(document: RefCounted) -> bool:
	if document == null or _is_applied:
		return false
	var current_value: bool = bool(document.call("get_layer_flag", layer_id, flag_name))
	var first_execution: bool = not _captured_original
	if first_execution:
		if current_value == next_value:
			return false
		original_value = current_value
	elif current_value != original_value:
		return false
	if not bool(document.call("set_layer_flag", layer_id, flag_name, next_value)):
		return false
	if first_execution:
		_captured_original = true
	_is_applied = true
	return true


func undo(document: RefCounted) -> bool:
	if document == null or not _is_applied:
		return false
	if bool(document.call("get_layer_flag", layer_id, flag_name)) != next_value:
		return false
	if not bool(document.call("set_layer_flag", layer_id, flag_name, original_value)):
		return false
	_is_applied = false
	return true


## Reports whether undo/redo must invalidate the current composite preview.
func affects_rendering() -> bool:
	return flag_name == "visible"
