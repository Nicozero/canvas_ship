extends CanvasLayer
## Fullscreen Android-friendly mini-shmup Playtest sandbox flying your live animated
## ship + placed slots and firing each gun's own linked bullet sprite.

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")

signal exited

const PLAYER_HALF_HITBOX := Vector2(6.0, 6.0)
const ENEMY_HALF_HITBOX := Vector2(10.0, 8.0)
const BOSS_HALF_HITBOX := Vector2(42.0, 29.5)
const BOSS_HITBOX_OFFSET := Vector2(0.0, -4.5)

class ArenaView extends Control:
	var owner_overlay: CanvasLayer = null
	func _draw() -> void:
		if owner_overlay != null:
			owner_overlay._draw_arena(self)
	func _gui_input(event: InputEvent) -> void:
		if owner_overlay != null:
			owner_overlay._handle_arena_input(event)

var state: RefCounted = null
var exit_button_text: String = "← Studio"
var _root: Control
var _arena: ArenaView
var _mode_btn: Button
var _auto_btn: Button
var _hp_btn: Button
var _scale_btn: Button
var _hit_btn: Button
var _speed_btn: Button
var _tilt_btn: Button
var _tilt_calibrate_btn: Button
var _hud_lbl: Label
var _guns_hud: HBoxContainer
var _game_over_panel: PanelContainer
var _game_over_title: Label

var _running: bool = false
var _game_over: bool = false
var _mode: String = "stage" # "stage", "waves", "dummies", "free"
var _auto_fire: bool = true
var _invincible: bool = true
var _sprite_scale: int = 2
var _show_hitboxes: bool = false
var _bg_speed: float = 2.0

var _ship_pos: Vector2 = Vector2(360, 800)
var _ship_hp: int = 3
var _score: int = 0
var _wave: int = 1
var _stage_elapsed: float = 0.0
var _stage_event_index: int = 0
var _stage_cleared: bool = false
var _fire_cd: float = 0.0
var _anim_t: float = 0.0
var _fps_frames: int = 0
var _fps_timer: float = 0.0
var _fps_val: int = 60
var _dragging: bool = false
var _active_touch_index: int = -1
var _last_drag_pos: Vector2 = Vector2.ZERO
var _tilt_enabled: bool = false
var _tilt_available: bool = false
var _tilt_neutral: Vector3 = Vector3.ZERO
var _tilt_input: Vector2 = Vector2.ZERO
var _tilt_sensitivity: float = 1.8
var _tilt_deadzone: float = 0.08

var _ship_frames: Array = []
var _ship_fps: float = 8.0
var _bullet_cache: Dictionary = {} # bullet_id -> { "frames": Array[ImageTexture], "fps": float }
var _muzzles: Array = [] # { "pos": Vector2, "bullet_id": String }
var _ship_base_size: Vector2 = Vector2(32, 32)

var _stars: Array = []
var _bullets: Array = [] # { "pos": Vector2, "vel": Vector2, "bid": String }
var _enemy_bullets: Array = [] # { "pos": Vector2, "vel": Vector2 }
var _enemies: Array = [] # { "pos": Vector2, "base_x": float, "ph": float, "hp": int, "r": float, "dummy": bool, "fl": float, "cd": float }
var _sparks: Array = [] # { "pos": Vector2, "vel": Vector2, "life": float, "col": Color }

func _ready() -> void:
	layer = 100
	_root = Control.new()
	_root.visible = false
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	_arena = ArenaView.new()
	_arena.owner_overlay = self
	_arena.set_anchors_preset(Control.PRESET_FULL_RECT)
	_arena.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_arena.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_arena)

	# Top HUD bar
	var top_bar: PanelContainer = PanelContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_left = 10
	top_bar.offset_right = -10
	top_bar.offset_top = 10
	top_bar.offset_bottom = 58
	ThemeFactory.style_panel(top_bar, Color(0.05, 0.08, 0.14, 0.85), ThemeFactory.BORDER, 10, 8, 6)
	_root.add_child(top_bar)

	var top_hb: HBoxContainer = HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 8)
	top_bar.add_child(top_hb)

	var exit_b: Button = Button.new()
	exit_b.text = exit_button_text
	exit_b.custom_minimum_size = Vector2(88, 36)
	ThemeFactory.style_button(exit_b, false, ThemeFactory.DANGER, 13)
	exit_b.pressed.connect(close_playtest)
	top_hb.add_child(exit_b)

	_hud_lbl = ThemeFactory.make_label("SCORE 0  W1  HP ∞  60 FPS", 13, ThemeFactory.ACCENT)
	_hud_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hud_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top_hb.add_child(_hud_lbl)

	_mode_btn = Button.new()
	_mode_btn.custom_minimum_size = Vector2(86, 36)
	_mode_btn.pressed.connect(_cycle_mode)
	top_hb.add_child(_mode_btn)

	# Gun -> Bullet HUD chips
	_guns_hud = HBoxContainer.new()
	_guns_hud.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_guns_hud.offset_left = 14
	_guns_hud.offset_right = -14
	_guns_hud.offset_top = 64
	_guns_hud.offset_bottom = 90
	_guns_hud.add_theme_constant_override("separation", 6)
	_guns_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_guns_hud)

	# Bottom toggle bar
	var bot_bar: PanelContainer = PanelContainer.new()
	bot_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_bar.offset_left = 10
	bot_bar.offset_right = -10
	bot_bar.offset_bottom = -10
	bot_bar.offset_top = -62
	ThemeFactory.style_panel(bot_bar, Color(0.05, 0.08, 0.14, 0.85), ThemeFactory.BORDER, 10, 6, 6)
	_root.add_child(bot_bar)

	var bot_hb: HBoxContainer = HBoxContainer.new()
	bot_hb.add_theme_constant_override("separation", 6)
	bot_bar.add_child(bot_hb)

	_auto_btn = _make_tog(bot_hb, _on_toggle_auto)
	_hp_btn = _make_tog(bot_hb, _on_toggle_hp)
	_scale_btn = _make_tog(bot_hb, _on_cycle_scale)
	_speed_btn = _make_tog(bot_hb, _on_cycle_speed)
	_tilt_btn = _make_tog(bot_hb, _on_toggle_tilt)
	_tilt_calibrate_btn = _make_tog(bot_hb, _on_calibrate_tilt)
	_hit_btn = _make_tog(bot_hb, _on_toggle_hitboxes)

	# Game Over overlay
	_game_over_panel = PanelContainer.new()
	_game_over_panel.visible = false
	_game_over_panel.set_anchors_preset(Control.PRESET_CENTER)
	_game_over_panel.offset_left = -130
	_game_over_panel.offset_right = 130
	_game_over_panel.offset_top = -80
	_game_over_panel.offset_bottom = 80
	ThemeFactory.style_panel(_game_over_panel, Color(0.04, 0.07, 0.13, 0.94), ThemeFactory.DANGER, 14, 16, 16)
	_root.add_child(_game_over_panel)

	var go_vb: VBoxContainer = VBoxContainer.new()
	go_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	go_vb.add_theme_constant_override("separation", 12)
	_game_over_panel.add_child(go_vb)

	_game_over_title = ThemeFactory.make_label("GAME OVER", 22, ThemeFactory.DANGER)
	_game_over_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	go_vb.add_child(_game_over_title)

	var go_row: HBoxContainer = HBoxContainer.new()
	go_row.add_theme_constant_override("separation", 8)
	var retry_b: Button = Button.new()
	retry_b.text = "Retry"
	retry_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	retry_b.custom_minimum_size = Vector2(0, 42)
	ThemeFactory.style_button(retry_b, true, ThemeFactory.SUCCESS, 14)
	retry_b.pressed.connect(_reset_run)
	var go_exit_b: Button = Button.new()
	go_exit_b.text = "Exit"
	go_exit_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go_exit_b.custom_minimum_size = Vector2(0, 42)
	ThemeFactory.style_button(go_exit_b, false, ThemeFactory.DANGER, 14)
	go_exit_b.pressed.connect(close_playtest)
	go_row.add_child(retry_b)
	go_row.add_child(go_exit_b)
	go_vb.add_child(go_row)

func _make_tog(parent: HBoxContainer, cb: Callable) -> Button:
	var b: Button = Button.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 38)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func setup(studio_state: RefCounted) -> void:
	state = studio_state

func open_playtest() -> void:
	_bake_assets()
	_anim_t = 0.0
	_dragging = false
	_running = true
	_root.visible = true
	_reset_run()

func _reset_run() -> void:
	_game_over = false
	_game_over_panel.visible = false
	_fire_cd = 0.0
	_bullets.clear()
	_enemy_bullets.clear()
	_enemies.clear()
	_sparks.clear()
	_score = 0
	_wave = 1
	_stage_elapsed = 0.0
	_stage_event_index = 0
	_stage_cleared = false
	_game_over_title.text = "GAME OVER"
	_game_over_title.add_theme_color_override("font_color", ThemeFactory.DANGER)
	_ship_hp = 3
	_fps_frames = 0
	_fps_timer = 0.0
	var vp: Vector2 = get_viewport().get_visible_rect().size
	_ship_pos = Vector2(vp.x * 0.5, vp.y * 0.72)
	_stars.clear()
	for i in range(42):
		_stars.append({
			"pos": Vector2(randf(), randf()),
			"spd": randf_range(0.28, 0.83),
			"sz": 2.0 if randf() < 0.3 else 1.0,
		})
	_spawn_wave(vp)
	_refresh_buttons()

func close_playtest() -> void:
	var was_open: bool = _running or (_root != null and is_instance_valid(_root) and _root.visible)
	_running = false
	_dragging = false
	if _root != null and is_instance_valid(_root):
		_root.visible = false
	if was_open:
		exited.emit()

func _bake_assets() -> void:
	_ship_frames.clear()
	_bullet_cache.clear()
	var ship_asset: Dictionary
	if state.is_editing_slot():
		ship_asset = state.profiles.get(str(state.editing_slot.get("return_profile", state.active_profile_id)), state.profiles.get(state.active_profile_id, {}))
	else:
		ship_asset = state.profiles.get(state.active_profile_id, state.get_active_asset())
	if ship_asset.is_empty():
		ship_asset = state.profiles.get("ship", state.get_active_asset())
	state.ensure_frame_layers(ship_asset)
	_ship_base_size = Vector2(int(ship_asset.get("width", 32)), int(ship_asset.get("height", 32)))
	_ship_fps = float(ship_asset.get("fps", 8))
	var frames: Array = ship_asset.get("frames", [])
	for fi in range(maxi(1, frames.size())):
		var img: Image = state.render_asset_frame_image(ship_asset, fi, true)
		_ship_frames.append(ImageTexture.create_from_image(img))

	_muzzles = state.get_gun_muzzles(ship_asset)
	if _muzzles.is_empty():
		_muzzles.append({"pos": Vector2(_ship_base_size.x * 0.5, 0.0), "bullet_id": "pulse_orb"})

	for b in state.libraries.get("bullet", []):
		var bd: Dictionary = b
		var bid: String = str(bd.get("id", ""))
		var b_texs: Array = []
		var b_frames: Array = bd.get("frames", [])
		for bfi in range(maxi(1, b_frames.size())):
			var bi: Image = state.render_asset_frame_image(bd, bfi, false)
			b_texs.append(ImageTexture.create_from_image(bi))
		_bullet_cache[bid] = {"frames": b_texs, "fps": float(bd.get("fps", 10)), "speed": maxf(1.0, float(bd.get("speed", 400.0))), "damage": maxi(1, int(bd.get("damage", 1)))}

	for c in _guns_hud.get_children():
		c.queue_free()
	for s in (ship_asset.get("placed_slots", []) as Array):
		var sd: Dictionary = s
		if str(sd.get("slot_type", "")) != "gun" or not bool(sd.get("visible", true)):
			continue
		var gun_item: Dictionary = state.find_library_item("gun", str(sd.get("item_id", "")))
		var bid: String = state.get_effective_bullet_id(sd)
		var b_item: Dictionary = state.find_library_item("bullet", bid)
		var chip: PanelContainer = PanelContainer.new()
		ThemeFactory.style_panel(chip, Color(0.05, 0.08, 0.14, 0.8), ThemeFactory.BORDER, 8, 8, 3)
		chip.add_child(ThemeFactory.make_label("%s → %s" % [str(sd.get("name", gun_item.get("name", "Gun"))), str(b_item.get("name", "Orb"))], 11, ThemeFactory.WARN))
		_guns_hud.add_child(chip)

func _spawn_wave(vp: Vector2) -> void:
	_enemies.clear()
	if _mode == "free" or _mode == "stage":
		return
	var count: int = 4 if _mode == "dummies" else mini(8, 3 + _wave)
	var cols: int = mini(count, 4)
	for i in range(count):
		var ex: float = (vp.x / float(cols + 1)) * float((i % 4) + 1)
		var ey: float = 112.0 + float(int(i / 4.0)) * 52.0
		_enemies.append({
			"pos": Vector2(ex, ey),
			"base_x": ex,
			"ph": float(i) * 1.1,
			"hp": 8 if _mode == "dummies" else 3,
			"dummy": (_mode == "dummies"),
			"fl": 0.0,
			"cd": randf_range(1.4, 3.0),
		})

func _stage_events() -> Array:
	return [
		{"at": 0.8, "pattern": "line", "count": 4, "hp": 3},
		{"at": 8.0, "pattern": "vee", "count": 5, "hp": 4},
		{"at": 17.0, "pattern": "sweep", "count": 6, "hp": 4},
		{"at": 28.0, "pattern": "line", "count": 7, "hp": 5},
		{"at": 40.0, "pattern": "vee", "count": 7, "hp": 5},
		{"at": 53.0, "pattern": "boss", "count": 1, "hp": 90}
	]

func _update_stage(dt: float, vp: Vector2) -> void:
	_stage_elapsed += dt
	var events: Array = _stage_events()
	while _stage_event_index < events.size():
		var event: Dictionary = events[_stage_event_index]
		if _stage_elapsed < float(event["at"]):
			break
		_spawn_stage_formation(str(event["pattern"]), int(event["count"]), int(event["hp"]), vp)
		_stage_event_index += 1
		_wave = _stage_event_index

func _spawn_stage_formation(pattern: String, count: int, enemy_hp: int, vp: Vector2) -> void:
	_enemies.clear()
	_enemy_bullets.clear()
	if pattern == "boss":
		_enemies.append({
			"pos": Vector2(vp.x * 0.5, 142.0), "base_x": vp.x * 0.5,
			"ph": 0.0, "hp": enemy_hp, "max_hp": enemy_hp,
			"boss": true, "boss_phase": 1, "dummy": false, "move": "boss",
			"fl": 0.0, "cd": 1.0
		})
		return
	var spacing: float = minf(58.0, vp.x / float(count + 1))
	for i in range(count):
		var offset_x: float = (float(i) - float(count - 1) * 0.5) * spacing
		var row_y: float = 112.0
		if pattern == "vee":
			row_y += absf(float(i) - float(count - 1) * 0.5) * 20.0
		elif pattern == "sweep":
			row_y += float(i % 2) * 34.0
		var spawn_x: float = vp.x * 0.5 + offset_x
		_enemies.append({
			"pos": Vector2(spawn_x, row_y), "base_x": spawn_x,
			"ph": float(i) * 0.72, "hp": enemy_hp,
			"boss": false, "dummy": false,
			"move": "wide" if pattern == "sweep" else "sine",
			"fl": 0.0, "cd": randf_range(1.5, 2.8)
		})

func _finish_stage() -> void:
	_stage_cleared = true
	_game_over = true
	_game_over_title.text = "STAGE CLEAR"
	_game_over_title.add_theme_color_override("font_color", ThemeFactory.SUCCESS)
	_game_over_panel.visible = true

func _cycle_mode() -> void:
	if _mode == "stage":
		_mode = "waves"
	elif _mode == "waves":
		_mode = "dummies"
	elif _mode == "dummies":
		_mode = "free"
	else:
		_mode = "stage"
	_reset_run()

func _on_toggle_auto() -> void:
	_auto_fire = not _auto_fire
	_refresh_buttons()

func _on_toggle_hp() -> void:
	_invincible = not _invincible
	if _invincible:
		_game_over = false
		_game_over_panel.visible = false
	_refresh_buttons()

func _on_cycle_scale() -> void:
	_sprite_scale = 2 if _sprite_scale >= 5 else (_sprite_scale + 1)
	_refresh_buttons()

func _on_cycle_speed() -> void:
	_bg_speed = 1.0 if is_equal_approx(_bg_speed, 0.0) else (2.0 if is_equal_approx(_bg_speed, 1.0) else (4.0 if is_equal_approx(_bg_speed, 2.0) else 0.0))
	_refresh_buttons()

func _on_toggle_tilt() -> void:
	if not _tilt_available:
		var sample: Vector3 = Input.get_accelerometer()
		_tilt_available = sample.length() > 0.1
	if not _tilt_available:
		_tilt_enabled = false
		_show_tilt_notice("Motion sensor unavailable on this device.")
		_refresh_buttons()
		return
	_tilt_enabled = not _tilt_enabled
	_tilt_input = Vector2.ZERO
	if _tilt_enabled:
		_calibrate_tilt(false)
		_show_tilt_notice("Tilt control ON — tilt the device to steer.")
	else:
		_show_tilt_notice("Tilt control OFF.")
	_refresh_buttons()

func _on_calibrate_tilt() -> void:
	if not _tilt_available:
		var sample: Vector3 = Input.get_accelerometer()
		_tilt_available = sample.length() > 0.1
	if not _tilt_available:
		_show_tilt_notice("Motion sensor unavailable on this device.")
		return
	_calibrate_tilt(true)

func _calibrate_tilt(show_notice: bool) -> void:
	_tilt_neutral = Input.get_accelerometer()
	_tilt_input = Vector2.ZERO
	if show_notice:
		_show_tilt_notice("Accelerometer calibrated. Hold the device in its neutral position.")

func _show_tilt_notice(message: String) -> void:
	_hud_lbl.text = message

func _read_tilt_input() -> Vector2:
	if not _tilt_enabled:
		return Vector2.ZERO
	var acceleration: Vector3 = Input.get_accelerometer()
	if acceleration.length() < 0.1:
		_tilt_available = false
		_tilt_enabled = false
		_refresh_buttons()
		return Vector2.ZERO
	var tilt: Vector2 = Vector2(acceleration.x - _tilt_neutral.x, -(acceleration.y - _tilt_neutral.y))
	var magnitude: float = tilt.length()
	if magnitude <= _tilt_deadzone:
		return Vector2.ZERO
	var adjusted: float = clampf((magnitude - _tilt_deadzone) / (0.45 - _tilt_deadzone), 0.0, 1.0)
	return tilt.normalized() * adjusted * _tilt_sensitivity

func _on_toggle_hitboxes() -> void:
	_show_hitboxes = not _show_hitboxes
	_refresh_buttons()

func _refresh_buttons() -> void:
	_mode_btn.text = "Stage 01" if _mode == "stage" else _mode.capitalize()
	ThemeFactory.style_button(_mode_btn, true, ThemeFactory.WARN, 12, 6, 4)
	_auto_btn.text = "Auto: %s" % ("ON" if _auto_fire else "OFF")
	ThemeFactory.style_button(_auto_btn, _auto_fire, ThemeFactory.ACCENT, 11, 4, 4)
	_hp_btn.text = "HP: ∞" if _invincible else "HP: %d" % _ship_hp
	ThemeFactory.style_button(_hp_btn, _invincible, ThemeFactory.SUCCESS, 11, 4, 4)
	_scale_btn.text = "%dx" % _sprite_scale
	ThemeFactory.style_button(_scale_btn, false, ThemeFactory.ACCENT, 11, 4, 4)
	_speed_btn.text = "BG %d×" % int(_bg_speed)
	ThemeFactory.style_button(_speed_btn, false, ThemeFactory.ACCENT, 11, 4, 4)
	_tilt_btn.text = "Tilt: %s" % ("ON" if _tilt_enabled else "OFF")
	ThemeFactory.style_button(_tilt_btn, _tilt_enabled, ThemeFactory.ACCENT_WARM, 10, 3, 4)
	_tilt_calibrate_btn.text = "Calibrate"
	_tilt_calibrate_btn.disabled = not _tilt_available
	ThemeFactory.style_button(_tilt_calibrate_btn, false, ThemeFactory.ACCENT, 10, 3, 4)
	_hit_btn.text = "Hitbox"
	ThemeFactory.style_button(_hit_btn, _show_hitboxes, ThemeFactory.ACCENT_WARM, 11, 4, 4)

func _handle_arena_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			# Only the first finger controls the ship; extra fingers must not
			# steal the drag or reset its origin.
			if not _dragging:
				_dragging = true
				_active_touch_index = st.index
				_last_drag_pos = st.position
		elif _dragging and st.index == _active_touch_index:
			_dragging = false
			_active_touch_index = -1
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		if _dragging and sd.index == _active_touch_index:
			_ship_pos += (sd.position - _last_drag_pos)
			_last_drag_pos = sd.position
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.device == -1:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			_active_touch_index = -1
			_last_drag_pos = mb.position
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if mm.device == -1:
			return
		if _dragging and _active_touch_index == -1:
			_ship_pos += (mm.position - _last_drag_pos)
			_last_drag_pos = mm.position

func _unhandled_key_input(event: InputEvent) -> void:
	if not _running:
		return
	if event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		close_playtest()

func _point_inside_hitbox(point: Vector2, center: Vector2, half_extents: Vector2) -> bool:
	return absf(point.x - center.x) < half_extents.x and absf(point.y - center.y) < half_extents.y

func _process(raw_dt: float) -> void:
	if not _running:
		return
	var dt: float = minf(raw_dt, 0.05)
	_anim_t += dt
	_fps_frames += 1
	_fps_timer += dt
	if _fps_timer >= 0.5:
		_fps_val = maxi(1, int(round(float(_fps_frames) / _fps_timer)))
		_fps_frames = 0
		_fps_timer = 0.0

	var vp: Vector2 = _arena.size
	if vp.x < 10.0 or vp.y < 10.0:
		vp = get_viewport().get_visible_rect().size

	if not _game_over:
		var gyro_axis: Vector2 = _read_tilt_input()
		_tilt_input = _tilt_input.lerp(gyro_axis, minf(1.0, dt * 10.0))
		if not _dragging and _tilt_input != Vector2.ZERO:
			_ship_pos += _tilt_input * 230.0 * dt
		var k_spd: float = 230.0
		if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
			_ship_pos.x -= k_spd * dt
		if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
			_ship_pos.x += k_spd * dt
		if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W):
			_ship_pos.y -= k_spd * dt
		if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S):
			_ship_pos.y += k_spd * dt

	_ship_pos.x = clampf(_ship_pos.x, 24.0, vp.x - 24.0)
	_ship_pos.y = clampf(_ship_pos.y, 96.0, vp.y - 84.0)

	if _mode == "stage" and not _game_over and not _stage_cleared:
		_update_stage(dt, vp)

	# Stars
	for st in _stars:
		var sd: Dictionary = st
		var p: Vector2 = sd["pos"]
		p.y = fposmod(p.y + 0.25 * _bg_speed * float(sd["spd"]) * dt, 1.0)
		sd["pos"] = p

	# Firing from each gun muzzle using its own linked bullet!
	_fire_cd -= dt
	var space_fire: bool = Input.is_key_pressed(KEY_SPACE)
	if not _game_over and (_invincible or _ship_hp > 0) and (_auto_fire or space_fire) and _fire_cd <= 0.0:
		_fire_cd = 0.16
		var half_ship: Vector2 = _ship_base_size * 0.5
		for mz in _muzzles:
			var md: Dictionary = mz
			var m_pos: Vector2 = md["pos"]
			var offset: Vector2 = (m_pos - half_ship) * float(_sprite_scale)
			var bid: String = str(md.get("bullet_id", "pulse_orb"))
			var bullet_data: Dictionary = _bullet_cache.get(bid, _bullet_cache.get("pulse_orb", {"speed": 400.0, "damage": 1}))
			var bullet_speed: float = maxf(1.0, float(bullet_data.get("speed", 400.0)))
			var bullet_damage: int = maxi(1, int(bullet_data.get("damage", 1)))
			_bullets.append({
				"pos": _ship_pos + offset,
				"vel": Vector2(0, -bullet_speed),
				"bid": bid,
				"damage": bullet_damage,
			})

	# Update player bullets
	for i in range(_bullets.size() - 1, -1, -1):
		var b: Dictionary = _bullets[i]
		var bp: Vector2 = (b["pos"] as Vector2) + (b["vel"] as Vector2) * dt
		b["pos"] = bp
		if bp.y < -30.0:
			_bullets.remove_at(i)
			continue
		var hit: bool = false
		for ei in range(_enemies.size() - 1, -1, -1):
			var en: Dictionary = _enemies[ei]
			var is_boss: bool = bool(en.get("boss", false))
			var half_extents: Vector2 = BOSS_HALF_HITBOX if is_boss else ENEMY_HALF_HITBOX
			var hitbox_center: Vector2 = en["pos"] + (BOSS_HITBOX_OFFSET if is_boss else Vector2.ZERO)
			if _point_inside_hitbox(bp, hitbox_center, half_extents):
				hit = true
				en["fl"] = 0.08
				en["hp"] = int(en["hp"]) - maxi(1, int(b.get("damage", 1)))
				if int(en["hp"]) <= 0:
					_score += 2500 if is_boss else 100
					_spawn_sparks(en["pos"], Color("#67e8f9") if is_boss else Color("#fde047"))
					_enemies.remove_at(ei)
					if is_boss and _mode == "stage":
						_finish_stage()
				break
		if hit:
			_bullets.remove_at(i)

	# Update enemies (formation sway + firing in Waves mode)
	for i in range(_enemies.size() - 1, -1, -1):
		var en: Dictionary = _enemies[i]
		var is_boss: bool = bool(en.get("boss", false))
		var ph: float = float(en["ph"]) + dt * (0.9 if is_boss else 2.0)
		en["ph"] = ph
		var ep: Vector2 = en["pos"]
		if is_boss:
			ep.x = clampf(vp.x * 0.5 + sin(ph) * vp.x * 0.27, 58.0, vp.x - 58.0)
		else:
			ep.x = clampf(float(en["base_x"]) + sin(ph) * (34.0 if str(en.get("move", "")) == "wide" else 24.0), 28.0, vp.x - 28.0)
		en["pos"] = ep
		if float(en["fl"]) > 0.0:
			en["fl"] = maxf(0.0, float(en["fl"]) - dt)
		if (_mode == "waves" or _mode == "stage") and not bool(en["dummy"]) and not _game_over:
			en["cd"] = float(en["cd"]) - dt
			if float(en["cd"]) <= 0.0:
				if is_boss:
					var hp_ratio: float = float(en.get("hp", 1)) / float(maxi(1, int(en.get("max_hp", 1))))
					var next_phase: int = 3 if hp_ratio <= 0.30 else (2 if hp_ratio <= 0.60 else 1)
					if next_phase != int(en.get("boss_phase", 1)):
						en["boss_phase"] = next_phase
						en["fl"] = 0.22
					var spread: Array = [-0.42, -0.21, 0.0, 0.21, 0.42] if next_phase >= 2 else [-0.28, 0.0, 0.28]
					en["cd"] = 0.82 if next_phase == 3 else (0.95 if next_phase == 2 else 1.15)
					for shot_angle in spread:
						_enemy_bullets.append({"pos": ep + Vector2(0.0, 20.0), "vel": Vector2(sin(shot_angle), cos(shot_angle)) * (175.0 if next_phase == 3 else 145.0)})
				else:
					en["cd"] = randf_range(1.6, 2.6)
					var aim: Vector2 = (_ship_pos - ep).normalized()
					_enemy_bullets.append({"pos": ep + Vector2(0.0, 10.0), "vel": aim * (120.0 + float(_wave) * 10.0)})

	if _mode == "waves" and _enemies.is_empty():
		_wave += 1
		_spawn_wave(vp)

	# Update enemy bullets
	for i in range(_enemy_bullets.size() - 1, -1, -1):
		var eb: Dictionary = _enemy_bullets[i]
		var ebp: Vector2 = (eb["pos"] as Vector2) + (eb["vel"] as Vector2) * dt
		eb["pos"] = ebp
		if ebp.y > vp.y + 24.0:
			_enemy_bullets.remove_at(i)
			continue
		if not _invincible and not _game_over and _ship_hp > 0 and _point_inside_hitbox(ebp, _ship_pos, PLAYER_HALF_HITBOX):
			_enemy_bullets.remove_at(i)
			_ship_hp = maxi(0, _ship_hp - 1)
			if _ship_hp == 0:
				_game_over = true
				_game_over_panel.visible = true

	for i in range(_sparks.size() - 1, -1, -1):
		var sp: Dictionary = _sparks[i]
		sp["life"] = float(sp["life"]) - dt
		sp["pos"] = (sp["pos"] as Vector2) + (sp["vel"] as Vector2) * dt
		if float(sp["life"]) <= 0.0:
			_sparks.remove_at(i)

	var hp_txt: String = "∞" if _invincible else str(_ship_hp)
	if _mode == "stage":
		var stage_clock: int = int(maxf(0.0, 62.0 - _stage_elapsed))
		_hud_lbl.text = "FIRST CONTACT  %02d:%02d  SCORE %d  HP %s  %d FPS" % [int(stage_clock / 60), stage_clock % 60, _score, hp_txt, _fps_val]
	else:
		_hud_lbl.text = "SCORE %d  W%d  HP %s  %d FPS" % [_score, _wave, hp_txt, _fps_val]
	_arena.queue_redraw()

func _spawn_sparks(pos: Vector2, col: Color) -> void:
	for i in range(7):
		var velocity: Vector2 = Vector2(randf_range(-70.0, 70.0), randf_range(-70.0, 70.0))
		_sparks.append({"pos": pos, "vel": velocity, "life": 0.32, "col": col})

func _draw_arena(c: Control) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color("#060a10"))
	for st in _stars:
		var sd: Dictionary = st
		var p: Vector2 = sd["pos"]
		var sz: float = float(sd["sz"])
		var screen_pos: Vector2 = Vector2(p.x * c.size.x, p.y * c.size.y)
		c.draw_rect(Rect2(screen_pos.x, screen_pos.y, sz, sz), Color("#475569"))

	# Enemies and boss use distinct silhouettes.
	for en in _enemies:
		var ed: Dictionary = en
		var ep: Vector2 = ed["pos"]
		var flashing: bool = (float(ed.get("fl", 0.0)) > 0.0)
		if bool(ed.get("boss", false)):
			var boss_col: Color = Color.WHITE if flashing else Color("#a855f7")
			c.draw_colored_polygon(PackedVector2Array([ep + Vector2(0, -34), ep + Vector2(42, -10), ep + Vector2(30, 25), ep + Vector2(-30, 25), ep + Vector2(-42, -10)]), boss_col)
			c.draw_rect(Rect2(ep.x - 13.0, ep.y - 8.0, 26.0, 18.0), Color("#f0abfc"))
			var boss_hp_ratio: float = clampf(float(ed.get("hp", 1)) / float(ed.get("max_hp", 1)), 0.0, 1.0)
			c.draw_rect(Rect2(ep.x - 42.0, ep.y - 43.0, 84.0, 4.0), Color("#334155"))
			c.draw_rect(Rect2(ep.x - 42.0, ep.y - 43.0, 84.0 * boss_hp_ratio, 4.0), Color("#e879f9"))
		else:
			var col: Color = Color.WHITE if flashing else Color("#ef4444")
			c.draw_rect(Rect2(ep.x - 10.0, ep.y - 8.0, 20.0, 16.0), col)
			c.draw_rect(Rect2(ep.x - 4.0, ep.y - 3.0, 8.0, 6.0), Color("#0b1019"))

	# Enemy bullets
	for eb in _enemy_bullets:
		var ebp: Vector2 = (eb as Dictionary)["pos"]
		c.draw_rect(Rect2(ebp.x - 2.0, ebp.y - 3.0, 5.0, 6.0), Color("#f59e0b"))

	# Player Bullets (each gun fires its linked bullet frames!)
	for b in _bullets:
		var bd: Dictionary = b
		var bp: Vector2 = bd["pos"]
		var bid: String = str(bd.get("bid", "pulse_orb"))
		var entry: Dictionary = _bullet_cache.get(bid, _bullet_cache.get("pulse_orb", {}))
		var b_texs: Array = entry.get("frames", [])
		if not b_texs.is_empty():
			var bfi: int = int(_anim_t * float(entry.get("fps", 10.0))) % b_texs.size()
			var tex: ImageTexture = b_texs[bfi]
			var sz: Vector2 = Vector2(tex.get_width(), tex.get_height()) * 2.0
			c.draw_texture_rect(tex, Rect2(bp - sz * 0.5, sz), false)
		else:
			c.draw_rect(Rect2(bp.x - 2.0, bp.y - 6.0, 4.0, 12.0), Color("#22d3ee"))

	# Player Ship
	if (_invincible or _ship_hp > 0) and not _ship_frames.is_empty():
		var sfi: int = int(_anim_t * _ship_fps) % _ship_frames.size()
		var s_tex: ImageTexture = _ship_frames[sfi]
		var s_sz: Vector2 = _ship_base_size * float(_sprite_scale)
		c.draw_texture_rect(s_tex, Rect2(_ship_pos - s_sz * 0.5, s_sz), false)
	if _show_hitboxes:
		c.draw_rect(Rect2(_ship_pos - PLAYER_HALF_HITBOX, PLAYER_HALF_HITBOX * 2.0), Color("#22c55e"), false, 1.0)
		for en in _enemies:
			var enemy_data: Dictionary = en
			var enemy_pos: Vector2 = enemy_data["pos"]
			var enemy_half: Vector2 = BOSS_HALF_HITBOX if bool(enemy_data.get("boss", false)) else ENEMY_HALF_HITBOX
			var enemy_hitbox_center: Vector2 = enemy_pos + (BOSS_HITBOX_OFFSET if bool(enemy_data.get("boss", false)) else Vector2.ZERO)
			c.draw_rect(Rect2(enemy_hitbox_center - enemy_half, enemy_half * 2.0), Color("#f97316"), false, 1.0)

	# Sparks
	for sp in _sparks:
		var spd: Dictionary = sp
		var sc: Color = spd["col"]
		c.draw_rect(Rect2(spd["pos"] as Vector2, Vector2(3, 3)), sc)
