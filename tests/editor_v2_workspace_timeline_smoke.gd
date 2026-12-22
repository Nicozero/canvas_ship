extends SceneTree
## Exercises workspace frame/layer buttons and round-trips the resulting shared-cel graph.
## Run: godot --headless --path . --script res://tests/editor_v2_workspace_timeline_smoke.gd

const WorkspaceScene: PackedScene = preload("res://editor_v2/views/editor_workspace.tscn")
const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const ProjectDocumentScript = preload("res://editor_v2/domain/project_document.gd")
const EditorSessionScript = preload("res://editor_v2/application/editor_session.gd")
const CommandHistoryScript = preload("res://editor_v2/commands/command_history.gd")
const StateScript = preload("res://scripts/core/state.gd")
const ProjectDtoAdapterScript = preload("res://editor_v2/services/project_dto_adapter.gd")
const ProjectRepositoryScript = preload("res://editor_v2/services/project_repository.gd")

const SAVE_PATH: String = "user://editor_v2_workspace_timeline_smoke.json"

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	_cleanup()
	await _verify_timeline_actions_and_round_trip()
	_cleanup()
	print("Editor v2 workspace timeline smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _verify_timeline_actions_and_round_trip() -> void:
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
	_expect(bool(session.call("bind_project", project)), "timeline workspace session binds project")
	var history: RefCounted = CommandHistoryScript.new()
	_expect(bool(workspace.call("bind", session, history)), "timeline workspace binds history")
	await process_frame

	var add_frame_button: Button = workspace.call("get_add_frame_button") as Button
	var add_layer_button: Button = workspace.call("get_add_layer_button") as Button
	_expect(add_frame_button != null and add_frame_button.custom_minimum_size.y >= 44.0, "add-frame action has a touch-sized button")
	_expect(add_layer_button != null and add_layer_button.custom_minimum_size.y >= 44.0, "add-layer action has a touch-sized button")

	add_frame_button.pressed.emit()
	await process_frame
	var frames: Array = document.get("frames")
	_expect(frames.size() == 3, "add-frame button creates one exposure")
	var new_frame_id: String = str(session.get("active_frame_id"))
	_expect(not new_frame_id.is_empty() and str(frames[2].get("id")) == new_frame_id, "new frame is selected by its stable ID")
	_expect(document.call("get_cel_content_id", 0, "layer_hull") == "cel_shared", "first existing frame retains its shared cel ID")
	_expect(document.call("get_cel_content_id", 1, "layer_hull") == "cel_shared", "second existing frame retains its shared cel ID")
	var new_frame_cel_id: String = str(document.call("get_cel_content_id", 2, "layer_hull"))
	_expect(not new_frame_cel_id.is_empty() and new_frame_cel_id != "cel_shared", "new frame receives an independent empty cel")

	add_layer_button.pressed.emit()
	await process_frame
	var layers: Array = document.get("layers")
	_expect(layers.size() == 2, "add-layer button creates one persistent layer")
	var new_layer_id: String = str(session.get("active_layer_id"))
	_expect(not new_layer_id.is_empty() and str(layers[1].get("id")) == new_layer_id, "new layer is selected by its stable ID")
	var new_layer_cel_ids: Dictionary = {}
	for frame_index in range(frames.size()):
		var cel_id: String = str(document.call("get_cel_content_id", frame_index, new_layer_id))
		_expect(not cel_id.is_empty(), "new layer has a cel in frame %d" % frame_index)
		_expect(not new_layer_cel_ids.has(cel_id), "new layer cels are independent across frames")
		new_layer_cel_ids[cel_id] = true
	_expect(history.call("get_history_size") == 2, "frame and layer actions each create one undo command")

	var undo_button: Button = workspace.call("get_undo_button") as Button
	var redo_button: Button = workspace.call("get_redo_button") as Button
	undo_button.pressed.emit()
	_expect(layers.size() == 1, "workspace undo removes the newly added layer")
	_expect(str(session.get("active_layer_id")) == "layer_hull", "undo restores a valid layer selection")
	redo_button.pressed.emit()
	_expect(layers.size() == 2 and str(layers[1].get("id")) == new_layer_id, "workspace redo restores the same layer ID")
	session.call("select_layer", new_layer_id)
	undo_button.pressed.emit()
	_expect(layers.size() == 1, "second undo removes the layer before undoing its source frame")
	_expect(str(session.get("active_layer_id")) == "layer_hull", "second undo keeps a valid layer selection")
	undo_button.pressed.emit()
	_expect(frames.size() == 2, "workspace undo removes the newly added frame")
	_expect(str(session.get("active_frame_id")) != new_frame_id, "undo restores a valid frame selection")
	redo_button.pressed.emit()
	_expect(frames.size() == 3 and str(frames[2].get("id")) == new_frame_id, "workspace redo restores the same frame ID")
	redo_button.pressed.emit()
	_expect(layers.size() == 2 and str(layers[1].get("id")) == new_layer_id, "redo restores the layer after its frame")
	session.call("select_frame", new_frame_id)
	session.call("select_layer", new_layer_id)
	_expect(document.call("validate").is_empty(), "edited timeline graph preserves document invariants")
	_expect(project.call("validate").is_empty(), "edited project graph remains valid before save")

	var state: Variant = StateScript.new()
	state.set_save_scheduler(Callable(self, "_noop"))
	state.init_defaults()
	var adapter: RefCounted = ProjectDtoAdapterScript.new()
	var repository: RefCounted = ProjectRepositoryScript.new()
	var save_result: Dictionary = repository.call("save_project", SAVE_PATH, project, adapter)
	_expect(bool(save_result.get("ok", false)), "workspace timeline project saves through ProjectRepository")
	var load_result: Dictionary = repository.call(
		"load_project",
		SAVE_PATH,
		adapter,
		Callable(state, "ensure_frame_layers")
	)
	_expect(bool(load_result.get("ok", false)), "workspace timeline project reloads through ProjectRepository")
	var restored_project: RefCounted = load_result.get("project") as RefCounted
	_expect(restored_project != null, "repository returns a fresh project graph")
	if restored_project != null:
		var restored: RefCounted = restored_project.call("get_profile", "ship") as RefCounted
		_expect(restored.get("frames").size() == 3 and restored.get("layers").size() == 2, "save/reload preserves frame and layer structure")
		_expect(restored.call("get_cel_content_id", 0, "layer_hull") == "cel_shared", "save/reload preserves the first shared-cel reference")
		_expect(restored.call("get_cel_content_id", 1, "layer_hull") == "cel_shared", "save/reload preserves the second shared-cel reference")
		_expect(restored.call("get_cel_content_id", 2, "layer_hull") == new_frame_cel_id, "save/reload preserves the new frame's cel identity")
		for frame_index in range(3):
			var restored_cel_id: String = str(restored.call("get_cel_content_id", frame_index, new_layer_id))
			_expect(restored_cel_id == str(document.call("get_cel_content_id", frame_index, new_layer_id)), "save/reload preserves new layer cel identity")

	workspace.queue_free()
	viewport.queue_free()
	await process_frame


func _make_document() -> RefCounted:
	var dto: Dictionary = {
		"format": "dankyanz.editor_v2.asset.v1",
		"id": "workspace_timeline_smoke",
		"name": "Workspace Timeline Smoke",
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
