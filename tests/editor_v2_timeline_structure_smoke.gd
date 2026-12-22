extends SceneTree
## Verifies stable-ID frame/layer reordering and undoable removal with orphan-safe restoration.
## Run: godot --headless --path . --script res://tests/editor_v2_timeline_structure_smoke.gd

const WorkspaceScene: PackedScene = preload("res://editor_v2/views/editor_workspace.tscn")
const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const ProjectDocumentScript = preload("res://editor_v2/domain/project_document.gd")
const EditorSessionScript = preload("res://editor_v2/application/editor_session.gd")
const CommandHistoryScript = preload("res://editor_v2/commands/command_history.gd")

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	await _verify_frame_layer_order_and_removal()
	print("Editor v2 timeline structure smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _verify_frame_layer_order_and_removal() -> void:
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
	_expect(bool(session.call("bind_project", project)), "timeline structure session binds project")
	var history: RefCounted = CommandHistoryScript.new()
	_expect(bool(workspace.call("bind", session, history)), "timeline structure workspace binds session")
	await process_frame

	var undo_button: Button = workspace.call("get_undo_button") as Button
	var redo_button: Button = workspace.call("get_redo_button") as Button

	(workspace.call("get_frame_menu_button", "frame_a") as MenuButton).get_popup().id_pressed.emit(2)
	_expect(_frame_ids(document) == ["frame_b", "frame_a", "frame_c"], "frame menu moves stable ID later")
	_expect(str(session.get("active_frame_id")) == "frame_a", "frame reorder preserves selected frame ID")
	undo_button.pressed.emit()
	_expect(_frame_ids(document) == ["frame_a", "frame_b", "frame_c"], "frame reorder undo restores original order")
	redo_button.pressed.emit()
	_expect(_frame_ids(document) == ["frame_b", "frame_a", "frame_c"], "frame reorder redo restores destination order")

	(workspace.call("get_frame_menu_button", "frame_c") as MenuButton).get_popup().id_pressed.emit(3)
	_expect(_frame_ids(document) == ["frame_b", "frame_a"], "frame menu removes the requested stable ID")
	_expect(not (document.get("cel_contents") as Dictionary).has("cel_orphan"), "frame removal prunes its orphan cel payload")
	undo_button.pressed.emit()
	_expect(_frame_ids(document) == ["frame_b", "frame_a", "frame_c"], "frame removal undo restores its original position")
	_expect((document.get("cel_contents") as Dictionary).has("cel_orphan"), "frame removal undo restores orphan payload")
	_expect(document.call("get_cel_content_id", 2, "layer_top") == "cel_orphan", "frame restore preserves its original cel ID")
	redo_button.pressed.emit()
	_expect(_frame_ids(document) == ["frame_b", "frame_a"], "frame removal redo removes the same frame again")
	undo_button.pressed.emit()

	(workspace.call("get_layer_menu_button", "layer_top") as MenuButton).get_popup().id_pressed.emit(2)
	_expect(_layer_ids(document) == ["layer_bottom", "layer_top"], "layer menu moves stable ID down")
	_expect(str(session.get("active_layer_id")) == "layer_top", "layer reorder preserves selected layer ID")
	undo_button.pressed.emit()
	_expect(_layer_ids(document) == ["layer_top", "layer_bottom"], "layer reorder undo restores original order")
	redo_button.pressed.emit()
	_expect(_layer_ids(document) == ["layer_bottom", "layer_top"], "layer reorder redo restores destination order")
	(workspace.call("get_layer_menu_button", "layer_top") as MenuButton).get_popup().id_pressed.emit(1)
	_expect(_layer_ids(document) == ["layer_top", "layer_bottom"], "layer menu moves stable ID up")

	(workspace.call("get_layer_menu_button", "layer_top") as MenuButton).get_popup().id_pressed.emit(3)
	_expect(_layer_ids(document) == ["layer_bottom"], "layer menu removes the selected layer")
	_expect(str(session.get("active_layer_id")) == "layer_bottom", "removing active layer selects a remaining layer")
	_expect(not (document.get("cel_contents") as Dictionary).has("cel_shared"), "layer removal prunes orphan shared cel payload")
	undo_button.pressed.emit()
	_expect(_layer_ids(document) == ["layer_top", "layer_bottom"], "layer removal undo restores original layer order")
	_expect(str(session.get("active_layer_id")) == "layer_bottom", "layer restore preserves the valid current selection")
	_expect(document.call("get_cel_content_id", 0, "layer_top") == "cel_shared", "layer restore preserves shared cel ID")
	_expect(document.call("get_cel_content_id", 1, "layer_top") == "cel_shared", "layer restore preserves both shared exposures")
	redo_button.pressed.emit()
	_expect(_layer_ids(document) == ["layer_bottom"], "layer removal redo removes the same layer again")
	var remaining_menu: MenuButton = workspace.call("get_layer_menu_button", "layer_bottom") as MenuButton
	_expect(remaining_menu.get_popup().is_item_disabled(3), "last layer cannot be removed")
	_expect(document.call("validate").is_empty(), "timeline reorder/removal preserves document invariants")

	workspace.queue_free()
	viewport.queue_free()
	await process_frame


func _frame_ids(document: RefCounted) -> Array[String]:
	var ids: Array[String] = []
	for frame in (document.get("frames") as Array):
		ids.append(str((frame as Object).get("id")))
	return ids


func _layer_ids(document: RefCounted) -> Array[String]:
	var ids: Array[String] = []
	for layer in (document.get("layers") as Array):
		ids.append(str((layer as Object).get("id")))
	return ids


func _make_document() -> RefCounted:
	var dto: Dictionary = {
		"format": "dankyanz.editor_v2.asset.v1",
		"id": "timeline_structure_smoke",
		"name": "Timeline Structure Smoke",
		"width": 8,
		"height": 8,
		"fps": 8,
		"layers": [
			{"id": "layer_top", "name": "Top", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"},
			{"id": "layer_bottom", "name": "Bottom", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}
		],
		"frames": [
			{"id": "frame_a", "duration_ticks": 1, "cels": {"layer_top": "cel_shared", "layer_bottom": "cel_bottom_a"}},
			{"id": "frame_b", "duration_ticks": 1, "cels": {"layer_top": "cel_shared", "layer_bottom": "cel_bottom_b"}},
			{"id": "frame_c", "duration_ticks": 1, "cels": {"layer_top": "cel_orphan", "layer_bottom": "cel_bottom_c"}}
		],
		"cel_contents": {
			"cel_shared": {"1,1": "#ff0000"},
			"cel_orphan": {"2,2": "#00ff00"},
			"cel_bottom_a": {"3,3": "#0000ff"},
			"cel_bottom_b": {"3,3": "#0000ff"},
			"cel_bottom_c": {"3,3": "#0000ff"}
		},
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
