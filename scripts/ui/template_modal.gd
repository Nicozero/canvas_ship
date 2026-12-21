extends CanvasLayer
## Ship Templates modal: 5 animated premade ships + user saved templates.

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")
const Presets = preload("res://scripts/core/presets.gd")

signal template_loaded

var state: RefCounted = null
var _overlay: ColorRect
var _tab_premade: Button
var _tab_custom: Button
var _name_input: LineEdit
var _list: VBoxContainer
var _tab: String = "premade"
var _confirm_load_id: String = ""
var _anim_timer: float = 0.0
var _anim_frame: int = 0
var _preview_refs: Array = []

func _ready() -> void:
	layer = 91
	_overlay = ColorRect.new()
	_overlay.color = Color(0.02, 0.04, 0.08, 0.80)
	_overlay.visible = false
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	_overlay.add_child(margin)

	var panel: PanelContainer = PanelContainer.new()
	ThemeFactory.style_panel(panel, ThemeFactory.BG_PANEL, ThemeFactory.BORDER_BRIGHT, 14, 12, 12)
	margin.add_child(panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	var hdr: HBoxContainer = HBoxContainer.new()
	var title: Label = ThemeFactory.make_label("Ship Templates", 18, ThemeFactory.ACCENT)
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
	_tab_premade = Button.new()
	_tab_premade.text = "PREMADE (5)"
	_tab_premade.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_premade.custom_minimum_size = Vector2(0, 42)
	_tab_premade.pressed.connect(_set_tab.bind("premade"))
	_tab_custom = Button.new()
	_tab_custom.text = "CUSTOM"
	_tab_custom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_custom.custom_minimum_size = Vector2(0, 42)
	_tab_custom.pressed.connect(_set_tab.bind("custom"))
	tabs.add_child(_tab_premade)
	tabs.add_child(_tab_custom)
	vb.add_child(tabs)

	var save_row: HBoxContainer = HBoxContainer.new()
	save_row.add_theme_constant_override("separation", 6)
	_name_input = LineEdit.new()
	_name_input.placeholder_text = "Save current ship as..."
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.custom_minimum_size = Vector2(0, 40)
	ThemeFactory.style_input(_name_input, 14)
	var save_b: Button = Button.new()
	save_b.text = "Save"
	save_b.custom_minimum_size = Vector2(72, 40)
	ThemeFactory.style_button(save_b, false, ThemeFactory.SUCCESS, 14)
	save_b.pressed.connect(_on_save_template)
	save_row.add_child(_name_input)
	save_row.add_child(save_b)
	vb.add_child(save_row)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)

	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)

func setup(studio_state: RefCounted) -> void:
	state = studio_state

func open_modal() -> void:
	_confirm_load_id = ""
	_overlay.visible = true
	_rebuild()

func close_modal() -> void:
	_overlay.visible = false
	_preview_refs.clear()

func _set_tab(t: String) -> void:
	_tab = t
	_confirm_load_id = ""
	_rebuild()

func _on_save_template() -> void:
	var nm: String = _name_input.text.strip_edges()
	state.save_current_as_template(nm)
	_name_input.text = ""
	_tab = "custom"
	_rebuild()

func _process(delta: float) -> void:
	if not _overlay.visible or _preview_refs.is_empty():
		return
	_anim_timer += delta
	if _anim_timer >= 0.20:
		_anim_timer = 0.0
		_anim_frame += 1
		for ref in _preview_refs:
			var rd: Dictionary = ref
			var tr: TextureRect = rd["tr"]
			if not is_instance_valid(tr):
				continue
			var f_texs: Array = rd["frames"]
			if f_texs.size() > 0:
				tr.texture = f_texs[_anim_frame % f_texs.size()]

func _rebuild() -> void:
	ThemeFactory.style_button(_tab_premade, _tab == "premade", ThemeFactory.ACCENT, 14)
	ThemeFactory.style_button(_tab_custom, _tab == "custom", ThemeFactory.ACCENT, 14)
	for c in _list.get_children():
		c.queue_free()
	_preview_refs.clear()

	var arr: Array = Presets.get_premade_ships() if _tab == "premade" else state.custom_templates
	if arr.is_empty():
		var empty: Label = ThemeFactory.make_label("No custom templates saved yet.", 14, ThemeFactory.TEXT_DIM)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_list.add_child(empty)
		return

	for tpl in arr:
		var td: Dictionary = tpl
		var tid: String = str(td.get("id", ""))
		var card: PanelContainer = PanelContainer.new()
		ThemeFactory.style_panel(card, ThemeFactory.BG_CARD, ThemeFactory.BORDER, 10, 10, 10)
		_list.add_child(card)

		var hb: HBoxContainer = HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		card.add_child(hb)

		var pbg: PanelContainer = PanelContainer.new()
		ThemeFactory.style_panel(pbg, ThemeFactory.BG_INPUT, ThemeFactory.BORDER, 8, 4, 4)
		var tr: TextureRect = TextureRect.new()
		tr.custom_minimum_size = Vector2(64, 64)
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var f_texs: Array = []
		var frames: Array = td.get("frames", [])
		for fi in range(maxi(1, frames.size())):
			var img: Image = state.render_asset_frame_image(td, fi, true)
			f_texs.append(ImageTexture.create_from_image(img))
		tr.texture = f_texs[0]
		_preview_refs.append({"tr": tr, "frames": f_texs})
		pbg.add_child(tr)
		hb.add_child(pbg)

		var ivb: VBoxContainer = VBoxContainer.new()
		ivb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ivb.add_theme_constant_override("separation", 6)
		hb.add_child(ivb)

		ivb.add_child(ThemeFactory.make_label(str(td.get("name", "Ship")), 15, ThemeFactory.TEXT_MAIN))
		var slots_cnt: int = (td.get("placed_slots", []) as Array).size()
		ivb.add_child(ThemeFactory.make_label("%dx%d • %d slots" % [int(td.get("width", 32)), int(td.get("height", 32)), slots_cnt], 12, ThemeFactory.TEXT_MUTED))

		var act: HBoxContainer = HBoxContainer.new()
		act.add_theme_constant_override("separation", 6)
		var load_b: Button = Button.new()
		var confirming: bool = (_confirm_load_id == tid)
		load_b.text = "Confirm Load?" if confirming else "Load (Undoable)"
		load_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		load_b.custom_minimum_size = Vector2(0, 38)
		ThemeFactory.style_button(load_b, confirming, ThemeFactory.WARN if confirming else ThemeFactory.ACCENT, 13)
		load_b.pressed.connect(func() -> void:
			if _confirm_load_id == tid:
				state.load_template_into_active(td)
				close_modal()
				template_loaded.emit()
			else:
				_confirm_load_id = tid
				_rebuild()
		)
		var newp_b: Button = Button.new()
		newp_b.text = "→ New"
		newp_b.custom_minimum_size = Vector2(68, 38)
		ThemeFactory.style_button(newp_b, false, ThemeFactory.SUCCESS, 13)
		newp_b.pressed.connect(func() -> void:
			var pid: String = state.add_custom_profile(str(td.get("name", "Ship")), int(td.get("width", 32)), int(td.get("height", 32)))
			var loaded: Dictionary = td.duplicate(true)
			loaded["id"] = pid
			loaded["name"] = str(td.get("name", "Ship"))
			loaded["type"] = "ship"
			loaded["frame_idx"] = 0
			loaded.erase("premade")
			state.ensure_frame_layers(loaded)
			state.profiles[pid] = loaded
			state.active_frame_idx = 0
			state.active_layer_idx = 0
			state.selected_placed_id = ""
			state.save_to_disk()
			state.state_changed.emit()
			close_modal()
			template_loaded.emit()
		)
		act.add_child(load_b)
		act.add_child(newp_b)
		if _tab == "custom":
			var del_b: Button = Button.new()
			var del_confirm: bool = (_confirm_load_id == "del:" + tid)
			del_b.text = "Sure?" if del_confirm else "Del"
			del_b.custom_minimum_size = Vector2(62 if del_confirm else 48, 38)
			ThemeFactory.style_danger_button(del_b, del_confirm, 12)
			del_b.pressed.connect(func() -> void:
				if _confirm_load_id == "del:" + tid:
					state.delete_custom_template(tid)
					_confirm_load_id = ""
					_rebuild()
				else:
					_confirm_load_id = "del:" + tid
					_rebuild()
			)
			act.add_child(del_b)
		ivb.add_child(act)
