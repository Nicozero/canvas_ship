extends CanvasLayer
## Global Android hold-to-show (450ms) tooltip system with safe click suppression.

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")
const HOLD_SECONDS := 0.45
const SUPPRESS_SECONDS := 0.35

var _panel: PanelContainer
var _title_lbl: Label
var _desc_lbl: Label

var _holding_ctrl: Control = null
var _holding_title: String = ""
var _holding_desc: String = ""
var _hold_start_pos: Vector2 = Vector2.ZERO
var _hold_timer: float = 0.0
var _tooltip_shown_for_hold: bool = false

var _suppressed_ctrl: Control = null
var _suppress_until: float = 0.0

func _ready() -> void:
	layer = 120
	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.custom_minimum_size = Vector2(220, 0)
	ThemeFactory.style_panel(_panel, Color("#0c1220f5"), ThemeFactory.ACCENT, 10, 12, 10)
	add_child(_panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 4)
	_panel.add_child(vb)

	_title_lbl = ThemeFactory.make_label("", 15, ThemeFactory.ACCENT)
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_title_lbl)

	_desc_lbl = ThemeFactory.make_label("", 13, ThemeFactory.TEXT_MAIN)
	_desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_lbl.custom_minimum_size = Vector2(210, 0)
	vb.add_child(_desc_lbl)

func register_tip(ctrl: Control, title: String, desc: String) -> void:
	ctrl.gui_input.connect(_on_ctrl_input.bind(ctrl, title, desc))
	ctrl.mouse_exited.connect(_cancel_hold.bind(ctrl))

func was_suppressed(ctrl: Control) -> bool:
	var now_s: float = Time.get_ticks_msec() / 1000.0
	if _suppressed_ctrl == ctrl and now_s <= _suppress_until:
		_suppressed_ctrl = null
		return true
	return false

func hide_tooltip() -> void:
	if _panel != null:
		_panel.visible = false

func _process(delta: float) -> void:
	if _holding_ctrl == null:
		return
	if not is_instance_valid(_holding_ctrl) or not _holding_ctrl.is_visible_in_tree():
		_reset_hold()
		return
	if _tooltip_shown_for_hold:
		return
	_hold_timer += delta
	if _hold_timer >= HOLD_SECONDS:
		_tooltip_shown_for_hold = true
		_suppressed_ctrl = _holding_ctrl
		_suppress_until = (Time.get_ticks_msec() / 1000.0) + 1.5
		_show_for(_holding_ctrl, _holding_title, _holding_desc)

func _on_ctrl_input(event: InputEvent, ctrl: Control, title: String, desc: String) -> void:
	if event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			_start_hold(ctrl, title, desc, st.position)
		else:
			_release_hold(ctrl)
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		if _holding_ctrl == ctrl and sd.position.distance_to(_hold_start_pos) > 14.0:
			_cancel_hold(ctrl)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.device == -1:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_start_hold(ctrl, title, desc, mb.position)
			else:
				_release_hold(ctrl)
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _holding_ctrl == ctrl and mm.position.distance_to(_hold_start_pos) > 14.0:
			_cancel_hold(ctrl)

func _start_hold(ctrl: Control, title: String, desc: String, pos: Vector2) -> void:
	_holding_ctrl = ctrl
	_holding_title = title
	_holding_desc = desc
	_hold_start_pos = pos
	_hold_timer = 0.0
	_tooltip_shown_for_hold = false

func _release_hold(ctrl: Control) -> void:
	if _holding_ctrl == ctrl and _tooltip_shown_for_hold:
		_suppress_until = (Time.get_ticks_msec() / 1000.0) + SUPPRESS_SECONDS
		_panel.visible = false
	_reset_hold()

func _cancel_hold(ctrl: Control) -> void:
	if _holding_ctrl == ctrl:
		if _tooltip_shown_for_hold:
			_panel.visible = false
		_reset_hold()

func _reset_hold() -> void:
	_holding_ctrl = null
	_hold_timer = 0.0
	_tooltip_shown_for_hold = false

func _show_for(ctrl: Control, title: String, desc: String) -> void:
	_title_lbl.text = title
	_desc_lbl.text = desc
	_panel.reset_size()
	_panel.visible = true
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var gr: Rect2 = ctrl.get_global_rect()
	var pw: float = maxf(230.0, _panel.size.x)
	var ph: float = maxf(68.0, _panel.size.y)
	var tx: float = clampf(gr.position.x + gr.size.x * 0.5 - pw * 0.5, 10.0, vp_size.x - pw - 10.0)
	var ty: float = gr.position.y - ph - 12.0
	if ty < 12.0:
		ty = minf(vp_size.y - ph - 12.0, gr.position.y + gr.size.y + 12.0)
	_panel.position = Vector2(tx, ty)
