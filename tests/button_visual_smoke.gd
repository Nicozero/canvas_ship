extends SceneTree
## Renders button states and audits production menu/editor buttons.
## Run with a display server:
## xvfb-run -a env LIBGL_ALWAYS_SOFTWARE=1 godot --path . --script res://tests/button_visual_smoke.gd

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")
const MENU_SCENE: PackedScene = preload("res://scenes/main_menu.tscn")
const EDITOR_SCENE: PackedScene = preload("res://scenes/main.tscn")
const CAPTURE_DIR := "res://build/visual"
const FIXTURE_SIZE := Vector2i(260, 100)
const BUTTON_RECT := Rect2i(24, 24, 212, 52)

var failed: int = 0
var checked_buttons: int = 0


func _initialize() -> void:
	await process_frame
	await _verify_button_state_rendering()
	await _verify_production_scene(MENU_SCENE, "main_menu", Vector2i(720, 1280), 2)
	await _verify_production_scene(EDITOR_SCENE, "editor", Vector2i(720, 1280), 1)
	print("Button visual smoke: %d buttons checked, %d failed" % [checked_buttons, failed])
	quit(1 if failed > 0 else 0)


func _verify_button_state_rendering() -> void:
	var viewport: SubViewport = _create_viewport(FIXTURE_SIZE)
	var fixture: Control = Control.new()
	fixture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(fixture)

	var background: ColorRect = ColorRect.new()
	background.color = ThemeFactory.BG_ROOT
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fixture.add_child(background)

	var state_label: Label = Label.new()
	state_label.position = Vector2(24, 4)
	state_label.add_theme_font_size_override("font_size", 10)
	state_label.add_theme_color_override("font_color", ThemeFactory.TEXT_DIM)
	fixture.add_child(state_label)

	var button: Button = Button.new()
	button.text = "OPEN ASSET STUDIO"
	button.position = Vector2(BUTTON_RECT.position)
	button.size = Vector2(BUTTON_RECT.size)
	ThemeFactory.style_button(button, true, ThemeFactory.ACCENT, 16, 12, 10)
	fixture.add_child(button)

	await process_frame
	await process_frame
	state_label.text = "NORMAL"
	_expect(button.get_draw_mode() == BaseButton.DRAW_NORMAL, "fixture begins in normal state")
	var normal_image: Image = await _capture_viewport(viewport)

	var center: Vector2 = Vector2(BUTTON_RECT.position) + Vector2(BUTTON_RECT.size) * 0.5
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = center
	motion.global_position = center
	viewport.push_input(motion, true)
	await process_frame
	state_label.text = "HOVER"
	_expect(button.is_hovered(), "pointer motion enters the button")
	_expect(button.get_draw_mode() == BaseButton.DRAW_HOVER, "hover state is selected")
	var hover_image: Image = await _capture_viewport(viewport)

	var down: InputEventMouseButton = InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = center
	down.global_position = center
	viewport.push_input(down, true)
	await process_frame
	state_label.text = "PRESSED"
	var mouse_draw_mode: int = button.get_draw_mode()
	_expect(
		mouse_draw_mode == BaseButton.DRAW_PRESSED or mouse_draw_mode == BaseButton.DRAW_HOVER_PRESSED,
		"pointer down selects a pressed visual state"
	)
	var pressed_image: Image = await _capture_viewport(viewport)

	var up: InputEventMouseButton = InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = center
	up.global_position = center
	viewport.push_input(up, true)
	await process_frame
	var leave_motion: InputEventMouseMotion = InputEventMouseMotion.new()
	leave_motion.position = Vector2(4, 4)
	leave_motion.global_position = Vector2(4, 4)
	viewport.push_input(leave_motion, true)
	await process_frame

	var touch_down: InputEventScreenTouch = InputEventScreenTouch.new()
	touch_down.index = 0
	touch_down.pressed = true
	touch_down.position = center
	viewport.push_input(touch_down, true)
	await process_frame
	state_label.text = "TOUCH"
	_expect(button.get_draw_mode() == BaseButton.DRAW_PRESSED, "finger down selects the pressed visual state")
	var touch_image: Image = await _capture_viewport(viewport)
	var touch_up: InputEventScreenTouch = InputEventScreenTouch.new()
	touch_up.index = 0
	touch_up.pressed = false
	touch_up.position = center
	viewport.push_input(touch_up, true)
	await process_frame

	button.disabled = true
	await process_frame
	state_label.text = "DISABLED"
	_expect(button.get_draw_mode() == BaseButton.DRAW_DISABLED, "disabled state is selected")
	var disabled_image: Image = await _capture_viewport(viewport)

	var normal_crop: Image = normal_image.get_region(BUTTON_RECT)
	var hover_crop: Image = hover_image.get_region(BUTTON_RECT)
	var pressed_crop: Image = pressed_image.get_region(BUTTON_RECT)
	var touch_crop: Image = touch_image.get_region(BUTTON_RECT)
	var disabled_crop: Image = disabled_image.get_region(BUTTON_RECT)
	_expect(_image_difference_ratio(normal_crop, hover_crop) > 0.01, "hover rendering visibly differs from normal")
	_expect(_image_difference_ratio(hover_crop, pressed_crop) > 0.01, "mouse-pressed rendering visibly differs from hover")
	_expect(_image_difference_ratio(normal_crop, touch_crop) > 0.01, "touch-pressed rendering visibly differs from normal")
	_expect(_image_difference_ratio(normal_crop, disabled_crop) > 0.01, "disabled rendering visibly differs from normal")

	var atlas: Image = Image.create(FIXTURE_SIZE.x * 5, FIXTURE_SIZE.y, false, Image.FORMAT_RGBA8)
	var source_rect: Rect2i = Rect2i(Vector2i.ZERO, FIXTURE_SIZE)
	atlas.blit_rect(normal_image, source_rect, Vector2i.ZERO)
	atlas.blit_rect(hover_image, source_rect, Vector2i(FIXTURE_SIZE.x, 0))
	atlas.blit_rect(pressed_image, source_rect, Vector2i(FIXTURE_SIZE.x * 2, 0))
	atlas.blit_rect(touch_image, source_rect, Vector2i(FIXTURE_SIZE.x * 3, 0))
	atlas.blit_rect(disabled_image, source_rect, Vector2i(FIXTURE_SIZE.x * 4, 0))
	_save_image(atlas, CAPTURE_DIR.path_join("button_states.png"))

	viewport.queue_free()
	await process_frame


func _verify_production_scene(
	packed_scene: PackedScene,
	scene_label: String,
	viewport_size: Vector2i,
	minimum_button_count: int
) -> void:
	var viewport: SubViewport = _create_viewport(viewport_size)
	var scene_root: Control = packed_scene.instantiate() as Control
	if scene_root == null:
		_expect(false, "%s scene root is a Control" % scene_label)
		viewport.queue_free()
		return
	scene_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(scene_root)
	for _frame in range(4):
		await process_frame

	var buttons: Array[Button] = []
	_collect_buttons(scene_root, buttons)
	_expect(
		buttons.size() >= minimum_button_count,
		"%s creates at least %d visible buttons (found %d)" % [
			scene_label, minimum_button_count, buttons.size()
		]
	)
	for button: Button in buttons:
		_audit_button(button, scene_label)

	var scene_image: Image = await _capture_viewport(viewport)
	_expect(not scene_image.is_empty(), "%s viewport produces a rendered image" % scene_label)
	_expect(_count_distinct_samples(scene_image) >= 4, "%s screenshot contains visible UI detail" % scene_label)
	_save_image(scene_image, CAPTURE_DIR.path_join("%s_buttons.png" % scene_label))

	viewport.queue_free()
	await process_frame


func _audit_button(button: Button, scene_label: String) -> void:
	checked_buttons += 1
	var label: String = "%s/%s" % [scene_label, str(button.name)]
	var rect: Rect2 = button.get_global_rect()
	_expect(rect.size.x > 0.0 and rect.size.y > 0.0, "%s has non-zero rendered bounds" % label)

	for state_name: String in ["normal", "hover", "pressed", "disabled"]:
		var style: StyleBox = button.get_theme_stylebox(state_name)
		_expect(style != null, "%s resolves its %s stylebox" % [label, state_name])

	if not button.text.is_empty():
		var text_color: Color = button.get_theme_color("font_color")
		_expect(text_color.a > 0.05, "%s text color is visible" % label)
		var font: Font = button.get_theme_font("font")
		_expect(font != null, "%s resolves a font for its label" % label)

	if button.icon != null:
		_expect(
			button.icon.get_width() > 0 and button.icon.get_height() > 0,
			"%s icon texture has visible dimensions" % label
		)

	var minimum_size: Vector2 = button.get_combined_minimum_size()
	_expect(
		button.size.x + 1.0 >= minimum_size.x and button.size.y + 1.0 >= minimum_size.y,
		"%s is not smaller than its combined minimum size" % label
	)


func _collect_buttons(node: Node, output: Array[Button]) -> void:
	if node is Button:
		var button: Button = node as Button
		if button.is_visible_in_tree():
			output.append(button)
	for child: Node in node.get_children():
		_collect_buttons(child, output)


func _create_viewport(viewport_size: Vector2i) -> SubViewport:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = viewport_size
	viewport.disable_3d = true
	viewport.transparent_bg = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	return viewport


func _capture_viewport(viewport: SubViewport) -> Image:
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()


func _image_difference_ratio(first: Image, second: Image) -> float:
	if first.get_size() != second.get_size() or first.is_empty():
		return 0.0
	var changed_pixels: int = 0
	var total_pixels: int = first.get_width() * first.get_height()
	for y in range(first.get_height()):
		for x in range(first.get_width()):
			var first_luminance: float = first.get_pixel(x, y).get_luminance()
			var second_luminance: float = second.get_pixel(x, y).get_luminance()
			if absf(first_luminance - second_luminance) > 0.025:
				changed_pixels += 1
	return float(changed_pixels) / float(total_pixels)


func _count_distinct_samples(image: Image) -> int:
	var colors: Dictionary = {}
	for y_step in range(1, 9):
		for x_step in range(1, 9):
			var x: int = mini(image.get_width() - 1, image.get_width() * x_step / 9)
			var y: int = mini(image.get_height() - 1, image.get_height() * y_step / 9)
			colors[image.get_pixel(x, y).to_html(false)] = true
	return colors.size()


func _save_image(image: Image, target_path: String) -> void:
	var absolute_dir: String = ProjectSettings.globalize_path(CAPTURE_DIR)
	var error: Error = DirAccess.make_dir_recursive_absolute(absolute_dir)
	if error != OK and error != ERR_ALREADY_EXISTS:
		_expect(false, "visual capture directory can be created")
		return
	var save_error: Error = image.save_png(ProjectSettings.globalize_path(target_path))
	_expect(save_error == OK, "visual evidence saves to %s" % target_path)


func _expect(condition: bool, label: String) -> void:
	if not condition:
		failed += 1
		push_error("FAIL: " + label)
