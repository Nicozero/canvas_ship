extends SceneTree
## Verifies keyboard shortcuts route through session and command APIs without stealing text input.
## Run: godot --headless --path . --script res://tests/editor_v2_keyboard_shortcuts_smoke.gd

const WorkspaceScene: PackedScene = preload("res://editor_v2/views/editor_workspace.tscn")
const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const ProjectDocumentScript = preload("res://editor_v2/domain/project_document.gd")
const EditorSessionScript = preload("res://editor_v2/application/editor_session.gd")
const CommandHistoryScript = preload("res://editor_v2/commands/command_history.gd")
const SetFrameDurationCommandScript = preload("res://editor_v2/commands/set_frame_duration_command.gd")

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	await _verify_keyboard_shortcuts()
	print("Editor v2 keyboard shortcuts smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _verify_keyboard_shortcuts() -> void:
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
	var project: RefCounted = _make_project(document)
	var session: RefCounted = EditorSessionScript.new()
	_expect(bool(session.call("bind_project", project)), "keyboard session binds project")
	var history: RefCounted = CommandHistoryScript.new()
	_expect(bool(workspace.call("bind", session, history)), "keyboard workspace binds session")
	await process_frame

	var duration_command: RefCounted = SetFrameDurationCommandScript.new()
	_expect(bool(duration_command.call("configure", "frame_a", 5)), "duration command configures for undo/redo shortcut test")
	_expect(bool(history.call("execute", duration_command, document)), "duration command enters history")
	_send_key(workspace, KEY_Z, true)
	_expect(document.call("get_frame_duration", "frame_a") == 1, "Ctrl+Z routes to undo")
	_send_key(workspace, KEY_Z, true, true)
	_expect(document.call("get_frame_duration", "frame_a") == 5, "Ctrl+Shift+Z routes to redo")
	_send_key(workspace, KEY_Z, true)
	_expect(document.call("get_frame_duration", "frame_a") == 1, "Ctrl+Z can undo the redone command")
	_send_key(workspace, KEY_Y, true)
	_expect(document.call("get_frame_duration", "frame_a") == 5, "Ctrl+Y also routes to redo")

	_send_key(workspace, KEY_B)
	_expect(str(session.get("active_tool")) == "brush", "B selects Brush")
	_send_key(workspace, KEY_E)
	_expect(str(session.get("active_tool")) == "erase", "E selects Erase")
	_send_key(workspace, KEY_F)
	_expect(str(session.get("active_tool")) == "fill", "F selects Fill")
	_send_key(workspace, KEY_I)
	_expect(str(session.get("active_tool")) == "pick", "I selects Pick")
	_send_key(workspace, KEY_H)
	_expect(str(session.get("active_tool")) == "hand", "H selects Hand")

	_expect(session.call("select_frame", "frame_a"), "frame A can be selected before keyboard stepping")
	_send_key(workspace, KEY_RIGHT)
	_expect(str(session.get("active_frame_id")) == "frame_b", "Right arrow steps to the next frame")
	_send_key(workspace, KEY_LEFT)
	_expect(str(session.get("active_frame_id")) == "frame_a", "Left arrow steps to the previous frame")
	_send_key(workspace, KEY_SPACE)
	_expect(bool(session.get("is_playing")), "Space starts playback")
	_send_key(workspace, KEY_RIGHT)
	_expect(not bool(session.get("is_playing")) and str(session.get("active_frame_id")) == "frame_b", "manual frame stepping stops playback")
	_send_key(workspace, KEY_SPACE)
	_expect(bool(session.get("is_playing")), "Space restarts playback")
	_send_key(workspace, KEY_SPACE)
	_expect(not bool(session.get("is_playing")), "Space toggles playback off")

	_send_key(workspace, KEY_EQUAL)
	_expect(is_equal_approx(float(session.get("zoom")), 1.25), "Equals zooms in")
	_send_key(workspace, KEY_MINUS)
	_expect(is_equal_approx(float(session.get("zoom")), 1.0), "Minus zooms out")
	_send_key(workspace, KEY_KP_ADD)
	_expect(is_equal_approx(float(session.get("zoom")), 1.25), "Keypad plus zooms in")
	_send_key(workspace, KEY_KP_SUBTRACT)
	_expect(is_equal_approx(float(session.get("zoom")), 1.0), "Keypad minus zooms out")
	session.call("set_pan", Vector2(20.0, -10.0))
	_send_key(workspace, KEY_0)
	_expect(is_equal_approx(float(session.get("zoom")), 1.0) and _session_pan(session).is_zero_approx(), "0 fits the canvas and resets pan")

	_send_key(workspace, KEY_G)
	_expect(bool(session.get("grid_enabled")), "G toggles the pixel grid on")
	_send_key(workspace, KEY_G)
	_expect(not bool(session.get("grid_enabled")), "G toggles the pixel grid off")
	_send_key(workspace, KEY_O)
	_expect(bool(session.get("onion_skin_enabled")), "O toggles onion skin on")
	_send_key(workspace, KEY_O)
	_expect(not bool(session.get("onion_skin_enabled")), "O toggles onion skin off")

	var history_size_before_focus: int = int(history.call("get_history_size"))
	var selected_frame_before_focus: String = str(session.get("active_frame_id"))
	var selected_tool_before_focus: String = str(session.get("active_tool"))
	var line_edit: LineEdit = LineEdit.new()
	line_edit.focus_mode = Control.FOCUS_ALL
	line_edit.position = Vector2(8.0, 8.0)
	workspace.add_child(line_edit)
	await process_frame
	line_edit.grab_focus()
	await process_frame
	_expect(workspace.get_viewport().gui_get_focus_owner() == line_edit, "test LineEdit owns keyboard focus")
	_send_key(workspace, KEY_E)
	_send_key(workspace, KEY_Z, true)
	_send_key(workspace, KEY_RIGHT)
	_expect(str(session.get("active_tool")) == selected_tool_before_focus, "tool shortcuts do not intercept LineEdit typing")
	_expect(str(session.get("active_frame_id")) == selected_frame_before_focus, "frame shortcuts do not intercept LineEdit typing")
	_expect(history.call("get_history_size") == history_size_before_focus, "undo shortcuts do not intercept LineEdit editing")

	var duration_spinbox: SpinBox = workspace.call("get_frame_duration_spinbox") as SpinBox
	duration_spinbox.grab_focus()
	await process_frame
	_expect(bool(workspace.call("has_text_input_focus")), "SpinBox editing is recognized as text input focus")
	_send_key(workspace, KEY_RIGHT)
	_expect(str(session.get("active_frame_id")) == selected_frame_before_focus, "frame shortcuts do not intercept SpinBox editing")

	duration_spinbox.release_focus()
	_send_key(workspace, KEY_B, false, false, true)
	_expect(str(session.get("active_tool")) == selected_tool_before_focus, "key echo events are ignored")

	workspace.queue_free()
	viewport.queue_free()
	await process_frame


func _send_key(workspace: Control, keycode: Key, command: bool = false, shift: bool = false, echo: bool = false) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	event.ctrl_pressed = command
	event.shift_pressed = shift
	event.echo = echo
	# Push through the owning Viewport so GUI focus, shortcut routing, and
	# input-handled propagation are exercised instead of calling the dispatcher.
	workspace.get_viewport().push_input(event, true)


func _session_pan(session: RefCounted) -> Vector2:
	var pan: Vector2 = session.get("pan")
	return pan


func _make_project(document: RefCounted) -> RefCounted:
	var project: RefCounted = ProjectDocumentScript.new()
	project.set("profiles", {"ship": document})
	var profile_order: Array[String] = ["ship"]
	project.set("profile_order", profile_order)
	project.set("active_profile_id", "ship")
	return project


func _make_document() -> RefCounted:
	var dto: Dictionary = {
		"format": "dankyanz.editor_v2.asset.v1",
		"id": "keyboard_shortcuts_smoke",
		"name": "Keyboard Shortcuts Smoke",
		"width": 8,
		"height": 8,
		"fps": 8,
		"layers": [{"id": "layer_hull", "name": "Hull", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}],
		"frames": [
			{"id": "frame_a", "duration_ticks": 1, "cels": {"layer_hull": "cel_a"}},
			{"id": "frame_b", "duration_ticks": 1, "cels": {"layer_hull": "cel_b"}}
		],
		"cel_contents": {"cel_a": {}, "cel_b": {}},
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
