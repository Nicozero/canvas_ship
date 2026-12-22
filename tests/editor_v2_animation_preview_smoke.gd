extends SceneTree
## Verifies duration-aware looping playback, onion-skin overlays, edit-stop behavior, and export isolation.
## Run: godot --headless --path . --script res://tests/editor_v2_animation_preview_smoke.gd

const WorkspaceScene: PackedScene = preload("res://editor_v2/views/editor_workspace.tscn")
const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const ProjectDocumentScript = preload("res://editor_v2/domain/project_document.gd")
const EditorSessionScript = preload("res://editor_v2/application/editor_session.gd")
const CommandHistoryScript = preload("res://editor_v2/commands/command_history.gd")
const AssetCompositorScript = preload("res://editor_v2/services/asset_compositor.gd")

const EXPORT_PATH: String = "user://editor_v2_exports/animation_preview_smoke.png"

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	_cleanup()
	await _verify_playback_and_onion_skin()
	_cleanup()
	print("Editor v2 animation preview smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _verify_playback_and_onion_skin() -> void:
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
	_expect(bool(session.call("bind_project", project)), "animation preview session binds project")
	var history: RefCounted = CommandHistoryScript.new()
	_expect(bool(workspace.call("bind", session, history)), "animation preview workspace binds session")
	await process_frame

	_expect(session.call("select_frame", "frame_b"), "middle frame can be selected")
	var onion_button: Button = workspace.call("get_onion_skin_button") as Button
	onion_button.button_pressed = true
	onion_button.pressed.emit()
	_expect(bool(session.get("onion_skin_enabled")), "Onion button enables transient session state")
	var previous_overlay: TextureRect = workspace.call("get_onion_previous_texture") as TextureRect
	var next_overlay: TextureRect = workspace.call("get_onion_next_texture") as TextureRect
	_expect(previous_overlay.visible and next_overlay.visible, "middle frame displays both adjacent onion skins")
	var previous_texture: ImageTexture = previous_overlay.texture as ImageTexture
	var next_texture: ImageTexture = next_overlay.texture as ImageTexture
	_expect(previous_texture.get_image().get_pixel(1, 1).is_equal_approx(Color("#ff0000")), "previous onion skin uses the previous frame")
	_expect(next_texture.get_image().get_pixel(1, 1).is_equal_approx(Color("#0000ff")), "next onion skin uses the next frame")
	_expect(previous_overlay.modulate.a < 0.5 and next_overlay.modulate.a < 0.5, "onion references are low opacity")
	var canvas: TextureRect = workspace.call("get_canvas_control") as TextureRect
	var current_texture: ImageTexture = canvas.texture as ImageTexture
	_expect(current_texture.get_image().get_pixel(1, 1).is_equal_approx(Color("#00ff00")), "current frame remains the primary canvas image")
	_expect((workspace.get("_frame_texture_cache") as Dictionary).size() == 3, "current and adjacent frame textures are cached")

	var compositor: RefCounted = AssetCompositorScript.new()
	var expected_current: Image = compositor.call("render_frame", document, 1) as Image
	_expect(workspace.call("export_active_frame", EXPORT_PATH) == OK, "export works while onion skin is enabled")
	var exported: Image = Image.load_from_file(EXPORT_PATH)
	_expect(exported.get_data() == expected_current.get_data(), "onion overlays never contaminate exported pixels")

	onion_button.button_pressed = false
	onion_button.pressed.emit()
	_expect(not bool(session.get("onion_skin_enabled")), "Onion button disables the overlay state")
	_expect(not previous_overlay.visible and not next_overlay.visible, "disabling onion skin hides both references")

	var play_button: Button = workspace.call("get_play_button") as Button
	play_button.button_pressed = true
	play_button.pressed.emit()
	_expect(bool(session.get("is_playing")) and play_button.text == "Pause", "Play starts transient playback")
	workspace.call("_process", 0.249)
	print("DBG A ", session.get("active_frame_id"), " playing=", session.get("is_playing"), " elapsed=", workspace.get("_playback_elapsed_seconds"), " cycle=", workspace.get("_playback_cycle_duration"))
	_expect(str(session.get("active_frame_id")) == "frame_b", "duration-aware playback waits for the full two-tick exposure")
	workspace.call("_process", 0.002)
	print("DBG B ", session.get("active_frame_id"), " playing=", session.get("is_playing"), " elapsed=", workspace.get("_playback_elapsed_seconds"), " cycle=", workspace.get("_playback_cycle_duration"))
	_expect(str(session.get("active_frame_id")) == "frame_c", "playback advances after the two-tick exposure")
	workspace.call("_process", 0.126)
	print("DBG C ", session.get("active_frame_id"), " playing=", session.get("is_playing"), " elapsed=", workspace.get("_playback_elapsed_seconds"), " cycle=", workspace.get("_playback_cycle_duration"))
	_expect(str(session.get("active_frame_id")) == "frame_a", "playback advances after the next one-tick exposure")
	workspace.call("_process", 0.126)
	print("DBG D ", session.get("active_frame_id"), " playing=", session.get("is_playing"), " elapsed=", workspace.get("_playback_elapsed_seconds"), " cycle=", workspace.get("_playback_cycle_duration"))
	_expect(str(session.get("active_frame_id")) == "frame_b", "playback loops to the correct frame")
	_expect(history.call("get_history_size") == 0, "playback creates no undo commands")
	_expect((workspace.get("_frame_texture_cache") as Dictionary).size() == 3, "playback reuses cached frame textures")

	_expect(session.call("select_frame", "frame_c"), "manual frame selection succeeds")
	_expect(not bool(session.get("is_playing")) and play_button.text == "Play", "manual frame selection stops playback")
	session.call("set_tool", "pick")
	play_button.button_pressed = true
	play_button.pressed.emit()
	_expect(bool(session.get("is_playing")), "playback can restart after selection")
	print("DBG before click ", session.get("is_playing"), " tool=", session.get("active_tool"))
	_emit_mouse_click(canvas, _canvas_position(canvas, 0, 0))
	print("DBG after click ", session.get("is_playing"), " tool=", session.get("active_tool"))
	_expect(not bool(session.get("is_playing")), "canvas pointer interaction stops playback even on a transparent pixel")

	var single_document: RefCounted = _make_single_frame_document()
	_expect(bool(session.call("bind_project", _make_project(single_document))), "single-frame project replacement succeeds")
	_expect(not bool(session.get("is_playing")) and not bool(session.get("onion_skin_enabled")), "project replacement resets playback and onion state")
	_expect(play_button.disabled and onion_button.disabled, "single-frame project disables playback and onion skin")

	workspace.queue_free()
	viewport.queue_free()
	await process_frame


func _emit_mouse_click(canvas: Control, position: Vector2) -> void:
	var down: InputEventMouseButton = InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = position
	canvas.gui_input.emit(down)
	var up: InputEventMouseButton = InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = position
	canvas.gui_input.emit(up)


func _canvas_position(canvas: Control, pixel_x: int, pixel_y: int) -> Vector2:
	var scale_factor: float = minf(canvas.size.x / 8.0, canvas.size.y / 8.0)
	var rendered_size: Vector2 = Vector2(8.0, 8.0) * scale_factor
	var image_origin: Vector2 = (canvas.size - rendered_size) * 0.5
	return image_origin + Vector2(float(pixel_x) + 0.5, float(pixel_y) + 0.5) * scale_factor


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
		"id": "animation_preview_smoke",
		"name": "Animation Preview Smoke",
		"width": 8,
		"height": 8,
		"fps": 8,
		"layers": [{"id": "layer_hull", "name": "Hull", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}],
		"frames": [
			{"id": "frame_a", "duration_ticks": 1, "cels": {"layer_hull": "cel_a"}},
			{"id": "frame_b", "duration_ticks": 2, "cels": {"layer_hull": "cel_b"}},
			{"id": "frame_c", "duration_ticks": 1, "cels": {"layer_hull": "cel_c"}}
		],
		"cel_contents": {
			"cel_a": {"1,1": "#ff0000"},
			"cel_b": {"1,1": "#00ff00"},
			"cel_c": {"1,1": "#0000ff"}
		},
		"placed_slots": []
	}
	var document: RefCounted = AssetDocumentScript.new()
	if not bool(document.call("load_dto", dto)):
		return null
	return document


func _make_single_frame_document() -> RefCounted:
	var dto: Dictionary = {
		"format": "dankyanz.editor_v2.asset.v1",
		"id": "animation_preview_single",
		"name": "Animation Preview Single",
		"width": 8,
		"height": 8,
		"fps": 8,
		"layers": [{"id": "layer_hull", "name": "Hull", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}],
		"frames": [{"id": "frame_only", "duration_ticks": 1, "cels": {"layer_hull": "cel_only"}}],
		"cel_contents": {"cel_only": {}},
		"placed_slots": []
	}
	var document: RefCounted = AssetDocumentScript.new()
	if not bool(document.call("load_dto", dto)):
		return null
	return document


func _cleanup() -> void:
	if FileAccess.file_exists(EXPORT_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(EXPORT_PATH))


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
