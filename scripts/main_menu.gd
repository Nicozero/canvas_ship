extends Control
## DANKYANZ // Main Menu

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")
const EDITOR_SCENE_PATH := "res://scenes/main.tscn"
const PLAY_SCENE_PATH := "res://scenes/play_mode.tscn"
const SETTINGS_PATH := "user://dankyanz_settings.cfg"

var _theme: Theme
var _editor_load_requested: bool = false
var _editor_load_started: bool = false
var _settings_overlay: Control
var _fullscreen_toggle: CheckButton
var _volume_slider: HSlider
var _volume_value: Label
var _loading_overlay: Control
var _loading_status: Label
var _loading_bar: ProgressBar
var _settings: ConfigFile = ConfigFile.new()

func _ready() -> void:
	_theme = ThemeFactory.make_app_theme()
	theme = _theme
	_load_settings()
	_build_menu()
	# Preload editor resources in the background while the player is on the menu.
	var request_error: Error = ResourceLoader.load_threaded_request(
		EDITOR_SCENE_PATH, "PackedScene", true)
	_editor_load_started = request_error == OK
	if not _editor_load_started:
		push_warning("Editor scene background preload could not start: %s" % error_string(request_error))

func _process(_delta: float) -> void:
	if not _editor_load_requested:
		return
	var progress: Array = []
	var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(
		EDITOR_SCENE_PATH, progress)
	if not progress.is_empty():
		_loading_bar.value = float(progress[0]) * 100.0
	match status:
		ResourceLoader.THREAD_LOAD_LOADED:
			set_process(false)
			var packed_scene: PackedScene = ResourceLoader.load_threaded_get(
				EDITOR_SCENE_PATH) as PackedScene
			if packed_scene == null:
				_show_editor_load_error("The editor scene could not be loaded.")
				return
			var change_error: Error = get_tree().change_scene_to_packed(packed_scene)
			if change_error != OK:
				_show_editor_load_error("Could not open the editor: %s" % error_string(change_error))
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			set_process(false)
			_show_editor_load_error("Editor loading failed. Please try again.")

func _build_menu() -> void:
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
	eyebrow.text = "SHMUP CREATION STUDIO"
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eyebrow.add_theme_font_size_override("font_size", 12)
	eyebrow.add_theme_color_override("font_color", ThemeFactory.ACCENT)
	content.add_child(eyebrow)

	var title := Label.new()
	title.text = "DANKYANZ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", ThemeFactory.TEXT_MAIN)
	content.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "DESIGN THE SHIP. CREATE THE DANMAKU."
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
	actions.add_theme_constant_override("separation", 10)
	panel.add_child(actions)

	var section := Label.new()
	section.text = "MAIN MENU"
	section.add_theme_font_size_override("font_size", 11)
	section.add_theme_color_override("font_color", ThemeFactory.TEXT_DIM)
	actions.add_child(section)

	var play_button := _make_menu_button("PLAY", true, ThemeFactory.SUCCESS, 58)
	play_button.pressed.connect(_open_play)
	actions.add_child(play_button)
	play_button.call_deferred("grab_focus")

	var editor_button := _make_menu_button("R&D (EDITOR)", false, ThemeFactory.ACCENT, 58)
	editor_button.pressed.connect(_open_editor)
	actions.add_child(editor_button)

	var settings_button := _make_menu_button("SETTINGS", false, ThemeFactory.TEXT_MAIN, 48)
	settings_button.pressed.connect(_open_settings)
	actions.add_child(settings_button)

	var description := Label.new()
	description.text = "Playtest your current ship, or open the studio to create and animate assets."
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_font_size_override("font_size", 12)
	description.add_theme_color_override("font_color", ThemeFactory.TEXT_DIM)
	actions.add_child(description)

	var footer_row := HBoxContainer.new()
	footer_row.add_theme_constant_override("separation", 8)
	content.add_child(footer_row)

	var footer := Label.new()
	footer.text = "GODOT 4.8  •  DANKYANZ"
	footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_size_override("font_size", 10)
	footer.add_theme_color_override("font_color", ThemeFactory.TEXT_MUTED)
	footer_row.add_child(footer)

	var quit_button := Button.new()
	quit_button.text = "QUIT"
	quit_button.custom_minimum_size = Vector2(72, 36)
	ThemeFactory.style_button(quit_button, false, ThemeFactory.TEXT_DIM, 11, 8, 4)
	quit_button.pressed.connect(_quit_app)
	footer_row.add_child(quit_button)

	_build_settings_overlay()
	_build_loading_overlay()

func _make_menu_button(button_text: String, primary: bool, accent: Color, height: float) -> Button:
	var button := Button.new()
	button.text = button_text
	button.custom_minimum_size = Vector2(0, height)
	button.focus_mode = Control.FOCUS_ALL
	ThemeFactory.style_button(button, primary, accent, 15, 12, 9)
	return button

func _build_settings_overlay() -> void:
	_settings_overlay = Control.new()
	_settings_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_overlay.visible = false
	_settings_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_settings_overlay)

	var shade := ColorRect.new()
	shade.color = Color(0.015, 0.025, 0.045, 0.88)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_overlay.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(320, 0)
	ThemeFactory.style_panel(panel, ThemeFactory.BG_PANEL, ThemeFactory.BORDER_BRIGHT, 14, 18, 18)
	center.add_child(panel)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	panel.add_child(body)

	var heading := Label.new()
	heading.text = "SETTINGS"
	heading.add_theme_font_size_override("font_size", 18)
	heading.add_theme_color_override("font_color", ThemeFactory.ACCENT)
	body.add_child(heading)

	_fullscreen_toggle = CheckButton.new()
	_fullscreen_toggle.text = "Fullscreen"
	_fullscreen_toggle.button_pressed = (
		DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	)
	_fullscreen_toggle.toggled.connect(_on_fullscreen_toggled)
	body.add_child(_fullscreen_toggle)

	var volume_row := HBoxContainer.new()
	volume_row.add_theme_constant_override("separation", 8)
	var volume_label := Label.new()
	volume_label.text = "Master volume"
	volume_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	volume_row.add_child(volume_label)
	_volume_value = Label.new()
	_volume_value.custom_minimum_size.x = 42
	_volume_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	volume_row.add_child(_volume_value)
	body.add_child(volume_row)

	_volume_slider = HSlider.new()
	_volume_slider.min_value = 0.0
	_volume_slider.max_value = 100.0
	_volume_slider.step = 1.0
	_volume_slider.value = float(_settings.get_value("audio", "master_volume", 100.0))
	_volume_slider.value_changed.connect(_on_volume_changed)
	body.add_child(_volume_slider)
	_update_volume_label(_volume_slider.value)
	_apply_master_volume(_volume_slider.value)

	var close_button := _make_menu_button("BACK", true, ThemeFactory.ACCENT, 44)
	close_button.pressed.connect(_close_settings)
	body.add_child(close_button)

func _build_loading_overlay() -> void:
	_loading_overlay = Control.new()
	_loading_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_overlay.visible = false
	_loading_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_loading_overlay)

	var shade := ColorRect.new()
	shade.color = Color(0.015, 0.025, 0.045, 0.94)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_overlay.add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_overlay.add_child(center)

	var body := VBoxContainer.new()
	body.custom_minimum_size.x = 280
	body.add_theme_constant_override("separation", 12)
	center.add_child(body)

	_loading_status = Label.new()
	_loading_status.text = "PREPARING EDITOR..."
	_loading_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_status.add_theme_color_override("font_color", ThemeFactory.ACCENT)
	body.add_child(_loading_status)

	_loading_bar = ProgressBar.new()
	_loading_bar.min_value = 0.0
	_loading_bar.max_value = 100.0
	_loading_bar.show_percentage = true
	body.add_child(_loading_bar)

func _open_play() -> void:
	var error: Error = get_tree().change_scene_to_file(PLAY_SCENE_PATH)
	if error != OK:
		push_error("Could not open Play mode. Error code: %s" % error)

func _open_editor() -> void:
	_settings_overlay.visible = false
	_loading_overlay.visible = true
	_loading_status.text = "LOADING R&D EDITOR..."
	_loading_bar.value = 0.0
	_editor_load_requested = true
	set_process(true)
	var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(
		EDITOR_SCENE_PATH)
	if status in [ResourceLoader.THREAD_LOAD_INVALID_RESOURCE, ResourceLoader.THREAD_LOAD_FAILED]:
		var request_error: Error = ResourceLoader.load_threaded_request(
			EDITOR_SCENE_PATH, "PackedScene", true)
		if request_error != OK:
			_show_editor_load_error("Could not start editor loading: %s" % error_string(request_error))

func _show_editor_load_error(message: String) -> void:
	_editor_load_requested = false
	_loading_overlay.visible = false
	_show_message(message)

func _show_message(message: String) -> void:
	var dialog := AcceptDialog.new()
	dialog.dialog_text = message
	dialog.title = "DANKYANZ"
	add_child(dialog)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()

func _open_settings() -> void:
	_settings_overlay.visible = true
	_fullscreen_toggle.grab_focus()

func _close_settings() -> void:
	_settings_overlay.visible = false

func _on_fullscreen_toggled(enabled: bool) -> void:
	var mode: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_FULLSCREEN
	if not enabled:
		mode = DisplayServer.WINDOW_MODE_WINDOWED
	DisplayServer.window_set_mode(mode)
	if not enabled:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
	_settings.set_value("display", "fullscreen", enabled)
	_save_settings()

func _on_volume_changed(value: float) -> void:
	_apply_master_volume(value)
	_update_volume_label(value)
	_settings.set_value("audio", "master_volume", value)
	_save_settings()

func _apply_master_volume(value: float) -> void:
	var master_bus: int = AudioServer.get_bus_index("Master")
	if master_bus >= 0:
		AudioServer.set_bus_volume_linear(master_bus, clampf(value / 100.0, 0.0, 1.0))

func _update_volume_label(value: float) -> void:
	_volume_value.text = "%d%%" % roundi(value)

func _load_settings() -> void:
	var load_error: Error = _settings.load(SETTINGS_PATH)
	if load_error != OK and load_error != ERR_FILE_NOT_FOUND:
		push_warning("Could not load settings: %s" % error_string(load_error))
	var fullscreen: bool = bool(_settings.get_value("display", "fullscreen", false))
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

func _save_settings() -> void:
	var save_error: Error = _settings.save(SETTINGS_PATH)
	if save_error != OK:
		push_warning("Could not save settings: %s" % error_string(save_error))

func _quit_app() -> void:
	get_tree().quit()
