extends SceneTree
## Verifies that the responsive editor workspace uses its available space in both orientations.
## Run with: godot --headless --path . --script res://tests/editor_layout_smoke.gd

const EDITOR_SCENE: PackedScene = preload("res://scenes/main.tscn")
const ContextMenuScript = preload("res://scripts/ui/context_menu.gd")

var failed: int = 0

func _initialize() -> void:
	await process_frame
	for size in [Vector2i(720, 1280), Vector2i(360, 640), Vector2i(320, 568)]:
		await _verify_layout(size, "portrait")
	for size in [Vector2i(1280, 720), Vector2i(640, 360), Vector2i(568, 320)]:
		await _verify_layout(size, "landscape")
	await _verify_context_menu_bounds(Vector2i(320, 568))
	await _verify_context_menu_bounds(Vector2i(568, 320))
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
	if viewport_size.x < 600:
		_print_minimum_tree(side_panel, 0)
	var viewport_rect: Rect2 = Rect2(Vector2.ZERO, Vector2(viewport_size))
	_expect(viewport_rect.encloses(canvas_rect), "%s canvas stays inside the viewport at %s" % [orientation, viewport_size])
	_expect(viewport_rect.encloses(side_rect), "%s inspector stays inside the viewport at %s" % [orientation, viewport_size])
	if is_portrait:
		_expect(canvas_host.size.y >= 120.0, "portrait canvas retains a usable minimum height")
		_expect(side_panel.custom_minimum_size.y >= 260.0 and side_panel.custom_minimum_size.y <= 330.0, "portrait inspector rail uses bounded height")
		_expect(canvas_rect.end.y <= side_rect.position.y + 2.0, "portrait canvas and inspector do not overlap")
		var last_child_edge: float = maxf(canvas_rect.end.y, side_rect.end.y)
		_expect(absf(workspace_rect.end.y - last_child_edge) <= 2.0, "portrait workspace has no unused bottom area")
	else:
		_expect(canvas_host.size.x >= 180.0, "landscape canvas retains a usable minimum width")
		_expect(side_panel.custom_minimum_size.x >= 260.0 and side_panel.custom_minimum_size.x <= 360.0, "landscape inspector rail uses bounded width")
		_expect(canvas_rect.end.x <= side_rect.position.x + 2.0, "landscape canvas and inspector do not overlap")
		var last_child_edge: float = maxf(canvas_rect.end.x, side_rect.end.x)
		_expect(absf(workspace_rect.end.x - last_child_edge) <= 2.0, "landscape workspace has no unused right area")

	var frame_strip: Control = editor.get("_frame_strip_view") as Control
	var timeline_view: Control = editor.get("_timeline_view") as Control
	_expect(frame_strip.size.x <= side_rect.size.x + 1.0, "frame strip scrolls within the inspector width at %s" % viewport_size)
	_expect(timeline_view.size.x <= side_rect.size.x + 1.0, "timeline scrolls within the inspector width at %s" % viewport_size)

	var profile_button: Button = editor.get("_profile_btn") as Button
	var toolbar: Control = profile_button.get_parent() as Control
	var toolbar_rect: Rect2 = toolbar.get_global_rect()
	for button_name in ["_profile_btn", "_undo_btn", "_redo_btn", "_play_btn", "_top_more_btn"]:
		var toolbar_button: Button = editor.get(button_name) as Button
		var button_rect: Rect2 = toolbar_button.get_global_rect()
		_expect(button_rect.position.x >= toolbar_rect.position.x - 1.0, "%s stays inside the toolbar at %s" % [button_name, viewport_size])
		_expect(button_rect.end.x <= toolbar_rect.end.x + 1.0, "%s does not overflow the toolbar at %s" % [button_name, viewport_size])
	if viewport_size.x < 390:
		_expect(is_equal_approx(profile_button.custom_minimum_size.x, 82.0), "compact portrait profile button contracts")

	editor.queue_free()
	viewport.queue_free()
	await process_frame


func _verify_context_menu_bounds(viewport_size: Vector2i) -> void:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = viewport_size
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var menu: CanvasLayer = ContextMenuScript.new()
	viewport.add_child(menu)
	await process_frame
	var entries: Array = []
	for index in range(6):
		entries.append({
			"label": "Context action %d" % (index + 1),
			"callback": Callable(self, "_noop"),
		})
	menu.call("open_menu", Vector2(viewport_size.x - 1.0, viewport_size.y - 1.0), entries)
	await process_frame
	var panel: Control = menu.get("_panel") as Control
	var panel_rect: Rect2 = panel.get_global_rect()
	_expect(panel_rect.position.x >= 9.0, "context menu left margin is visible at %s" % viewport_size)
	_expect(panel_rect.position.y >= 11.0, "context menu top margin is visible at %s" % viewport_size)
	_expect(panel_rect.end.x <= float(viewport_size.x) - 9.0, "context menu right edge stays inside %s" % viewport_size)
	_expect(panel_rect.end.y <= float(viewport_size.y) - 11.0, "context menu bottom edge stays inside %s" % viewport_size)
	_expect(panel_rect.size.x <= float(viewport_size.x) - 18.0, "context menu width fits %s" % viewport_size)
	menu.queue_free()
	viewport.queue_free()
	await process_frame


func _noop() -> void:
	pass


func _print_minimum_tree(node: Control, depth: int) -> void:
	print("MIN %s%s class=%s size=%s combined=%s custom=%s" % [
		"  ".repeat(depth), node.name, node.get_class(), node.size,
		node.get_combined_minimum_size(), node.custom_minimum_size
	])
	for child in node.get_children():
		if child is Control:
			_print_minimum_tree(child as Control, depth + 1)
