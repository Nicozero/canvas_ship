extends SceneTree

const MenuScene = preload("res://scenes/main_menu.tscn")

var failed: int = 0
var _watchdog: SceneTreeTimer


func _initialize() -> void:
	call_deferred("_run")


func _on_watchdog_timeout() -> void:
	push_error("Main menu smoke: scene transition watchdog timed out.")
	quit(1)


func _expect(condition: bool, label: String) -> void:
	if not condition:
		failed += 1
		push_error("FAIL: " + label)


func _run() -> void:
	_watchdog = create_timer(30.0)
	_watchdog.timeout.connect(_on_watchdog_timeout)
	var menu: Control = MenuScene.instantiate()
	root.add_child(menu)
	current_scene = menu
	await process_frame

	var play_button: Button = menu.find_child("PlayButton", true, false) as Button
	var editor_button: Button = menu.find_child("EditorButton", true, false) as Button
	var settings_button: Button = menu.find_child("SettingsButton", true, false) as Button
	var quit_button: Button = menu.find_child("QuitButton", true, false) as Button
	_expect(play_button != null and not play_button.disabled and play_button.text == "PLAY", "Play destination is enabled")
	_expect(editor_button != null and editor_button.text == "R&D  /  ASSET EDITOR", "R&D editor destination exists")
	_expect(settings_button != null and settings_button.text == "SETTINGS", "Settings destination exists")
	_expect(quit_button != null and quit_button.text == "QUIT", "Quit destination exists")

	if play_button != null:
		play_button.pressed.emit()
	await process_frame
	var play_mode: Node = current_scene
	_expect(play_mode != null and play_mode.scene_file_path == "res://scenes/play_mode.tscn", "Play opens the standalone Play scene")
	if play_mode != null:
		await process_frame
		await process_frame
		var overlay: Node = play_mode.get_node_or_null("PlaytestOverlay")
		_expect(overlay != null and bool(overlay.get("_running")), "Play scene opens the reusable playtest overlay")
		if overlay != null:
			_expect(str(overlay.get("exit_button_text")) == "← Menu", "standalone playtest uses a Menu exit label")
			overlay.call("close_playtest")
	await process_frame

	var returned_menu: Control = current_scene as Control
	_expect(returned_menu != null and returned_menu.scene_file_path == "res://scenes/main_menu.tscn", "Playtest exit returns to the main menu")
	if returned_menu != null:
		var returned_settings: Button = returned_menu.find_child("SettingsButton", true, false) as Button
		if returned_settings != null:
			returned_settings.pressed.emit()
		var settings_overlay: Control = returned_menu.get("_settings_overlay") as Control
		_expect(settings_overlay != null and settings_overlay.visible, "Settings panel opens")
		_expect(returned_menu.find_child("StarfieldToggle", true, false) != null, "starfield setting is present")
		_expect(returned_menu.find_child("ShipFollowToggle", true, false) != null, "ship-follow setting is present")
		_expect(returned_menu.find_child("FullscreenToggle", true, false) != null, "fullscreen setting is present")
		_expect(returned_menu.find_child("MasterVolumeSlider", true, false) != null, "master volume setting is present")
		if returned_settings != null:
			returned_settings.pressed.emit()
		_expect(settings_overlay != null and not settings_overlay.visible, "Settings panel closes")
		returned_menu.queue_free()
	await process_frame

	print("Main menu smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)
