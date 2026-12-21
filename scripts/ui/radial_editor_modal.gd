extends CanvasLayer
## Modal to edit the 4 directional swipe shortcuts for both Radial Corner Buttons,
## swipe sensitivity slider, show-labels toggle, and 2-tap reset.

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")
const Presets = preload("res://scripts/core/presets.gd")

signal shortcuts_saved

const TOOL_OPTIONS: Array = [
	"brush", "erase", "fill", "pick", "line", "rect", "rect_fill", "pan", "slot_move",
	"undo", "redo", "sym_x", "sym_y", "grid", "prev_frame", "next_frame", "play_pause",
]
const TOOL_OPTION_LABELS: Dictionary = {
	"brush": "Brush", "erase": "Eraser", "fill": "Fill", "pick": "Eyedropper",
	"line": "Line", "rect": "Rectangle", "rect_fill": "Filled Rectangle",
	"pan": "Pan", "slot_move": "Move Slot", "undo": "Undo", "redo": "Redo",
	"sym_x": "Toggle Mirror X", "sym_y": "Toggle Mirror Y", "grid": "Toggle Grid",
	"prev_frame": "Previous Frame", "next_frame": "Next Frame", "play_pause": "Play / Pause",
}
const PALETTE_ACTION_OPTIONS: Array = [
	"action:pick", "action:erase", "action:prev_color", "action:next_color",
	"action:swap_color", "action:undo", "action:redo",
]
const DIRS: Array = ["up", "right", "down", "left"]

var state: RefCounted = null
var _overlay: ColorRect
var _tab_tools: Button
var _tab_pal: Button
var _rows_box: VBoxContainer
var _sens_slider: HSlider
var _sens_val: Label
var _labels_btn: Button
var _tab: String = "tools"
var _confirm_reset: bool = false

func _ready() -> void:
	layer = 92
	_overlay = ColorRect.new()
	_overlay.color = Color(0.02, 0.04, 0.08, 0.80)
	_overlay.visible = false
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 36)
	margin.add_theme_constant_override("margin_bottom", 36)
	_overlay.add_child(margin)

	var panel: PanelContainer = PanelContainer.new()
	ThemeFactory.style_panel(panel, ThemeFactory.BG_PANEL, ThemeFactory.BORDER_BRIGHT, 14, 14, 14)
	margin.add_child(panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)

	var hdr: HBoxContainer = HBoxContainer.new()
	var title: Label = ThemeFactory.make_label("Radial Swipe Shortcuts", 18, ThemeFactory.ACCENT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close_b: Button = Button.new()
	close_b.text = "✕"
	close_b.custom_minimum_size = Vector2(44, 40)
	ThemeFactory.style_button(close_b, false, ThemeFactory.DANGER, 16)
	close_b.pressed.connect(close_modal)
	hdr.add_child(title)
	hdr.add_child(close_b)
	vb.add_child(hdr)

	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	_tab_tools = Button.new()
	_tab_tools.text = "Tools Button"
	_tab_tools.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_tools.custom_minimum_size = Vector2(0, 42)
	_tab_tools.pressed.connect(_set_tab.bind("tools"))
	_tab_pal = Button.new()
	_tab_pal.text = "Palette Button"
	_tab_pal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_pal.custom_minimum_size = Vector2(0, 42)
	_tab_pal.pressed.connect(_set_tab.bind("palette"))
	tabs.add_child(_tab_tools)
	tabs.add_child(_tab_pal)
	vb.add_child(tabs)

	_rows_box = VBoxContainer.new()
	_rows_box.add_theme_constant_override("separation", 8)
	vb.add_child(_rows_box)

	var sens_hdr: HBoxContainer = HBoxContainer.new()
	var slbl: Label = ThemeFactory.make_label("Swipe Sensitivity (px)", 14, ThemeFactory.TEXT_DIM)
	slbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sens_val = ThemeFactory.make_label("38", 14, ThemeFactory.ACCENT)
	sens_hdr.add_child(slbl)
	sens_hdr.add_child(_sens_val)
	vb.add_child(sens_hdr)

	_sens_slider = HSlider.new()
	_sens_slider.min_value = 24.0
	_sens_slider.max_value = 72.0
	_sens_slider.step = 2.0
	_sens_slider.custom_minimum_size = Vector2(0, 32)
	_sens_slider.value_changed.connect(_on_sens_changed)
	vb.add_child(_sens_slider)

	_labels_btn = Button.new()
	_labels_btn.custom_minimum_size = Vector2(0, 42)
	_labels_btn.pressed.connect(_on_toggle_labels)
	vb.add_child(_labels_btn)

	var foot: HBoxContainer = HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	var reset_b: Button = Button.new()
	reset_b.name = "ResetBtn"
	reset_b.text = "Reset Defaults"
	reset_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_b.custom_minimum_size = Vector2(0, 42)
	ThemeFactory.style_danger_button(reset_b, false, 14)
	reset_b.pressed.connect(func() -> void:
		if _confirm_reset:
			state.radial_config = Presets.get_default_radial_config()
			state.save_to_disk()
			_confirm_reset = false
			reset_b.text = "Reset Defaults"
			ThemeFactory.style_danger_button(reset_b, false, 14)
			shortcuts_saved.emit()
			_rebuild()
		else:
			_confirm_reset = true
			reset_b.text = "Tap again to reset"
			ThemeFactory.style_danger_button(reset_b, true, 14)
	)
	var done_b: Button = Button.new()
	done_b.text = "Done"
	done_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	done_b.custom_minimum_size = Vector2(0, 42)
	ThemeFactory.style_button(done_b, true, ThemeFactory.SUCCESS, 14)
	done_b.pressed.connect(close_modal)
	foot.add_child(reset_b)
	foot.add_child(done_b)
	vb.add_child(foot)

func setup(studio_state: RefCounted) -> void:
	state = studio_state

func open_modal(initial_tab: String = "tools") -> void:
	_tab = initial_tab
	_confirm_reset = false
	_overlay.visible = true
	_rebuild()

func close_modal() -> void:
	_overlay.visible = false

func _set_tab(t: String) -> void:
	_tab = t
	_rebuild()

func _on_sens_changed(v: float) -> void:
	state.radial_config["swipe_distance"] = v
	_sens_val.text = str(int(v))
	state.save_to_disk()
	shortcuts_saved.emit()

func _on_toggle_labels() -> void:
	var cur: bool = bool(state.radial_config.get("show_labels", true))
	state.radial_config["show_labels"] = not cur
	state.save_to_disk()
	shortcuts_saved.emit()
	_rebuild()

func _rebuild() -> void:
	ThemeFactory.style_button(_tab_tools, _tab == "tools", ThemeFactory.ACCENT, 14)
	ThemeFactory.style_button(_tab_pal, _tab == "palette", ThemeFactory.ACCENT, 14)
	var dist: float = float(state.radial_config.get("swipe_distance", 38.0))
	_sens_slider.set_value_no_signal(dist)
	_sens_val.text = str(int(dist))
	var show_l: bool = bool(state.radial_config.get("show_labels", true))
	_labels_btn.text = "Show Labels on Swipe: %s" % ("ON" if show_l else "OFF")
	ThemeFactory.style_button(_labels_btn, show_l, ThemeFactory.ACCENT, 14)

	for c in _rows_box.get_children():
		c.queue_free()

	var cfg: Dictionary = state.radial_config.get(_tab, {})
	var choices: Array = []
	if _tab == "tools":
		choices = TOOL_OPTIONS
	else:
		choices = state.palette.duplicate()
		for direction in DIRS:
			var saved_value: String = str(cfg.get(direction, ""))
			if saved_value.begins_with("#") and not choices.has(saved_value):
				choices.append(saved_value)
		choices.append_array(PALETTE_ACTION_OPTIONS)
	for d in DIRS:
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var dl: Label = ThemeFactory.make_label("Swipe %s" % d.to_upper(), 14, ThemeFactory.TEXT_MAIN)
		dl.custom_minimum_size = Vector2(96, 0)
		var opt: OptionButton = OptionButton.new()
		opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opt.custom_minimum_size = Vector2(0, 42)
		ThemeFactory.style_button(opt, false, ThemeFactory.ACCENT, 14)
		var cur_val: String = str(cfg.get(d, ""))
		var sel_idx: int = 0
		for i in range(choices.size()):
			var cv: String = str(choices[i])
			var option_label: String = str(TOOL_OPTION_LABELS.get(cv, cv.capitalize()))
			if _tab == "palette":
				option_label = "Action: " + cv.trim_prefix("action:").replace("_", " ").capitalize() if cv.begins_with("action:") else cv.to_upper()
			opt.add_item(option_label, i)
			if cv.to_lower() == cur_val.to_lower():
				sel_idx = i
		opt.select(sel_idx)
		opt.item_selected.connect(func(idx: int) -> void:
			var picked: String = str(choices[idx])
			if not state.radial_config.has(_tab):
				state.radial_config[_tab] = {}
			state.radial_config[_tab][d] = picked
			state.save_to_disk()
			shortcuts_saved.emit()
		)
		row.add_child(dl)
		row.add_child(opt)
		_rows_box.add_child(row)
