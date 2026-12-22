extends SceneTree

const MainScene = preload("res://scenes/main.tscn")

var failed: int = 0

func _expect(condition: bool, label: String) -> void:
	if not condition:
		failed += 1
		push_error("FAIL: " + label)

func _run() -> void:
	var main: Control = MainScene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	var studio_state: RefCounted = main.get("state")
	var asset: Dictionary = studio_state.get_active_asset()
	var frames: Array = asset.get("frames", [])
	if frames.size() < 2:
		studio_state.add_frame(false)
		await process_frame
		asset = studio_state.get_active_asset()
		frames = asset.get("frames", [])
	_expect(frames.size() >= 2, "playback fixture has at least two frames")
	if frames.size() < 2:
		main.queue_free()
		await process_frame
		quit(1)
		return

	asset["fps"] = 24
	for frame_variant in frames:
		var frame: Dictionary = frame_variant
		frame["duration_ticks"] = 1
	studio_state.set_active_frame(0, false)
	main.set("_preview_asset_key", "")
	main.set("_preview_open", true)
	main.set("_anim_playing", false)
	main.call("_process", 0.05)
	var preview_after_idle: int = int(main.get("_preview_frame"))
	_expect(preview_after_idle != 0, "live preview advances while canvas playback is stopped")
	_expect(studio_state.active_frame_idx == 0, "preview playback does not move the editable canvas frame")

	main.call("_toggle_anim_play")
	main.call("_process", 0.05)
	_expect(studio_state.active_frame_idx != 0, "main Play advances the actual editable canvas frame")
	var preview_before_select: int = int(main.get("_preview_frame"))
	main.call("_select_frame_for_edit", 0)
	_expect(not bool(main.get("_anim_playing")), "manual frame selection stops canvas playback")
	_expect(int(main.get("_preview_frame")) == preview_before_select, "manual frame selection does not rewind the independent preview")
	main.call("_process", 0.05)
	_expect(int(main.get("_preview_frame")) != preview_before_select, "preview continues after canvas playback is stopped")

	main.queue_free()
	await process_frame
	print("Animation playback smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _initialize() -> void:
	call_deferred("_run")
