extends SceneTree
## Checks Editor v2 workspace geometry, focus, and button-to-command responsiveness.
## Run: godot --headless --path . --script res://tests/editor_v2_workspace_smoke.gd

const WorkspaceScene: PackedScene = preload("res://editor_v2/views/editor_workspace.tscn")
const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const ProjectDocumentScript = preload("res://editor_v2/domain/project_document.gd")
const EditorSessionScript = preload("res://editor_v2/application/editor_session.gd")
const CommandHistoryScript = preload("res://editor_v2/commands/command_history.gd")
const PixelStrokeCommandScript = preload("res://editor_v2/commands/pixel_stroke_command.gd")

var passed: int = 0
var failed: int = 0

func _initialize() -> void:
	await _verify_workspace_size(Vector2i(720, 1280), true)
	await _verify_workspace_size(Vector2i(360, 640), true)
	await _verify_workspace_size(Vector2i(320, 568), true)
	await _verify_workspace_size(Vector2i(1280, 720), false)
	await _verify_workspace_size(Vector2i(640, 360), false)
	await _verify_workspace_size(Vector2i(568, 320), false)
	print("Editor v2 workspace smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _verify_workspace_size(viewport_size: Vector2i, portrait: bool) -> void:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = viewport_size
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var workspace: Control = WorkspaceScene.instantiate() as Control
	workspace.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(workspace)
	await process_frame
	await process_frame

	var document: Variant = _make_document()
	var project: RefCounted = ProjectDocumentScript.new()
	project.set("profiles", {"ship": document})
	var test_profile_order: Array[String] = ["ship"]
	project.set("profile_order", test_profile_order)
	project.set("active_profile_id", "ship")
	var project_errors: Array = project.call("validate")
	if not project_errors.is_empty():
		print("Workspace test project validation errors: %s" % str(project_errors))
	_expect(project_errors.is_empty(), "workspace test project satisfies project invariants")
	var session: RefCounted = EditorSessionScript.new()
	_expect(bool(session.call("bind_project", project)), "session binds workspace test project")
	var history: RefCounted = CommandHistoryScript.new()
	var stroke: Variant = PixelStrokeCommandScript.new()
	_expect(stroke.configure([
		{"frame_index": 0, "layer_id": "layer_hull", "x": 3, "y": 3, "color": "#00ff00"}
	]), "workspace test stroke configures")
	_expect(history.call("execute", stroke, document), "workspace test stroke creates undo history")
	_expect(bool(workspace.call("bind", session, history)), "workspace binds session and command history")
	await process_frame
	await process_frame

	var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(viewport_size))
	for control in [
		workspace.call("get_header_panel"),
		workspace.call("get_toolbar_panel"),
		workspace.call("get_canvas_panel"),
		workspace.call("get_side_panel"),
		workspace.call("get_timeline_panel"),
	]:
		_expect(screen.encloses((control as Control).get_global_rect()), "workspace panel stays inside %s viewport" % ("portrait" if portrait else "landscape"))

	var axis_layout: BoxContainer = workspace.call("get_workspace") as BoxContainer
	_expect(axis_layout.vertical == portrait, "workspace switches to the correct orientation")
	var compact_portrait: bool = portrait and viewport_size.x < 520
	var compact_landscape: bool = not portrait and viewport_size.y < 400
	if viewport_size.x < 340:
		_expect(not (workspace.get("_profile_label") as Control).visible, "profile label hides below 340px to protect narrow header width")
	var side_scroll: ScrollContainer = workspace.call("get_side_scroll") as ScrollContainer
	_expect(side_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO, "side inspector can scroll when its content exceeds the viewport")
	var toolbar_scroll: ScrollContainer = workspace.call("get_toolbar_scroll") as ScrollContainer
	_expect(toolbar_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO, "toolbar scrolls horizontally when compact actions overflow")
	if compact_portrait or compact_landscape:
		_expect(toolbar_scroll.get_h_scroll_bar().max_value > toolbar_scroll.get_h_scroll_bar().page, "compact toolbar exposes a horizontal scroll range")
	if compact_portrait or compact_landscape:
		_expect(side_scroll.get_v_scroll_bar().max_value > side_scroll.get_v_scroll_bar().page, "compact side inspector exposes a vertical scroll range")
	var timeline_heading: Control = workspace.call("get_timeline_heading") as Control
	var toolbar_row: Control = workspace.call("get_toolbar_row") as Control
	var frame_scroll: ScrollContainer = workspace.call("get_frame_scroll") as ScrollContainer
	if compact_portrait or compact_landscape:
		_expect(not timeline_heading.visible, "compact screens hide the wide timeline heading")
		for timeline_control in [
			workspace.get("_duration_spinbox"),
			workspace.get("_onion_skin_button"),
			workspace.get("_play_button"),
			workspace.get("_add_frame_button"),
		]:
			_expect((timeline_control as Control).get_parent() == toolbar_row, "compact screens move timeline actions into the scrollable toolbar")
		_expect(frame_scroll.size.y >= 44.0, "compact screens preserve touch-sized frame buttons")
	if compact_landscape:
		_expect(not (workspace.call("get_header_panel") as Control).visible, "compact landscape hides the separate header panel")
		for header_control in [
			workspace.get("_undo_button"),
			workspace.get("_redo_button"),
			workspace.get("_export_button"),
			workspace.get("_project_menu_button"),
		]:
			_expect((header_control as Control).get_parent() == toolbar_row, "compact landscape keeps header actions reachable in the toolbar scroll")
	else:
		_expect((workspace.call("get_header_panel") as Control).visible, "header panel returns outside compact landscape")
		_expect((workspace.get("_undo_button") as Control).get_parent() == workspace.call("get_header_row"), "header actions return to their original row")
	if not compact_portrait and not compact_landscape:
		_expect(timeline_heading.visible, "timeline heading returns outside compact layouts")
		_expect((workspace.get("_play_button") as Control).get_parent() == timeline_heading, "timeline actions return to the timeline heading")
	var canvas: Control = workspace.call("get_canvas_panel") as Control
	var side: Control = workspace.call("get_side_panel") as Control
	if portrait:
		_expect(canvas.size.y > side.size.y, "portrait canvas receives more height than the layer panel")
	else:
		_expect(canvas.size.x > side.size.x, "landscape canvas receives more width than the layer panel")

	var undo_button: Button = workspace.call("get_undo_button") as Button
	var redo_button: Button = workspace.call("get_redo_button") as Button
	_expect(undo_button.custom_minimum_size.y >= 44.0, "undo button meets touch target minimum")
	_expect(redo_button.custom_minimum_size.y >= 44.0, "redo button meets touch target minimum")
	_expect(undo_button.focus_mode == Control.FOCUS_ALL, "undo button supports keyboard/gamepad focus")
	_expect(viewport.gui_get_focus_owner() != null, "workspace gives an actionable control initial focus")
	_expect(undo_button.disabled == false and redo_button.disabled, "history buttons reflect command availability")

	undo_button.pressed.emit()
	_expect(document.get_pixel(0, "layer_hull", 3, 3) == "", "undo button immediately reverses its command")
	_expect(redo_button.disabled == false, "redo button enables after undo")
	redo_button.pressed.emit()
	_expect(document.get_pixel(0, "layer_hull", 3, 3) == "#00ff00", "redo button immediately reapplies its command")

	var frame_button: Button = workspace.call("get_frame_button", "frame_b") as Button
	_expect(frame_button != null, "timeline creates a button for every stable frame ID")
	if frame_button != null:
		frame_button.pressed.emit()
		_expect(str(session.get("active_frame_id")) == "frame_b", "frame button selects its stable frame ID")
	var layer_button: Button = workspace.call("get_layer_button", "layer_hull") as Button
	_expect(layer_button != null, "layer panel creates a button for every stable layer ID")
	if layer_button != null:
		layer_button.pressed.emit()
		_expect(str(session.get("active_layer_id")) == "layer_hull", "layer button selects its stable layer ID")
	var erase_button: Button = workspace.call("get_tool_button", "erase") as Button
	_expect(erase_button != null, "toolbar creates the erase tool")
	if erase_button != null:
		erase_button.pressed.emit()
		_expect(str(session.get("active_tool")) == "erase", "tool button updates the editor session")

	workspace.queue_free()
	viewport.queue_free()
	await process_frame


func _make_document() -> Variant:
	var dto: Dictionary = {
		"format": "dankyanz.editor_v2.asset.v1",
		"id": "workspace_smoke_asset",
		"name": "Workspace Smoke",
		"width": 16,
		"height": 16,
		"fps": 8,
		"layers": [{"id": "layer_hull", "name": "Hull", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}],
		"frames": [
			{"id": "frame_a", "duration_ticks": 1, "cels": {"layer_hull": "cel_a"}},
			{"id": "frame_b", "duration_ticks": 1, "cels": {"layer_hull": "cel_b"}}
		],
		"cel_contents": {"cel_a": {}, "cel_b": {}},
		"placed_slots": []
	}
	var document: Variant = AssetDocumentScript.new()
	if not document.load_dto(dto):
		return null
	return document


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
