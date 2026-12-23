class_name PixelSelection
extends RefCounted
## Stores a per-pixel selection mask for one active cel.
##
## The mask is transient editor state: it is not serialized into the asset and
## does not mutate cel pixels. Rectangles use half-open bounds (left/top
## included, right/bottom excluded), matching Rect2i and Image region APIs.
## This keeps the selection model reusable for rectangular, lasso, and
## color-based selection tools without coupling it to canvas input handling.

const MODE_REPLACE: String = "replace"
const MODE_ADD: String = "add"
const MODE_SUBTRACT: String = "subtract"
const MODE_INTERSECT: String = "intersect"

var width: int = 0
var height: int = 0
var _mask: PackedByteArray = PackedByteArray()
var _bounds: Rect2i = Rect2i()
var _selected_count: int = 0


## Resizes the mask and clears it when the target cel dimensions change.
func configure(canvas_width: int, canvas_height: int) -> void:
	var safe_width: int = maxi(0, canvas_width)
	var safe_height: int = maxi(0, canvas_height)
	if width == safe_width and height == safe_height and _mask.size() == safe_width * safe_height:
		return
	width = safe_width
	height = safe_height
	_mask.resize(width * height)
	_mask.fill(0)
	_bounds = Rect2i()
	_selected_count = 0


## Clears the current selection. Returns true only when pixels were selected.
func clear() -> bool:
	if _selected_count == 0:
		return false
	_mask.fill(0)
	_bounds = Rect2i()
	_selected_count = 0
	return true


## Replaces, adds, subtracts, or intersects a rectangle with the current mask.
## Input coordinates are normalized and clipped to the canvas dimensions.
func select_rect(rect: Rect2i, mode: String = MODE_REPLACE) -> bool:
	if width <= 0 or height <= 0:
		return false
	if not [MODE_REPLACE, MODE_ADD, MODE_SUBTRACT, MODE_INTERSECT].has(mode):
		return false

	var raw_end: Vector2i = rect.position + rect.size
	var left: int = clampi(mini(rect.position.x, raw_end.x), 0, width)
	var top: int = clampi(mini(rect.position.y, raw_end.y), 0, height)
	var right: int = clampi(maxi(rect.position.x, raw_end.x), 0, width)
	var bottom: int = clampi(maxi(rect.position.y, raw_end.y), 0, height)
	var has_area: bool = right > left and bottom > top
	var changed: bool = false

	for y in range(height):
		for x in range(width):
			var index: int = y * width + x
			var was_selected: bool = _mask[index] != 0
			var inside_rect: bool = has_area and x >= left and x < right and y >= top and y < bottom
			var should_select: bool = false
			match mode:
				MODE_REPLACE:
					should_select = inside_rect
				MODE_ADD:
					should_select = was_selected or inside_rect
				MODE_SUBTRACT:
					should_select = was_selected and not inside_rect
				MODE_INTERSECT:
					should_select = was_selected and inside_rect
			if should_select == was_selected:
				continue
			_mask[index] = 1 if should_select else 0
			_selected_count += 1 if should_select else -1
			changed = true

	if changed:
		_recalculate_bounds()
	return changed


## Selects the complete canvas.
func select_all() -> bool:
	return select_rect(Rect2i(0, 0, width, height), MODE_REPLACE)


## Inverts the mask within the canvas bounds.
func invert() -> bool:
	if width <= 0 or height <= 0:
		return false
	for index in range(_mask.size()):
		_mask[index] = 0 if _mask[index] != 0 else 1
	_selected_count = _mask.size() - _selected_count
	_recalculate_bounds()
	return true


## Returns whether a canvas coordinate is part of the selection.
func contains(x: int, y: int) -> bool:
	if x < 0 or x >= width or y < 0 or y >= height:
		return false
	return _mask[y * width + x] != 0


func is_empty() -> bool:
	return _selected_count == 0


func get_selected_count() -> int:
	return _selected_count


## Returns the smallest half-open rectangle containing all selected pixels.
func get_bounds() -> Rect2i:
	return _bounds


## Returns an isolated copy so callers cannot mutate the selection accidentally.
func get_mask_copy() -> PackedByteArray:
	return _mask.duplicate()


func _recalculate_bounds() -> void:
	if _selected_count == 0:
		_bounds = Rect2i()
		return
	var min_x: int = width
	var min_y: int = height
	var max_x: int = -1
	var max_y: int = -1
	for y in range(height):
		for x in range(width):
			if _mask[y * width + x] == 0:
				continue
			min_x = mini(min_x, x)
			min_y = mini(min_y, y)
			max_x = maxi(max_x, x)
			max_y = maxi(max_y, y)
	_bounds = Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)
