extends SceneTree

var failed: int = 0
var _watchdog: SceneTreeTimer

func _on_watchdog_timeout() -> void:
	push_error("Playtest smoke: startup/test watchdog timed out.")
	quit(1)


func _initialize() -> void:
	_watchdog = create_timer(45.0)
	_watchdog.timeout.connect(_on_watchdog_timeout)
	var packed: PackedScene = load("res://scenes/main.tscn")
	if packed == null:
		push_error("Playtest smoke: main scene failed to load.")
		quit(1)
		return

	var main: Node = packed.instantiate()
	var startup: Dictionary = {"completed": false}
	if not main.has_signal("startup_completed"):
		failed += 1
		push_error("Playtest smoke: editor startup signal is missing.")
		quit(1)
		return
	main.connect("startup_completed", func(_duration_ms: float) -> void:
		startup["completed"] = true
	, CONNECT_ONE_SHOT)
	root.add_child(main)
	while not bool(startup["completed"]):
		await process_frame

	if main.get("playtest") != null:
		failed += 1
		push_error("Playtest smoke: playtest overlay was constructed eagerly.")
	main.call("_open_playtest_sandbox")
	await process_frame
	var overlay: Node = main.get("playtest") as Node
	if overlay == null:
		failed += 1
		push_error("Playtest smoke: lazy Playtest Sandbox did not create its overlay.")
	else:
		if not bool(overlay.get("_running")):
			failed += 1
			push_error("Playtest smoke: lazy Playtest Sandbox did not start.")
		if not bool(ProjectSettings.get_setting("input_devices/sensors/enable_accelerometer", false)):
			failed += 1
			push_error("Playtest smoke: project accelerometer input is not enabled.")
		var tilt_button: Button = overlay.get("_tilt_btn") as Button
		if tilt_button == null or not tilt_button.text.begins_with("Tilt:"):
			failed += 1
			push_error("Playtest smoke: accelerometer steering control is not labeled as tilt.")
		var hitbox_test_point := Vector2(15.0, 8.0)
		if not bool(overlay.call("_point_inside_hitbox", hitbox_test_point, Vector2.ZERO, Vector2(16.0, 9.0))):
			failed += 1
			push_error("Playtest smoke: hitbox edge interior was rejected.")
		if bool(overlay.call("_point_inside_hitbox", Vector2(16.0, 0.0), Vector2.ZERO, Vector2(16.0, 9.0))):
			failed += 1
			push_error("Playtest smoke: hitbox boundary was treated as interior.")
		for _i in range(60):
			await process_frame
		if not bool(overlay.get("_running")):
			failed += 1
			push_error("Playtest smoke: overlay did not enter the running state.")
		else:
			# A second finger must not take over the ship's active drag.
			var start_pos: Vector2 = overlay.get("_ship_pos")
			var first_down := InputEventScreenTouch.new()
			first_down.index = 0
			first_down.pressed = true
			first_down.position = Vector2(100, 100)
			overlay.call("_handle_arena_input", first_down)

			var second_down := InputEventScreenTouch.new()
			second_down.index = 1
			second_down.pressed = true
			second_down.position = Vector2(300, 300)
			overlay.call("_handle_arena_input", second_down)

			var second_drag := InputEventScreenDrag.new()
			second_drag.index = 1
			second_drag.position = Vector2(320, 320)
			overlay.call("_handle_arena_input", second_drag)
			var actual_pos: Vector2 = overlay.get("_ship_pos")
			if actual_pos.distance_to(start_pos) > 0.01:
				failed += 1
				push_error("Playtest smoke: secondary finger took over ship drag.")

			var first_drag := InputEventScreenDrag.new()
			first_drag.index = 0
			first_drag.position = Vector2(110, 105)
			overlay.call("_handle_arena_input", first_drag)
			var expected_pos: Vector2 = start_pos + Vector2(10, 5)
			actual_pos = overlay.get("_ship_pos")
			if actual_pos.distance_to(expected_pos) > 0.01:
				failed += 1
				push_error("Playtest smoke: active finger did not move the ship.")

			var first_up := InputEventScreenTouch.new()
			first_up.index = 0
			first_up.pressed = false
			first_up.position = Vector2(110, 105)
			overlay.call("_handle_arena_input", first_up)
			second_drag.position = Vector2(340, 340)
			overlay.call("_handle_arena_input", second_drag)
			actual_pos = overlay.get("_ship_pos")
			if actual_pos.distance_to(expected_pos) > 0.01:
				failed += 1
				push_error("Playtest smoke: released drag remained controlled by secondary finger.")

			# Stage 01 must run its opening scripted event and spawn a real formation.
			overlay.set("_mode", "stage")
			overlay.call("_reset_run")
			overlay.call("_update_stage", 1.0, Vector2(720, 1280))
			var stage_enemies: Array = overlay.get("_enemies")
			if stage_enemies.size() != 4 or int(overlay.get("_stage_event_index")) != 1:
				failed += 1
				push_error("Playtest smoke: Stage 01 opening formation did not spawn.")

			# Timed encounters replace stragglers instead of stacking formations.
			overlay.call("_update_stage", 7.2, Vector2(720, 1280))
			stage_enemies = overlay.get("_enemies")
			if stage_enemies.size() != 5 or int(overlay.get("_stage_event_index")) != 2:
				failed += 1
				push_error("Playtest smoke: Stage 01 V formation did not replace the opening wave.")

			# Fast-forward to the boss and verify its phase/health setup.
			overlay.call("_update_stage", 45.0, Vector2(720, 1280))
			stage_enemies = overlay.get("_enemies")
			if stage_enemies.size() != 1 or not bool(stage_enemies[0].get("boss", false)):
				failed += 1
				push_error("Playtest smoke: Stage 01 boss did not replace the final formation.")
			elif int(stage_enemies[0].get("boss_phase", 0)) != 1 or int(stage_enemies[0].get("max_hp", 0)) != 90:
				failed += 1
				push_error("Playtest smoke: Stage 01 boss phase/health setup is invalid.")

			# Boss collision/debug bounds share the same rectangular footprint.
			if not bool(overlay.call("_point_inside_hitbox", Vector2(40.0, -4.5), Vector2(0.0, -4.5), Vector2(42.0, 29.5))):
				failed += 1
				push_error("Playtest smoke: boss hitbox rejected a point inside its bounds.")
			if bool(overlay.call("_point_inside_hitbox", Vector2(42.0, -4.5), Vector2(0.0, -4.5), Vector2(42.0, 29.5))):
				failed += 1
				push_error("Playtest smoke: boss hitbox accepted a point on its boundary.")

			# Damage thresholds advance the boss through all three attack phases.
			overlay.set("_auto_fire", false)
			var boss_data: Dictionary = stage_enemies[0]
			boss_data["hp"] = 50
			boss_data["cd"] = 0.0
			overlay.call("_process", 0.016)
			stage_enemies = overlay.get("_enemies")
			if int(stage_enemies[0].get("boss_phase", 0)) != 2:
				failed += 1
				push_error("Playtest smoke: boss did not enter phase two below 60% health.")
			boss_data = stage_enemies[0]
			boss_data["hp"] = 25
			boss_data["cd"] = 0.0
			overlay.call("_process", 0.016)
			stage_enemies = overlay.get("_enemies")
			if int(stage_enemies[0].get("boss_phase", 0)) != 3:
				failed += 1
				push_error("Playtest smoke: boss did not enter phase three below 30% health.")

			# A real player projectile must defeat the boss and show the clear state.
			boss_data = stage_enemies[0]
			boss_data["hp"] = 1
			var boss_position: Vector2 = boss_data["pos"]
			var player_bullets: Array = overlay.get("_bullets")
			player_bullets.append({"pos": boss_position, "vel": Vector2.ZERO, "damage": 1, "bid": "pulse_orb"})
			overlay.call("_process", 0.016)
			var stage_title: Label = overlay.get("_game_over_title") as Label
			if not bool(overlay.get("_stage_cleared")) or stage_title == null or stage_title.text != "STAGE CLEAR":
				failed += 1
				push_error("Playtest smoke: defeating the boss did not show the stage-clear state.")

			# Exercise the mode cycle and HUD update path before closing.
			overlay.call("_cycle_mode")
			overlay.call("_on_toggle_auto")
			overlay.call("_on_toggle_hitboxes")
			overlay.call("close_playtest")

	main.queue_free()
	await process_frame
	print("Playtest smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)
