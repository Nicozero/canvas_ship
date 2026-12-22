extends "res://editor_v2/commands/editor_command.gd"
## One complete drawing stroke. Pixel changes are coalesced by frame/layer/coordinate,
## and the original values are captured once so the whole stroke is one undo entry.

var changes: Array[Dictionary] = []
var _captured_before: bool = false
var _is_applied: bool = false

func configure(pixel_changes: Array) -> bool:
	if _captured_before or pixel_changes.is_empty():
		return false
	var next_changes: Array[Dictionary] = []
	var change_indices: Dictionary = {}
	for raw_change in pixel_changes:
		if typeof(raw_change) != TYPE_DICTIONARY:
			return false
		var change: Dictionary = raw_change
		if not change.has("frame_index") or not change.has("layer_id") or not change.has("x") or not change.has("y") or not change.has("color"):
			return false
		var frame_index: int = int(change["frame_index"])
		var layer_id: String = str(change["layer_id"])
		if frame_index < 0 or layer_id.is_empty():
			return false
		var normalized: Dictionary = {
			"frame_index": frame_index,
			"layer_id": layer_id,
			"x": int(change["x"]),
			"y": int(change["y"]),
			"after": str(change["color"]),
		}
		var key: String = _pixel_key(normalized)
		if change_indices.has(key):
			var existing_index: int = int(change_indices[key])
			next_changes[existing_index]["after"] = normalized["after"]
		else:
			change_indices[key] = next_changes.size()
			next_changes.append(normalized)
	changes = next_changes
	return not changes.is_empty()

func get_change_count() -> int:
	return changes.size()

func apply(document: RefCounted) -> bool:
	if document == null or changes.is_empty() or _is_applied:
		return false
	var first_execution: bool = not _captured_before
	if first_execution:
		# Validate and capture every before-value before mutating any pixel.
		for change in changes:
			if not bool(document.call("has_cel", int(change["frame_index"]), str(change["layer_id"]))):
				return false
			change["before"] = str(document.call(
				"get_pixel",
				int(change["frame_index"]),
				str(change["layer_id"]),
				int(change["x"]),
				int(change["y"])
			))
		_captured_before = true
	else:
		if not _matches_current_values(document, "before"):
			return false

	if not _apply_values(document, "after", "before"):
		if first_execution:
			_captured_before = false
			for change in changes:
				change.erase("before")
		return false
	_is_applied = true
	return true

func undo(document: RefCounted) -> bool:
	if document == null or not _is_applied or not _matches_current_values(document, "after"):
		return false
	if not _apply_values(document, "before", "after"):
		return false
	_is_applied = false
	return true

func _matches_current_values(document: RefCounted, expected_key: String) -> bool:
	for change in changes:
		if not bool(document.call("has_cel", int(change["frame_index"]), str(change["layer_id"]))):
			return false
		var current: String = str(document.call(
			"get_pixel",
			int(change["frame_index"]),
			str(change["layer_id"]),
			int(change["x"]),
			int(change["y"])
		))
		if current != str(change.get(expected_key, "")):
			return false
	return true

## Applies one side of the stroke. If a setter unexpectedly fails, prior writes are rolled back.
func _apply_values(document: RefCounted, target_key: String, rollback_key: String) -> bool:
	var applied_indices: Array[int] = []
	for index in range(changes.size()):
		var change: Dictionary = changes[index]
		var target_value: String = str(change.get(target_key, ""))
		var rollback_value: String = str(change.get(rollback_key, ""))
		if target_value == rollback_value:
			continue
		var success: bool = bool(document.call(
			"set_pixel",
			int(change["frame_index"]),
			str(change["layer_id"]),
			int(change["x"]),
			int(change["y"]),
			target_value
		))
		if not success:
			for applied_position in range(applied_indices.size() - 1, -1, -1):
				var rollback_change: Dictionary = changes[applied_indices[applied_position]]
				document.call(
					"set_pixel",
					int(rollback_change["frame_index"]),
					str(rollback_change["layer_id"]),
					int(rollback_change["x"]),
					int(rollback_change["y"]),
					str(rollback_change[rollback_key])
				)
			return false
		applied_indices.append(index)
	return not applied_indices.is_empty()

func _pixel_key(change: Dictionary) -> String:
	return "%d|%s|%d|%d" % [
		int(change["frame_index"]),
		str(change["layer_id"]),
		int(change["x"]),
		int(change["y"]),
	]
