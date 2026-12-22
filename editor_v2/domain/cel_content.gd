extends RefCounted
## Owns one pixel payload shared by any number of frame exposures.
## The stable ID lives on the content object; exposures store only that ID.

var id: String = ""
var pixels: Dictionary = {}

func configure(content_id: String, source_pixels: Dictionary) -> bool:
	if content_id.is_empty():
		return false
	id = content_id
	pixels = source_pixels.duplicate(true)
	return true

func get_pixel(x: int, y: int) -> String:
	return str(pixels.get("%d,%d" % [x, y], ""))

func set_pixel(x: int, y: int, color_hex: String) -> void:
	var key: String = "%d,%d" % [x, y]
	if color_hex.is_empty():
		pixels.erase(key)
	else:
		pixels[key] = color_hex

func duplicate_with_id(new_id: String) -> RefCounted:
	if new_id.is_empty():
		return null
	var copy: Object = get_script().new()
	copy.set("id", new_id)
	copy.set("pixels", pixels.duplicate(true))
	return copy as RefCounted

func to_dto() -> Dictionary:
	return pixels.duplicate(true)
