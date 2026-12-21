extends Control
## Floating thumb-friendly radial corner button (Tools bottom-left, Palette bottom-right).
## Tap = opens curved arc fan; Press & Swipe = triggers 1 of 4 editable shortcuts.

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")

signal action_triggered(value: String)
signal edit_shortcuts_requested

const BTN_SIZE := 60.0
const DIRS := ["up", "right", "down", "left"]

var mode: String = "tools" # "tools" or "palette"
var corner: String = "left" # "left" or "right"
var items: Array = [] # Array of { "id": String, "label": String, "color": Color }
var shortcuts: Dictionary = {} # { "up": id, "right": id, "down": id, "left": id }
var active_id: String = ""
var swipe_distance: float = 38.0
var show_labels: bool = true

var _fan_open: bool = false
var _pressing: bool = false
var _active_touch_index: int = -1
var _swiping: bool = false
var _press_start: Vector2 = Vector2.ZERO
var _press_curr: Vector2 = Vector2.ZERO
var _swipe_dir: String = ""
var _fan_buttons: Array = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(BTN_SIZE, BTN_SIZE)
	size = Vector2(BTN_SIZE, BTN_SIZE)

func configure(p_mode: String, p_corner: String, p_items: Array, p_shortcuts: Dictionary, p_active_id: String, p_dist: float, p_show_labels: bool) -> void:
	mode = p_mode
	corner = p_corner
	items = p_items
	shortcuts = p_shortcuts
	active_id = p_active_id
	swipe_distance = maxf(20.0, p_dist)
	show_labels = p_show_labels
	_rebuild_fan_buttons()
	queue_redraw()

func set_active_id(aid: String) -> void:
	active_id = aid
	queue_redraw()
	if _fan_open:
		_rebuild_fan_buttons()

func close_fan() -> void:
	if _fan_open:
		_fan_open = false
		_clear_fan_buttons()
		queue_redraw()

func _clear_fan_buttons() -> void:
	for b in _fan_buttons:
		if is_instance_valid(b):
			b.queue_free()
	_fan_buttons.clear()

func _rebuild_fan_buttons() -> void:
	_clear_fan_buttons()
	if not _fan_open:
		return
	var total: int = items.size() + 1 # +1 for settings gear
	var start_ang: float = -PI * 0.5
	var end_ang: float = 0.0 if corner == "left" else -PI
	var center: Vector2 = size * 0.5
	var palette_radius: float = 220.0
	if mode == "palette":
		var host: Control = get_parent() as Control
		if host != null:
			palette_radius = clampf(minf(host.size.x - 90.0, host.size.y - 90.0), 120.0, 260.0)
	var palette_inner_radius: float = palette_radius * 0.58
	var palette_button_size: float = clampf(palette_radius * 0.15, 18.0, 40.0)

	for idx in range(total):
		var is_gear: bool = (idx == total - 1)
		var b_pos: Vector2 = center
		if mode == "tools":
			if is_gear:
				b_pos = center + Vector2(0.0, -210.0)
			elif idx < 5:
				# Outer ring: 5 tools spaced ~62px apart at r=160
				var t_out: float = float(idx) / 4.0
				var a_out: float = lerpf(start_ang, end_ang, t_out)
				b_pos = center + Vector2(cos(a_out), sin(a_out)) * 160.0
			else:
				# Inner ring: remaining tools spaced ~54px apart at r=104
				var inner_count: int = maxi(1, items.size() - 5)
				var t_in: float = float(idx - 5) / float(maxi(1, inner_count - 1))
				var a_in: float = lerpf(start_ang, end_ang, t_in)
				b_pos = center + Vector2(cos(a_in), sin(a_in)) * 104.0
		else:
			if is_gear:
				# Place settings beyond the arc so it cannot overlap the first inner swatch.
				b_pos = center + Vector2(-palette_radius * 0.95, -palette_radius * 0.95)
			elif idx < 8:
				var outer_t: float = float(idx) / 7.0
				var outer_ang: float = lerpf(start_ang, end_ang, outer_t)
				b_pos = center + Vector2(cos(outer_ang), sin(outer_ang)) * palette_radius
			else:
				# Offset the inner ring between outer swatches to keep tap rectangles separate.
				var inner_count: int = maxi(1, total - 9)
				var inner_t: float = (float(idx - 8) + 0.5) / float(inner_count)
				var inner_ang: float = lerpf(start_ang, end_ang, inner_t)
				b_pos = center + Vector2(cos(inner_ang), sin(inner_ang)) * palette_inner_radius

		var btn: Button = Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		var b_sz: float = 48.0 if mode == "tools" and not is_gear else (palette_button_size if mode == "palette" else 36.0)
		btn.custom_minimum_size = Vector2(b_sz, b_sz)
		btn.size = Vector2(b_sz, b_sz)
		btn.position = b_pos - btn.size * 0.5

		if is_gear:
			btn.text = "⚙"
			ThemeFactory.style_button(btn, false, ThemeFactory.WARN, 16, 2, 2, int(b_sz * 0.5))
			btn.pressed.connect(_on_gear_pressed)
		else:
			var item: Dictionary = items[idx]
			var iid: String = str(item.get("id", ""))
			var is_act: bool = (iid.to_lower() == active_id.to_lower())
			if mode == "palette":
				var sw_col: Color = item.get("color", Color.WHITE)
				var sb: StyleBoxFlat = ThemeFactory.make_box(sw_col, Color.WHITE if is_act else Color("#20304a"), int(b_sz * 0.5), 3 if is_act else 1, 0, 0)
				btn.add_theme_stylebox_override("normal", sb)
				btn.add_theme_stylebox_override("hover", sb)
				btn.add_theme_stylebox_override("pressed", sb)
				btn.text = ""
			else:
				btn.text = str(item.get("label", "?"))
				ThemeFactory.style_button(btn, is_act, ThemeFactory.ACCENT, 11, 2, 2, int(b_sz * 0.5))
			btn.pressed.connect(_on_fan_item_pressed.bind(iid))
		add_child(btn)
		_fan_buttons.append(btn)

func _on_fan_item_pressed(iid: String) -> void:
	action_triggered.emit(iid)
	close_fan()

func _on_gear_pressed() -> void:
	close_fan()
	edit_shortcuts_requested.emit()

func _draw() -> void:
	var c: Vector2 = size * 0.5
	var r: float = BTN_SIZE * 0.5 - 2.0

	# Active swipe sector feedback ring
	if _swiping:
		draw_arc(c, swipe_distance + 12.0, 0.0, TAU, 32, Color(0.0, 0.9, 1.0, 0.25), 2.0)
		for d in DIRS:
			var ang: float = _dir_to_angle(d)
			var pos: Vector2 = c + Vector2(cos(ang), sin(ang)) * (swipe_distance + 20.0)
			var is_sel: bool = (d == _swipe_dir)
			var pill_col: Color = ThemeFactory.ACCENT if is_sel else Color(0.07, 0.1, 0.16, 0.9)
			draw_circle(pos, 18.0 if is_sel else 13.0, pill_col)
			var sid: String = str(shortcuts.get(d, ""))
			if mode == "palette" and sid.begins_with("#"):
				draw_circle(pos, 11.0 if is_sel else 8.0, Color(sid))
			elif show_labels:
				var short_lbl: String = _label_for_id(sid)
				if mode == "palette" and sid.begins_with("action:"):
					short_lbl = sid.trim_prefix("action:").replace("_", " ").to_upper()
				var font: Font = ThemeDB.fallback_font
				draw_string(font, pos + Vector2(-14.0, 4.0), short_lbl.substr(0, 4), HORIZONTAL_ALIGNMENT_CENTER, 28.0, 10, Color.BLACK if is_sel else Color.WHITE)
		if show_labels and not _swipe_dir.is_empty():
			var sel_id: String = str(shortcuts.get(_swipe_dir, ""))
			var sel_lbl: String = _label_for_id(sel_id) if mode == "tools" else sel_id.to_upper()
			if mode == "palette" and sel_id.begins_with("action:"):
				sel_lbl = sel_id.trim_prefix("action:").replace("_", " ").to_upper()
			var font2: Font = ThemeDB.fallback_font
			var badge_pos: Vector2 = c + Vector2(0.0, -swipe_distance - 50.0)
			draw_rect(Rect2(badge_pos.x - 46.0, badge_pos.y - 16.0, 92.0, 24.0), Color("#0b1220e8"))
			draw_string(font2, Vector2(badge_pos.x - 42.0, badge_pos.y), sel_lbl, HORIZONTAL_ALIGNMENT_CENTER, 84.0, 12, ThemeFactory.ACCENT)

	# Main floating corner button
	draw_circle(c + Vector2(0, 3), r, Color(0, 0, 0, 0.45))
	var fill_col: Color = Color("#182438")
	var ring_col: Color = ThemeFactory.ACCENT if (_fan_open or _swiping) else ThemeFactory.BORDER_BRIGHT
	draw_circle(c, r, fill_col)
	draw_arc(c, r, 0.0, TAU, 32, ring_col, 2.5)
	if mode == "palette":
		var col: Color = Color(active_id) if active_id.begins_with("#") else Color.CYAN
		draw_circle(c, r - 10.0, col)
		draw_arc(c, r - 10.0, 0.0, TAU, 24, Color.WHITE, 1.5)
	else:
		var lbl: String = _label_for_id(active_id)
		var f: Font = ThemeDB.fallback_font
		draw_string(f, Vector2(4.0, c.y + 5.0), lbl.substr(0, 5), HORIZONTAL_ALIGNMENT_CENTER, size.x - 8.0, 12, ThemeFactory.ACCENT.lightened(0.25))

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			# A radial gesture belongs to the first finger that touched it.
			# Secondary fingers must not replace its origin or complete the gesture.
			if _active_touch_index == -1:
				_active_touch_index = st.index
				_begin_press(st.position)
		elif st.index == _active_touch_index:
			_end_press(st.position)
			_active_touch_index = -1
		accept_event()
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		if sd.index == _active_touch_index:
			_move_press(sd.position)
			accept_event()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.device == -1:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_begin_press(mb.position)
			else:
				_end_press(mb.position)
			accept_event()
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if mm.device == -1:
			return
		if _pressing:
			_move_press(mm.position)
			accept_event()

func _begin_press(pos: Vector2) -> void:
	_pressing = true
	_swiping = false
	_swipe_dir = ""
	_press_start = pos
	_press_curr = pos
	queue_redraw()

func _move_press(pos: Vector2) -> void:
	if not _pressing:
		return
	_press_curr = pos
	var delta: Vector2 = pos - _press_start
	if delta.length() >= swipe_distance:
		_swiping = true
		_swipe_dir = _vec_to_dir(delta)
		if _fan_open:
			close_fan()
	else:
		_swipe_dir = ""
	queue_redraw()

func _end_press(pos: Vector2) -> void:
	if not _pressing:
		return
	_pressing = false
	var delta: Vector2 = pos - _press_start
	if _swiping and delta.length() >= swipe_distance and not _swipe_dir.is_empty():
		var target_id: String = str(shortcuts.get(_swipe_dir, ""))
		if not target_id.is_empty():
			action_triggered.emit(target_id)
	else:
		_fan_open = not _fan_open
		_rebuild_fan_buttons()
	_swiping = false
	_swipe_dir = ""
	queue_redraw()

func _vec_to_dir(v: Vector2) -> String:
	if absf(v.x) > absf(v.y):
		return "right" if v.x > 0.0 else "left"
	return "down" if v.y > 0.0 else "up"

func _dir_to_angle(d: String) -> float:
	if d == "up":
		return -PI * 0.5
	if d == "right":
		return 0.0
	if d == "down":
		return PI * 0.5
	return PI

func _label_for_id(iid: String) -> String:
	for it in items:
		var d: Dictionary = it
		if str(d.get("id", "")) == iid:
			return str(d.get("label", iid))
	return iid.capitalize()
