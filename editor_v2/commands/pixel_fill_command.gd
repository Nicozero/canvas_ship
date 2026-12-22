extends "res://editor_v2/commands/editor_command.gd"
## Reversible four-connected flood fill for one frame/layer exposure.
## The command snapshots the exact before-values once; redo reuses that region rather than
## recomputing it against potentially changed cel references.

var frame_index: int = -1
var layer_id: String = ""
var start_x: int = -1
var start_y: int = -1
var replacement_color: String = ""
var _changes: Array[Dictionary] = []
var _captured_before: bool = false
var _is_applied: bool = false


func configure(target_frame_index: int, target_layer_id: String, x: int, y: int, color_hex: String) -> bool:
	if _captured_before or _is_applied or target_frame_index < 0 or target_layer_id.is_empty():
		return false
	if x < 0 or y < 0 or color_hex.is_empty():
		return false
	frame_index = target_frame_index
	layer_id = target_layer_id
	start_x = x
	start_y = y
	replacement_color = color_hex
	label = "Fill Region"
	return true


func get_change_count() -> int:
	return _changes.size()


func apply(document: RefCounted) -> bool:
	if document == null or _is_applied:
		return false
	var first_execution: bool = not _captured_before
	if first_execution:
		if not _capture_region(document):
			return false
		_captured_before = true
	elif not _matches_current_values(document, "before"):
		return false

	if not _apply_values(document, "after", "before"):
		if first_execution:
			_changes.clear()
			_captured_before = false
		return false
	_is_applied = true
	return true


func undo(document: RefCounted) -> bool:
	if document == null or not _is_applied:
		return false
	if not _matches_current_values(document, "after"):
		return false
	if not _apply_values(document, "before", "after"):
		return false
	_is_applied = false
	return true


## Discovers the full region before writing, using packed linear indices to limit allocations.
func _capture_region(document: RefCounted) -> bool:
	if not bool(document.call("has_cel", frame_index, layer_id)):
		return false
	var width: int = int(document.get("width"))
	var height: int = int(document.get("height"))
	if start_x >= width or start_y >= height or width <= 0 or height <= 0:
		return false

	var target_color: String = str(document.call("get_pixel", frame_index, layer_id, start_x, start_y))
	var target_lower: String = target_color.to_lower()
	if target_lower == replacement_color.to_lower():
		return false

	var start_index: int = start_y * width + start_x
	var queue: PackedInt32Array = PackedInt32Array([start_index])
	var region: PackedInt32Array = PackedInt32Array()
	var visited: PackedByteArray = PackedByteArray()
	visited.resize(width * height)
	visited[start_index] = 1
	var head: int = 0
	while head < queue.size():
		var index: int = queue[head]
		head += 1
		var x: int = index % width
		var y: int = index / width
		var current_color: String = str(document.call("get_pixel", frame_index, layer_id, x, y))
		if current_color.to_lower() != target_lower:
			continue
		region.append(index)
		if x + 1 < width:
			var right_index: int = index + 1
			if visited[right_index] == 0:
				visited[right_index] = 1
				queue.append(right_index)
		if x > 0:
			var left_index: int = index - 1
			if visited[left_index] == 0:
				visited[left_index] = 1
				queue.append(left_index)
		if y + 1 < height:
			var down_index: int = index + width
			if visited[down_index] == 0:
				visited[down_index] = 1
				queue.append(down_index)
		if y > 0:
			var up_index: int = index - width
			if visited[up_index] == 0:
				visited[up_index] = 1
				queue.append(up_index)

	for index in region:
		var pixel_x: int = index % width
		var pixel_y: int = index / width
		var before_color: String = str(document.call("get_pixel", frame_index, layer_id, pixel_x, pixel_y))
		_changes.append({
			"x": pixel_x,
			"y": pixel_y,
			"before": before_color,
			"after": replacement_color,
		})
	return not _changes.is_empty()


func _matches_current_values(document: RefCounted, expected_key: String) -> bool:
	if not bool(document.call("has_cel", frame_index, layer_id)):
		return false
	for change in _changes:
		var current_color: String = str(document.call(
			"get_pixel",
			frame_index,
			layer_id,
			int(change["x"]),
			int(change["y"])
		))
		if current_color != str(change.get(expected_key, "")):
			return false
	return true


## Applies one side of the snapshot; unexpected failures roll back every earlier write.
func _apply_values(document: RefCounted, target_key: String, rollback_key: String) -> bool:
	var applied_indices: Array[int] = []
	for index in range(_changes.size()):
		var change: Dictionary = _changes[index]
		var target_color: String = str(change.get(target_key, ""))
		var rollback_color: String = str(change.get(rollback_key, ""))
		if target_color == rollback_color:
			continue
		var success: bool = bool(document.call(
			"set_pixel",
			frame_index,
			layer_id,
			int(change["x"]),
			int(change["y"]),
			target_color
		))
		if not success:
			for applied_position in range(applied_indices.size() - 1, -1, -1):
				var rollback_change: Dictionary = _changes[applied_indices[applied_position]]
				document.call(
					"set_pixel",
					frame_index,
					layer_id,
					int(rollback_change["x"]),
					int(rollback_change["y"]),
					str(rollback_change[rollback_key])
				)
			return false
		applied_indices.append(index)
	return not applied_indices.is_empty()
