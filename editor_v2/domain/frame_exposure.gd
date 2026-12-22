extends RefCounted
## One ordered timeline exposure. Cel IDs point into AssetDocument.cel_contents.

var id: String = ""
var duration_ticks: int = 1
var cel_ids: Dictionary = {}

func load_dto(dto: Dictionary) -> bool:
	var next_id: String = str(dto.get("id", ""))
	var raw_cels: Variant = dto.get("cels", {})
	if next_id.is_empty() or typeof(raw_cels) != TYPE_DICTIONARY:
		return false
	var next_cels: Dictionary = {}
	for raw_layer_id in (raw_cels as Dictionary).keys():
		var layer_id: String = str(raw_layer_id)
		var content_id: String = str((raw_cels as Dictionary)[raw_layer_id])
		if layer_id.is_empty() or content_id.is_empty():
			return false
		next_cels[layer_id] = content_id
	id = next_id
	duration_ticks = clampi(int(dto.get("duration_ticks", 1)), 1, 24)
	cel_ids = next_cels
	return true

func get_cel_id(layer_id: String) -> String:
	return str(cel_ids.get(layer_id, ""))


## Frame timing is stored in integer ticks and bounded by the asset's supported range.
func set_duration_ticks(ticks: int) -> bool:
	var next_duration: int = clampi(ticks, 1, 24)
	if duration_ticks == next_duration:
		return false
	duration_ticks = next_duration
	return true

func set_cel_id(layer_id: String, content_id: String) -> bool:
	if layer_id.is_empty() or content_id.is_empty():
		return false
	cel_ids[layer_id] = content_id
	return true

func remove_layer(layer_id: String) -> bool:
	if not cel_ids.has(layer_id):
		return false
	cel_ids.erase(layer_id)
	return true

func to_dto() -> Dictionary:
	return {
		"id": id,
		"duration_ticks": duration_ticks,
		"cels": cel_ids.duplicate(true),
	}
