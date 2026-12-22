extends SceneTree
## Verifies injected project persistence actions replace the session and clear stale history.
## Run: godot --headless --path . --script res://tests/editor_v2_workspace_persistence_smoke.gd

const WorkspaceScene: PackedScene = preload("res://editor_v2/views/editor_workspace.tscn")
const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const ProjectDocumentScript = preload("res://editor_v2/domain/project_document.gd")
const EditorSessionScript = preload("res://editor_v2/application/editor_session.gd")
const CommandHistoryScript = preload("res://editor_v2/commands/command_history.gd")
const StateScript = preload("res://scripts/core/state.gd")
const ProjectDtoAdapterScript = preload("res://editor_v2/services/project_dto_adapter.gd")
const ProjectRepositoryScript = preload("res://editor_v2/services/project_repository.gd")

const SAVE_PATH: String = "user://projects/dankyanz_project.json"

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	_cleanup()
	await _verify_project_menu_save_and_open()
	_cleanup()
	print("Editor v2 workspace persistence smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _verify_project_menu_save_and_open() -> void:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(720, 1280)
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var workspace: Control = WorkspaceScene.instantiate() as Control
	workspace.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(workspace)
	await process_frame
	await process_frame

	var document: RefCounted = _make_document()
	var project: RefCounted = ProjectDocumentScript.new()
	project.set("profiles", {"ship": document})
	var profile_order: Array[String] = ["ship"]
	project.set("profile_order", profile_order)
	project.set("active_profile_id", "ship")
	var session: RefCounted = EditorSessionScript.new()
	_expect(bool(session.call("bind_project", project)), "persistence session binds project")
	var history: RefCounted = CommandHistoryScript.new()
	_expect(bool(workspace.call("bind", session, history)), "persistence workspace binds session")

	var state: Variant = StateScript.new()
	state.set_save_scheduler(Callable(self, "_noop"))
	state.init_defaults()
	var repository: RefCounted = ProjectRepositoryScript.new()
	var adapter: RefCounted = ProjectDtoAdapterScript.new()
	_expect(bool(workspace.call("configure_project_persistence", repository, adapter, Callable(state, "ensure_frame_layers"))), "workspace accepts injected persistence services")
	var file_menu: MenuButton = workspace.call("get_project_menu_button") as MenuButton
	_expect(file_menu != null and not file_menu.disabled, "File menu enables after persistence is configured")

	(workspace.call("get_add_frame_button") as Button).pressed.emit()
	(workspace.call("get_add_layer_button") as Button).pressed.emit()
	_expect(history.call("get_history_size") == 2, "pre-save timeline changes are tracked")
	file_menu.get_popup().id_pressed.emit(1)
	await process_frame
	_expect(FileAccess.file_exists(SAVE_PATH), "File menu Save Project writes the default project path")

	(workspace.call("get_add_frame_button") as Button).pressed.emit()
	_expect(document.get("frames").size() == 4, "post-save edit mutates the live project")
	_expect(history.call("get_history_size") == 3, "post-save edit remains in live history")
	file_menu.get_popup().id_pressed.emit(2)
	await process_frame
	await process_frame

	var restored_project: RefCounted = session.get("project") as RefCounted
	var restored: RefCounted = session.call("get_active_asset") as RefCounted
	_expect(restored_project != project, "Open Project replaces the session with a fresh project graph")
	_expect(restored.get("frames").size() == 3 and restored.get("layers").size() == 2, "Open Project restores the saved frame/layer structure")
	_expect(history.call("get_history_size") == 0, "Open Project clears commands targeting the previous document")
	_expect((workspace.call("get_undo_button") as Button).disabled, "undo is disabled after project replacement")
	_expect(str(session.get("active_frame_id")) == "frame_a", "loaded session resets to the first stable frame")
	_expect(str(session.get("active_layer_id")) == "layer_hull", "loaded session resets to the first stable layer")
	_expect(restored.call("get_cel_content_id", 0, "layer_hull") == "cel_shared", "project open preserves shared cel identity")
	_expect(restored.call("get_cel_content_id", 1, "layer_hull") == "cel_shared", "project open preserves both shared exposures")
	_expect(restored_project.call("validate").is_empty(), "loaded project graph validates")

	workspace.queue_free()
	viewport.queue_free()
	await process_frame


func _make_document() -> RefCounted:
	var dto: Dictionary = {
		"format": "dankyanz.editor_v2.asset.v1",
		"id": "workspace_persistence_smoke",
		"name": "Workspace Persistence Smoke",
		"width": 16,
		"height": 16,
		"fps": 8,
		"layers": [{"id": "layer_hull", "name": "Hull", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}],
		"frames": [
			{"id": "frame_a", "duration_ticks": 1, "cels": {"layer_hull": "cel_shared"}},
			{"id": "frame_b", "duration_ticks": 1, "cels": {"layer_hull": "cel_shared"}}
		],
		"cel_contents": {"cel_shared": {"1,1": "#222222"}},
		"placed_slots": []
	}
	var document: RefCounted = AssetDocumentScript.new()
	if not bool(document.call("load_dto", dto)):
		return null
	return document


func _noop() -> void:
	pass


func _cleanup() -> void:
	for suffix in ["", ".tmp", ".bak"]:
		var path: String = SAVE_PATH + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
