extends SceneTree
## Verifies editable frame ticks and shared-cel duplication through the timeline UI.
## Run: godot --headless --path . --script res://tests/editor_v2_frame_timing_smoke.gd

const WorkspaceScene: PackedScene = preload("res://editor_v2/views/editor_workspace.tscn")
const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const ProjectDocumentScript = preload("res://editor_v2/domain/project_document.gd")
const EditorSessionScript = preload("res://editor_v2/application/editor_session.gd")
const CommandHistoryScript = preload("res://editor_v2/commands/command_history.gd")

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	await _verify_duration_and_duplicate_frame()
	print("Editor v2 frame timing smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _verify_duration_and_duplicate_frame() -> void:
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
	_expect(bool(session.call("bind_project", project)), "frame timing session binds project")
	var history: RefCounted = CommandHistoryScript.new()
	_expect(bool(workspace.call("bind", session, history)), "frame timing workspace binds session")
	await process_frame

	var duration_spinbox: SpinBox = workspace.call("get_frame_duration_spinbox") as SpinBox
	_expect(duration_spinbox != null and duration_spinbox.min_value == 1.0 and duration_spinbox.max_value == 24.0, "duration editor enforces the supported tick range")
	_expect(duration_spinbox.value == 2.0, "duration editor reflects the selected frame")
	duration_spinbox.value_changed.emit(5.0)
	_expect(document.call("get_frame_duration", "frame_a") == 5, "duration edit updates the selected stable frame ID")
	_expect(history.call("get_history_size") == 1, "duration edit is one undo command")
	var undo_button: Button = workspace.call("get_undo_button") as Button
	var redo_button: Button = workspace.call("get_redo_button") as Button
	undo_button.pressed.emit()
	_expect(document.call("get_frame_duration", "frame_a") == 2, "duration undo restores the previous tick count")
	redo_button.pressed.emit()
	_expect(document.call("get_frame_duration", "frame_a") == 5, "duration redo restores the new tick count")

	var frame_menu: MenuButton = workspace.call("get_frame_menu_button", "frame_a") as MenuButton
	frame_menu.get_popup().id_pressed.emit(3)
	var duplicate_id: String = str(session.get("active_frame_id"))
	var duplicate_index: int = int(document.call("get_frame_index", duplicate_id))
	_expect(not duplicate_id.is_empty() and duplicate_id != "frame_a", "Duplicate Frame selects a new stable frame ID")
	_expect(document.get("frames").size() == 3, "Duplicate Frame inserts one timeline exposure")
	_expect(document.call("get_cel_content_id", 0, "layer_hull") == document.call("get_cel_content_id", duplicate_index, "layer_hull"), "duplicate initially shares source cel IDs")
	_expect(document.call("get_cel_reference_count", duplicate_index, "layer_hull") == 2, "duplicate increases the shared cel reference count")
	_expect(document.call("get_frame_duration", duplicate_id) == 5, "duplicate preserves source frame duration")
	_expect(duration_spinbox.value == 5.0, "duration editor follows the duplicated frame")

	var make_unique_button: Button = workspace.call("get_make_unique_button") as Button
	_expect(not make_unique_button.disabled, "duplicate exposure can be made unique")
	make_unique_button.pressed.emit()
	var detached_id: String = str(document.call("get_cel_content_id", duplicate_index, "layer_hull"))
	_expect(detached_id != str(document.call("get_cel_content_id", 0, "layer_hull")), "Make Unique detaches the duplicate exposure")
	_expect(document.call("get_cel_content_id", 0, "layer_hull") == "cel_shared", "source exposure retains its shared cel")

	undo_button.pressed.emit()
	_expect(document.call("get_cel_content_id", duplicate_index, "layer_hull") == "cel_shared", "undo Make Unique restores duplicate sharing")
	undo_button.pressed.emit()
	_expect(document.get("frames").size() == 2, "undo Duplicate Frame removes the duplicate")
	_expect(document.call("get_frame_duration", "frame_a") == 5, "undo Duplicate Frame leaves source duration unchanged")
	redo_button.pressed.emit()
	_expect(document.get("frames").size() == 3, "redo Duplicate Frame restores the exposure")
	_expect(str(session.get("active_frame_id")) == "frame_a", "redo Duplicate Frame keeps the current valid session selection")
	_expect(document.call("get_cel_content_id", duplicate_index, "layer_hull") == "cel_shared", "redo Duplicate Frame restores shared cel identity")
	redo_button.pressed.emit()
	_expect(document.call("get_cel_content_id", duplicate_index, "layer_hull") == detached_id, "redo Make Unique restores the same detached cel ID")

	var dto: Dictionary = document.call("to_dto")
	var round_trip: RefCounted = AssetDocumentScript.new()
	_expect(bool(round_trip.call("load_dto", dto)), "frame timing DTO round-trip loads")
	_expect(round_trip.call("get_frame_duration", "frame_a") == 5, "DTO round-trip preserves source duration")
	_expect(round_trip.call("get_frame_duration", duplicate_id) == 5, "DTO round-trip preserves duplicate duration")
	_expect(round_trip.call("get_cel_content_id", 0, "layer_hull") == "cel_shared", "DTO round-trip preserves source cel identity")
	_expect(round_trip.call("get_cel_content_id", duplicate_index, "layer_hull") == detached_id, "DTO round-trip preserves detached duplicate identity")
	_expect(document.call("validate").is_empty(), "frame duration and duplicate operations preserve document invariants")

	workspace.queue_free()
	viewport.queue_free()
	await process_frame


func _make_document() -> RefCounted:
	var dto: Dictionary = {
		"format": "dankyanz.editor_v2.asset.v1",
		"id": "frame_timing_smoke",
		"name": "Frame Timing Smoke",
		"width": 8,
		"height": 8,
		"fps": 8,
		"layers": [{"id": "layer_hull", "name": "Hull", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}],
		"frames": [
			{"id": "frame_a", "duration_ticks": 2, "cels": {"layer_hull": "cel_shared"}},
			{"id": "frame_b", "duration_ticks": 3, "cels": {"layer_hull": "cel_shared"}}
		],
		"cel_contents": {"cel_shared": {"1,1": "#ff0000"}},
		"placed_slots": []
	}
	var document: RefCounted = AssetDocumentScript.new()
	if not bool(document.call("load_dto", dto)):
		return null
	return document


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
