extends SceneTree

var failed: int = 0

func _initialize() -> void:
	await _run_checks()
	print("DonPachi prototype smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _run_checks() -> void:
	var packed: PackedScene = load("res://runtime_prototype/donpachi_placeholder/shmup_prototype.tscn")
	if packed == null:
		_fail("prototype scene did not load")
		return
	var prototype: Node2D = packed.instantiate() as Node2D
	if prototype == null:
		_fail("prototype root is not Node2D")
		return
	prototype.set("_shot_cooldown", 10.0)
	prototype.set("_wave_cooldown", 10.0)
	root.add_child(prototype)
	await process_frame
	var initial_bullets: Array = prototype.get("_player_bullets")
	initial_bullets.clear()
	if prototype.get("player_texture") == null or prototype.get("enemy_texture") == null:
		_fail("placeholder visual slots did not receive generated textures")
	if prototype.get("player_bullet_texture") == null or prototype.get("enemy_bullet_texture") == null:
		_fail("projectile visual slots did not receive generated textures")

	var viewport_size: Vector2 = prototype.get_viewport_rect().size
	prototype.call("debug_move_player", Vector2(-100.0, viewport_size.y + 100.0))
	var player_position: Vector2 = prototype.get("_player_position")
	if player_position.x < 12.0 or player_position.y > viewport_size.y - 14.0:
		_fail("player movement did not clamp to the playfield")

	prototype.call("debug_fire_player_weapon")
	var player_bullets: Array = prototype.get("_player_bullets")
	if player_bullets.size() != 1:
		_fail("player weapon did not create a projectile")
	else:
		var bullet: Dictionary = player_bullets[0]
		var velocity: Vector2 = bullet["velocity"]
		if velocity.y >= 0.0:
			_fail("player projectile is not traveling upward")
		var expected_muzzle: Vector2 = player_position + prototype.get("player_muzzle_offset")
		var actual_muzzle: Vector2 = bullet["position"]
		if actual_muzzle.distance_to(expected_muzzle) > 0.01:
			_fail("player projectile did not use the configured muzzle offset")

	prototype.call("debug_spawn_enemy", Vector2(240.0, 240.0))
	prototype.call("debug_fire_player_weapon")
	player_bullets = prototype.get("_player_bullets")
	var enemies: Array = prototype.get("_enemies")
	if player_bullets.is_empty() or enemies.is_empty():
		_fail("collision fixture did not spawn")
	else:
		var enemy: Dictionary = enemies[0]
		var projectile: Dictionary = player_bullets[player_bullets.size() - 1]
		projectile["position"] = enemy["position"]
		player_bullets[player_bullets.size() - 1] = projectile
		prototype.set("_player_bullets", player_bullets)
		prototype.call("debug_resolve_collisions")
		enemies = prototype.get("_enemies")
		if int(enemies[0].get("hp", 0)) != 1:
			_fail("first projectile did not damage an enemy")
		else:
			prototype.call("debug_fire_player_weapon")
			player_bullets = prototype.get("_player_bullets")
			var finishing_shot: Dictionary = player_bullets[player_bullets.size() - 1]
			finishing_shot["position"] = enemies[0]["position"]
			player_bullets[player_bullets.size() - 1] = finishing_shot
			prototype.set("_player_bullets", player_bullets)
			prototype.call("debug_resolve_collisions")
			var remaining_enemies: Array = prototype.get("_enemies")
			if not remaining_enemies.is_empty():
				_fail("second projectile did not defeat the enemy")
			if int(prototype.get("_score")) != 100:
				_fail("enemy defeat did not award score")

	prototype.call("_spawn_wave")
	var wave_enemies: Array = prototype.get("_enemies")
	if wave_enemies.size() != 3:
		_fail("opening enemy wave did not spawn three enemies")

	var hit_position: Vector2 = prototype.get("_player_position")
	prototype.call("debug_spawn_enemy_bullet", hit_position + Vector2(5.0, 0.0))
	prototype.call("debug_resolve_collisions")
	if int(prototype.get("_lives")) != 3:
		_fail("point projectile outside the tiny hitbox caused damage")
	prototype.call("debug_spawn_enemy_bullet", hit_position + Vector2(4.0, 0.0))
	prototype.call("debug_resolve_collisions")
	if int(prototype.get("_lives")) != 2:
		_fail("enemy projectile did not damage the player")
	if float(prototype.get("_invulnerability")) <= 0.0:
		_fail("player hit did not enable temporary invulnerability")

	prototype.queue_free()
	await process_frame

func _fail(message: String) -> void:
	failed += 1
	push_error("FAIL: %s" % message)
