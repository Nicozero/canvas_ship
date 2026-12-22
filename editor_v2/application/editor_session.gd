extends RefCounted
## Transient application state for the Editor v2 workspace.
## Owns active-document routing, selection, tool/viewport state, and per-document
## command histories. It never serializes UI state or mutates document data directly.

signal project_opened
signal project_closed
signal active_document_changed(document_key: String)
signal selection_changed(frame_id: String, layer_id: String)
signal document_changed(document_key: String, revision: int)
signal active_tool_changed(tool: StringName)
signal viewport_changed(zoom: float, pan_offset: Vector2)

const CommandHistoryScript = preload("res://editor_v2/commands/command_history.gd")

const DOCUMENT_PROFILE: String = "profile"
const DOCUMENT_LIBRARY: String = "library"
const DOCUMENT_OVERRIDE: String = "override"

var project: RefCounted
var active_profile_id: String = ""
var active_document_kind: String = DOCUMENT_PROFILE
var active_document_id: String = ""
var active_library_slot_type: String = ""
var active_override_instance_id: String = ""
var selected_frame_id: String = ""
var selected_layer_id: String = ""
var active_tool: StringName = &"brush"
var zoom: float = 1.0
var pan_offset: Vector2 = Vector2.ZERO

var _histories: Dictionary = {}
var _revisions: Dictionary = {}


## Opens a validated project graph and starts a fresh transient editing session.
func open_project(candidate: RefCounted) -> bool:
	if candidate == null or not (candidate.call("validate") as Array).is_empty():
		return false
	var profile_id: String = str(candidate.get("active_profile_id"))
	var profile: RefCounted = candidate.call("get_profile", profile_id) as RefCounted
	if profile == null:
		return false

	project = candidate
	_histories.clear()
	_revisions.clear()
	active_profile_id = profile_id
	active_document_kind = DOCUMENT_PROFILE
	active_document_id = profile_id
	active_library_slot_type = ""
	active_override_instance_id = ""
	selected_frame_id = ""
	selected_layer_id = ""
	active_tool = &"brush"
	zoom = 1.0
	pan_offset = Vector2.ZERO
	_reconcile_selection()
	project_opened.emit()
	active_document_changed.emit(get_active_document_key())
	selection_changed.emit(selected_frame_id, selected_layer_id)
	active_tool_changed.emit(active_tool)
	viewport_changed.emit(zoom, pan_offset)
	return true


func close_project() -> void:
	if project == null:
		return
	project = null
	active_profile_id = ""
	active_document_kind = DOCUMENT_PROFILE
	active_document_id = ""
	active_library_slot_type = ""
	active_override_instance_id = ""
	selected_frame_id = ""
	selected_layer_id = ""
	_histories.clear()
	_revisions.clear()
	project_closed.emit()
	active_document_changed.emit("")
	selection_changed.emit("", "")


func select_profile(profile_id: String) -> bool:
	if project == null or project.call("get_profile", profile_id) == null:
		return false
	project.set("active_profile_id", profile_id)
	return _activate_document(DOCUMENT_PROFILE, profile_id, "", profile_id, "")


func select_library_asset(slot_type: String, asset_id: String) -> bool:
	if project == null or project.call("get_library_asset", slot_type, asset_id) == null:
		return false
	return _activate_document(DOCUMENT_LIBRARY, asset_id, slot_type, active_profile_id, "")


func select_mounted_override(profile_id: String, instance_id: String) -> bool:
	if project == null or project.call("get_profile", profile_id) == null:
		return false
	var overrides: Dictionary = project.get("mounted_overrides")
	var profile_overrides: Dictionary = overrides.get(profile_id, {})
	if not profile_overrides.has(instance_id):
		return false
	project.set("active_profile_id", profile_id)
	return _activate_document(DOCUMENT_OVERRIDE, instance_id, "", profile_id, instance_id)


func return_to_active_profile() -> bool:
	if active_profile_id.is_empty():
		return false
	return select_profile(active_profile_id)


func get_active_document() -> RefCounted:
	if project == null:
		return null
	match active_document_kind:
		DOCUMENT_PROFILE:
			return project.call("get_profile", active_document_id) as RefCounted
		DOCUMENT_LIBRARY:
			return project.call("get_library_asset", active_library_slot_type, active_document_id) as RefCounted
		DOCUMENT_OVERRIDE:
			var overrides: Dictionary = project.get("mounted_overrides")
			var profile_overrides: Dictionary = overrides.get(active_profile_id, {})
			return profile_overrides.get(active_override_instance_id) as RefCounted
	return null


func get_active_document_key() -> String:
	if project == null:
		return ""
	match active_document_kind:
		DOCUMENT_PROFILE:
			return "profile:%s" % active_document_id
		DOCUMENT_LIBRARY:
			return "library:%s:%s" % [active_library_slot_type, active_document_id]
		DOCUMENT_OVERRIDE:
			return "override:%s:%s" % [active_profile_id, active_override_instance_id]
	return ""


func get_active_frame_index() -> int:
	var document: RefCounted = get_active_document()
	if document == null:
		return -1
	return int(document.call("find_frame_index", selected_frame_id))


func get_active_layer_index() -> int:
	var document: RefCounted = get_active_document()
	if document == null:
		return -1
	return int(document.call("find_layer_index", selected_layer_id))


func select_frame(frame_id: String) -> bool:
	var document: RefCounted = get_active_document()
	if document == null or int(document.call("find_frame_index", frame_id)) < 0:
		return false
	if selected_frame_id == frame_id:
		return false
	selected_frame_id = frame_id
	selection_changed.emit(selected_frame_id, selected_layer_id)
	return true


func select_layer(layer_id: String) -> bool:
	var document: RefCounted = get_active_document()
	if document == null or int(document.call("find_layer_index", layer_id)) < 0:
		return false
	if selected_layer_id == layer_id:
		return false
	selected_layer_id = layer_id
	selection_changed.emit(selected_frame_id, selected_layer_id)
	return true


func set_active_tool(tool: StringName) -> bool:
	if String(tool).is_empty() or active_tool == tool:
		return false
	active_tool = tool
	active_tool_changed.emit(active_tool)
	return true


## Stores transient viewport state. It is intentionally absent from ProjectDocument DTOs.
func set_viewport_state(next_zoom: float, next_pan_offset: Vector2) -> void:
	var clamped_zoom: float = clampf(next_zoom, 0.25, 32.0)
	if is_equal_approx(zoom, clamped_zoom) and pan_offset.is_equal_approx(next_pan_offset):
		return
	zoom = clamped_zoom
	pan_offset = next_pan_offset
	viewport_changed.emit(zoom, pan_offset)


func get_active_revision() -> int:
	return int(_revisions.get(get_active_document_key(), 0))


func get_active_history() -> RefCounted:
	var document_key: String = get_active_document_key()
	if document_key.is_empty():
		return null
	if not _histories.has(document_key):
		_histories[document_key] = CommandHistoryScript.new()
	return _histories[document_key] as RefCounted


## Executes one atomic command against the active document.
func execute_command(command: RefCounted) -> bool:
	var document: RefCounted = get_active_document()
	var history: RefCounted = get_active_history()
	if document == null or history == null or command == null:
		return false
	if not bool(history.call("execute", command, document)):
		return false
	_reconcile_selection()
	_publish_document_change()
	return true


func undo() -> bool:
	var document: RefCounted = get_active_document()
	var history: RefCounted = get_active_history()
	if document == null or history == null or not bool(history.call("undo", document)):
		return false
	_reconcile_selection()
	_publish_document_change()
	return true


func redo() -> bool:
	var document: RefCounted = get_active_document()
	var history: RefCounted = get_active_history()
	if document == null or history == null or not bool(history.call("redo", document)):
		return false
	_reconcile_selection()
	_publish_document_change()
	return true


func _activate_document(kind: String, document_id: String, slot_type: String, profile_id: String, instance_id: String) -> bool:
	var previous_state: Dictionary = {
		"kind": active_document_kind,
		"document_id": active_document_id,
		"slot_type": active_library_slot_type,
		"profile_id": active_profile_id,
		"instance_id": active_override_instance_id,
	}
	active_document_kind = kind
	active_document_id = document_id
	active_library_slot_type = slot_type
	active_profile_id = profile_id
	active_override_instance_id = instance_id
	if get_active_document() == null:
		active_document_kind = str(previous_state["kind"])
		active_document_id = str(previous_state["document_id"])
		active_library_slot_type = str(previous_state["slot_type"])
		active_profile_id = str(previous_state["profile_id"])
		active_override_instance_id = str(previous_state["instance_id"])
		return false
	_reconcile_selection()
	active_document_changed.emit(get_active_document_key())
	selection_changed.emit(selected_frame_id, selected_layer_id)
	return true


func _reconcile_selection() -> void:
	var document: RefCounted = get_active_document()
	if document == null:
		selected_frame_id = ""
		selected_layer_id = ""
		return
	var frames: Array = document.get("frames")
	if int(document.call("find_frame_index", selected_frame_id)) < 0:
		if frames.is_empty():
			selected_frame_id = ""
		else:
			var fallback_frame_index: int = clampi(int(document.get("frame_idx")), 0, frames.size() - 1)
			selected_frame_id = str((frames[fallback_frame_index] as RefCounted).get("id"))
	var layers: Array = document.get("layers")
	if int(document.call("find_layer_index", selected_layer_id)) < 0:
		selected_layer_id = str((layers[0] as RefCounted).get("id")) if not layers.is_empty() else ""


func _publish_document_change() -> void:
	var document_key: String = get_active_document_key()
	var revision: int = int(_revisions.get(document_key, 0)) + 1
	_revisions[document_key] = revision
	document_changed.emit(document_key, revision)
