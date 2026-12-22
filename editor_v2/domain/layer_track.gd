extends RefCounted
## Persistent timeline track metadata. Selection and visibility in the UI are session/view state.

var id: String = ""
var name: String = "Layer"
var visible: bool = true
var locked: bool = false
var opacity: float = 1.0
var blend_mode: String = "normal"

func load_dto(dto: Dictionary) -> bool:
	var next_id: String = str(dto.get("id", ""))
	if next_id.is_empty():
		return false
	id = next_id
	name = str(dto.get("name", "Layer")).strip_edges().left(48)
	if name.is_empty():
		name = "Layer"
	visible = bool(dto.get("visible", true))
	locked = bool(dto.get("locked", false))
	opacity = clampf(float(dto.get("opacity", 1.0)), 0.0, 1.0)
	var requested_blend_mode: String = str(dto.get("blend_mode", "normal"))
	blend_mode = requested_blend_mode if requested_blend_mode in ["normal", "multiply", "screen", "add"] else "normal"
	return true

func to_dto() -> Dictionary:
	return {
		"id": id,
		"name": name,
		"visible": visible,
		"locked": locked,
		"opacity": opacity,
		"blend_mode": blend_mode,
	}
