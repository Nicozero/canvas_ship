extends Node2D
## Independent shmup-feel prototype. Gameplay never depends on placeholder pixels.

const VisualSlots = preload("res://runtime_prototype/donpachi_placeholder/visual_slots.gd")

@export_group("Replaceable visual slots")
@export var player_texture: Texture2D
@export var enemy_texture: Texture2D
@export var player_bullet_texture: Texture2D
@export var enemy_bullet_texture: Texture2D

@export_group("P2-style local metadata")
@export var player_pivot: Vector2 = Vector2(8.0, 10.0)
@export var player_muzzle_offset: Vector2 = Vector2(0.0, -10.0)

@export_group("Feel tuning")
@export var player_speed: float = 360.0
@export var shot_interval: float = 0.14
@export var wave_interval: float = 2.0

var _player_position: Vector2 = Vector2.ZERO
var _player_bullets: Array[Dictionary] = []
var _enemy_bullets: Array[Dictionary] = []
var _enemies: Array[Dictionary] = []
var _shot_cooldown: float = 0.0
var _wave_cooldown: float = 0.8
var _wave_index: int = 0
var _elapsed: float = 0.0
var _invulnerability: float = 0.0
var _hit_flash: float = 0.0
var _lives: int = 3
var _score: int = 0
var _game_over: bool = false
var _stars: Array[Vector2] = []

const PLAYER_HIT_RADIUS: float = 4.5
const PLAYER_BULLET_SPEED: float = 650.0
const ENEMY_BULLET_SPEED: float = 220.0
const ENEMY_HIT_RADIUS: float = 12.0

func _ready() -> void:
	if player_texture == null:
		player_texture = VisualSlots.make_player()
	if enemy_texture == null:
		enemy_texture = VisualSlots.make_enemy()
	if player_bullet_texture == null:
		player_bullet_texture = VisualSlots.make_player_bullet()
	if enemy_bullet_texture == null:
		enemy_bullet_texture = VisualSlots.make_enemy_bullet()
	var viewport_size: Vector2 = get_viewport_rect().size
	_player_position = Vector2(viewport_size.x * 0.5, viewport_size.y - 110.0)
	for index: int in range(48):
		var x: float = float((index * 97 + 31) % maxi(1, int(viewport_size.x)))
		var y: float = float((index * 193 + 17) % maxi(1, int(viewport_size.y)))
		_stars.append(Vector2(x, y))
	set_process(true)

func _process(delta: float) -> void:
	if _game_over:
		queue_redraw()
		return
	var step: float = maxf(0.0, delta)
	_elapsed += step
	_shot_cooldown = maxf(0.0, _shot_cooldown - step)
	_wave_cooldown -= step
	_invulnerability = maxf(0.0, _invulnerability - step)
	_hit_flash = maxf(0.0, _hit_flash - step)

	_update_player_input(step)
	if _shot_cooldown <= 0.0:
		_fire_player_weapon()
		_shot_cooldown = shot_interval

	if _wave_cooldown <= 0.0:
		_spawn_wave()
		_wave_cooldown = wave_interval

	_update_player_bullets(step)
	_update_enemies(step)
	_update_enemy_bullets(step)
	_resolve_collisions()
	queue_redraw()

func _update_player_input(delta: float) -> void:
	var direction: Vector2 = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if direction.length_squared() > 0.0:
		_move_player_to(_player_position + direction.normalized() * player_speed * delta)

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event as InputEventScreenTouch
		if touch.pressed:
			_move_player_to(touch.position)
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event as InputEventScreenDrag
		_move_player_to(drag.position)
	elif event is InputEventMouseButton:
		var mouse_button: InputEventMouseButton = event as InputEventMouseButton
		if mouse_button.button_index == MOUSE_BUTTON_LEFT and mouse_button.pressed:
			_move_player_to(mouse_button.position)
	elif event is InputEventMouseMotion:
		var mouse_motion: InputEventMouseMotion = event as InputEventMouseMotion
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_move_player_to(mouse_motion.position)

func _move_player_to(target: Vector2) -> void:
	var bounds: Vector2 = get_viewport_rect().size
	var half_size: Vector2 = Vector2(12.0, 14.0)
	_player_position = Vector2(
		clampf(target.x, half_size.x, bounds.x - half_size.x),
		clampf(target.y, half_size.y, bounds.y - half_size.y)
	)

func _fire_player_weapon() -> void:
	var muzzle_position: Vector2 = _player_position + player_muzzle_offset
	_player_bullets.append({
		"position": muzzle_position,
		"velocity": Vector2.UP * PLAYER_BULLET_SPEED,
		"damage": 1
	})

func _spawn_wave() -> void:
	_wave_index += 1
	var viewport_width: float = get_viewport_rect().size.x
	var count: int = 3 if _wave_index % 3 != 0 else 5
	for index: int in range(count):
		var lane: float = float(index + 1) / float(count + 1)
		var x_position: float = lerpf(42.0, viewport_width - 42.0, lane)
		var offset: float = sin(float(_wave_index) * 0.7 + float(index)) * 18.0
		_spawn_enemy(Vector2(x_position + offset, -24.0), index)

func _spawn_enemy(spawn_position: Vector2, lane: int = 0) -> void:
	_enemies.append({
		"position": spawn_position,
		"age": 0.0,
		"fire_timer": 1.0 + float(lane % 3) * 0.16,
		"hp": 2,
		"lane": lane
	})

func _update_player_bullets(delta: float) -> void:
	for index: int in range(_player_bullets.size() - 1, -1, -1):
		var bullet: Dictionary = _player_bullets[index]
		var position: Vector2 = bullet["position"]
		var velocity: Vector2 = bullet["velocity"]
		position += velocity * delta
		if position.y < -24.0:
			_player_bullets.remove_at(index)
		else:
			bullet["position"] = position
			_player_bullets[index] = bullet

func _update_enemies(delta: float) -> void:
	var viewport_size: Vector2 = get_viewport_rect().size
	for index: int in range(_enemies.size() - 1, -1, -1):
		var enemy: Dictionary = _enemies[index]
		var age: float = float(enemy["age"]) + delta
		var position: Vector2 = enemy["position"]
		var lane: int = int(enemy["lane"])
		position.y += 72.0 * delta
		position.x += sin(age * 1.6 + float(lane)) * 24.0 * delta
		var fire_timer: float = float(enemy["fire_timer"]) - delta
		if fire_timer <= 0.0 and position.y > 20.0 and position.y < viewport_size.y * 0.68:
			var aim: Vector2 = (_player_position - position).normalized()
			_enemy_bullets.append({
				"position": position + Vector2(0.0, 8.0),
				"velocity": aim * ENEMY_BULLET_SPEED
			})
			fire_timer = 1.5
		enemy["age"] = age
		enemy["position"] = position
		enemy["fire_timer"] = fire_timer
		if position.y > viewport_size.y + 30.0:
			_enemies.remove_at(index)
		else:
			_enemies[index] = enemy

func _update_enemy_bullets(delta: float) -> void:
	var viewport_size: Vector2 = get_viewport_rect().size
	for index: int in range(_enemy_bullets.size() - 1, -1, -1):
		var bullet: Dictionary = _enemy_bullets[index]
		var position: Vector2 = bullet["position"]
		var velocity: Vector2 = bullet["velocity"]
		position += velocity * delta
		if position.y > viewport_size.y + 24.0 or position.x < -24.0 or position.x > viewport_size.x + 24.0:
			_enemy_bullets.remove_at(index)
		else:
			bullet["position"] = position
			_enemy_bullets[index] = bullet

func _resolve_collisions() -> void:
	for bullet_index: int in range(_player_bullets.size() - 1, -1, -1):
		var bullet: Dictionary = _player_bullets[bullet_index]
		var bullet_position: Vector2 = bullet["position"]
		var hit_index: int = -1
		for enemy_index: int in range(_enemies.size() - 1, -1, -1):
			var enemy: Dictionary = _enemies[enemy_index]
			var enemy_position: Vector2 = enemy["position"]
			if bullet_position.distance_squared_to(enemy_position) <= (ENEMY_HIT_RADIUS + 3.0) * (ENEMY_HIT_RADIUS + 3.0):
				var hp: int = int(enemy["hp"]) - int(bullet["damage"])
				if hp <= 0:
					_enemies.remove_at(enemy_index)
					_score += 100
				else:
					enemy["hp"] = hp
					_enemies[enemy_index] = enemy
				hit_index = bullet_index
				break
		if hit_index >= 0:
			_player_bullets.remove_at(hit_index)

	if _invulnerability > 0.0:
		return
	for enemy: Dictionary in _enemies:
		var enemy_position: Vector2 = enemy["position"]
		if enemy_position.distance_squared_to(_player_position) <= 14.0 * 14.0:
			_damage_player()
			return
	for bullet_index: int in range(_enemy_bullets.size() - 1, -1, -1):
		var bullet: Dictionary = _enemy_bullets[bullet_index]
		var bullet_position: Vector2 = bullet["position"]
		if bullet_position.distance_squared_to(_player_position) <= (PLAYER_HIT_RADIUS + 2.0) * (PLAYER_HIT_RADIUS + 2.0):
			_enemy_bullets.remove_at(bullet_index)
			_damage_player()
			return

func _damage_player() -> void:
	if _invulnerability > 0.0 or _game_over:
		return
	_lives -= 1
	_invulnerability = 1.4
	_hit_flash = 0.22
	if _lives <= 0:
		_game_over = true

func _draw() -> void:
	var viewport_size: Vector2 = get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, viewport_size), Color(0.012, 0.018, 0.065, 1.0))
	for index: int in range(_stars.size()):
		var star: Vector2 = _stars[index]
		var twinkle: float = 0.45 + 0.35 * sin(_elapsed * 1.8 + float(index))
		var star_y: float = fposmod(
			star.y + _elapsed * (12.0 + float(index % 4) * 5.0),
			viewport_size.y
		)
		draw_circle(Vector2(star.x, star_y), 1.0, Color(0.42, 0.66, 0.88, twinkle))

	var player_bullet_origin: Vector2 = player_bullet_texture.get_size() * 0.5
	for bullet: Dictionary in _player_bullets:
		var bullet_position: Vector2 = bullet["position"]
		draw_texture(player_bullet_texture, bullet_position - player_bullet_origin)
	var enemy_bullet_origin: Vector2 = enemy_bullet_texture.get_size() * 0.5
	for bullet: Dictionary in _enemy_bullets:
		var bullet_position: Vector2 = bullet["position"]
		draw_texture(enemy_bullet_texture, bullet_position - enemy_bullet_origin)
	var enemy_origin: Vector2 = enemy_texture.get_size() * 0.5
	for enemy: Dictionary in _enemies:
		var enemy_position: Vector2 = enemy["position"]
		draw_texture(enemy_texture, enemy_position - enemy_origin)
		if int(enemy["hp"]) == 1:
			draw_arc(enemy_position, 10.0, 0.0, TAU, 20, Color(1.0, 0.72, 0.22, 0.8), 1.0)

	if _invulnerability <= 0.0 or int(_elapsed * 14.0) % 2 == 0:
		var player_color: Color = Color(1.0, 0.48, 0.38, 1.0) if _hit_flash > 0.0 else Color.WHITE
		draw_texture(player_texture, _player_position - player_pivot, player_color)
	draw_circle(_player_position, PLAYER_HIT_RADIUS, Color(0.92, 1.0, 1.0, 0.9))
	draw_string(
		ThemeDB.fallback_font, Vector2(16.0, 28.0), "SCORE %07d" % _score,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, Color(0.78, 0.92, 1.0)
	)
	draw_string(
		ThemeDB.fallback_font, Vector2(16.0, 50.0), "SHIPS %d" % _lives,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, Color(1.0, 0.76, 0.56)
	)
	draw_string(
		ThemeDB.fallback_font, Vector2(16.0, viewport_size.y - 18.0),
		"DRAG TO MOVE  •  AUTO FIRE", HORIZONTAL_ALIGNMENT_LEFT,
		-1.0, 12, Color(0.55, 0.68, 0.84)
	)
	if _game_over:
		draw_rect(Rect2(Vector2.ZERO, viewport_size), Color(0.02, 0.01, 0.04, 0.72))
		draw_string(ThemeDB.fallback_font, viewport_size * 0.5, "SHIP LOST", HORIZONTAL_ALIGNMENT_CENTER, viewport_size.x, 30, Color(1.0, 0.72, 0.56))

func debug_move_player(target: Vector2) -> void:
	_move_player_to(target)

func debug_fire_player_weapon() -> void:
	_fire_player_weapon()

func debug_spawn_enemy(target: Vector2) -> void:
	_spawn_enemy(target)

func debug_spawn_enemy_bullet(target: Vector2) -> void:
	_enemy_bullets.append({"position": target, "velocity": Vector2.ZERO})

func debug_resolve_collisions() -> void:
	_resolve_collisions()
