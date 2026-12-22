extends "res://editor_v2/commands/editor_command.gd"
## Detaches one frame/layer exposure from shared cel content.
## Undo restores the original stable content ID and prunes the detached copy if orphaned.

var frame_index: int = -1
var layer_id: String = ""
var new_content_id: String = ""
var original_content_id: String = ""
var _captured_original: bool = false
var _is_applied: bool = false


func configure(target_frame_index: int, target_layer_id: String, detached_content_id: String) -> bool:
	if _captured_original or _is_applied:
		return false
	if target_frame_index < 0 or target_layer_id.is_empty() or detached_content_id.is_empty():
		return false
	frame_index = target_frame_index
	layer_id = target_layer_id
	new_content_id = detached_content_id
	label = "Make Cel Unique"
	return true


func apply(document: RefCounted) -> bool:
	if document == null or _is_applied:
		return false
	var current_content_id: String = str(document.call("get_cel_content_id", frame_index, layer_id))
	var first_execution: bool = not _captured_original
	if first_execution:
		if current_content_id.is_empty() or int(document.call("get_cel_reference_count", frame_index, layer_id)) <= 1:
			return false
		if (document.get("cel_contents") as Dictionary).has(new_content_id):
			return false
	elif current_content_id != original_content_id:
		return false

	if not bool(document.call("make_cel_unique", frame_index, layer_id, new_content_id)):
		return false
	if first_execution:
		original_content_id = current_content_id
		_captured_original = true
	_is_applied = true
	return true


func undo(document: RefCounted) -> bool:
	if document == null or not _is_applied:
		return false
	if str(document.call("get_cel_content_id", frame_index, layer_id)) != new_content_id:
		return false
	if not bool(document.call("set_cel_content_id", frame_index, layer_id, original_content_id)):
		return false
	_is_applied = false
	return true


## Reports whether undo/redo must invalidate the current composite preview.
func affects_rendering() -> bool:
	return false
