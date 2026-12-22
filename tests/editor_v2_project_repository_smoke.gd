extends SceneTree
## Verifies versioned project-graph DTO persistence, mounted overrides, and backup recovery.
## Run: godot --headless --path . --script res://tests/editor_v2_project_repository_smoke.gd

const StateScript = preload("res://scripts/core/state.gd")
const ProjectDocumentScript = preload("res://editor_v2/domain/project_document.gd")
const ProjectDtoAdapterScript = preload("res://editor_v2/services/project_dto_adapter.gd")
const ProjectRepositoryScript = preload("res://editor_v2/services/project_repository.gd")

const TEST_PATH: String = "user://editor_v2_project_repository_smoke.json"

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	_cleanup_files()
	_test_project_graph_roundtrip()
	_test_atomic_dto_rejection()
	_test_backup_recovery()
	_cleanup_files()
	print("Editor v2 project repository smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _make_project() -> RefCounted:
	var state: RefCounted = StateScript.new()
	state.call("set_save_scheduler", Callable(self, "_noop"))
	state.call("init_defaults")
	var library_asset: Dictionary = state.call("create_new_library_item", "gun", "Repository Fixture")
	var library_id: String = str(library_asset.get("id", ""))
	if library_id.is_empty():
		return null
	var first_slot: Dictionary = state.call("place_slot_on_active_asset", "gun", library_id)
	var second_slot: Dictionary = state.call("place_slot_on_active_asset", "gun", library_id)
	var first_instance_id: String = str(first_slot.get("id", ""))
	if first_instance_id.is_empty() or str(second_slot.get("id", "")).is_empty():
		return null
	var override_asset: Dictionary = state.call("begin_edit_placed_slot", first_instance_id, true)
	if override_asset.is_empty():
		return null
	var layer: Dictionary = state.call("get_active_layer_dict", override_asset)
	var layer_id: String = str(layer.get("id", ""))
	if layer_id.is_empty():
		return null
	var pixels: Dictionary = state.call("get_active_pixel_map", override_asset)
	pixels["4,5"] = "#ff00ff"
	state.call("finish_edit_slot")

	var adapter: RefCounted = ProjectDtoAdapterScript.new()
	return adapter.call(
		"from_current_bundle",
		_bundle_from_state(state),
		Callable(state, "ensure_frame_layers")
	) as RefCounted


func _test_project_graph_roundtrip() -> void:
	var project: RefCounted = _make_project()
	_expect(project != null, "production project bundle converts to a valid Editor v2 project")
	if project == null:
		return
	var repository: RefCounted = ProjectRepositoryScript.new()
	var saved: Dictionary = repository.call("save_document", TEST_PATH, project)
	_expect(bool(saved.get("ok", false)), "complete project graph saves")
	_expect(
		str(saved.get("document_format", "")) == "dankyanz.editor_v2.project.v1",
		"save reports the versioned project DTO format"
	)
	_expect(int(saved.get("bytes", 0)) > 0, "project save reports serialized byte count")

	var loaded: Dictionary = repository.call("load_document", TEST_PATH)
	_expect(bool(loaded.get("ok", false)), "saved project graph reloads")
	_expect(str(loaded.get("document_format", "")) == "dankyanz.editor_v2.project.v1", "load identifies the project DTO format")
	if not bool(loaded.get("ok", false)):
		return
	var restored: RefCounted = loaded.get("document") as RefCounted
	_expect(restored != null and (restored.call("validate") as Array).is_empty(), "reloaded project graph validates")
	if restored == null:
		return
	_expect(restored.get("profile_order") == project.get("profile_order"), "reload preserves profile ordering")
	_expect(restored.get("active_profile_id") == project.get("active_profile_id"), "reload preserves active profile ID")

	var profile: RefCounted = restored.call("get_profile", "ship") as RefCounted
	var slots: Array = profile.get("placed_slots")
	var override_id: String = ""
	var library_id: String = ""
	for raw_slot in slots:
		var slot: Dictionary = raw_slot
		if override_id.is_empty() and typeof(slot.get("asset_override", {})) == TYPE_DICTIONARY and not (slot.get("asset_override", {}) as Dictionary).is_empty():
			override_id = str(slot.get("id", ""))
			library_id = str(slot.get("item_id", ""))
	if override_id.is_empty() or library_id.is_empty():
		_expect(false, "fixture contains one mounted override and one shared library source")
		return
	var override_document: RefCounted = restored.call("resolve_mounted_asset", "ship", override_id) as RefCounted
	var library_document: RefCounted = restored.call("get_library_asset", "gun", library_id) as RefCounted
	_expect(override_document != null and library_document != null, "reload resolves both override and library source")
	if override_document != null and library_document != null:
		var override_layers: Array = override_document.get("layers")
		var override_layer_id: String = str((override_layers[0] as RefCounted).get("id"))
		_expect(override_document.get_pixel(0, override_layer_id, 4, 5) == "#ff00ff", "reload preserves mounted override pixels")
		_expect(override_document != library_document, "mounted override remains separately owned from the shared source")

	var encoded: String = JSON.stringify(restored.call("to_dto"))
	var parsed: Variant = JSON.parse_string(encoded)
	_expect(typeof(parsed) == TYPE_DICTIONARY, "project DTO remains JSON-compatible")
	if typeof(parsed) == TYPE_DICTIONARY:
		var second_restore: RefCounted = ProjectDocumentScript.new()
		_expect(bool(second_restore.call("load_dto", parsed as Dictionary)), "project DTO loads into a fresh graph")
		_expect(
			JSON.stringify(second_restore.call("to_dto")) == encoded,
			"project DTO round-trip is deterministic"
		)


func _test_atomic_dto_rejection() -> void:
	var project: RefCounted = _make_project()
	_expect(project != null, "atomic-load fixture builds")
	if project == null:
		return
	var original_profile_order: Array = project.get("profile_order").duplicate()
	var invalid_dto: Dictionary = project.call("to_dto")
	invalid_dto["active_profile_id"] = "missing_profile"
	_expect(not bool(project.call("load_dto", invalid_dto)), "project loader rejects an unknown active profile")
	_expect(project.get("profile_order") == original_profile_order, "failed project load leaves the existing graph untouched")
	_expect((project.call("validate") as Array).is_empty(), "existing project remains valid after rejected load")


func _test_backup_recovery() -> void:
	var project: RefCounted = _make_project()
	if project == null:
		_expect(false, "backup recovery fixture builds")
		return
	var repository: RefCounted = ProjectRepositoryScript.new()
	_expect(bool(repository.call("save_document", TEST_PATH, project).get("ok", false)), "project recovery source saves")
	var primary_absolute: String = ProjectSettings.globalize_path(TEST_PATH)
	var backup_absolute: String = ProjectSettings.globalize_path(TEST_PATH + ".bak")
	_expect(DirAccess.rename_absolute(primary_absolute, backup_absolute) == OK, "project save can be moved to backup for recovery simulation")
	var corrupt_file: FileAccess = FileAccess.open(TEST_PATH, FileAccess.WRITE)
	_expect(corrupt_file != null, "corrupt project primary can be created")
	if corrupt_file != null:
		corrupt_file.store_string("{ invalid project json")
		corrupt_file.close()
	var recovered: Dictionary = repository.call("load_document", TEST_PATH)
	_expect(bool(recovered.get("ok", false)), "repository falls back to a valid project backup")
	_expect(bool(recovered.get("recovered_from_backup", false)), "project fallback reports backup recovery")
	_expect(recovered.get("document") != null, "backup recovery returns a project document")
	if bool(recovered.get("ok", false)):
		_expect(
			bool(repository.call("save_document", TEST_PATH, recovered.get("document") as RefCounted).get("ok", false)),
			"recovered project can replace the corrupt primary"
		)


func _bundle_from_state(state: RefCounted) -> Dictionary:
	return {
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


func _cleanup_files() -> void:
	for suffix in ["", ".tmp", ".bak"]:
		var path: String = TEST_PATH + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _noop() -> void:
	pass


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
