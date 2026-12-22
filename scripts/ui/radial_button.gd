extends Control
## Floating radial control: tap opens the fan; swipe selects from that same fan.
## Palette swatches select on tap and open their editor on a sustained hold.

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")

signal action_triggered(value: String)
signal edit_shortcuts_requested
signal color_edit_requested(color_id: String)

const BTN_SIZE := 60.0
const HOLD_SECONDS := 0.55
const TOOLS_RADIUS := 142.0
const PALETTE_RADIUS := 150.0

var mode: String = "tools"
var corner: String = "left"
var items: Array = []
var active_id: String = ""
var swipe_distance: float = 38.0
var show_labels: bool = true

var _fan_open := false
var _pressing := false
var _active_touch_index := -1
var _swiping := false
var _press_start := Vector2.ZERO
var _press_curr := Vector2.ZERO
var _swipe_dir := ""
var _swipe_item_id := ""
var _fan_buttons: Array[Button] = []
var _fan_positions: Array[Vector2] = []
var _hold_timers: Array[Timer] = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(BTN_SIZE, BTN_SIZE)
	size = Vector2(BTN_SIZE, BTN_SIZE)
	resized.connect(_on_resized)

func configure(p_mode: String, p_corner: String, p_items: Array, _p_shortcuts: Dictionary, p_active_id: String, p_dist: float, p_show_labels: bool) -> void:
	mode = p_mode
	corner = p_corner
	items = p_items.duplicate(true)
	active_id = p_active_id
	swipe_distance = maxf(20.0, p_dist)
	show_labels = p_show_labels
	if _fan_open:
		_rebuild_fan_buttons()
	queue_redraw()

func set_active_id(aid: String) -> void:
	active_id = aid
	queue_redraw()
	if _fan_open:
		_rebuild_fan_buttons()

func close_fan() -> void:
	if not _fan_open:
		return
	_fan_open = false
	_clear_fan_buttons()
	queue_redraw()

func _on_resized() -> void:
	if _fan_open:
		_rebuild_fan_buttons()
	queue_redraw()

func _available_radius() -> float:
	var host := get_parent() as Control
	if host == null:
		return 112.0
	var usable := minf(host.size.x, host.size.y) - 84.0
	return clampf(usable * 0.34, 76.0, PALETTE_RADIUS)

func _fan_point(index: int, radius: float) -> Vector2:
	var center := size * 0.5
	var start_angle := -PI * 0.5
	var end_angle := 0.0 if corner == "left" else -PI
	if mode == "tools":
		if index < mini(items.size(), 5):
			var t := float(index) / float(maxi(1, mini(items.size(), 5) - 1))
			var angle := lerpf(start_angle, end_angle, t)
			return center + Vector2(cos(angle), sin(angle)) * radius
		var inner_count := maxi(1, items.size() - 5)
		var inner_index := index - 5
		var inner_t := (float(inner_index) + 0.5) / float(inner_count)
		var inner_angle := lerpf(start_angle, end_angle, inner_t)
		return center + Vector2(cos(inner_angle), sin(inner_angle)) * radius * 0.62
	if index < mini(items.size(), 8):
		var outer_t := float(index) / float(maxi(1, mini(items.size(), 8) - 1))
		var outer_angle := lerpf(start_angle, end_angle, outer_t)
		return center + Vector2(cos(outer_angle), sin(outer_angle)) * radius
	var inner_count := maxi(1, items.size() - 8)
	var inner_index := index - 8
	var inner_t := (float(inner_index) + 0.5) / float(inner_count)
	var inner_angle := lerpf(start_angle, end_angle, inner_t)
	return center + Vector2(cos(inner_angle), sin(inner_angle)) * radius * 0.62

func _clear_fan_buttons() -> void:
	for timer in _hold_timers:
		if is_instance_valid(timer):
			timer.stop()
	_hold_timers.clear()
	for button in _fan_buttons:
		if is_instance_valid(button):
			button.queue_free()
	_fan_buttons.clear()
	_fan_positions.clear()

func _rebuild_fan_buttons() -> void:
	_clear_fan_buttons()
	if not _fan_open:
		return
	var radius := _available_radius()
	var button_size := clampf(radius * 0.23, 28.0, 42.0) if mode == "tools" else clampf(radius * 0.21, 26.0, 36.0)
	for index in range(items.size()):
		var item: Dictionary = items[index]
		var item_id := str(item.get("id", ""))
		var button := Button.new()
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(button_size, button_size)
		button.size = Vector2(button_size, button_size)
		var point := _fan_point(index, radius)
		button.position = point - button.size * 0.5
		button.set_meta("fan_item_id", item_id)
		if mode == "palette":
			var swatch: Color = item.get("color", Color.WHITE)
			var selected := item_id.to_lower() == active_id.to_lower()
			var style := ThemeFactory.make_box(swatch, Color.WHITE if selected else Color("#20304a"), int(button_size * 0.5), 3 if selected else 1, 0, 0)
			button.add_theme_stylebox_override("normal", style)
			button.add_theme_stylebox_override("hover", style)
			button.add_theme_stylebox_override("pressed", style)
			button.text = ""
			var hold_timer := Timer.new()
			hold_timer.one_shot = true
			hold_timer.wait_time = HOLD_SECONDS
			button.add_child(hold_timer)
			hold_timer.timeout.connect(_on_swatch_hold_timeout.bind(button, item_id))
			button.button_down.connect(hold_timer.start)
			button.button_up.connect(hold_timer.stop)
			button.pressed.connect(_on_swatch_tapped.bind(button, item_id))
			_hold_timers.append(hold_timer)
		else:
			button.text = str(item.get("label", "?"))
			var selected := item_id.to_lower() == active_id.to_lower()
			ThemeFactory.style_button(button, selected, ThemeFactory.ACCENT, 11, 2, 2, int(button_size * 0.5))
			button.pressed.connect(_on_fan_item_pressed.bind(item_id))
		add_child(button)
		_fan_buttons.append(button)
		_fan_positions.append(point - size * 0.5)

func _on_swatch_hold_timeout(button: Button, item_id: String) -> void:
	if not is_instance_valid(button):
		return
	button.set_meta("hold_edit_fired", true)
	color_edit_requested.emit(item_id)
	close_fan()

func _on_swatch_tapped(button: Button, item_id: String) -> void:
	if bool(button.get_meta("hold_edit_fired", false)):
		button.set_meta("hold_edit_fired", false)
		return
	_on_fan_item_pressed(item_id)

func _on_fan_item_pressed(item_id: String) -> void:
	action_triggered.emit(item_id)
	close_fan()

func _draw() -> void:
	var center := size * 0.5
	var radius := BTN_SIZE * 0.5 - 2.0
	if _swiping:
		draw_arc(center, swipe_distance + 12.0, 0.0, TAU, 32, Color(0.0, 0.9, 1.0, 0.25), 2.0)
		for button_index in range(_fan_positions.size()):
			var point := center + _fan_positions[button_index]
			var selected := str(_fan_buttons[button_index].get_meta("fan_item_id", "")) == _swipe_item_id
			draw_circle(point, 19.0 if selected else 13.0, ThemeFactory.ACCENT if selected else Color(0.07, 0.1, 0.16, 0.9))
			if selected and show_labels:
				var label := _label_for_id(_swipe_item_id)
				draw_string(ThemeDB.fallback_font, point + Vector2(-28.0, 4.0), label.substr(0, 8), HORIZONTAL_ALIGNMENT_CENTER, 56.0, 10, Color.BLACK)
		draw_arc(center, radius, 0.0, TAU, 32, ThemeFactory.ACCENT, 2.5)
	else:
		draw_circle(center + Vector2(0, 3), radius, Color(0, 0, 0, 0.45))
		draw_circle(center, radius, Color("#182438"))
		draw_arc(center, radius, 0.0, TAU, 32, ThemeFactory.BORDER_BRIGHT, 2.5)
	if mode == "palette":
		var color := Color(active_id) if active_id.begins_with("#") else Color.CYAN
		draw_circle(center, radius - 10.0, color)
		draw_arc(center, radius - 10.0, 0.0, TAU, 24, Color.WHITE, 1.5)
	else:
		var label := _label_for_id(active_id)
		draw_string(ThemeDB.fallback_font, Vector2(4.0, center.y + 5.0), label.substr(0, 5), HORIZONTAL_ALIGNMENT_CENTER, size.x - 8.0, 12, ThemeFactory.ACCENT.lightened(0.25))

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if _active_touch_index == -1:
				_active_touch_index = touch.index
				_begin_press(touch.position)
		elif touch.index == _active_touch_index:
			_end_press(touch.position)
			_active_touch_index = -1
		accept_event()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _active_touch_index:
			_move_press(drag.position)
			accept_event()
	elif event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.device == -1:
			return
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			if mouse.pressed:
				_begin_press(mouse.position)
			else:
				_end_press(mouse.position)
			accept_event()
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if motion.device != -1 and _pressing:
			_move_press(motion.position)
			accept_event()

func _begin_press(position: Vector2) -> void:
	_pressing = true
	_swiping = false
	_swipe_dir = ""
	_swipe_item_id = ""
	_press_start = position
	_press_curr = position
	queue_redraw()

func _move_press(position: Vector2) -> void:
	if not _pressing:
		return
	_press_curr = position
	var delta := position - _press_start
	if delta.length() >= swipe_distance:
		_swiping = true
		_swipe_dir = _vec_to_dir(delta)
		_swipe_item_id = _item_for_swipe(delta)
		if _fan_open:
			close_fan()
	else:
		_swiping = false
		_swipe_dir = ""
		_swipe_item_id = ""
	queue_redraw()

func _item_for_swipe(delta: Vector2) -> String:
	if items.is_empty():
		return ""
	var direction := delta.normalized()
	var target_radius := clampf(delta.length() / maxf(swipe_distance, 1.0), 0.0, 1.0) * _available_radius()
	var best_id := ""
	var best_score := INF
	for index in range(_fan_positions.size()):
		var point: Vector2 = _fan_positions[index]
		var point_radius := point.length()
		var angle_score := 1.0 - clampf(direction.dot(point.normalized()), -1.0, 1.0)
		var radius_score := absf(point_radius - target_radius) / maxf(_available_radius(), 1.0)
		var score := angle_score + radius_score * 0.7
		if score < best_score:
			best_score = score
			best_id = str(_fan_buttons[index].get_meta("fan_item_id", ""))
		if best_score < 0.001:
			break
	# If the fan has not been opened yet, calculate positions without instantiating controls.
	if _fan_positions.is_empty():
		var radius := _available_radius()
		for index in range(items.size()):
			var point := _fan_point(index, radius) - size * 0.5
			var score := (1.0 - clampf(direction.dot(point.normalized()), -1.0, 1.0)) + absf(point.length() - target_radius) / maxf(radius, 1.0) * 0.7
			if score < best_score:
				best_score = score
				best_id = str((items[index] as Dictionary).get("id", ""))
	return best_id

func _end_press(position: Vector2) -> void:
	if not _pressing:
		return
	_pressing = false
	var delta := position - _press_start
	if _swiping and delta.length() >= swipe_distance and not _swipe_item_id.is_empty():
		action_triggered.emit(_swipe_item_id)
	else:
		_fan_open = not _fan_open
		_rebuild_fan_buttons()
	_swiping = false
	_swipe_dir = ""
	_swipe_item_id = ""
	queue_redraw()

func _vec_to_dir(vector: Vector2) -> String:
	if absf(vector.x) > absf(vector.y):
		return "right" if vector.x > 0.0 else "left"
	return "down" if vector.y > 0.0 else "up"

func _label_for_id(item_id: String) -> String:
	for item_variant in items:
		var item: Dictionary = item_variant
		if str(item.get("id", "")) == item_id:
			return str(item.get("label", item_id))
	return item_id.capitalize()
