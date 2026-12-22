extends "res://editor_v2/commands/editor_command.gd"
## Reversible creation of a persistent layer and one blank cel per existing frame.

var layer_dto: Dictionary = {}
var content_ids_by_frame: Array[String] = []
var insert_index: int = -1
var _is_applied: bool = false

func configure(next_layer_dto: Dictionary, content_ids: Array, index: int = -1) -> bool:
	if _is_applied or index < -1 or str(next_layer_dto.get("id", "")).is_empty() or content_ids.is_empty():
		return false
	var next_ids: Array[String] = []
	for raw_content_id in content_ids:
		var content_id: String = str(raw_content_id)
		if content_id.is_empty() or next_ids.has(content_id):
			return false
		next_ids.append(content_id)
	layer_dto = next_layer_dto.duplicate(true)
	content_ids_by_frame = next_ids
	insert_index = index
	label = "Add Layer"
	return true

func apply(document: RefCounted) -> bool:
	if document == null or _is_applied:
		return false
	if not bool(document.call("add_layer", layer_dto, content_ids_by_frame, insert_index)):
		return false
	_is_applied = true
	return true

func undo(document: RefCounted) -> bool:
	if document == null or not _is_applied:
		return false
	if not bool(document.call("remove_layer", str(layer_dto.get("id", "")))):
		return false
	_is_applied = false
	return true


## Reports whether undo/redo must invalidate the current composite preview.
func affects_rendering() -> bool:
	return false
