extends Control
## DANKYANZ // Interactive Pixel-Art Title Menu

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")
const TitleBackdrop = preload("res://scripts/ui/title_menu_backdrop.gd")
const EDITOR_SCENE_PATH: String = "res://scenes/main.tscn"
const PLAY_SCENE_PATH: String = "res://scenes/play_mode.tscn"
const SETTINGS_PATH: String = "user://settings.cfg"

var _theme: Theme
var _backdrop: Control
var _settings_overlay: ColorRect
var _loading_overlay: ColorRect
var _loading_label: Label
var _loading_progress: ProgressBar
var _editor_button: Button
var _editor_preload_requested: bool = false
var _editor_load_in_progress: bool = false
var _starfield_enabled: bool = true
var _ship_follow_enabled: bool = true
var _fullscreen_enabled: bool = false
var _master_volume: float = 1.0
var _volume_value_label: Label


func _ready() -> void:
	_load_settings()
	_theme = ThemeFactory.make_app_theme()
	# Start parsing the editor scene while the player is still on the title screen.
	# This moves resource I/O and scene parsing off the tap-to-open critical path.
	_request_editor_preload()
	_build_menu()


func _build_menu() -> void:
	theme = _theme

	_backdrop = TitleBackdrop.new()
	_backdrop.name = "TitleBackdrop"
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)
	_backdrop.call("set_starfield_enabled", _starfield_enabled)
	_backdrop.call("set_ship_follow_enabled", _ship_follow_enabled)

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
	play_button.text = "PLAY"
	play_button.disabled = false
	play_button.custom_minimum_size = Vector2(0, 52)
	ThemeFactory.style_button(play_button, false, ThemeFactory.ACCENT, 14, 12, 8)
	play_button.pressed.connect(_open_play)
	actions.add_child(play_button)

	var editor_button := Button.new()
	editor_button.name = "EditorButton"
	_editor_button = editor_button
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
	_build_loading_overlay()


func _build_loading_overlay() -> void:
	_loading_overlay = ColorRect.new()
	_loading_overlay.name = "EditorLoadingOverlay"
	_loading_overlay.color = Color(0.015, 0.025, 0.045, 0.96)
	_loading_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_loading_overlay.visible = false
	add_child(_loading_overlay)

	var panel: PanelContainer = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -164.0
	panel.offset_top = -54.0
	panel.offset_right = 164.0
	panel.offset_bottom = 54.0
	ThemeFactory.style_panel(panel, ThemeFactory.BG_PANEL, ThemeFactory.BORDER_BRIGHT, 10, 18, 14)
	_loading_overlay.add_child(panel)

	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)

	_loading_label = Label.new()
	_loading_label.text = "PREPARING ASSET STUDIO"
	_loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_label.add_theme_font_size_override("font_size", 12)
	_loading_label.add_theme_color_override("font_color", ThemeFactory.TEXT_MAIN)
	content.add_child(_loading_label)

	_loading_progress = ProgressBar.new()
	_loading_progress.custom_minimum_size = Vector2(280.0, 14.0)
	_loading_progress.min_value = 0.0
	_loading_progress.max_value = 100.0
	_loading_progress.value = 0.0
	_loading_progress.show_percentage = false
	content.add_child(_loading_progress)


func _request_editor_preload() -> void:
	var request_error: Error = ResourceLoader.load_threaded_request(
		EDITOR_SCENE_PATH, "PackedScene"
	)
	_editor_preload_requested = request_error == OK or request_error == ERR_BUSY
	if not _editor_preload_requested:
		push_warning("Editor scene preload could not start. Error code: %d" % int(request_error))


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
	panel.offset_left = -170.0
	panel.offset_top = -184.0
	panel.offset_right = 170.0
	panel.offset_bottom = 184.0
	ThemeFactory.style_panel(panel, ThemeFactory.BG_PANEL, ThemeFactory.BORDER_BRIGHT, 10, 18, 16)
	_settings_overlay.add_child(panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	panel.add_child(content)

	var heading := Label.new()
	heading.text = "SETTINGS"
	heading.add_theme_font_size_override("font_size", 13)
	heading.add_theme_color_override("font_color", ThemeFactory.ACCENT)
	content.add_child(heading)

	var starfield_toggle := CheckButton.new()
	starfield_toggle.name = "StarfieldToggle"
	starfield_toggle.text = "Animated starfield"
	starfield_toggle.button_pressed = _starfield_enabled
	starfield_toggle.toggled.connect(_on_starfield_toggled)
	content.add_child(starfield_toggle)

	var ship_toggle := CheckButton.new()
	ship_toggle.name = "ShipFollowToggle"
	ship_toggle.text = "Ship follows pointer / touch"
	ship_toggle.button_pressed = _ship_follow_enabled
	ship_toggle.toggled.connect(_on_ship_follow_toggled)
	content.add_child(ship_toggle)

	var fullscreen_toggle := CheckButton.new()
	fullscreen_toggle.name = "FullscreenToggle"
	fullscreen_toggle.text = "Fullscreen (desktop)"
	fullscreen_toggle.button_pressed = _fullscreen_enabled
	fullscreen_toggle.disabled = not OS.has_feature("pc")
	fullscreen_toggle.toggled.connect(_on_fullscreen_toggled)
	content.add_child(fullscreen_toggle)

	var volume_heading := Label.new()
	volume_heading.text = "MASTER VOLUME"
	volume_heading.add_theme_font_size_override("font_size", 10)
	volume_heading.add_theme_color_override("font_color", ThemeFactory.TEXT_DIM)
	content.add_child(volume_heading)

	var volume_row := HBoxContainer.new()
	volume_row.add_theme_constant_override("separation", 8)
	content.add_child(volume_row)

	var volume_slider := HSlider.new()
	volume_slider.name = "MasterVolumeSlider"
	volume_slider.min_value = 0.0
	volume_slider.max_value = 100.0
	volume_slider.step = 1.0
	volume_slider.value = _master_volume * 100.0
	volume_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	volume_slider.custom_minimum_size = Vector2(220.0, 28.0)
	volume_slider.value_changed.connect(_on_master_volume_changed)
	volume_row.add_child(volume_slider)

	_volume_value_label = Label.new()
	_volume_value_label.name = "MasterVolumeValue"
	_volume_value_label.custom_minimum_size.x = 42.0
	_volume_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_volume_value_label.text = "%d%%" % roundi(_master_volume * 100.0)
	volume_row.add_child(_volume_value_label)

	var close_button := Button.new()
	close_button.name = "SettingsDoneButton"
	close_button.text = "DONE"
	close_button.custom_minimum_size.y = 46
	ThemeFactory.style_button(close_button, true, ThemeFactory.ACCENT, 13, 10, 6)
	close_button.pressed.connect(_toggle_settings)
	content.add_child(close_button)


func _on_starfield_toggled(enabled: bool) -> void:
	_starfield_enabled = enabled
	_backdrop.call("set_starfield_enabled", enabled)
	_save_settings()


func _on_ship_follow_toggled(enabled: bool) -> void:
	_ship_follow_enabled = enabled
	_backdrop.call("set_ship_follow_enabled", enabled)
	_save_settings()


func _on_fullscreen_toggled(enabled: bool) -> void:
	if not OS.has_feature("pc"):
		return
	_fullscreen_enabled = enabled
	DisplayServer.window_set_mode(
		DisplayServer.WINDOW_MODE_FULLSCREEN if enabled else DisplayServer.WINDOW_MODE_WINDOWED
	)
	_save_settings()


func _on_master_volume_changed(value: float) -> void:
	_master_volume = clampf(value / 100.0, 0.0, 1.0)
	var master_bus: int = AudioServer.get_bus_index("Master")
	if master_bus >= 0:
		AudioServer.set_bus_volume_linear(master_bus, _master_volume)
	if _volume_value_label != null:
		_volume_value_label.text = "%d%%" % roundi(_master_volume * 100.0)


func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		_starfield_enabled = bool(config.get_value("title", "starfield_enabled", true))
		_ship_follow_enabled = bool(config.get_value("title", "ship_follow_enabled", true))
		_fullscreen_enabled = bool(config.get_value("display", "fullscreen", false))
		_master_volume = clampf(float(config.get_value("audio", "master_volume", 1.0)), 0.0, 1.0)
	var master_bus: int = AudioServer.get_bus_index("Master")
	if master_bus >= 0:
		AudioServer.set_bus_volume_linear(master_bus, _master_volume)
	if OS.has_feature("pc"):
		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_FULLSCREEN if _fullscreen_enabled else DisplayServer.WINDOW_MODE_WINDOWED
		)


func _save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("title", "starfield_enabled", _starfield_enabled)
	config.set_value("title", "ship_follow_enabled", _ship_follow_enabled)
	config.set_value("display", "fullscreen", _fullscreen_enabled)
	config.set_value("audio", "master_volume", _master_volume)
	var save_error: Error = config.save(SETTINGS_PATH)
	if save_error != OK:
		push_warning("Could not save title menu settings. Error code: %d" % int(save_error))


func _toggle_settings() -> void:
	if _settings_overlay.visible:
		_save_settings()
	_settings_overlay.visible = not _settings_overlay.visible


func _open_play() -> void:
	var error: Error = get_tree().change_scene_to_file(PLAY_SCENE_PATH)
	if error != OK:
		push_error("Could not open Play mode. Error code: %d" % int(error))


func _exit_tree() -> void:
	_save_settings()


func _open_editor() -> void:
	if _editor_load_in_progress:
		return
	_editor_load_in_progress = true
	get_tree().root.set_meta("editor_transition_started_usec", Time.get_ticks_usec())
	if _editor_button != null:
		_editor_button.disabled = true
	_loading_overlay.visible = true
	_loading_label.text = "PREPARING ASSET STUDIO"
	_loading_progress.value = 0.0

	if not _editor_preload_requested:
		_request_editor_preload()
	if not _editor_preload_requested:
		_fail_editor_transition("Could not start editor scene loading.")
		return

	var progress: Array = []
	while is_inside_tree():
		var load_status: int = (
			ResourceLoader.load_threaded_get_status(EDITOR_SCENE_PATH, progress)
		)
		if not progress.is_empty():
			_loading_progress.value = clampf(float(progress[0]) * 100.0, 0.0, 100.0)
			_loading_label.text = "PREPARING ASSET STUDIO  %d%%" % int(_loading_progress.value)
		if load_status == ResourceLoader.THREAD_LOAD_LOADED:
			break
		if load_status in [
			ResourceLoader.THREAD_LOAD_FAILED,
			ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
		]:
			_fail_editor_transition("Editor scene could not be loaded.")
			return
		await get_tree().process_frame

	if not is_inside_tree():
		return
	var loaded_resource: Resource = ResourceLoader.load_threaded_get(EDITOR_SCENE_PATH)
	var editor_scene: PackedScene = loaded_resource as PackedScene
	if editor_scene == null:
		_fail_editor_transition("Editor scene resource is invalid.")
		return

	# The editor consumes the tap timestamp and reports when its views are usable.
	var change_error: Error = get_tree().change_scene_to_packed(editor_scene)
	if change_error != OK:
		get_tree().root.remove_meta("editor_transition_started_usec")
		_fail_editor_transition("Could not open Asset Studio. Error code: %d." % int(change_error))


func _fail_editor_transition(message: String) -> void:
	push_error(message)
	if get_tree().root.has_meta("editor_transition_started_usec"):
		get_tree().root.remove_meta("editor_transition_started_usec")
	_editor_load_in_progress = false
	_editor_preload_requested = false
	_loading_overlay.visible = false
	if _editor_button != null:
		_editor_button.disabled = false


func _quit_app() -> void:
	get_tree().quit()
