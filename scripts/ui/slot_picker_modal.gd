extends CanvasLayer
## Unified modal browser for Thruster, Gun, Accessory, and Bullet libraries.
## Supports PREMADE / CUSTOM tabs, animated previews, + NEW, Edit, Clone,
## 2-tap Delete, and clicking a Gun's Linked Bullet chip to assign its bullet.

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")
const Presets = preload("res://scripts/core/presets.gd")

signal library_changed
signal edit_requested(slot_type: String, item_id: String)
signal place_requested(slot_type: String, item_id: String)
signal bullet_linked(bullet_id: String)

var state: RefCounted = null
var _overlay: ColorRect
var _title_lbl: Label
var _tab_premade: Button
var _tab_custom: Button
var _search_input: LineEdit
var _grid: VBoxContainer
var _slot_type: String = "thruster"
var _tab: String = "premade"
var _link_bullet_mode: bool = false
var _link_callback: Callable = Callable()
var _swap_mode: bool = false
var _swap_callback: Callable = Callable()
var _confirm_del_id: String = ""
var _anim_timer: float = 0.0
var _anim_frame: int = 0
var _preview_refs: Array = [] # Array of { "tex_rect": TextureRect, "frames": Array[ImageTexture] }

func _ready() -> void:
	layer = 90
	_overlay = ColorRect.new()
	_overlay.color = Color(0.02, 0.04, 0.08, 0.78)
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
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ThemeFactory.style_panel(panel, ThemeFactory.BG_PANEL, ThemeFactory.BORDER_BRIGHT, 14, 12, 12)
	margin.add_child(panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	var hdr: HBoxContainer = HBoxContainer.new()
	_title_lbl = ThemeFactory.make_label("Slots", 18, ThemeFactory.ACCENT)
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close_btn: Button = Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(44, 40)
	ThemeFactory.style_button(close_btn, false, ThemeFactory.DANGER, 16)
	close_btn.pressed.connect(close_modal)
	hdr.add_child(_title_lbl)
	hdr.add_child(close_btn)
	vb.add_child(hdr)

	var tab_row: HBoxContainer = HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	_tab_premade = Button.new()
	_tab_premade.text = "PREMADE"
	_tab_premade.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_premade.custom_minimum_size = Vector2(0, 42)
	_tab_premade.pressed.connect(_set_tab.bind("premade"))
	_tab_custom = Button.new()
	_tab_custom.text = "CUSTOM"
	_tab_custom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_custom.custom_minimum_size = Vector2(0, 42)
	_tab_custom.pressed.connect(_set_tab.bind("custom"))
	var new_btn: Button = Button.new()
	new_btn.text = "+ BLANK"
	new_btn.tooltip_text = "Create a new blank custom asset"
	new_btn.custom_minimum_size = Vector2(88, 42)
	ThemeFactory.style_button(new_btn, false, ThemeFactory.SUCCESS, 14)
	new_btn.pressed.connect(_on_new_item)
	tab_row.add_child(_tab_premade)
	tab_row.add_child(_tab_custom)
	tab_row.add_child(new_btn)
	vb.add_child(tab_row)

	_search_input = LineEdit.new()
	_search_input.placeholder_text = "Search assets by name…"
	_search_input.clear_button_enabled = true
	_search_input.custom_minimum_size = Vector2(0, 38)
	_search_input.text_changed.connect(func(_text: String) -> void:
		_confirm_del_id = ""
		_rebuild()
	)
	vb.add_child(_search_input)

	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	vb.add_child(scroll)

	_grid = VBoxContainer.new()
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_grid.add_theme_constant_override("separation", 8)
	scroll.add_child(_grid)

func setup(studio_state: RefCounted) -> void:
	state = studio_state

func open_browser(slot_type: String) -> void:
	_slot_type = slot_type
	_link_bullet_mode = false
	_link_callback = Callable()
	_swap_mode = false
	_swap_callback = Callable()
	_confirm_del_id = ""
	var meta: Dictionary = Presets.SLOT_META.get(slot_type, {"label": slot_type.capitalize()})
	_title_lbl.text = "%s Library" % str(meta.get("label", "Slot"))
	_search_input.text = ""
	_search_input.placeholder_text = "Search %s assets…" % str(meta.get("label", "slot")).to_lower()
	_overlay.visible = true
	_rebuild()

func open_swap_browser(slot_type: String, on_selected: Callable) -> void:
	_slot_type = slot_type
	_link_bullet_mode = false
	_link_callback = Callable()
	_swap_mode = true
	_swap_callback = on_selected
	_confirm_del_id = ""
	var meta: Dictionary = Presets.SLOT_META.get(slot_type, {"label": slot_type.capitalize()})
	_title_lbl.text = "Swap %s" % str(meta.get("label", "Slot"))
	_search_input.text = ""
	_search_input.placeholder_text = "Search %s assets…" % str(meta.get("label", "slot")).to_lower()
	_overlay.visible = true
	_rebuild()

func open_bullet_linker(title_text: String, on_selected: Callable) -> void:
	_slot_type = "bullet"
	_link_bullet_mode = true
	_link_callback = on_selected
	_swap_mode = false
	_swap_callback = Callable()
	_confirm_del_id = ""
	_title_lbl.text = title_text
	_search_input.text = ""
	_search_input.placeholder_text = "Search bullet assets…"
	_overlay.visible = true
	_rebuild()

func close_modal() -> void:
	_overlay.visible = false
	_preview_refs.clear()

func _set_tab(t: String) -> void:
	_tab = t
	_confirm_del_id = ""
	_rebuild()

func _on_new_item() -> void:
	var item: Dictionary = state.create_new_library_item(_slot_type)
	var iid: String = str(item.get("id", ""))
	if _link_bullet_mode and _link_callback.is_valid():
		var cb: Callable = _link_callback
		close_modal()
		cb.call(iid)
	else:
		close_modal()
		edit_requested.emit(_slot_type, iid)

func _process(delta: float) -> void:
	if not _overlay.visible or _preview_refs.is_empty():
		return
	_anim_timer += delta
	if _anim_timer >= 0.18:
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
	for c in _grid.get_children():
		c.queue_free()
	_preview_refs.clear()

	var all_items: Array = state.libraries.get(_slot_type, [])
	var shown: int = 0
	var query: String = _search_input.text.strip_edges().to_lower()
	for it in all_items:
		var item: Dictionary = it
		var is_pre: bool = bool(item.get("premade", false))
		if (_tab == "premade" and not is_pre) or (_tab == "custom" and is_pre):
			continue
		if not _item_matches_search(item, query):
			continue
		shown += 1
		_add_item_card(item)

	if shown == 0:
		var empty_message: String = "No assets match \"%s\"." % query if not query.is_empty() else "No custom items yet. Tap + NEW or Clone a premade."
		if _tab == "premade" and query.is_empty():
			empty_message = "No premade assets in this category."
		var empty_lbl: Label = ThemeFactory.make_label(
			empty_message,
			14, ThemeFactory.TEXT_DIM
		)
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_grid.add_child(empty_lbl)

func _item_matches_search(item: Dictionary, query: String) -> bool:
	if query.is_empty():
		return true
	var searchable: String = "%s %s" % [str(item.get("name", "")), str(item.get("id", ""))]
	return searchable.to_lower().contains(query.to_lower())

func _add_item_card(item: Dictionary) -> void:
	var iid: String = str(item.get("id", ""))
	var is_pre: bool = bool(item.get("premade", false))

	var card: PanelContainer = PanelContainer.new()
	ThemeFactory.style_panel(card, ThemeFactory.BG_CARD, ThemeFactory.BORDER, 10, 10, 10)
	_grid.add_child(card)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	card.add_child(hb)

	var preview_bg: PanelContainer = PanelContainer.new()
	ThemeFactory.style_panel(preview_bg, ThemeFactory.BG_INPUT, ThemeFactory.BORDER, 8, 4, 4)
	var tr: TextureRect = TextureRect.new()
	tr.custom_minimum_size = Vector2(56, 56)
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var f_texs: Array = []
	var frames: Array = item.get("frames", [])
	for fi in range(maxi(1, frames.size())):
		var img: Image = state.render_asset_frame_image(item, fi, false)
		f_texs.append(ImageTexture.create_from_image(img))
	tr.texture = f_texs[0]
	_preview_refs.append({"tr": tr, "frames": f_texs})
	preview_bg.add_child(tr)
	hb.add_child(preview_bg)

	var info_vb: VBoxContainer = VBoxContainer.new()
	info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vb.add_theme_constant_override("separation", 6)
	hb.add_child(info_vb)

	var name_row: HBoxContainer = HBoxContainer.new()
	var nm: Label = ThemeFactory.make_label(str(item.get("name", "Item")), 15, ThemeFactory.TEXT_MAIN)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sz_lbl: Label = ThemeFactory.make_label("%dx%d • %dF" % [int(item.get("width", 16)), int(item.get("height", 16)), frames.size()], 12, ThemeFactory.TEXT_MUTED)
	var usage_count: int = state.get_library_item_usage_count(_slot_type, iid)
	var usage_lbl: Label = ThemeFactory.make_label("Used %d" % usage_count if usage_count > 0 else "Unused", 11, ThemeFactory.TEXT_MUTED)
	name_row.add_child(nm)
	name_row.add_child(sz_lbl)
	name_row.add_child(usage_lbl)
	info_vb.add_child(name_row)

	# Linked Bullet chip on Gun cards
	if _slot_type == "gun":
		var bid: String = str(item.get("bullet_id", "pulse_orb"))
		var b_item: Dictionary = state.find_library_item("bullet", bid)
		var b_name: String = str(b_item.get("name", "Pulse Orb"))
		var chip: Button = Button.new()
		chip.text = "Bullet: %s  ✎" % b_name
		chip.custom_minimum_size = Vector2(0, 34)
		chip.alignment = HORIZONTAL_ALIGNMENT_LEFT
		ThemeFactory.style_button(chip, true, ThemeFactory.WARN, 12, 8, 4)
		var on_link_gun: Callable = func(new_bid: String) -> void:
			item["bullet_id"] = new_bid
			state.save_to_disk()
			library_changed.emit()
			open_browser("gun")
		var gun_title: String = "Link Bullet → %s" % str(item.get("name", "Gun"))
		chip.pressed.connect(func() -> void: open_bullet_linker(gun_title, on_link_gun))
		info_vb.add_child(chip)

	var act_row: HBoxContainer = HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 6)
	info_vb.add_child(act_row)

	if _link_bullet_mode:
		var link_b: Button = Button.new()
		link_b.text = "Select Bullet"
		link_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		link_b.custom_minimum_size = Vector2(0, 38)
		ThemeFactory.style_button(link_b, true, ThemeFactory.SUCCESS, 13)
		link_b.pressed.connect(func() -> void:
			var cb: Callable = _link_callback
			bullet_linked.emit(iid)
			close_modal()
			if cb.is_valid():
				cb.call(iid)
		)
		act_row.add_child(link_b)
	elif _swap_mode:
		var swap_b: Button = Button.new()
		swap_b.text = "Swap Here"
		swap_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		swap_b.custom_minimum_size = Vector2(0, 38)
		ThemeFactory.style_button(swap_b, true, ThemeFactory.WARN, 13)
		swap_b.pressed.connect(func() -> void:
			var cb: Callable = _swap_callback
			close_modal()
			if cb.is_valid():
				cb.call(iid)
		)
		act_row.add_child(swap_b)
	elif _slot_type != "bullet":
		var place_b: Button = Button.new()
		place_b.text = "Place"
		place_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		place_b.custom_minimum_size = Vector2(0, 38)
		ThemeFactory.style_button(place_b, true, ThemeFactory.ACCENT, 13)
		place_b.pressed.connect(func() -> void:
			close_modal()
			place_requested.emit(_slot_type, iid)
		)
		act_row.add_child(place_b)

	var edit_b: Button = Button.new()
	edit_b.text = "Edit"
	edit_b.custom_minimum_size = Vector2(64, 38)
	ThemeFactory.style_button(edit_b, false, ThemeFactory.ACCENT, 13)
	edit_b.pressed.connect(func() -> void:
		close_modal()
		edit_requested.emit(_slot_type, iid)
	)
	act_row.add_child(edit_b)

	var clone_b: Button = Button.new()
	clone_b.text = "Use Template" if is_pre else "Duplicate"
	clone_b.tooltip_text = "Create an editable custom asset from this premade template" if is_pre else "Create a separate editable copy of this custom asset"
	clone_b.custom_minimum_size = Vector2(68, 38)
	ThemeFactory.style_button(clone_b, false, ThemeFactory.TEXT_DIM, 13)
	clone_b.pressed.connect(func() -> void:
		state.clone_item_to_custom(_slot_type, iid)
		_tab = "custom"
		library_changed.emit()
		_rebuild()
	)
	act_row.add_child(clone_b)

	if not is_pre:
		var del_b: Button = Button.new()
		var in_use: bool = usage_count > 0
		del_b.text = "In Use" if in_use else ("Confirm?" if _confirm_del_id == iid else "Del")
		del_b.custom_minimum_size = Vector2(72 if in_use or _confirm_del_id == iid else 52, 38)
		del_b.disabled = in_use
		del_b.tooltip_text = "Remove all placements or bullet references before deleting this asset." if in_use else "Delete this custom asset"
		ThemeFactory.style_danger_button(del_b, _confirm_del_id == iid, 12)
		del_b.pressed.connect(func() -> void:
			if _confirm_del_id == iid:
				if state.delete_library_item(_slot_type, iid):
					_confirm_del_id = ""
					library_changed.emit()
					_rebuild()
			else:
				_confirm_del_id = iid
				_rebuild()
		)
		act_row.add_child(del_b)
