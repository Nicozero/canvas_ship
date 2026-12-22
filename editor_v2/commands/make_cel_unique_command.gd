extends "res://editor_v2/commands/editor_command.gd"
## Detaches one exposure from shared cel content. Undo reconnects the original ID;
## the document prunes the detached payload only after its final reference is removed.

var frame_id: String = ""
var layer_id: String = ""
var new_content_id: String = ""
var _original_content_id: String = ""
var _is_applied: bool = false


func configure(target_frame_id: String, target_layer_id: String, unique_content_id: String) -> bool:
	if _is_applied or target_frame_id.is_empty() or target_layer_id.is_empty() or unique_content_id.is_empty():
		return false
	frame_id = target_frame_id
	layer_id = target_layer_id
	new_content_id = unique_content_id
	return true


func apply(document: RefCounted) -> bool:
	if document == null or _is_applied:
		return false
	var frame_index: int = int(document.call("find_frame_index", frame_id))
	if frame_index < 0:
		return false
	var current_content_id: String = str(document.call("get_cel_content_id", frame_index, layer_id))
	if current_content_id.is_empty():
		return false
	if _original_content_id.is_empty():
		_original_content_id = current_content_id
	elif current_content_id != _original_content_id:
		return false
	if not bool(document.call("make_cel_unique", frame_index, layer_id, new_content_id)):
		return false
	_is_applied = true
	return true


func undo(document: RefCounted) -> bool:
	if document == null or not _is_applied:
		return false
	var frame_index: int = int(document.call("find_frame_index", frame_id))
	if frame_index < 0:
		return false
	if str(document.call("get_cel_content_id", frame_index, layer_id)) != new_content_id:
		return false
	if not bool(document.call("set_cel_reference", frame_index, layer_id, _original_content_id)):
		return false
	_is_applied = false
	return true
