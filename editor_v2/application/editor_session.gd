extends RefCounted
## Transient editor interaction state. Nothing in this class is serialized into ProjectDocument.

signal changed

var project: RefCounted
var active_profile_id: String = ""
var active_frame_id: String = ""
var active_layer_id: String = ""
var selected_instance_id: String = ""
var active_tool: String = "brush"
var active_color: String = "#ffffff"
var zoom: float = 1.0
var pan: Vector2 = Vector2.ZERO
var is_playing: bool = false
var onion_skin_enabled: bool = false
var grid_enabled: bool = false
var gesture_owner: String = ""


func bind_project(next_project: RefCounted) -> bool:
	if next_project == null:
		return false
	var errors: Array = next_project.call("validate")
	if not errors.is_empty():
		return false
	project = next_project
	active_profile_id = str(project.get("active_profile_id"))
	_reset_profile_selection()
	active_tool = "brush"
	active_color = "#ffffff"
	zoom = 1.0
	pan = Vector2.ZERO
	is_playing = false
	onion_skin_enabled = false
	grid_enabled = false
	gesture_owner = ""
	selected_instance_id = ""
	changed.emit()
	return get_active_asset() != null


func get_active_asset() -> RefCounted:
	if project == null:
		return null
	return project.call("get_profile", active_profile_id) as RefCounted


func select_profile(profile_id: String) -> bool:
	if project == null or project.call("get_profile", profile_id) == null:
		return false
	if active_profile_id == profile_id:
		return true
	active_profile_id = profile_id
	is_playing = false
	selected_instance_id = ""
	_reset_profile_selection()
	changed.emit()
	return true


func select_frame(frame_id: String) -> bool:
	var asset: RefCounted = get_active_asset()
	if asset == null or frame_id.is_empty():
		return false
	for frame in (asset.get("frames") as Array):
		if str((frame as Object).get("id")) == frame_id:
			if active_frame_id != frame_id or is_playing:
				is_playing = false
				active_frame_id = frame_id
				changed.emit()
			return true
	return false


func select_layer(layer_id: String) -> bool:
	var asset: RefCounted = get_active_asset()
	if asset == null or layer_id.is_empty():
		return false
	for layer in (asset.get("layers") as Array):
		if str((layer as Object).get("id")) == layer_id:
			if active_layer_id != layer_id or is_playing:
				is_playing = false
				active_layer_id = layer_id
				changed.emit()
			return true
	return false


func select_instance(instance_id: String) -> bool:
	var asset: RefCounted = get_active_asset()
	if asset == null:
		return false
	if instance_id.is_empty():
		selected_instance_id = ""
		changed.emit()
		return true
	for raw_slot in (asset.get("placed_slots") as Array):
		if typeof(raw_slot) == TYPE_DICTIONARY and str((raw_slot as Dictionary).get("id", "")) == instance_id:
			selected_instance_id = instance_id
			changed.emit()
			return true
	return false


func set_tool(tool_id: String) -> bool:
	if tool_id.is_empty():
		return false
	if active_tool == tool_id:
		if is_playing:
			is_playing = false
			changed.emit()
		return true
	is_playing = false
	active_tool = tool_id
	changed.emit()
	return true


## Active color is transient session state; it is not serialized into the project document.
func set_active_color(hex_color: String) -> bool:
	if hex_color.is_empty():
		return false
	if active_color == hex_color:
		if is_playing:
			is_playing = false
			changed.emit()
		return true
	is_playing = false
	active_color = hex_color
	changed.emit()
	return true


func set_zoom(value: float) -> void:
	var next_zoom: float = clampf(value, 0.25, 16.0)
	if is_equal_approx(zoom, next_zoom):
		return
	zoom = next_zoom
	changed.emit()


func set_pan(value: Vector2) -> void:
	if pan.is_equal_approx(value):
		return
	pan = value
	changed.emit()


func set_view(next_zoom: float, next_pan: Vector2) -> void:
	var clamped_zoom: float = clampf(next_zoom, 0.25, 16.0)
	if is_equal_approx(zoom, clamped_zoom) and pan.is_equal_approx(next_pan):
		return
	zoom = clamped_zoom
	pan = next_pan
	changed.emit()


func set_grid_enabled(value: bool) -> void:
	if grid_enabled == value:
		return
	grid_enabled = value
	changed.emit()


func set_playing(value: bool) -> void:
	if is_playing == value:
		return
	is_playing = value
	changed.emit()


func set_onion_skin_enabled(value: bool) -> void:
	if onion_skin_enabled == value:
		return
	onion_skin_enabled = value
	changed.emit()


## A single gesture owner prevents canvas, timeline, and popup handlers consuming one pointer.
func begin_gesture(owner: String) -> bool:
	if owner.is_empty() or not gesture_owner.is_empty():
		return false
	is_playing = false
	gesture_owner = owner
	changed.emit()
	return true


func end_gesture(owner: String) -> bool:
	if owner.is_empty() or gesture_owner != owner:
		return false
	gesture_owner = ""
	changed.emit()
	return true


func step_frame(delta: int) -> bool:
	var asset: RefCounted = get_active_asset()
	if asset == null or delta == 0:
		return false
	var frames: Array = asset.get("frames")
	if frames.is_empty():
		return false
	var current_index: int = get_active_frame_index()
	var next_index: int = posmod(current_index + delta, frames.size())
	active_frame_id = str((frames[next_index] as Object).get("id"))
	changed.emit()
	return true


func get_active_frame_index() -> int:
	var asset: RefCounted = get_active_asset()
	if asset == null:
		return -1
	var frames: Array = asset.get("frames")
	for index in range(frames.size()):
		if str((frames[index] as Object).get("id")) == active_frame_id:
			return index
	return -1


func is_active_layer_locked() -> bool:
	var asset: RefCounted = get_active_asset()
	if asset == null:
		return true
	for layer in (asset.get("layers") as Array):
		if str((layer as Object).get("id")) == active_layer_id:
			return bool((layer as Object).get("locked"))
	return true


func get_session_snapshot() -> Dictionary:
	return {
		"active_profile_id": active_profile_id,
		"active_frame_id": active_frame_id,
		"active_layer_id": active_layer_id,
		"selected_instance_id": selected_instance_id,
		"active_tool": active_tool,
		"active_color": active_color,
		"zoom": zoom,
		"pan": pan,
		"is_playing": is_playing,
		"onion_skin_enabled": onion_skin_enabled,
		"grid_enabled": grid_enabled,
		"gesture_owner": gesture_owner,
	}


func _reset_profile_selection() -> void:
	active_frame_id = ""
	active_layer_id = ""
	var asset: RefCounted = get_active_asset()
	if asset == null:
		return
	var frames: Array = asset.get("frames")
	var layers: Array = asset.get("layers")
	if not frames.is_empty():
		active_frame_id = str((frames[0] as Object).get("id"))
	if not layers.is_empty():
		active_layer_id = str((layers[0] as Object).get("id"))
