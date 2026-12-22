extends Control
## STARFORGE // Main Menu

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")

func _ready() -> void:
	_theme = ThemeFactory.make_app_theme()
	_build_menu()

var _theme: Theme

func _build_menu() -> void:
	theme = _theme

	var background := ColorRect.new()
	background.color = ThemeFactory.BG_ROOT
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.add_theme_constant_override("margin_left", 20)
	center.add_theme_constant_override("margin_right", 20)
	center.add_theme_constant_override("margin_top", 24)
	center.add_theme_constant_override("margin_bottom", 24)
	add_child(center)

	var content := VBoxContainer.new()
	content.custom_minimum_size = Vector2(320, 0)
	content.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	content.add_theme_constant_override("separation", 14)
	center.add_child(content)

	var eyebrow := Label.new()
	eyebrow.text = "SHMUP ASSET WORKSHOP"
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eyebrow.add_theme_font_size_override("font_size", 12)
	eyebrow.add_theme_color_override("font_color", ThemeFactory.ACCENT)
	content.add_child(eyebrow)

	var title := Label.new()
	title.text = "STARFORGE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", ThemeFactory.TEXT_MAIN)
	content.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "DESIGN THE SHIP. BUILD THE ARSENAL."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 11)
	subtitle.add_theme_color_override("font_color", ThemeFactory.TEXT_DIM)
	content.add_child(subtitle)

	var spacer := Control.new()
	spacer.custom_minimum_size.y = 22
	content.add_child(spacer)

	var panel := PanelContainer.new()
	ThemeFactory.style_panel(panel, ThemeFactory.BG_PANEL, ThemeFactory.BORDER_BRIGHT, 14, 18, 18)
	content.add_child(panel)

	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	panel.add_child(actions)

	var section := Label.new()
	section.text = "WORKSPACE"
	section.add_theme_font_size_override("font_size", 11)
	section.add_theme_color_override("font_color", ThemeFactory.TEXT_DIM)
	actions.add_child(section)

	var editor_button := Button.new()
	editor_button.text = "OPEN ASSET STUDIO"
	editor_button.custom_minimum_size = Vector2(0, 60)
	ThemeFactory.style_button(editor_button, true, ThemeFactory.ACCENT, 16, 12, 10)
	editor_button.pressed.connect(_open_editor)
	actions.add_child(editor_button)

	var description := Label.new()
	description.text = "Create and animate ships, weapons, bullets, and effects."
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_font_size_override("font_size", 12)
	description.add_theme_color_override("font_color", ThemeFactory.TEXT_DIM)
	actions.add_child(description)

	var divider := HSeparator.new()
	divider.add_theme_color_override("separator", ThemeFactory.BORDER)
	actions.add_child(divider)

	var quit_button := Button.new()
	quit_button.text = "QUIT"
	quit_button.custom_minimum_size = Vector2(0, 48)
	ThemeFactory.style_button(quit_button, false, ThemeFactory.TEXT_DIM, 14, 12, 8)
	quit_button.pressed.connect(_quit_app)
	actions.add_child(quit_button)

	var footer := Label.new()
	footer.text = "GODOT 4.8  •  STARFORGE ASSET STUDIO"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_size_override("font_size", 10)
	footer.add_theme_color_override("font_color", ThemeFactory.TEXT_MUTED)
	content.add_child(footer)

func _open_editor() -> void:
	var error := get_tree().change_scene_to_file("res://scenes/main.tscn")
	if error != OK:
		push_error("Could not open Asset Studio. Error code: %s" % error)

func _quit_app() -> void:
	get_tree().quit()
