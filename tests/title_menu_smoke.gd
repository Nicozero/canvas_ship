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
	var loading_overlay: Control = menu.find_child("EditorLoadingOverlay", true, false) as Control
	var starfield_toggle: CheckButton = menu.find_child("StarfieldToggle", true, false) as CheckButton
	var ship_toggle: CheckButton = menu.find_child("ShipFollowToggle", true, false) as CheckButton

	if backdrop == null or not backdrop.has_method("set_starfield_enabled"):
		failed += 1
		push_error("Title menu smoke: animated backdrop is missing.")
	if play_button == null or play_button.disabled:
		failed += 1
		push_error("Title menu smoke: standalone Play destination is unavailable.")
	if ResourceLoader.load("res://scenes/play_mode.tscn") == null:
		failed += 1
		push_error("Title menu smoke: standalone Play scene failed to load.")
	if editor_button == null or editor_button.disabled:
		failed += 1
		push_error("Title menu smoke: R&D / Asset Editor action is unavailable.")
	if settings_button == null or quit_button == null or settings_overlay == null:
		failed += 1
		push_error("Title menu smoke: a required menu action or settings overlay is missing.")
	if starfield_toggle == null or ship_toggle == null:
		failed += 1
		push_error("Title menu smoke: interactive backdrop settings are missing.")
	if loading_overlay == null or loading_overlay.visible:
		failed += 1
		push_error("Title menu smoke: editor loading overlay is missing or visible before navigation.")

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

	# The menu starts a threaded preload. Wait for it, then exercise the same
	# staged editor initialization used by the R&D navigation path.
	var editor_progress: Array = []
	var editor_load_status: int = ResourceLoader.load_threaded_get_status(
		"res://scenes/main.tscn", editor_progress
	)
	for _frame in range(120):
		if editor_load_status == ResourceLoader.THREAD_LOAD_LOADED:
			break
		if (
			editor_load_status == ResourceLoader.THREAD_LOAD_FAILED
			or editor_load_status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
		):
			break
		await process_frame
		editor_load_status = ResourceLoader.load_threaded_get_status(
			"res://scenes/main.tscn", editor_progress
		)
	if editor_load_status != ResourceLoader.THREAD_LOAD_LOADED:
		failed += 1
		push_error("Title menu smoke: background editor scene preload did not finish.")
	else:
		var editor_packed: PackedScene = ResourceLoader.load_threaded_get(
			"res://scenes/main.tscn"
		) as PackedScene
		if editor_packed == null:
			failed += 1
			push_error("Title menu smoke: preloaded editor scene is not a PackedScene.")
		else:
			var editor: Control = editor_packed.instantiate() as Control
			var startup_state: Dictionary = {"completed": false}
			var startup_callback: Callable = func(_duration_ms: float) -> void:
				startup_state["completed"] = true
			editor.connect("startup_completed", startup_callback)
			root.add_child(editor)
			for _frame in range(300):
				if bool(startup_state["completed"]):
					break
				await process_frame
			if not bool(startup_state["completed"]):
				failed += 1
				push_error("Title menu smoke: staged editor initialization did not complete.")
			if (
				editor.get("_pixel_canvas") == null
				or editor.get("_frame_strip_view") == null
				or editor.get("_timeline_view") == null
				or editor.get("_inspector_view") == null
			):
				failed += 1
				push_error("Title menu smoke: an editor view was not initialized.")
			else:
				var pixel_canvas: Control = editor.get("_pixel_canvas") as Control
				var render_diagnostics: Dictionary = pixel_canvas.call(
					"get_render_diagnostics"
				)
				if int(render_diagnostics.get("texture_refresh_count", 0)) != 1:
					failed += 1
					push_error(
						"Title menu smoke: startup should refresh the initial canvas only once."
					)
			var startup_phases: Dictionary = editor.get("_startup_phase_timings")
			if (
				not startup_phases.has("state_load_and_normalize")
				or not startup_phases.has("workspace_construction")
				or not startup_phases.has("canvas")
				or not startup_phases.has("timeline")
			):
				failed += 1
				push_error("Title menu smoke: startup phase diagnostics are incomplete.")
			editor.queue_free()
			await process_frame

	print("Title menu smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)
