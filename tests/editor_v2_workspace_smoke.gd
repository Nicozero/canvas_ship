extends SceneTree
## Exercises the isolated ship workspace through real Control/Button signal paths.
## Run: godot --headless --path . --script res://tests/editor_v2_workspace_smoke.gd

const WorkspaceScene: PackedScene = preload("res://editor_v2/views/editor_workspace.tscn")
const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const ProjectDocumentScript = preload("res://editor_v2/domain/project_document.gd")

var passed: int = 0
var failed: int = 0
var exit_count: int = 0


func _initialize() -> void:
	await process_frame
	await _test_viewport(Vector2i(720, 1280), "portrait")
	await _test_viewport(Vector2i(1280, 720), "landscape")
	await _test_viewport(Vector2i(960, 540), "compact desktop")
	print("Editor v2 workspace smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _test_viewport(viewport_size: Vector2i, label: String) -> void:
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

	var project: RefCounted = _make_project("ship")
	_expect(bool(workspace.call("bind_project", project)), "%s binds a valid ship-only project" % label)
	await process_frame
	await process_frame

	var session: RefCounted = workspace.call("get_session") as RefCounted
	_expect(session != null, "%s owns an EditorSession" % label)
	if session == null:
		workspace.queue_free()
		viewport.queue_free()
		await process_frame
		return

	var canvas: Control = workspace.get_node("%CanvasView") as Control
	var timeline: ScrollContainer = workspace.get_node("%TimelineView") as ScrollContainer
	var layers: PanelContainer = workspace.get_node("%LayerPanel") as PanelContainer
	var layer_scroll: ScrollContainer = layers.call("get_scroll_container") as ScrollContainer
	_expect(canvas.size.x > 120.0 and canvas.size.y > 120.0, "%s gives the canvas useful space" % label)
	_expect(canvas.call("get_preview_texture") != null, "%s renders the ship document into an ImageTexture" % label)
	_expect(
		timeline.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO
		and timeline.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED,
		"%s timeline owns horizontal scrolling only" % label
	)
	_expect(
		layer_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED
		and layer_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO,
		"%s layer panel owns vertical scrolling only" % label
	)

	var bounds: Rect2 = Rect2(Vector2.ZERO, Vector2(viewport_size))
	for node_path in ["%BackButton", "%ZoomOutButton", "%ZoomInButton", "%CanvasView", "%TimelineView", "%LayerPanel"]:
		var control: Control = workspace.get_node(node_path) as Control
		_expect(bounds.encloses(control.get_global_rect()), "%s keeps %s inside the viewport" % [label, node_path])

	var frame_button: Button = timeline.call("get_frame_button", "frame_b") as Button
	_expect(frame_button != null, "%s creates one button per frame" % label)
	if frame_button != null:
		frame_button.emit_signal("pressed")
		_expect(str(session.get("active_frame_id")) == "frame_b", "%s frame button selects by stable ID" % label)

	var layer_button: Button = layers.call("get_layer_button", "layer_detail") as Button
	_expect(layer_button != null, "%s creates one button per layer" % label)
	if layer_button != null:
		layer_button.emit_signal("pressed")
		_expect(str(session.get("active_layer_id")) == "layer_detail", "%s layer button selects by stable ID" % label)

	var zoom_in: Button = workspace.get_node("%ZoomInButton") as Button
	var zoom_before: float = float(session.get("zoom"))
	zoom_in.emit_signal("pressed")
	_expect(float(session.get("zoom")) > zoom_before, "%s zoom control updates transient session state" % label)

	exit_count = 0
	workspace.exit_requested.connect(Callable(self, "_on_exit_requested"))
	var back_button: Button = workspace.get_node("%BackButton") as Button
	back_button.emit_signal("pressed")
	_expect(exit_count == 1, "%s back button emits the workspace exit signal" % label)

	var no_ship_project: RefCounted = _make_project("other")
	_expect(not bool(workspace.call("bind_project", no_ship_project)), "%s rejects projects without the ship profile" % label)
	_expect(workspace.call("get_session") == session, "%s failed bind leaves the current session intact" % label)

	workspace.queue_free()
	viewport.queue_free()
	await process_frame


func _make_project(profile_id: String) -> RefCounted:
	var asset: RefCounted = AssetDocumentScript.new()
	var asset_dto: Dictionary = {
		"format": "dankyanz.editor_v2.asset.v1",
		"id": "asset_%s" % profile_id,
		"name": "Ship Preview",
		"width": 16,
		"height": 16,
		"fps": 8,
		"frame_idx": 0,
		"layers": [
			{"id": "layer_hull", "name": "Hull", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"},
			{"id": "layer_detail", "name": "Details", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}
		],
		"frames": [
			{
				"id": "frame_a",
				"duration_ticks": 2,
				"cels": {"layer_hull": "cel_a_hull", "layer_detail": "cel_a_detail"}
			},
			{
				"id": "frame_b",
				"duration_ticks": 3,
				"cels": {"layer_hull": "cel_b_hull", "layer_detail": "cel_b_detail"}
			}
		],
		"cel_contents": {
			"cel_a_hull": {"7,5": "#00e5ff", "7,6": "#00e5ff", "8,6": "#00e5ff"},
			"cel_a_detail": {"7,4": "#ffffff"},
			"cel_b_hull": {"6,5": "#00e5ff", "7,6": "#00e5ff", "8,5": "#00e5ff"},
			"cel_b_detail": {"7,7": "#ffffff"}
		},
		"placed_slots": []
	}
	if not bool(asset.call("load_dto", asset_dto)):
		return null

	var project: RefCounted = ProjectDocumentScript.new()
	project.set("profiles", {profile_id: asset})
	project.set("profile_order", [profile_id])
	project.set("active_profile_id", profile_id)
	project.set("libraries", {})
	project.set("library_order", {})
	project.set("custom_templates", [])
	project.set("project_settings", {})
	project.set("mounted_overrides", {})
	return project


func _on_exit_requested() -> void:
	exit_count += 1


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
