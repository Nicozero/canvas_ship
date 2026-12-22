extends SceneTree
## Verifies transient session state, document routing, and isolated per-asset histories.
## Run: godot --headless --path . --script res://tests/editor_v2_session_smoke.gd

const StateScript = preload("res://scripts/core/state.gd")
const ProjectDtoAdapterScript = preload("res://editor_v2/services/project_dto_adapter.gd")
const EditorSessionScript = preload("res://editor_v2/application/editor_session.gd")
const PixelStrokeCommandScript = preload("res://editor_v2/commands/pixel_stroke_command.gd")
const ProjectDocumentScript = preload("res://editor_v2/domain/project_document.gd")

var passed: int = 0
var failed: int = 0
var changed_keys: Array[String] = []
var changed_revisions: Array[int] = []


func _initialize() -> void:
	_test_session_document_routing_and_history()
	print("Editor v2 session smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _test_session_document_routing_and_history() -> void:
	var project: RefCounted = _make_project()
	_expect(project != null, "production bundle creates a project graph")
	if project == null:
		return

	var session: RefCounted = EditorSessionScript.new()
	_expect(bool(session.call("open_project", project)), "session opens a valid project")
	_expect(str(session.get("active_profile_id")) == "ship", "session starts on the project's active profile")
	var profile_document: RefCounted = session.call("get_active_document") as RefCounted
	_expect(profile_document == project.call("get_profile", "ship"), "profile selection resolves the profile document")
	_expect(not str(session.get("selected_frame_id")).is_empty(), "session selects a stable frame ID")
	_expect(not str(session.get("selected_layer_id")).is_empty(), "session selects a stable layer ID")
	_expect(int(session.call("get_active_frame_index")) >= 0, "selected frame resolves to an ordered index")
	_expect(int(session.call("get_active_layer_index")) >= 0, "selected layer resolves to an ordered index")

	session.call("set_active_tool", &"erase")
	session.call("set_viewport_state", 100.0, Vector2(18.0, -9.0))
	_expect(str(session.get("active_tool")) == "erase", "tool selection stays in transient session state")
	_expect(is_equal_approx(float(session.get("zoom")), 32.0), "viewport zoom clamps to the supported range")
	_expect((session.get("pan_offset") as Vector2).is_equal_approx(Vector2(18.0, -9.0)), "viewport pan is held by the session")
	var project_dto_before_edit: String = JSON.stringify(project.call("to_dto"))
	_expect(not project_dto_before_edit.contains("active_tool"), "project DTO excludes transient tool state")
	_expect(not project_dto_before_edit.contains("pan_offset"), "project DTO excludes transient viewport state")

	session.document_changed.connect(Callable(self, "_on_document_changed"))
	var profile_layer_id: String = str(session.get("selected_layer_id"))
	var profile_stroke: RefCounted = _make_stroke(profile_layer_id, "#ff0000")
	_expect(bool(session.call("execute_command", profile_stroke)), "profile command executes through the session")
	_expect(str(profile_document.call("get_pixel", 0, profile_layer_id, 2, 2)) == "#ff0000", "profile document receives the command")

	var library_document: RefCounted = project.call("get_library_asset", "gun", _find_library_id(project)) as RefCounted
	var library_id: String = _find_library_id(project)
	_expect(library_document != null and session.call("select_library_asset", "gun", library_id), "session switches to a reusable library asset")
	_expect(session.call("get_active_document") == library_document, "library selection resolves the shared source document")
	var library_layer_id: String = str(((library_document.get("layers") as Array)[0] as RefCounted).get("id"))
	var library_stroke: RefCounted = _make_stroke(library_layer_id, "#00ff00")
	_expect(bool(session.call("execute_command", library_stroke)), "library command executes through its own history")
	_expect(str(library_document.call("get_pixel", 0, library_layer_id, 2, 2)) == "#00ff00", "library document receives its edit")
	_expect(bool(session.call("undo")), "library history undoes independently")
	_expect(str(library_document.call("get_pixel", 0, library_layer_id, 2, 2)).is_empty(), "library undo restores its prior pixels")

	_expect(bool(session.call("select_profile", "ship")), "session returns to the profile")
	_expect(bool(session.call("undo")), "profile history remains available after switching documents")
	_expect(str(profile_document.call("get_pixel", 0, profile_layer_id, 2, 2)).is_empty(), "profile undo does not affect the library source")
	_expect(bool(session.call("redo")), "profile history redoes independently")
	_expect(str(profile_document.call("get_pixel", 0, profile_layer_id, 2, 2)) == "#ff0000", "profile redo restores its own edit")

	var override_id: String = _find_override_id(project)
	_expect(not override_id.is_empty(), "fixture includes a mounted instance override")
	_expect(bool(session.call("select_mounted_override", "ship", override_id)), "session opens the selected mounted override")
	var override_document: RefCounted = session.call("get_active_document") as RefCounted
	_expect(override_document != null and override_document != library_document, "override selection resolves isolated ownership")
	_expect(str(session.call("get_active_document_key")).begins_with("override:ship:"), "override history uses a distinct document key")

	_expect(changed_keys.size() == 5, "each successful command, undo, and redo emits one document-change event")
	if changed_keys.size() == 5:
		_expect(changed_keys[0].begins_with("profile:"), "profile edit event identifies the profile document")
		_expect(changed_keys[1].begins_with("library:gun:"), "library edit event identifies the library source")
		_expect(changed_keys[2] == changed_keys[1], "library undo emits for the same library document")
		_expect(changed_keys[3] == changed_keys[0] and changed_keys[4] == changed_keys[0], "profile undo/redo emits for the profile document")
		_expect(changed_revisions == [1, 1, 2, 2, 3], "document revisions increase independently per document")

	var invalid_project: RefCounted = ProjectDocumentScript.new()
	_expect(not bool(session.call("open_project", invalid_project)), "session rejects an invalid project")
	_expect(session.call("get_active_document") == override_document, "failed open leaves the active session untouched")
	_expect(not bool(session.call("select_frame", "missing_frame")), "session rejects an unknown frame selection")
	_expect(not bool(session.call("select_layer", "missing_layer")), "session rejects an unknown layer selection")
	session.call("close_project")
	_expect(session.call("get_active_document") == null, "closing the project clears the active document")
	_expect(str(session.call("get_active_document_key")).is_empty(), "closing the project clears the document key")


func _make_project() -> RefCounted:
	var state: RefCounted = StateScript.new()
	state.call("set_save_scheduler", Callable(self, "_noop"))
	state.call("init_defaults")
	var library_asset: Dictionary = state.call("create_new_library_item", "gun", "Session Fixture")
	var library_id: String = str(library_asset.get("id", ""))
	if library_id.is_empty():
		return null
	var first_slot: Dictionary = state.call("place_slot_on_active_asset", "gun", library_id)
	var second_slot: Dictionary = state.call("place_slot_on_active_asset", "gun", library_id)
	var instance_id: String = str(first_slot.get("id", ""))
	if instance_id.is_empty() or str(second_slot.get("id", "")).is_empty():
		return null
	var override_asset: Dictionary = state.call("begin_edit_placed_slot", instance_id, true)
	if override_asset.is_empty():
		return null
	var layer: Dictionary = state.call("get_active_layer_dict", override_asset)
	var layer_id: String = str(layer.get("id", ""))
	if layer_id.is_empty():
		return null
	var pixels: Dictionary = state.call("get_active_pixel_map", override_asset)
	pixels["5,5"] = "#ff00ff"
	state.call("finish_edit_slot")
	var bundle: Dictionary = {
		"version": 3,
		"profiles": (state.get("profiles") as Dictionary).duplicate(true),
		"profile_order": (state.get("profile_order") as Array).duplicate(),
		"active_profile_id": str(state.get("active_profile_id")),
		"libraries": (state.get("libraries") as Dictionary).duplicate(true),
		"custom_templates": (state.get("custom_templates") as Array).duplicate(true),
		"palette": (state.get("palette") as Array).duplicate(true),
		"active_color": str(state.get("active_color")),
		"sym_x": bool(state.get("sym_x")),
		"sym_y": bool(state.get("sym_y")),
		"show_grid": bool(state.get("show_grid")),
		"onion_skin": bool(state.get("onion_skin")),
		"layout_override": str(state.get("layout_override")),
		"radial_config": (state.get("radial_config") as Dictionary).duplicate(true),
	}
	var adapter: RefCounted = ProjectDtoAdapterScript.new()
	return adapter.call("from_current_bundle", bundle, Callable(state, "ensure_frame_layers")) as RefCounted


func _find_library_id(project: RefCounted) -> String:
	var libraries: Dictionary = project.get("libraries")
	var gun_category: Dictionary = libraries.get("gun", {})
	if gun_category.is_empty():
		return ""
	return str(gun_category.keys()[0])


func _find_override_id(project: RefCounted) -> String:
	var overrides: Dictionary = project.get("mounted_overrides")
	var ship_overrides: Dictionary = overrides.get("ship", {})
	if ship_overrides.is_empty():
		return ""
	return str(ship_overrides.keys()[0])


func _make_stroke(layer_id: String, color: String) -> RefCounted:
	var command: RefCounted = PixelStrokeCommandScript.new()
	if not bool(command.call("configure", [{
		"frame_index": 0,
		"layer_id": layer_id,
		"x": 2,
		"y": 2,
		"color": color,
	}])):
		return null
	return command


func _on_document_changed(document_key: String, revision: int) -> void:
	changed_keys.append(document_key)
	changed_revisions.append(revision)


func _noop() -> void:
	pass


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
