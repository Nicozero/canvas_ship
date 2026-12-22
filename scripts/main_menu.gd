extends Control
## DANKYANZ // Interactive Pixel-Art Title Menu

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")
const TitleBackdrop = preload("res://scripts/ui/title_menu_backdrop.gd")

var _theme: Theme
var _backdrop: Control
var _settings_overlay: ColorRect


func _ready() -> void:
	_theme = ThemeFactory.make_app_theme()
	_build_menu()


func _build_menu() -> void:
	theme = _theme

	_backdrop = TitleBackdrop.new()
	_backdrop.name = "TitleBackdrop"
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)

	var margins := MarginContainer.new()
	margins.set_anchors_preset(Control.PRESET_FULL_RECT)
	margins.add_theme_constant_override("margin_left", 28)
	margins.add_theme_constant_override("margin_right", 28)
	margins.add_theme_constant_override("margin_top", 30)
	margins.add_theme_constant_override("margin_bottom", 22)
	add_child(margins)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	margins.add_child(layout)

	var heading := VBoxContainer.new()
	heading.add_theme_constant_override("separation", 7)
	layout.add_child(heading)

	var eyebrow := Label.new()
	eyebrow.text = "A DANMAKU CREATION STUDIO"
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eyebrow.add_theme_font_size_override("font_size", 12)
	eyebrow.add_theme_color_override("font_color", ThemeFactory.ACCENT)
	heading.add_child(eyebrow)

	var title := Label.new()
	title.text = "DANKYANZ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", Color("#f0f8ff"))
	title.add_theme_color_override("font_shadow_color", Color("#087eaa"))
	title.add_theme_constant_override("shadow_offset_x", 3)
	title.add_theme_constant_override("shadow_offset_y", 3)
	heading.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "BUILD YOUR SHIP. SHAPE THE BULLET HELL."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 10)
	subtitle.add_theme_color_override("font_color", ThemeFactory.TEXT_DIM)
	heading.add_child(subtitle)

	var flexible_space := Control.new()
	flexible_space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(flexible_space)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(320, 0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ThemeFactory.style_panel(panel, Color("#0d1728"), Color("#315477"), 10, 18, 16)
	layout.add_child(panel)

	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	panel.add_child(actions)

	var section := Label.new()
	section.text = "SELECT DESTINATION"
	section.add_theme_font_size_override("font_size", 10)
	section.add_theme_color_override("font_color", ThemeFactory.TEXT_DIM)
	actions.add_child(section)

	var play_button := Button.new()
	play_button.name = "PlayButton"
	play_button.text = "PLAY  //  COMING SOON"
	play_button.disabled = true
	play_button.custom_minimum_size = Vector2(0, 52)
	ThemeFactory.style_button(play_button, false, ThemeFactory.TEXT_MUTED, 14, 12, 8)
	actions.add_child(play_button)

	var editor_button := Button.new()
	editor_button.name = "EditorButton"
	editor_button.text = "R&D  /  ASSET EDITOR"
	editor_button.custom_minimum_size = Vector2(0, 58)
	ThemeFactory.style_button(editor_button, true, ThemeFactory.ACCENT, 16, 12, 9)
	editor_button.pressed.connect(_open_editor)
	actions.add_child(editor_button)

	var settings_button := Button.new()
	settings_button.name = "SettingsButton"
	settings_button.text = "SETTINGS"
	settings_button.custom_minimum_size = Vector2(0, 48)
	ThemeFactory.style_button(settings_button, false, ThemeFactory.TEXT_DIM, 13, 12, 7)
	settings_button.pressed.connect(_toggle_settings)
	actions.add_child(settings_button)

	var quit_button := Button.new()
	quit_button.name = "QuitButton"
	quit_button.text = "QUIT"
	quit_button.custom_minimum_size = Vector2(0, 44)
	ThemeFactory.style_button(quit_button, false, ThemeFactory.TEXT_DIM, 12, 12, 6)
	quit_button.pressed.connect(_quit_app)
	actions.add_child(quit_button)

	var footer := Label.new()
	footer.text = "GODOT 4.8  •  DANKYANZ"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_size_override("font_size", 10)
	footer.add_theme_color_override("font_color", ThemeFactory.TEXT_MUTED)
	layout.add_child(footer)

	_build_settings_overlay()


func _build_settings_overlay() -> void:
	_settings_overlay = ColorRect.new()
	_settings_overlay.name = "SettingsOverlay"
	_settings_overlay.color = Color(0.01, 0.025, 0.06, 0.88)
	_settings_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_overlay.visible = false
	_settings_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_settings_overlay)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -160.0
	panel.offset_top = -132.0
	panel.offset_right = 160.0
	panel.offset_bottom = 132.0
	ThemeFactory.style_panel(panel, ThemeFactory.BG_PANEL, ThemeFactory.BORDER_BRIGHT, 10, 18, 16)
	_settings_overlay.add_child(panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	panel.add_child(content)

	var heading := Label.new()
	heading.text = "TITLE SCREEN SETTINGS"
	heading.add_theme_font_size_override("font_size", 13)
	heading.add_theme_color_override("font_color", ThemeFactory.ACCENT)
	content.add_child(heading)

	var starfield_toggle := CheckButton.new()
	starfield_toggle.name = "StarfieldToggle"
	starfield_toggle.text = "Animated starfield"
	starfield_toggle.button_pressed = true
	starfield_toggle.toggled.connect(_on_starfield_toggled)
	content.add_child(starfield_toggle)

	var ship_toggle := CheckButton.new()
	ship_toggle.name = "ShipFollowToggle"
	ship_toggle.text = "Ship follows pointer / touch"
	ship_toggle.button_pressed = true
	ship_toggle.toggled.connect(_on_ship_follow_toggled)
	content.add_child(ship_toggle)

	var close_button := Button.new()
	close_button.text = "DONE"
	close_button.custom_minimum_size.y = 46
	ThemeFactory.style_button(close_button, true, ThemeFactory.ACCENT, 13, 10, 6)
	close_button.pressed.connect(_toggle_settings)
	content.add_child(close_button)


func _on_starfield_toggled(enabled: bool) -> void:
	_backdrop.call("set_starfield_enabled", enabled)


func _on_ship_follow_toggled(enabled: bool) -> void:
	_backdrop.call("set_ship_follow_enabled", enabled)


func _toggle_settings() -> void:
	_settings_overlay.visible = not _settings_overlay.visible


func _open_editor() -> void:
	var error: Error = get_tree().change_scene_to_file("res://scenes/main.tscn")
	if error != OK:
		push_error("Could not open Asset Studio. Error code: %s" % error)


func _quit_app() -> void:
	get_tree().quit()
