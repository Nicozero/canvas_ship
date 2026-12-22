extends "res://editor_v2/commands/editor_command.gd"
## Reversible creation of a blank timeline exposure with independent empty cels.

var frame_id: String = ""
var content_ids_by_layer: Dictionary = {}
var insert_index: int = -1
var duration_ticks: int = 1
var _is_applied: bool = false

func configure(next_frame_id: String, content_ids: Dictionary, index: int = -1, duration: int = 1) -> bool:
	if _is_applied or next_frame_id.is_empty() or content_ids.is_empty() or index < -1:
		return false
	var seen_ids: Dictionary = {}
	for layer_id_variant in content_ids.keys():
		var layer_id: String = str(layer_id_variant)
		var content_id: String = str(content_ids[layer_id_variant])
		if layer_id.is_empty() or content_id.is_empty() or seen_ids.has(content_id):
			return false
		seen_ids[content_id] = true
	frame_id = next_frame_id
	content_ids_by_layer = content_ids.duplicate(true)
	insert_index = index
	duration_ticks = clampi(duration, 1, 24)
	label = "Add Frame"
	return true

func apply(document: RefCounted) -> bool:
	if document == null or _is_applied:
		return false
	if not bool(document.call("add_empty_frame", frame_id, content_ids_by_layer, insert_index, duration_ticks)):
		return false
	_is_applied = true
	return true

func undo(document: RefCounted) -> bool:
	if document == null or not _is_applied:
		return false
	if not bool(document.call("remove_frame", frame_id)):
		return false
	_is_applied = false
	return true
