extends SceneTree

var failed: int = 0

func _initialize() -> void:
	await process_frame
	var menu_scene: PackedScene = load("res://scenes/main_menu.tscn") as PackedScene
	if menu_scene == null:
		_fail("main menu scene loads")
		quit(1)
		return
	var play_scene: PackedScene = load("res://scenes/play_mode.tscn") as PackedScene
	if play_scene != null:
		_pass("standalone Play scene loads")
	else:
		_fail("standalone Play scene is missing")
	var menu: Control = menu_scene.instantiate() as Control
	root.add_child(menu)
	await process_frame
	await process_frame

	var found: Array[String] = []
	for node: Node in menu.find_children("*", "Button", true, false):
		var button: Button = node as Button
		if button != null:
			found.append(button.text)
	for required_label: String in ["PLAY", "R&D (EDITOR)", "SETTINGS", "QUIT"]:
		if found.has(required_label):
			_pass("main menu contains %s" % required_label)
		else:
			_fail("main menu is missing %s" % required_label)

	menu.call("_open_settings")
	var settings_overlay: Control = menu.get("_settings_overlay") as Control
	if settings_overlay != null and settings_overlay.visible:
		_pass("settings panel opens")
	else:
		_fail("settings panel did not open")
	menu.call("_close_settings")
	if settings_overlay != null and not settings_overlay.visible:
		_pass("settings panel closes")
	else:
		_fail("settings panel did not close")

	menu.queue_free()
	await process_frame
	print("Main menu smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _pass(_label: String) -> void:
	pass

func _fail(label: String) -> void:
	failed += 1
	push_error("FAIL: %s" % label)
