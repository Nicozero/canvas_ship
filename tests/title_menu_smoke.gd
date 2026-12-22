extends SceneTree

func _initialize() -> void:
	var packed: PackedScene = load("res://scenes/main_menu.tscn")
	var menu: Control = packed.instantiate()
	root.add_child(menu)
	await process_frame

	var failed: int = 0
	var backdrop: Control = menu.find_child("TitleBackdrop", true, false) as Control
	var play_button: Button = menu.find_child("PlayButton", true, false) as Button
	var editor_button: Button = menu.find_child("EditorButton", true, false) as Button
	var settings_button: Button = menu.find_child("SettingsButton", true, false) as Button
	var quit_button: Button = menu.find_child("QuitButton", true, false) as Button
	var settings_overlay: Control = menu.find_child("SettingsOverlay", true, false) as Control
	var starfield_toggle: CheckButton = menu.find_child("StarfieldToggle", true, false) as CheckButton
	var ship_toggle: CheckButton = menu.find_child("ShipFollowToggle", true, false) as CheckButton

	if backdrop == null or not backdrop.has_method("set_starfield_enabled"):
		failed += 1
		push_error("Title menu smoke: animated backdrop is missing.")
	if play_button == null or not play_button.disabled:
		failed += 1
		push_error("Title menu smoke: Play must remain disabled until a game scene exists.")
	if editor_button == null or editor_button.disabled:
		failed += 1
		push_error("Title menu smoke: R&D / Asset Editor action is unavailable.")
	if settings_button == null or quit_button == null or settings_overlay == null:
		failed += 1
		push_error("Title menu smoke: a required menu action or settings overlay is missing.")
	if starfield_toggle == null or ship_toggle == null:
		failed += 1
		push_error("Title menu smoke: interactive backdrop settings are missing.")

	if settings_button != null and settings_overlay != null:
		settings_button.pressed.emit()
		if not settings_overlay.visible:
			failed += 1
			push_error("Title menu smoke: Settings does not open its overlay.")
		settings_button.pressed.emit()
		if settings_overlay.visible:
			failed += 1
			push_error("Title menu smoke: Settings does not close its overlay.")

	if backdrop != null:
		backdrop.call("set_starfield_enabled", false)
		backdrop.call("set_ship_follow_enabled", false)

	menu.queue_free()
	await process_frame
	print("Title menu smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)
