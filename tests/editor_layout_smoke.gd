extends SceneTree
## Verifies that the responsive editor workspace uses its available space in both orientations.
## Run with: godot --headless --path . --script res://tests/editor_layout_smoke.gd

const EDITOR_SCENE: PackedScene = preload("res://scenes/main.tscn")

var failed: int = 0

func _initialize() -> void:
	await process_frame
	await _verify_layout(Vector2i(720, 1280), "portrait")
	await _verify_layout(Vector2i(1280, 720), "landscape")
	print("Editor layout smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _expect(condition: bool, label: String) -> void:
	if not condition:
		failed += 1
		push_error("FAIL: " + label)

func _verify_layout(viewport_size: Vector2i, orientation: String) -> void:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = viewport_size
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)

	var editor: Control = EDITOR_SCENE.instantiate() as Control
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(editor)
	await process_frame
	await process_frame

	var editor_state: RefCounted = editor.get("state") as RefCounted
	editor_state.set("layout_override", "auto")
	_expect(
		int(editor.call("_get_requested_screen_orientation")) == DisplayServer.SCREEN_SENSOR,
		"Auto follows the device orientation sensor"
	)
	editor_state.set("layout_override", orientation)
	var expected_orientation: int = DisplayServer.SCREEN_PORTRAIT if orientation == "portrait" else DisplayServer.SCREEN_LANDSCAPE
	_expect(
		int(editor.call("_get_requested_screen_orientation")) == expected_orientation,
		"%s requests the matching mobile orientation" % orientation
	)
	editor.call("_apply_layout_orientation")
	await process_frame
	await process_frame

	var workspace: BoxContainer = editor.get("_workspace") as BoxContainer
	var canvas_host: Control = editor.get("_canvas_host") as Control
	var side_panel: Control = editor.get("_side_panel") as Control
	var is_portrait: bool = orientation == "portrait"
	_expect(workspace.vertical == is_portrait, "%s uses the expected workspace axis" % orientation)

	var workspace_rect: Rect2 = workspace.get_global_rect()
	var canvas_rect: Rect2 = canvas_host.get_global_rect()
	var side_rect: Rect2 = side_panel.get_global_rect()
	if is_portrait:
		_expect(canvas_host.size.y > side_panel.size.y, "portrait canvas receives flexible vertical space")
		var last_child_edge: float = maxf(canvas_rect.end.y, side_rect.end.y)
		_expect(absf(workspace_rect.end.y - last_child_edge) <= 2.0, "portrait workspace has no unused bottom area")
	else:
		_expect(canvas_host.size.x > side_panel.size.x, "landscape canvas receives flexible horizontal space")
		var last_child_edge: float = maxf(canvas_rect.end.x, side_rect.end.x)
		_expect(absf(workspace_rect.end.x - last_child_edge) <= 2.0, "landscape workspace has no unused right area")

	editor.queue_free()
	viewport.queue_free()
	await process_frame
