extends SceneTree

const MainScene = preload("res://scenes/main.tscn")

var failed: int = 0
var _watchdog: SceneTreeTimer


func _initialize() -> void:
	call_deferred("_run")


func _on_watchdog_timeout() -> void:
	push_error("Animation playback smoke: startup/test watchdog timed out.")
	quit(1)


func _run() -> void:
	_watchdog = create_timer(30.0)
	_watchdog.timeout.connect(_on_watchdog_timeout)
	var main: Control = MainScene.instantiate()
	var startup: Dictionary = {"completed": false}
	if not main.has_signal("startup_completed"):
		push_error("Animation playback smoke: editor startup signal is missing.")
		quit(1)
		return
	main.connect("startup_completed", func(_duration_ms: float) -> void:
		startup["completed"] = true
	, CONNECT_ONE_SHOT)
	root.add_child(main)
	while not bool(startup["completed"]):
		await process_frame

	var studio_state = main.get("state")
	var asset: Dictionary = studio_state.get_active_asset()
	var frames: Array = asset.get("frames", [])
	if frames.size() < 2:
		studio_state.add_frame(false)
		await process_frame
		asset = studio_state.get_active_asset()
		frames = asset.get("frames", [])
	if frames.size() < 2:
		push_error("Animation playback smoke: fixture needs at least two frames.")
		main.queue_free()
		await process_frame
		quit(1)
		return

	asset["fps"] = 24
	for frame_variant in frames:
		var frame: Dictionary = frame_variant
		frame["duration_ticks"] = 1
	studio_state.animation_playback_mode = "once"
	studio_state.set_active_frame(0, false)
	main.set("_preview_asset_key", "")
	main.set("_preview_open", true)
	main.set("_anim_playing", false)
	main.set("_preview_frame", 0)
	main.set("_preview_accum", 0.0)
	main.call("_update_frame_strip_playback_button")

	main.call("_process", 0.05)
	var preview_after_idle: int = int(main.get("_preview_frame"))
	_expect(preview_after_idle != 0, "live preview advances while canvas playback is stopped")
	_expect(studio_state.active_frame_idx == 0, "preview playback does not move the editable canvas frame")

	main.set("_preview_frame", frames.size() - 1)
	main.set("_preview_accum", 0.0)
	main.call("_process", 0.05)
	_expect(int(main.get("_preview_frame")) == 0, "preview loops even when canvas playback mode is once")

	var play_button: Button = main.get("_play_btn") as Button
	_expect(play_button != null and not play_button.disabled, "main Play button is enabled for multi-frame assets")
	if play_button != null:
		play_button.pressed.emit()
	_expect(bool(main.get("_anim_playing")), "main Play button starts canvas playback")
	_expect(play_button == null or play_button.text.contains("Pause") or play_button.text == "⏸", "main Play button reflects the playing state")
	main.call("_process", 0.05)
	_expect(studio_state.active_frame_idx != 0, "main Play advances the actual editable canvas frame")

	var preview_before_select: int = int(main.get("_preview_frame"))
	main.call("_select_frame_for_edit", 0)
	_expect(not bool(main.get("_anim_playing")), "manual frame selection stops canvas playback")
	_expect(int(main.get("_preview_frame")) == preview_before_select, "manual frame selection does not rewind the independent preview")
	_expect(play_button == null or play_button.text == "▶ Play", "main Play button returns to the stopped state")
	main.call("_process", 0.05)
	_expect(int(main.get("_preview_frame")) != preview_before_select, "preview continues after canvas playback is stopped")

	main.queue_free()
	await process_frame
	print("Animation playback smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)


func _expect(condition: bool, label: String) -> void:
	if not condition:
		failed += 1
		push_error("FAIL: " + label)
