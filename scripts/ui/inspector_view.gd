extends VBoxContainer
## Renders the Layers and Slots inspector panels.
## Editing actions and thumbnail cache policy are delegated to StudioState/main callbacks.

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")
const Presets = preload("res://scripts/core/presets.gd")

var state: RefCounted
var get_active_tab: Callable
var thumbnail_provider: Callable
var button_binder: Callable
var actions: Dictionary = {}
var _structure_signature: String = ""

func setup(
	studio_state: RefCounted,
	active_tab_getter: Callable,
	thumbnail_getter: Callable,
	bind_button: Callable,
	action_callbacks: Dictionary
) -> void:
	state = studio_state
	get_active_tab = active_tab_getter
	thumbnail_provider = thumbnail_getter
	button_binder = bind_button
	actions = action_callbacks

func invalidate_structure() -> void:
	_structure_signature = ""

func rebuild() -> void:
	if state == null or not get_active_tab.is_valid():
		return
	var asset: Dictionary = state.get_active_asset()
	var signature: String = _get_inspector_structure_signature(asset)
	if signature == _structure_signature:
		return
	_structure_signature = signature
	for child in get_children():
		child.queue_free()
	if str(get_active_tab.call()) == "layers":
		_build_layers_list()
	else:
		_build_slots_list()

func _run_action(action_name: String, args: Array = []) -> void:
	var action: Callable = actions.get(action_name, Callable())
	if action.is_valid():
		action.callv(args)

func _get_thumbnail(asset: Dictionary, frame_index: int, include_slots: bool) -> Texture2D:
	if thumbnail_provider.is_valid():
		return thumbnail_provider.call(asset, frame_index, include_slots) as Texture2D
	return null

func _bind_tip(button: Button, title: String, description: String, callback: Callable) -> void:
	if button_binder.is_valid():
		button_binder.call(button, title, description, callback)
	else:
		button.pressed.connect(callback)

func _get_inspector_structure_signature(asset: Dictionary) -> String:
	var layer_signature: Array = []
	var cel_signature: Array = []
	if str(get_active_tab.call()) == "layers":
		for layer_variant in asset.get("layers", []):
			var layer: Dictionary = layer_variant
			var layer_id: String = str(layer.get("id", ""))
			layer_signature.append([
				layer_id,
				str(layer.get("name", "")),
				bool(layer.get("visible", true)),
				bool(layer.get("locked", false)),
				float(layer.get("opacity", 1.0)),
				str(layer.get("blend_mode", "normal"))
			])
			cel_signature.append([layer_id, state.is_cel_linked(asset, state.active_frame_idx, layer_id)])
	var slot_signature: Array = []
	var library_signature: Array = []
	if str(get_active_tab.call()) == "slots":
		for slot_variant in asset.get("placed_slots", []):
			var slot: Dictionary = slot_variant
			var slot_type: String = str(slot.get("slot_type", ""))
			var item_id: String = str(slot.get("item_id", ""))
			var library_item: Dictionary = state.find_library_item(slot_type, item_id)
			var override_asset: Dictionary = slot.get("asset_override", {})
			slot_signature.append([
				str(slot.get("id", "")),
				slot_type,
				item_id,
				str(library_item.get("name", slot.get("name", ""))),
				int(slot.get("x", 0)),
				int(slot.get("y", 0)),
				bool(slot.get("visible", true)),
				int(slot.get("rotation", 0)),
				bool(slot.get("mirror_x", false)),
				str(slot.get("z_order", "front")),
				str(slot.get("animation_mode", "sync")),
				int(slot.get("frame_offset", 0)),
				str(slot.get("bullet_override_id", "")),
				slot.has("asset_override"),
				str(override_asset.get("id", "")),
				str(override_asset.get("name", "")),
				int(override_asset.get("width", 0)),
				int(override_asset.get("height", 0)),
				(override_asset.get("frames", []) as Array).size()
			])
		for slot_type in ["thruster", "gun", "accessory"]:
			var items: Array = state.libraries.get(slot_type, [])
			if items.is_empty():
				library_signature.append([slot_type, ""])
			else:
				var first_item: Dictionary = items[0]
				library_signature.append([slot_type, str(first_item.get("id", "")), str(first_item.get("name", ""))])
	return str(hash([
		str(asset.get("id", "")),
		str(get_active_tab.call()),
		state.active_layer_idx,
		state.active_frame_idx,
		str(state.selected_placed_id),
		layer_signature,
		cel_signature,
		slot_signature,
		library_signature
	]))

func _build_layers_list() -> void:
	var asset: Dictionary = state.get_active_asset()
	var layers: Array = asset.get("layers", [])
	var add_b: Button = Button.new()
	add_b.text = "+ Add Layer"
	add_b.custom_minimum_size = Vector2(0, 42)
	ThemeFactory.style_button(add_b, false, ThemeFactory.SUCCESS, 14)
	add_b.pressed.connect(func() -> void: state.add_layer())
	add_child(add_b)

	for i in range(layers.size()):
		var ld: Dictionary = layers[i]
		var is_act: bool = (i == state.active_layer_idx)
		var row_panel: PanelContainer = PanelContainer.new()
		ThemeFactory.style_panel(row_panel, ThemeFactory.BG_CARD if is_act else ThemeFactory.BG_ELEVATED, ThemeFactory.ACCENT if is_act else ThemeFactory.BORDER, 8, 6, 4)
		add_child(row_panel)

		var hb: HBoxContainer = HBoxContainer.new()
		hb.add_theme_constant_override("separation", 4)
		row_panel.add_child(hb)

		var layer_id: String = str(ld.get("id", ""))
		var eye_b: Button = Button.new()
		var vis: bool = bool(ld.get("visible", true))
		eye_b.text = "👁" if vis else "— "
		eye_b.custom_minimum_size = Vector2(40, 38)
		ThemeFactory.style_button(eye_b, vis, ThemeFactory.ACCENT, 13, 2, 2)
		eye_b.pressed.connect(func() -> void:
			state.set_layer_visible(layer_id, not bool(ld.get("visible", true)))
		)
		hb.add_child(eye_b)

		var lock_b: Button = Button.new()
		var is_locked: bool = bool(ld.get("locked", false))
		lock_b.text = "🔒" if is_locked else "🔓"
		lock_b.tooltip_text = "Unlock layer" if is_locked else "Lock layer against pixel edits"
		lock_b.custom_minimum_size = Vector2(36, 38)
		ThemeFactory.style_button(lock_b, is_locked, ThemeFactory.WARN, 13, 2, 2)
		lock_b.pressed.connect(func() -> void:
			state.set_layer_locked(layer_id, not bool(ld.get("locked", false)))
		)
		hb.add_child(lock_b)

		var sel_b: Button = Button.new()
		var layer_opacity_percent: int = roundi(clampf(float(ld.get("opacity", 1.0)), 0.0, 1.0) * 100.0)
		sel_b.text = str(ld.get("name", "Layer %d" % (i + 1))) + (" · %d%%" % layer_opacity_percent if layer_opacity_percent < 100 else "")
		sel_b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		sel_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sel_b.custom_minimum_size = Vector2(0, 38)
		ThemeFactory.style_button(sel_b, is_act, ThemeFactory.ACCENT, 13, 6, 4)
		sel_b.pressed.connect(func() -> void:
			_run_action("select_layer", [i])
		)
		hb.add_child(sel_b)

		var link_b: Button = Button.new()
		var active_frame: int = state.active_frame_idx
		var cel_linked: bool = state.is_cel_linked(asset, active_frame, layer_id)
		link_b.text = "Shared…" if cel_linked else "Cel…"
		link_b.tooltip_text = "Copy, paste, share, make unique, or clear this cel"
		link_b.custom_minimum_size = Vector2(68, 38)
		ThemeFactory.style_button(link_b, cel_linked, ThemeFactory.ACCENT, 12, 2, 2)
		link_b.pressed.connect(func() -> void:
			_run_action("open_cel_menu", [link_b, i])
		)
		hb.add_child(link_b)

		var up_b: Button = Button.new()
		up_b.text = "▲"
		up_b.disabled = (i == 0)
		up_b.custom_minimum_size = Vector2(36, 38)
		ThemeFactory.style_button(up_b, false, ThemeFactory.ACCENT, 11, 2, 2)
		up_b.pressed.connect(func() -> void: state.move_layer(i, -1))
		hb.add_child(up_b)

		var dn_b: Button = Button.new()
		dn_b.text = "▼"
		dn_b.disabled = (i >= layers.size() - 1)
		dn_b.custom_minimum_size = Vector2(36, 38)
		ThemeFactory.style_button(dn_b, false, ThemeFactory.ACCENT, 11, 2, 2)
		dn_b.pressed.connect(func() -> void: state.move_layer(i, 1))
		hb.add_child(dn_b)

		var more_b: Button = Button.new()
		more_b.text = "⋯"
		more_b.custom_minimum_size = Vector2(38, 38)
		ThemeFactory.style_button(more_b, false, ThemeFactory.ACCENT, 15, 2, 2)
		more_b.pressed.connect(func() -> void: _run_action("open_layer_menu", [more_b, i]))
		hb.add_child(more_b)

func _build_slots_list() -> void:
	# Rich single-tap Slot cards: thumbnail + label + placed count, opens Slot Browser directly!
	var asset: Dictionary = state.get_active_asset()
	var placed: Array = asset.get("placed_slots", [])
	var counts: Dictionary = {"thruster": 0, "gun": 0, "accessory": 0}
	for sd_any in placed:
		var t_key: String = str((sd_any as Dictionary).get("slot_type", ""))
		counts[t_key] = int(counts.get(t_key, 0)) + 1

	var grid_row: HBoxContainer = HBoxContainer.new()
	grid_row.add_theme_constant_override("separation", 6)
	add_child(grid_row)

	for st in ["thruster", "gun", "accessory"]:
		var meta: Dictionary = Presets.SLOT_META[st]
		var lib_items: Array = state.libraries.get(st, [])
		var slot_card: Button = Button.new()
		slot_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_card.custom_minimum_size = Vector2(0, 68)
		ThemeFactory.style_button(slot_card, int(counts.get(st, 0)) > 0, ThemeFactory.ACCENT, 12, 4, 4)

		var cvb: VBoxContainer = VBoxContainer.new()
		cvb.set_anchors_preset(Control.PRESET_FULL_RECT)
		cvb.alignment = BoxContainer.ALIGNMENT_CENTER
		cvb.add_theme_constant_override("separation", 2)
		cvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_card.add_child(cvb)

		if not lib_items.is_empty():
			var first_it: Dictionary = lib_items[0]
			var tr_c: TextureRect = TextureRect.new()
			tr_c.custom_minimum_size = Vector2(26, 26)
			tr_c.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			tr_c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr_c.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tr_c.texture = _get_thumbnail(first_it, 0, false)
			cvb.add_child(tr_c)

		var cnt: int = int(counts.get(st, 0))
		var lbl_c: Label = ThemeFactory.make_label("%s%s" % [str(meta["label"]), " (%d)" % cnt if cnt > 0 else ""], 11, ThemeFactory.TEXT_MAIN)
		lbl_c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.add_child(lbl_c)

		_bind_tip(slot_card, "%s Slot" % str(meta["label"]), "Tap to browse premade/custom %ss and place or edit them." % str(meta["label"]).to_lower(), func() -> void:
			_run_action("open_slot_browser", [st])
		)
		grid_row.add_child(slot_card)

	var hdr: Label = ThemeFactory.make_label("PLACED ON CANVAS (%d)" % placed.size(), 11, ThemeFactory.TEXT_MUTED)
	add_child(hdr)

	if placed.is_empty():
		var hint: Label = ThemeFactory.make_label("Tap Thruster, Gun, or Accessory above to place parts.", 13, ThemeFactory.TEXT_DIM)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		add_child(hint)
		return

	for s_idx in range(placed.size()):
		var sd: Dictionary = placed[s_idx]
		var pid: String = str(sd.get("id", ""))
		var st: String = str(sd.get("slot_type", ""))
		var iid: String = str(sd.get("item_id", ""))
		var item: Dictionary = state.find_library_item(st, iid)
		var is_sel: bool = (pid == str(state.selected_placed_id))

		var card: PanelContainer = PanelContainer.new()
		ThemeFactory.style_panel(card, ThemeFactory.BG_CARD if is_sel else ThemeFactory.BG_ELEVATED, ThemeFactory.WARN if is_sel else ThemeFactory.BORDER, 8, 6, 5)
		add_child(card)

		var vb: VBoxContainer = VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		card.add_child(vb)

		var hb: HBoxContainer = HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		vb.add_child(hb)

		var tr: TextureRect = TextureRect.new()
		tr.custom_minimum_size = Vector2(30, 30)
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		if not item.is_empty():
			tr.texture = _get_thumbnail(item, 0, false)
		hb.add_child(tr)

		var sel_b: Button = Button.new()
		var slot_label: String = str(sd.get("name", item.get("name", iid)))
		if not bool(sd.get("visible", true)):
			slot_label += " [Hidden]"
		sel_b.text = "%s (%d,%d)" % [slot_label, int(sd.get("x", 0)), int(sd.get("y", 0))]
		sel_b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		sel_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sel_b.custom_minimum_size = Vector2(0, 34)
		ThemeFactory.style_button(sel_b, is_sel, ThemeFactory.WARN, 12, 6, 2)
		sel_b.pressed.connect(func() -> void:
			_run_action("select_placed_slot", [pid])
		)
		hb.add_child(sel_b)

		var more_b: Button = Button.new()
		more_b.text = "⋯"
		more_b.custom_minimum_size = Vector2(38, 34)
		ThemeFactory.style_button(more_b, false, ThemeFactory.ACCENT, 15, 2, 2)
		more_b.pressed.connect(func() -> void: _run_action("open_placed_slot_menu", [more_b, s_idx]))
		hb.add_child(more_b)

		if st == "gun":
			var eff_bid: String = state.get_effective_bullet_id(sd)
			var b_obj: Dictionary = state.find_library_item("bullet", eff_bid)
			var is_ov: bool = not str(sd.get("bullet_override_id", "")).is_empty()
			var b_chip: Button = Button.new()
			b_chip.text = "Bullet: %s%s" % [str(b_obj.get("name", "Pulse Orb")), " (Override)" if is_ov else ""]
			b_chip.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b_chip.custom_minimum_size = Vector2(0, 30)
			ThemeFactory.style_button(b_chip, is_ov, ThemeFactory.WARN, 11, 6, 2)
			b_chip.pressed.connect(func() -> void: _run_action("open_bullet_linker", [sd]))
			vb.add_child(b_chip)
