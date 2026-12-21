extends CanvasLayer
## Shared lightweight modal dialogs: Rename, New Profile, and Resize Canvas (with Anchor).

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")

var _overlay: ColorRect
var _title_lbl: Label
var _body: VBoxContainer
var _action_row: HBoxContainer

func _ready() -> void:
	layer = 95
	_overlay = ColorRect.new()
	_overlay.color = Color(0.02, 0.04, 0.08, 0.78)
	_overlay.visible = false
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)

	var panel: PanelContainer = PanelContainer.new()
	panel.custom_minimum_size = Vector2(320, 0)
	ThemeFactory.style_panel(panel, ThemeFactory.BG_PANEL, ThemeFactory.BORDER_BRIGHT, 14, 14, 14)
	center.add_child(panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	var hdr: HBoxContainer = HBoxContainer.new()
	_title_lbl = ThemeFactory.make_label("DIALOG", 16, ThemeFactory.ACCENT)
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close_b: Button = Button.new()
	close_b.text = "✕"
	close_b.custom_minimum_size = Vector2(40, 38)
	ThemeFactory.style_button(close_b, false, ThemeFactory.DANGER, 15)
	close_b.pressed.connect(close_dialog)
	hdr.add_child(_title_lbl)
	hdr.add_child(close_b)
	vb.add_child(hdr)

	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 8)
	vb.add_child(_body)

	_action_row = HBoxContainer.new()
	_action_row.add_theme_constant_override("separation", 8)
	vb.add_child(_action_row)

func close_dialog() -> void:
	_overlay.visible = false

func _clear() -> void:
	for c in _body.get_children():
		c.queue_free()
	for c in _action_row.get_children():
		c.queue_free()

func open_rename(title_text: String, initial_text: String, on_confirm: Callable) -> void:
	_clear()
	_title_lbl.text = title_text
	var inp: LineEdit = LineEdit.new()
	inp.text = initial_text
	inp.max_length = 24
	inp.placeholder_text = "Enter name..."
	inp.custom_minimum_size = Vector2(0, 42)
	ThemeFactory.style_input(inp, 14)
	_body.add_child(inp)

	var cancel_b: Button = Button.new()
	cancel_b.text = "Cancel"
	cancel_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_b.custom_minimum_size = Vector2(0, 42)
	ThemeFactory.style_button(cancel_b, false, ThemeFactory.TEXT_DIM, 14)
	cancel_b.pressed.connect(close_dialog)

	var save_b: Button = Button.new()
	save_b.text = "Save Name"
	save_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_b.custom_minimum_size = Vector2(0, 42)
	ThemeFactory.style_button(save_b, true, ThemeFactory.SUCCESS, 14)
	var do_save: Callable = func() -> void:
		var nm: String = inp.text.strip_edges()
		if nm.is_empty():
			return
		close_dialog()
		on_confirm.call(nm)
	save_b.pressed.connect(do_save)
	inp.text_submitted.connect(func(_t: String) -> void: do_save.call())

	_action_row.add_child(cancel_b)
	_action_row.add_child(save_b)
	_overlay.visible = true
	inp.call_deferred("grab_focus")
	inp.call_deferred("select_all")

func open_new_profile(on_create: Callable) -> void:
	_clear()
	_title_lbl.text = "New Asset Profile"
	var name_inp: LineEdit = LineEdit.new()
	name_inp.placeholder_text = "Profile name (e.g. Drone)"
	name_inp.max_length = 18
	name_inp.custom_minimum_size = Vector2(0, 42)
	ThemeFactory.style_input(name_inp, 14)
	_body.add_child(name_inp)

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var sz_opt: OptionButton = OptionButton.new()
	sz_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sz_opt.custom_minimum_size = Vector2(0, 42)
	for sz in [16, 24, 32, 48, 64]:
		sz_opt.add_item("%dx%d" % [sz, sz], sz)
	sz_opt.select(2) # 32x32 default
	row.add_child(sz_opt)

	var fps_spin: SpinBox = SpinBox.new()
	fps_spin.min_value = 1
	fps_spin.max_value = 24
	fps_spin.step = 1
	fps_spin.value = 8
	fps_spin.prefix = "FPS "
	fps_spin.custom_minimum_size = Vector2(104, 42)
	row.add_child(fps_spin)
	_body.add_child(row)

	var cancel_b: Button = Button.new()
	cancel_b.text = "Cancel"
	cancel_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_b.custom_minimum_size = Vector2(0, 42)
	ThemeFactory.style_button(cancel_b, false, ThemeFactory.TEXT_DIM, 14)
	cancel_b.pressed.connect(close_dialog)

	var create_b: Button = Button.new()
	create_b.text = "Create Profile"
	create_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	create_b.custom_minimum_size = Vector2(0, 42)
	ThemeFactory.style_button(create_b, true, ThemeFactory.SUCCESS, 14)
	create_b.pressed.connect(func() -> void:
		var nm: String = name_inp.text.strip_edges()
		var sz: int = sz_opt.get_selected_id()
		var fps_val: int = clampi(int(fps_spin.value), 1, 24)
		close_dialog()
		on_create.call(nm, sz, fps_val)
	)
	_action_row.add_child(cancel_b)
	_action_row.add_child(create_b)
	_overlay.visible = true
	name_inp.call_deferred("grab_focus")

func open_resize(cur_w: int, cur_h: int, on_apply: Callable) -> void:
	_clear()
	_title_lbl.text = "Resize Canvas"

	var presets_row: HBoxContainer = HBoxContainer.new()
	presets_row.add_theme_constant_override("separation", 6)
	var w_spin: SpinBox = SpinBox.new()
	w_spin.min_value = 8
	w_spin.max_value = 64
	w_spin.value = clampi(cur_w, 8, 64)
	w_spin.prefix = "W "
	w_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w_spin.custom_minimum_size = Vector2(0, 42)

	var h_spin: SpinBox = SpinBox.new()
	h_spin.min_value = 8
	h_spin.max_value = 64
	h_spin.value = clampi(cur_h, 8, 64)
	h_spin.prefix = "H "
	h_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_spin.custom_minimum_size = Vector2(0, 42)

	for sz in [16, 24, 32, 48, 64]:
		var pb: Button = Button.new()
		pb.text = str(sz)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.custom_minimum_size = Vector2(0, 38)
		ThemeFactory.style_button(pb, cur_w == sz and cur_h == sz, ThemeFactory.ACCENT, 13, 4, 2)
		var target_sz: int = sz
		pb.pressed.connect(func() -> void:
			w_spin.value = target_sz
			h_spin.value = target_sz
		)
		presets_row.add_child(pb)
	_body.add_child(presets_row)

	var dim_row: HBoxContainer = HBoxContainer.new()
	dim_row.add_theme_constant_override("separation", 8)
	dim_row.add_child(w_spin)
	dim_row.add_child(h_spin)
	_body.add_child(dim_row)

	var anc_row: HBoxContainer = HBoxContainer.new()
	anc_row.add_theme_constant_override("separation", 8)
	anc_row.add_child(ThemeFactory.make_label("Anchor:", 13, ThemeFactory.TEXT_DIM))
	var anc_opt: OptionButton = OptionButton.new()
	anc_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	anc_opt.custom_minimum_size = Vector2(0, 40)
	anc_opt.add_item("Center", 0)
	anc_opt.add_item("Top-Left", 1)
	anc_opt.select(0)
	anc_row.add_child(anc_opt)
	_body.add_child(anc_row)

	var cancel_b: Button = Button.new()
	cancel_b.text = "Cancel"
	cancel_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_b.custom_minimum_size = Vector2(0, 42)
	ThemeFactory.style_button(cancel_b, false, ThemeFactory.TEXT_DIM, 14)
	cancel_b.pressed.connect(close_dialog)

	var apply_b: Button = Button.new()
	apply_b.text = "Apply Resize"
	apply_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	apply_b.custom_minimum_size = Vector2(0, 42)
	ThemeFactory.style_button(apply_b, true, ThemeFactory.SUCCESS, 14)
	apply_b.pressed.connect(func() -> void:
		var nw: int = clampi(int(w_spin.value), 8, 64)
		var nh: int = clampi(int(h_spin.value), 8, 64)
		var anc: String = "center" if anc_opt.get_selected_id() == 0 else "topleft"
		close_dialog()
		on_apply.call(nw, nh, anc)
	)
	_action_row.add_child(cancel_b)
	_action_row.add_child(apply_b)
	_overlay.visible = true
