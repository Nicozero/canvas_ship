extends CanvasLayer
## Reusable Android-friendly floating Context Menu (PopupMenu / ⋯ replacement)
## Supports headers, dividers, action rows, toggles, steppers, segmented choices,
## 4-way 1px shift D-pad, and inline 2-tap Confirm? destructive buttons.

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")

var _backdrop: ColorRect
var _panel: PanelContainer
var _list: VBoxContainer
var _confirm_key: String = ""
## Optional callback used by the main editor to measure synchronous menu action cost.
var action_timing_callback: Callable
## Optional callback for pointer-input-to-action latency.
var action_input_latency_callback: Callable
var _pointer_down_usec: int = 0

## Records pointer input before the menu button's GUI callback runs.
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		_pointer_down_usec = Time.get_ticks_usec() if touch.pressed else 0
	elif event is InputEventMouseButton:
		var mouse_button: InputEventMouseButton = event
		if mouse_button.device == -1 or mouse_button.button_index != MOUSE_BUTTON_LEFT:
			return
		_pointer_down_usec = Time.get_ticks_usec() if mouse_button.pressed else 0

func _ready() -> void:
	layer = 95
	_backdrop = ColorRect.new()
	_backdrop.color = Color(0, 0, 0, 0.35)
	_backdrop.visible = false
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.gui_input.connect(_on_backdrop_input)
	add_child(_backdrop)

	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.custom_minimum_size = Vector2(0, 0)
	ThemeFactory.style_panel(_panel, Color("#101725"), ThemeFactory.BORDER_BRIGHT, 12, 8, 8)
	add_child(_panel)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 0)
	_panel.add_child(scroll)

	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 5)
	scroll.add_child(_list)

func close_menu() -> void:
	_confirm_key = ""
	if _backdrop != null:
		_backdrop.visible = false
	if _panel != null:
		_panel.visible = false

func open_menu(global_pos: Vector2, entries: Array) -> void:
	_confirm_key = ""
	for c in _list.get_children():
		c.queue_free()

	for e in entries:
		var d: Dictionary = e
		var kind: String = str(d.get("type", "action"))
		if kind == "header":
			var hl: Label = ThemeFactory.make_label(str(d.get("label", "")).to_upper(), 11, ThemeFactory.TEXT_MUTED)
			_list.add_child(hl)
		elif kind == "divider":
			var sep: HSeparator = HSeparator.new()
			_list.add_child(sep)
		elif kind == "toggle":
			var btn: Button = Button.new()
			var is_on: bool = bool(d.get("value", false))
			btn.text = "%s   [%s]" % [str(d.get("label", "")), "ON" if is_on else "OFF"]
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.custom_minimum_size = Vector2(0, 42)
			ThemeFactory.style_button(btn, is_on, ThemeFactory.ACCENT, 14)
			var cb: Callable = d["callback"]
			btn.pressed.connect(_run_and_close.bind(cb, bool(d.get("keep_open", false))))
			_list.add_child(btn)
		elif kind == "stepper":
			var row: HBoxContainer = HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			var lbl: Label = ThemeFactory.make_label(str(d.get("label", "")), 14, ThemeFactory.TEXT_MAIN)
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var minus_b: Button = Button.new()
			minus_b.text = "−"
			minus_b.custom_minimum_size = Vector2(42, 40)
			ThemeFactory.style_button(minus_b, false, ThemeFactory.ACCENT, 16)
			var val_lbl: Label = ThemeFactory.make_label(str(d.get("display", "")), 14, ThemeFactory.ACCENT)
			val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			val_lbl.custom_minimum_size = Vector2(48, 0)
			var plus_b: Button = Button.new()
			plus_b.text = "+"
			plus_b.custom_minimum_size = Vector2(42, 40)
			ThemeFactory.style_button(plus_b, false, ThemeFactory.ACCENT, 16)
			var cb_step: Callable = d["callback"]
			minus_b.pressed.connect(func() -> void:
				_invoke_callback(cb_step, [-1])
				close_menu()
			)
			plus_b.pressed.connect(func() -> void:
				_invoke_callback(cb_step, [1])
				close_menu()
			)
			row.add_child(lbl)
			row.add_child(minus_b)
			row.add_child(val_lbl)
			row.add_child(plus_b)
			_list.add_child(row)
		elif kind == "segment":
			var srow: HBoxContainer = HBoxContainer.new()
			srow.add_theme_constant_override("separation", 4)
			var opts: Array = d.get("options", [])
			var cur_val: String = str(d.get("value", ""))
			var cb_seg: Callable = d["callback"]
			for opt in opts:
				var od: Dictionary = opt
				var ov: String = str(od.get("value", ""))
				var ob: Button = Button.new()
				ob.text = str(od.get("label", ov))
				ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				ob.custom_minimum_size = Vector2(0, 38)
				ThemeFactory.style_button(ob, ov == cur_val, ThemeFactory.ACCENT, 13, 6, 4)
				ob.pressed.connect(func() -> void:
					_invoke_callback(cb_seg, [ov])
					close_menu()
				)
				srow.add_child(ob)
			_list.add_child(srow)
		elif kind == "dpad":
			var d_row: HBoxContainer = HBoxContainer.new()
			d_row.alignment = BoxContainer.ALIGNMENT_CENTER
			d_row.add_theme_constant_override("separation", 6)
			var cb_dir: Callable = d["callback"]
			for spec in [["←", Vector2i(-1, 0)], ["↑", Vector2i(0, -1)], ["↓", Vector2i(0, 1)], ["→", Vector2i(1, 0)]]:
				var db: Button = Button.new()
				db.text = str(spec[0])
				db.custom_minimum_size = Vector2(46, 40)
				ThemeFactory.style_button(db, false, ThemeFactory.ACCENT, 15, 4, 4)
				var dv: Vector2i = spec[1]
				db.pressed.connect(func() -> void:
					_invoke_callback(cb_dir, [dv])
				)
				d_row.add_child(db)
			_list.add_child(d_row)
		elif kind == "danger":
			var key_id: String = str(d.get("label", "del"))
			var db2: Button = Button.new()
			db2.text = str(d.get("label", "Delete"))
			db2.custom_minimum_size = Vector2(0, 42)
			db2.disabled = bool(d.get("disabled", false))
			ThemeFactory.style_danger_button(db2, false, 14)
			var cb_del: Callable = d["callback"]
			db2.pressed.connect(func() -> void:
				if _confirm_key == key_id:
					close_menu()
					_invoke_callback(cb_del, [])
				else:
					_confirm_key = key_id
					db2.text = "Tap again to confirm?"
					ThemeFactory.style_danger_button(db2, true, 14)
			)
			_list.add_child(db2)
		else:
			var ab: Button = Button.new()
			ab.text = str(d.get("label", ""))
			ab.alignment = HORIZONTAL_ALIGNMENT_LEFT
			ab.custom_minimum_size = Vector2(0, 42)
			ab.disabled = bool(d.get("disabled", false))
			ThemeFactory.style_button(ab, bool(d.get("active", false)), ThemeFactory.ACCENT, 14)
			var cb_act: Callable = d["callback"]
			ab.pressed.connect(_run_and_close.bind(cb_act, false))
			_list.add_child(ab)

	_backdrop.visible = true
	_panel.visible = true
	_panel.reset_size()
	var vp: Vector2 = get_viewport().get_visible_rect().size
	# Keep the menu inside the visible viewport even on very narrow screens.
	var safe_width: float = maxf(1.0, vp.x - 20.0)
	var menu_width: float = minf(236.0, safe_width)
	var max_h: float = maxf(1.0, vp.y - 40.0)
	var desired_h: float = minf(max_h, maxf(120.0, float(entries.size()) * 44.0 + 24.0))
	_panel.custom_minimum_size = Vector2(menu_width, 0)
	(_panel.get_child(0) as ScrollContainer).custom_minimum_size = Vector2(maxf(0.0, menu_width - 16.0), desired_h)
	_panel.reset_size()
	var px: float = clampf(global_pos.x - _panel.size.x * 0.5, 10.0, maxf(10.0, vp.x - _panel.size.x - 10.0))
	var py: float = clampf(global_pos.y + 6.0, 12.0, maxf(12.0, vp.y - _panel.size.y - 12.0))
	_panel.position = Vector2(px, py)

func _run_and_close(cb: Callable, keep_open: bool) -> void:
	if not keep_open:
		close_menu()
	_invoke_callback(cb, [])

func _invoke_callback(callback: Callable, arguments: Array) -> void:
	if _pointer_down_usec > 0 and action_input_latency_callback.is_valid():
		action_input_latency_callback.call(float(Time.get_ticks_usec() - _pointer_down_usec) / 1000.0)
		_pointer_down_usec = 0
	var started_usec: int = Time.get_ticks_usec() if action_timing_callback.is_valid() else 0
	callback.callv(arguments)
	if action_timing_callback.is_valid():
		action_timing_callback.call(float(Time.get_ticks_usec() - started_usec) / 1000.0)

func _on_backdrop_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and (event as InputEventMouseButton).pressed) or (event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed):
		close_menu()
