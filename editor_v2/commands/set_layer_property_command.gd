extends "res://editor_v2/commands/editor_command.gd"
## Reversible edit to a layer's name, opacity, or blend mode, addressed by stable layer ID.

var layer_id: String = ""
var property_name: String = ""
var next_value: Variant
var original_value: Variant
var _captured_original: bool = false
var _is_applied: bool = false


func configure(target_layer_id: String, target_property: String, value: Variant) -> bool:
	if _captured_original or _is_applied or target_layer_id.is_empty():
		return false
	if target_property not in ["name", "opacity", "blend_mode"]:
		return false
	match target_property:
		"name":
			var normalized_name: String = str(value).strip_edges()
			if normalized_name.is_empty() or normalized_name.length() > 48:
				return false
			next_value = normalized_name
			label = "Rename Layer"
		"opacity":
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
				return false
			var requested_opacity: float = float(value)
			if not is_finite(requested_opacity):
				return false
			next_value = clampf(requested_opacity, 0.0, 1.0)
			label = "Set Layer Opacity"
		"blend_mode":
			var requested_mode: String = str(value)
			if requested_mode not in ["normal", "multiply", "screen", "add"]:
				return false
			next_value = requested_mode
			label = "Set Layer Blend Mode"
	layer_id = target_layer_id
	property_name = target_property
	return true


func apply(document: RefCounted) -> bool:
	if document == null or _is_applied:
		return false
	var current_value: Variant = document.call("get_layer_property", layer_id, property_name)
	if current_value == null:
		return false
	var first_execution: bool = not _captured_original
	if first_execution:
		if current_value == next_value:
			return false
		original_value = current_value
	elif current_value != original_value:
		return false
	if not bool(document.call("set_layer_property", layer_id, property_name, next_value)):
		return false
	if first_execution:
		_captured_original = true
	_is_applied = true
	return true


func undo(document: RefCounted) -> bool:
	if document == null or not _is_applied:
		return false
	var current_value: Variant = document.call("get_layer_property", layer_id, property_name)
	if current_value != next_value:
		return false
	if not bool(document.call("set_layer_property", layer_id, property_name, original_value)):
		return false
	_is_applied = false
	return true


## Reports whether undo/redo must invalidate the current composite preview.
func affects_rendering() -> bool:
	return property_name in ["opacity", "blend_mode"]
