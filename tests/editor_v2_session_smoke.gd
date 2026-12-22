extends SceneTree
## Verifies transient session ownership and full-project repository persistence.

const StateScript = preload("res://scripts/core/state.gd")
const ProjectDtoAdapterScript = preload("res://editor_v2/services/project_dto_adapter.gd")
const ProjectRepositoryScript = preload("res://editor_v2/services/project_repository.gd")
const EditorSessionScript = preload("res://editor_v2/application/editor_session.gd")

const PROJECT_PATH: String = "user://editor_v2_session_project.json"

var passed: int = 0
var failed: int = 0

func _initialize() -> void:
	_cleanup()
	_test_session_is_transient_and_project_persists()
	_cleanup()
	print("Editor v2 session/project persistence smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _test_session_is_transient_and_project_persists() -> void:
	var state: Variant = StateScript.new()
	state.set_save_scheduler(Callable(self, "_noop"))
	state.init_defaults()
	var gun: Dictionary = state.create_new_library_item("gun", "Session Gun")
	var gun_id: String = str(gun.get("id", ""))
	var first_slot: Dictionary = state.place_slot_on_active_asset("gun", gun_id)
	var second_slot: Dictionary = state.place_slot_on_active_asset("gun", gun_id)
	var first_instance_id: String = str(first_slot.get("id", ""))
	var second_instance_id: String = str(second_slot.get("id", ""))
	var override_asset: Dictionary = state.begin_edit_placed_slot(first_instance_id, true)
	var override_layer: Dictionary = state.get_active_layer_dict(override_asset)
	var override_layer_id: String = str(override_layer.get("id", ""))
	state.get_active_pixel_map(override_asset)["5,6"] = "#ff00ff"
	state.finish_edit_slot()

	var adapter: RefCounted = ProjectDtoAdapterScript.new()
	var project: RefCounted = adapter.call(
		"from_current_bundle",
		_bundle_from_state(state),
		Callable(state, "ensure_frame_layers")
	) as RefCounted
	_expect(project != null, "project graph is ready for session binding")
	if project == null:
		return

	var before_session: Variant = JSON.parse_string(JSON.stringify(adapter.call("to_current_bundle", project)))
	var session: RefCounted = EditorSessionScript.new()
	_expect(bool(session.call("bind_project", project)), "session binds a valid project")
	_expect(str(session.get("active_profile_id")) == "ship", "session starts on the project's active profile")
	_expect(not str(session.get("active_frame_id")).is_empty(), "session selects the first frame")
	_expect(not str(session.get("active_layer_id")).is_empty(), "session selects the first layer")

	var ship: RefCounted = project.call("get_profile", "ship") as RefCounted
	var ship_frames: Array = ship.get("frames")
	var ship_layers: Array = ship.get("layers")
	_expect(bool(session.call("select_frame", str((ship_frames[1] as Object).get("id")))), "session selects a frame by stable ID")
	_expect(bool(session.call("select_layer", str((ship_layers[0] as Object).get("id")))), "session selects a layer by stable ID")
	_expect(bool(session.call("select_instance", first_instance_id)), "session selects a mounted instance")
	_expect(bool(session.call("set_tool", "eraser")), "session changes active tool")
	session.call("set_zoom", 40.0)
	session.call("set_pan", Vector2(12.0, -7.0))
	_expect(float(session.get("zoom")) == 16.0, "session clamps zoom to its supported range")
	_expect(session.get("pan") == Vector2(12.0, -7.0), "session stores viewport pan")
	_expect(bool(session.call("begin_gesture", "canvas")), "canvas acquires gesture ownership")
	_expect(not bool(session.call("begin_gesture", "timeline")), "timeline cannot steal an active canvas gesture")
	_expect(not bool(session.call("end_gesture", "timeline")), "non-owner cannot release a gesture")
	_expect(bool(session.call("end_gesture", "canvas")), "gesture owner releases the pointer")
	session.call("set_playing", true)
	_expect(bool(session.get("is_playing")), "session stores playback state")
	_expect(bool(session.call("step_frame", 1)), "session advances the selected frame")
	_expect(bool(session.call("select_profile", "gun")), "session switches profiles")
	_expect(str(session.get("active_profile_id")) == "gun", "session stores its own active profile")
	_expect(str(project.get("active_profile_id")) == "ship", "session profile selection does not mutate the project document")
	_expect(bool(session.call("select_profile", "ship")), "session returns to the ship profile")
	_expect(bool(session.call("select_instance", second_instance_id)), "session selects another mounted instance")

	var after_session: Variant = JSON.parse_string(JSON.stringify(adapter.call("to_current_bundle", project)))
	_expect(after_session == before_session, "session selection and viewport state do not alter serialized project data")

	var repository: RefCounted = ProjectRepositoryScript.new()
	var save_result: Dictionary = repository.call("save_project", PROJECT_PATH, project, adapter)
	_expect(bool(save_result.get("ok", false)), "complete project saves through ProjectRepository")
	var load_result: Dictionary = repository.call(
		"load_project",
		PROJECT_PATH,
		adapter,
		Callable(state, "ensure_frame_layers")
	)
	_expect(bool(load_result.get("ok", false)), "complete project reloads through ProjectRepository")
	var restored_project: RefCounted = load_result.get("project") as RefCounted
	_expect(restored_project != null, "project repository returns a typed ProjectDocument")
	if restored_project != null:
		_expect((restored_project.call("validate") as Array).is_empty(), "reloaded project graph validates")
		var restored_override: RefCounted = restored_project.call("resolve_mounted_asset", "ship", first_instance_id) as RefCounted
		var restored_shared: RefCounted = restored_project.call("resolve_mounted_asset", "ship", second_instance_id) as RefCounted
		_expect(restored_override.get_pixel(0, override_layer_id, 5, 6) == "#ff00ff", "project persistence retains instance override pixels")
		_expect(restored_shared == restored_project.call("get_library_asset", "gun", gun_id), "project persistence retains shared library identity")


func _bundle_from_state(state: Variant) -> Dictionary:
	return {
		"version": 3,
		"profiles": (state.profiles as Dictionary).duplicate(true),
		"profile_order": (state.profile_order as Array).duplicate(),
		"active_profile_id": str(state.active_profile_id),
		"libraries": (state.libraries as Dictionary).duplicate(true),
		"custom_templates": (state.custom_templates as Array).duplicate(true),
		"palette": (state.palette as Array).duplicate(true),
		"active_color": str(state.active_color),
		"sym_x": bool(state.sym_x),
		"sym_y": bool(state.sym_y),
		"show_grid": bool(state.show_grid),
		"onion_skin": bool(state.onion_skin),
		"layout_override": str(state.layout_override),
		"radial_config": (state.radial_config as Dictionary).duplicate(true),
	}


func _noop() -> void:
	pass


func _cleanup() -> void:
	for suffix in ["", ".tmp", ".bak"]:
		var path: String = PROJECT_PATH + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
