extends CanvasLayer
## Fullscreen Android-friendly mini-shmup Playtest sandbox flying your live animated
## ship + placed slots and firing each gun's own linked bullet sprite.

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")

class ArenaView extends Control:
	var owner_overlay: CanvasLayer = null
	func _draw() -> void:
		if owner_overlay != null:
			owner_overlay._draw_arena(self)
	func _gui_input(event: InputEvent) -> void:
		if owner_overlay != null:
			owner_overlay._handle_arena_input(event)

var state: RefCounted = null
var _root: Control
var _arena: ArenaView
var _mode_btn: Button
var _auto_btn: Button
var _hp_btn: Button
var _scale_btn: Button
var _hit_btn: Button
var _speed_btn: Button
var _hud_lbl: Label

var _running: bool = false
var _mode: String = "waves" # "waves", "dummies", "free"
var _auto_fire: bool = true
var _invincible: bool = true
var _sprite_scale: int = 3
var _show_hitboxes: bool = false
var _bg_speed: float = 120.0

var _ship_pos: Vector2 = Vector2(360, 800)
var _ship_hp: int = 5
var _score: int = 0
var _fire_cd: float = 0.0
var _spawn_cd: float = 0.6
var _anim_t: float = 0.0
var _dragging: bool = false
var _last_drag_pos: Vector2 = Vector2.ZERO

var _ship_frames: Array = []
var _ship_fps: float = 8.0
var _bullet_cache: Dictionary = {} # bullet_id -> { "frames": Array[ImageTexture], "fps": float }
var _muzzles: Array = [] # { "pos": Vector2, "bullet_id": String }
var _ship_base_size: Vector2 = Vector2(32, 32)

var _stars: Array = []
var _bullets: Array = [] # { "pos": Vector2, "vel": Vector2, "bid": String }
var _enemies: Array = [] # { "pos": Vector2, "vel": Vector2, "hp": int, "r": float, "dummy": bool }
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
	exit_b.text = "← Studio"
	exit_b.custom_minimum_size = Vector2(88, 36)
	ThemeFactory.style_button(exit_b, false, ThemeFactory.DANGER, 13)
	exit_b.pressed.connect(close_playtest)
	top_hb.add_child(exit_b)

	_hud_lbl = ThemeFactory.make_label("SCORE 0   HP ∞", 14, ThemeFactory.ACCENT)
	_hud_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hud_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top_hb.add_child(_hud_lbl)

	_mode_btn = Button.new()
	_mode_btn.custom_minimum_size = Vector2(86, 36)
	_mode_btn.pressed.connect(_cycle_mode)
	top_hb.add_child(_mode_btn)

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
	_hit_btn = _make_tog(bot_hb, _on_toggle_hitboxes)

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
	_running = true
	_root.visible = true
	_bullets.clear()
	_enemies.clear()
	_sparks.clear()
	_score = 0
	_ship_hp = 5
	var vp: Vector2 = get_viewport().get_visible_rect().size
	_ship_pos = Vector2(vp.x * 0.5, vp.y * 0.72)
	_stars.clear()
	for i in range(60):
		_stars.append({
			"pos": Vector2(randf() * vp.x, randf() * vp.y),
			"spd": randf_range(0.35, 1.4),
			"sz": randf_range(1.2, 2.8),
		})
	if _mode == "dummies":
		_spawn_dummies(vp)
	_refresh_buttons()

func close_playtest() -> void:
	_running = false
	_root.visible = false

func _bake_assets() -> void:
	_ship_frames.clear()
	_bullet_cache.clear()
	var ship_asset: Dictionary = state.profiles.get("ship", state.get_active_asset())
	if state.is_editing_slot():
		ship_asset = state.profiles.get(str(state.editing_slot.get("return_profile", "ship")), state.get_active_asset())
	elif str(state.get_active_asset().get("type", "")) == "ship":
		ship_asset = state.get_active_asset()
	state.ensure_frame_layers(ship_asset)
	_ship_base_size = Vector2(int(ship_asset.get("width", 32)), int(ship_asset.get("height", 32)))
	_ship_fps = float(ship_asset.get("fps", 8))
	var frames: Array = ship_asset.get("frames", [])
	for fi in range(maxi(1, frames.size())):
		var img: Image = state.render_asset_frame_image(ship_asset, fi, true)
		_ship_frames.append(ImageTexture.create_from_image(img))

	_muzzles = state.get_gun_muzzles(ship_asset)
	if _muzzles.is_empty():
		_muzzles.append({"pos": Vector2(_ship_base_size.x * 0.5, 2.0), "bullet_id": "pulse_orb"})

	for b in state.libraries.get("bullet", []):
		var bd: Dictionary = b
		var bid: String = str(bd.get("id", ""))
		var b_texs: Array = []
		var b_frames: Array = bd.get("frames", [])
		for bfi in range(maxi(1, b_frames.size())):
			var bi: Image = state.render_asset_frame_image(bd, bfi, false)
			b_texs.append(ImageTexture.create_from_image(bi))
		_bullet_cache[bid] = {"frames": b_texs, "fps": float(bd.get("fps", 10))}

func _spawn_dummies(vp: Vector2) -> void:
	_enemies.clear()
	for i in range(4):
		var ex: float = vp.x * (0.2 + float(i) * 0.2)
		_enemies.append({"pos": Vector2(ex, vp.y * 0.24), "vel": Vector2.ZERO, "hp": 999, "r": 22.0, "dummy": true})

func _cycle_mode() -> void:
	if _mode == "waves":
		_mode = "dummies"
		_spawn_dummies(get_viewport().get_visible_rect().size)
	elif _mode == "dummies":
		_mode = "free"
		_enemies.clear()
	else:
		_mode = "waves"
		_enemies.clear()
	_refresh_buttons()

func _on_toggle_auto() -> void:
	_auto_fire = not _auto_fire
	_refresh_buttons()

func _on_toggle_hp() -> void:
	_invincible = not _invincible
	_ship_hp = 5
	_refresh_buttons()

func _on_cycle_scale() -> void:
	_sprite_scale = 2 if _sprite_scale >= 4 else (_sprite_scale + 1)
	_refresh_buttons()

func _on_cycle_speed() -> void:
	_bg_speed = 60.0 if _bg_speed >= 240.0 else (_bg_speed + 60.0)
	_refresh_buttons()

func _on_toggle_hitboxes() -> void:
	_show_hitboxes = not _show_hitboxes
	_refresh_buttons()

func _refresh_buttons() -> void:
	_mode_btn.text = _mode.capitalize()
	ThemeFactory.style_button(_mode_btn, true, ThemeFactory.WARN, 12, 6, 4)
	_auto_btn.text = "Auto: %s" % ("ON" if _auto_fire else "OFF")
	ThemeFactory.style_button(_auto_btn, _auto_fire, ThemeFactory.ACCENT, 11, 4, 4)
	_hp_btn.text = "HP: ∞" if _invincible else "HP: 5"
	ThemeFactory.style_button(_hp_btn, _invincible, ThemeFactory.SUCCESS, 11, 4, 4)
	_scale_btn.text = "%dx" % _sprite_scale
	ThemeFactory.style_button(_scale_btn, false, ThemeFactory.ACCENT, 11, 4, 4)
	_speed_btn.text = "BG %d" % int(_bg_speed)
	ThemeFactory.style_button(_speed_btn, false, ThemeFactory.ACCENT, 11, 4, 4)
	_hit_btn.text = "Hitbox"
	ThemeFactory.style_button(_hit_btn, _show_hitboxes, ThemeFactory.ACCENT_WARM, 11, 4, 4)

func _handle_arena_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		_dragging = st.pressed
		_last_drag_pos = st.position
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		if _dragging:
			_ship_pos += (sd.position - _last_drag_pos)
			_last_drag_pos = sd.position
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.device == -1:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			_last_drag_pos = mb.position
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if mm.device == -1:
			return
		if _dragging:
			_ship_pos += (mm.position - _last_drag_pos)
			_last_drag_pos = mm.position

func _process(raw_dt: float) -> void:
	if not _running:
		return
	var dt: float = minf(raw_dt, 0.05)
	_anim_t += dt
	var vp: Vector2 = _arena.size
	if vp.x < 10.0 or vp.y < 10.0:
		vp = get_viewport().get_visible_rect().size
	_ship_pos.x = clampf(_ship_pos.x, 24.0, vp.x - 24.0)
	_ship_pos.y = clampf(_ship_pos.y, 76.0, vp.y - 84.0)

	# Stars
	for st in _stars:
		var sd: Dictionary = st
		var p: Vector2 = sd["pos"]
		p.y += _bg_speed * float(sd["spd"]) * dt
		if p.y > vp.y:
			p.y = -4.0
			p.x = randf() * vp.x
		sd["pos"] = p

	# Firing from each gun muzzle using its own linked bullet!
	_fire_cd -= dt
	if (_auto_fire or _dragging) and _fire_cd <= 0.0:
		_fire_cd = 0.16
		var half_ship: Vector2 = _ship_base_size * 0.5
		for mz in _muzzles:
			var md: Dictionary = mz
			var m_pos: Vector2 = md["pos"]
			var offset: Vector2 = (m_pos - half_ship) * float(_sprite_scale)
			_bullets.append({
				"pos": _ship_pos + offset,
				"vel": Vector2(0, -680.0),
				"bid": str(md.get("bullet_id", "pulse_orb")),
			})

	# Update bullets
	for i in range(_bullets.size() - 1, -1, -1):
		var b: Dictionary = _bullets[i]
		var bp: Vector2 = b["pos"] + (b["vel"] as Vector2) * dt
		b["pos"] = bp
		if bp.y < -30.0:
			_bullets.remove_at(i)
			continue
		var hit: bool = false
		for ei in range(_enemies.size() - 1, -1, -1):
			var en: Dictionary = _enemies[ei]
			if bp.distance_to(en["pos"]) <= float(en["r"]) + 10.0:
				hit = true
				_spawn_sparks(bp, ThemeFactory.ACCENT)
				if not bool(en["dummy"]):
					en["hp"] = int(en["hp"]) - 1
					if int(en["hp"]) <= 0:
						_score += 100
						_spawn_sparks(en["pos"], ThemeFactory.WARN)
						_enemies.remove_at(ei)
				break
		if hit:
			_bullets.remove_at(i)

	# Waves spawning
	if _mode == "waves":
		_spawn_cd -= dt
		if _spawn_cd <= 0.0:
			_spawn_cd = 0.85
			_enemies.append({
				"pos": Vector2(randf_range(40.0, vp.x - 40.0), -24.0),
				"vel": Vector2(randf_range(-40.0, 40.0), randf_range(110.0, 190.0)),
				"hp": 2,
				"r": 20.0,
				"dummy": false,
			})

	for i in range(_enemies.size() - 1, -1, -1):
		var en: Dictionary = _enemies[i]
		if not bool(en["dummy"]):
			var ep: Vector2 = en["pos"] + (en["vel"] as Vector2) * dt
			en["pos"] = ep
			if ep.y > vp.y + 40.0:
				_enemies.remove_at(i)
			elif not _invincible and ep.distance_to(_ship_pos) < 30.0:
				_ship_hp = maxi(0, _ship_hp - 1)
				_spawn_sparks(_ship_pos, ThemeFactory.DANGER)
				_enemies.remove_at(i)
				if _ship_hp == 0:
					_ship_hp = 5
					_score = 0

	for i in range(_sparks.size() - 1, -1, -1):
		var sp: Dictionary = _sparks[i]
		sp["life"] = float(sp["life"]) - dt
		sp["pos"] = (sp["pos"] as Vector2) + (sp["vel"] as Vector2) * dt
		if float(sp["life"]) <= 0.0:
			_sparks.remove_at(i)

	_hud_lbl.text = "SCORE %d   HP %s" % [_score, "∞" if _invincible else str(_ship_hp)]
	_arena.queue_redraw()

func _spawn_sparks(pos: Vector2, col: Color) -> void:
	for i in range(6):
		var ang: float = randf() * TAU
		var spd: float = randf_range(60.0, 210.0)
		_sparks.append({"pos": pos, "vel": Vector2(cos(ang), sin(ang)) * spd, "life": 0.25, "col": col})

func _draw_arena(c: Control) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color("#050811"))
	for st in _stars:
		var sd: Dictionary = st
		var p: Vector2 = sd["pos"]
		var sz: float = float(sd["sz"])
		c.draw_rect(Rect2(p.x, p.y, sz, sz * 1.8), Color(0.75, 0.88, 1.0, 0.45))

	# Enemies
	for en in _enemies:
		var ed: Dictionary = en
		var ep: Vector2 = ed["pos"]
		var r: float = float(ed["r"])
		var col: Color = ThemeFactory.WARN if bool(ed["dummy"]) else ThemeFactory.DANGER
		c.draw_circle(ep, r, Color(col.r, col.g, col.b, 0.28))
		c.draw_arc(ep, r, 0.0, TAU, 16, col, 2.0)
		if _show_hitboxes:
			c.draw_arc(ep, r + 4.0, 0.0, TAU, 12, Color.GREEN, 1.0)

	# Bullets (each gun fires its linked bullet frames!)
	for b in _bullets:
		var bd: Dictionary = b
		var bp: Vector2 = bd["pos"]
		var bid: String = str(bd.get("bid", "pulse_orb"))
		var entry: Dictionary = _bullet_cache.get(bid, _bullet_cache.get("pulse_orb", {}))
		var b_texs: Array = entry.get("frames", [])
		if not b_texs.is_empty():
			var bfi: int = int(_anim_t * float(entry.get("fps", 10.0))) % b_texs.size()
			var tex: ImageTexture = b_texs[bfi]
			var sz: Vector2 = Vector2(tex.get_width(), tex.get_height()) * float(maxi(2, _sprite_scale - 1))
			c.draw_texture_rect(tex, Rect2(bp - sz * 0.5, sz), false)
		if _show_hitboxes:
			c.draw_circle(bp, 6.0, Color(0, 1, 0, 0.5))

	# Player Ship
	if not _ship_frames.is_empty():
		var sfi: int = int(_anim_t * _ship_fps) % _ship_frames.size()
		var s_tex: ImageTexture = _ship_frames[sfi]
		var s_sz: Vector2 = _ship_base_size * float(_sprite_scale)
		c.draw_texture_rect(s_tex, Rect2(_ship_pos - s_sz * 0.5, s_sz), false)
	if _show_hitboxes:
		c.draw_arc(_ship_pos, 16.0, 0.0, TAU, 16, Color.CYAN, 1.5)

	# Sparks
	for sp in _sparks:
		var spd: Dictionary = sp
		var sc: Color = spd["col"]
		sc.a = clampf(float(spd["life"]) * 4.0, 0.0, 1.0)
		c.draw_rect(Rect2((spd["pos"] as Vector2) - Vector2(2, 2), Vector2(4, 4)), sc)
