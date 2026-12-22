extends Control
## DANKYANZ // Shmup Asset Studio — Modular Godot 4.8 Android-first orchestrator.
## Dynamically reflows between Portrait and Landscape layouts while sharing one UI tree.

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")
const Presets = preload("res://scripts/core/presets.gd")
const StudioState = preload("res://scripts/core/state.gd")
const PixelCanvas = preload("res://scripts/ui/pixel_canvas.gd")
const RadialButton = preload("res://scripts/ui/radial_button.gd")
const TooltipManager = preload("res://scripts/ui/tooltip_manager.gd")
const ContextMenu = preload("res://scripts/ui/context_menu.gd")
const SlotPickerModal = preload("res://scripts/ui/slot_picker_modal.gd")
const TemplateModal = preload("res://scripts/ui/template_modal.gd")
const RadialEditorModal = preload("res://scripts/ui/radial_editor_modal.gd")
const IOModal = preload("res://scripts/ui/io_modal.gd")
const PlaytestOverlay = preload("res://scripts/ui/playtest_overlay.gd")
const StudioDialog = preload("res://scripts/ui/studio_dialog.gd")

const TOOL_ITEMS: Array = [
	{"id": "brush", "label": "Draw"},
	{"id": "erase", "label": "Erase"},
	{"id": "fill", "label": "Fill"},
	{"id": "pick", "label": "Pick"},
	{"id": "line", "label": "Line"},
	{"id": "rect", "label": "Rect"},
	{"id": "rect_fill", "label": "Box"},
	{"id": "pan", "label": "Pan"},
	{"id": "slot_move", "label": "Move"},
]

var state: StudioState
var tooltips: TooltipManager
var ctx_menu: ContextMenu
var slot_picker: SlotPickerModal
var tpl_modal: TemplateModal
var radial_modal: RadialEditorModal
var io_modal: IOModal
var playtest: PlaytestOverlay
var studio_dialog: StudioDialog

# Collapse multiple state notifications into one expensive UI synchronization pass.
var _sync_all_pending: bool = false

# Restarted on each save request; one JSON write occurs after edits settle.
var _save_timer: Timer

# Root layout containers
var _root_vb: VBoxContainer
var _workspace: BoxContainer # Swaps orientation via BoxContainer.vertical
var _canvas_host: Control
var _side_panel: PanelContainer
var _side_vb: VBoxContainer

# Top bar
var _profile_btn: Button
var _undo_btn: Button
var _redo_btn: Button
var _play_btn: Button
var _top_more_btn: Button

# Edit-slot banner
var _edit_banner: PanelContainer
var _edit_name_input: LineEdit
var _edit_bullet_chip: Button
var _edit_mode_lbl: Label

# Canvas & floating widgets
var _pixel_canvas: PixelCanvas
var _radial_tools: RadialButton
var _radial_pal: RadialButton
var _preview_card: PanelContainer
var _preview_toggle_btn: Button
var _preview_tex: TextureRect
var _preview_open: bool = true
var _preview_collapsed: bool = false
var _obj_bar: PanelContainer
var _obj_bar_lbl: Label

# Frame strip
var _frame_play_btn: Button
var _frame_scroll_box: HBoxContainer
var _frame_scroll: ScrollContainer
var _frame_buttons: Array[Button] = []
var _frame_active_marks: Array[Label] = []
var _frame_thumbnails: Array[TextureRect] = []
var _frame_panel_styles: Array[StyleBoxFlat] = []
var _frame_thumbnail_cache: Dictionary = {}
var _asset_thumbnail_cache: Dictionary = {}
var _timeline_scroll: ScrollContainer
var _timeline_rows: VBoxContainer
var _timeline_frame_buttons: Array[Button] = []
var _timeline_layer_buttons: Array[Button] = []
var _timeline_cell_buttons: Array[Dictionary] = []
var _timeline_component_buttons: Array[Dictionary] = []
var _timeline_structure_signature: String = ""
var _frame_add_btn: Button
var _frame_more_btn: Button

# Inspector
var _tab_layers_btn: Button
var _tab_slots_btn: Button
var _inspector_list: VBoxContainer
var _inspector_tab: String = "layers" # "layers" or "slots"
var _inspector_structure_signature: String = ""

# Toast
var _toast_panel: PanelContainer
var _toast_lbl: Label
var _toast_timer: float = 0.0

# Animation playback
var _anim_playing: bool = false
var _anim_accum: float = 0.0
var _preview_accum: float = 0.0
var _preview_frame: int = 0
var _preview_direction: int = 1
var _preview_finished: bool = false
var _anim_direction: int = 1
var _layout_initialized: bool = false
var _last_layout_is_land: bool = false

func _ready() -> void:
	theme = ThemeFactory.make_app_theme()
	state = StudioState.new()
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.45
	_save_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_save_timer.timeout.connect(_flush_project_save)
	add_child(_save_timer)
	state.set_save_scheduler(Callable(self, "_queue_project_save"))
	state.state_changed.connect(_queue_sync_all)
	state.status_message.connect(_show_toast)

	var bg: ColorRect = ColorRect.new()
	bg.color = ThemeFactory.BG_ROOT
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	_init_overlays()
	_build_ui()
	resized.connect(_apply_layout_orientation)
	_apply_layout_orientation()
	_sync_all()

## Debounce repeated persistence requests while keeping the state model scene-tree independent.
func _queue_project_save() -> void:
	if _save_timer != null and is_instance_valid(_save_timer):
		_save_timer.start(0.45)

func _flush_project_save() -> void:
	if state != null:
		state.flush_save_to_disk()

func _notification(what: int) -> void:
	# Mobile suspension may happen without a normal window-close event.
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _save_timer != null and is_instance_valid(_save_timer):
			_save_timer.stop()
		_flush_project_save()

func _init_overlays() -> void:
	tooltips = TooltipManager.new()
	add_child(tooltips)

	ctx_menu = ContextMenu.new()
	add_child(ctx_menu)

	slot_picker = SlotPickerModal.new()
	add_child(slot_picker)
	slot_picker.setup(state)
	slot_picker.library_changed.connect(_queue_sync_all)
	slot_picker.edit_requested.connect(_on_edit_slot_item)
	slot_picker.place_requested.connect(_on_place_slot_item)

	tpl_modal = TemplateModal.new()
	add_child(tpl_modal)
	tpl_modal.setup(state)
	tpl_modal.template_loaded.connect(_on_template_loaded)

	radial_modal = RadialEditorModal.new()
	add_child(radial_modal)
	radial_modal.setup(state)
	radial_modal.shortcuts_saved.connect(_sync_radials)

	io_modal = IOModal.new()
	add_child(io_modal)
	io_modal.setup(state)
	io_modal.data_imported.connect(func(msg: String) -> void:
		_show_toast(msg)
		_queue_sync_all()
	)

	playtest = PlaytestOverlay.new()
	add_child(playtest)
	playtest.setup(state)

	studio_dialog = StudioDialog.new()
	add_child(studio_dialog)

func _build_ui() -> void:
	var safe_margin: MarginContainer = MarginContainer.new()
	safe_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	safe_margin.add_theme_constant_override("margin_left", 6)
	safe_margin.add_theme_constant_override("margin_right", 6)
	safe_margin.add_theme_constant_override("margin_top", 6)
	safe_margin.add_theme_constant_override("margin_bottom", 6)
	add_child(safe_margin)

	_root_vb = VBoxContainer.new()
	_root_vb.add_theme_constant_override("separation", 6)
	safe_margin.add_child(_root_vb)

	_build_top_bar(_root_vb)
	_build_edit_banner(_root_vb)

	_workspace = BoxContainer.new()
	_workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_workspace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_workspace.add_theme_constant_override("separation", 6)
	_root_vb.add_child(_workspace)

	_build_canvas_host(_workspace)
	_build_side_panel(_workspace)
	_build_toast()

func _bind_btn(btn: Button, tip_title: String, tip_desc: String, cb: Callable) -> void:
	tooltips.register_tip(btn, tip_title, tip_desc)
	btn.pressed.connect(func() -> void:
		if tooltips.was_suppressed(btn):
			return
		cb.call()
	)

func _build_top_bar(parent: Control) -> void:
	var bar: PanelContainer = PanelContainer.new()
	ThemeFactory.style_panel(bar, ThemeFactory.BG_PANEL, ThemeFactory.BORDER, 10, 6, 5)
	parent.add_child(bar)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	bar.add_child(hb)

	_profile_btn = Button.new()
	_profile_btn.text = "Ship ▾"
	_profile_btn.custom_minimum_size = Vector2(106, 44)
	_profile_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ThemeFactory.style_button(_profile_btn, false, ThemeFactory.ACCENT, 14)
	_bind_btn(_profile_btn, "Asset Profile", "Switch between Ship, Bullet, Gun, FX, or create a custom profile.", _open_profile_menu)
	hb.add_child(_profile_btn)

	_undo_btn = Button.new()
	_undo_btn.text = "↶"
	_undo_btn.custom_minimum_size = Vector2(46, 44)
	ThemeFactory.style_button(_undo_btn, false, ThemeFactory.ACCENT, 18)
	_bind_btn(_undo_btn, "Undo", "Revert the last stroke, layer edit, frame edit, or slot placement.", _on_undo)
	hb.add_child(_undo_btn)

	_redo_btn = Button.new()
	_redo_btn.text = "↷"
	_redo_btn.custom_minimum_size = Vector2(46, 44)
	ThemeFactory.style_button(_redo_btn, false, ThemeFactory.ACCENT, 18)
	_bind_btn(_redo_btn, "Redo", "Reapply the last undone edit.", _on_redo)
	hb.add_child(_redo_btn)

	_play_btn = Button.new()
	_play_btn.text = "▶ Play"
	_play_btn.custom_minimum_size = Vector2(80, 44)
	ThemeFactory.style_button(_play_btn, true, ThemeFactory.SUCCESS, 14)
	_bind_btn(_play_btn, "Playtest Mode", "Launch the mini-shmup sandbox flying your animated ship and linked bullets.", func() -> void: playtest.open_playtest())
	hb.add_child(_play_btn)

	_top_more_btn = Button.new()
	_top_more_btn.text = "⋯"
	_top_more_btn.custom_minimum_size = Vector2(46, 44)
	ThemeFactory.style_button(_top_more_btn, false, ThemeFactory.ACCENT, 18)
	_bind_btn(_top_more_btn, "Studio Menu", "Templates, Symmetry, Grid, Canvas Size, Orientation, Radial Shortcuts, and Export/Import.", _open_top_menu)
	hb.add_child(_top_more_btn)

func _build_edit_banner(parent: Control) -> void:
	_edit_banner = PanelContainer.new()
	_edit_banner.visible = false
	ThemeFactory.style_panel(_edit_banner, Color("#1a2638"), ThemeFactory.WARN, 10, 8, 6)
	parent.add_child(_edit_banner)

	var hb: HBoxContainer = HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	_edit_banner.add_child(hb)

	var done_b: Button = Button.new()
	done_b.text = "← Back"
	done_b.custom_minimum_size = Vector2(78, 40)
	ThemeFactory.style_button(done_b, true, ThemeFactory.SUCCESS, 13)
	_bind_btn(done_b, "Finish Editing Slot", "Save changes to this slot item and return to your ship.", func() -> void: state.finish_edit_slot())
	hb.add_child(done_b)

	_edit_mode_lbl = ThemeFactory.make_label("SHARED", 10, ThemeFactory.WARN)
	_edit_mode_lbl.custom_minimum_size = Vector2(54, 0)
	hb.add_child(_edit_mode_lbl)

	_edit_name_input = LineEdit.new()
	_edit_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit_name_input.custom_minimum_size = Vector2(0, 40)
	ThemeFactory.style_input(_edit_name_input, 14)
	_edit_name_input.text_changed.connect(func(new_txt: String) -> void:
		if state.is_editing_slot():
			state.get_active_asset()["name"] = new_txt
			state.save_to_disk()
	)
	hb.add_child(_edit_name_input)

	_edit_bullet_chip = Button.new()
	_edit_bullet_chip.visible = false
	_edit_bullet_chip.custom_minimum_size = Vector2(96, 40)
	ThemeFactory.style_button(_edit_bullet_chip, true, ThemeFactory.WARN, 12, 6, 4)
	_bind_btn(_edit_bullet_chip, "Linked Bullet", "Tap to choose which bullet sprite this gun fires in Playtest.", _on_pick_edit_gun_bullet)
	hb.add_child(_edit_bullet_chip)

func _build_canvas_host(parent: Control) -> void:
	_canvas_host = Control.new()
	_canvas_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas_host.custom_minimum_size = Vector2(220, 220)
	parent.add_child(_canvas_host)

	var frame_panel: PanelContainer = PanelContainer.new()
	frame_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	ThemeFactory.style_panel(frame_panel, Color("#070b13"), ThemeFactory.BORDER, 10, 2, 2)
	_canvas_host.add_child(frame_panel)

	_pixel_canvas = PixelCanvas.new()
	_pixel_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pixel_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame_panel.add_child(_pixel_canvas)
	_pixel_canvas.setup(state)
	_pixel_canvas.pixels_modified.connect(_on_pixels_modified)
	_pixel_canvas.color_picked.connect(func(_hex: String) -> void: _sync_radials())
	_pixel_canvas.context_requested.connect(_open_canvas_context_menu)
	_pixel_canvas.status_notice.connect(_show_toast)
	_pixel_canvas.slot_moved.connect(func(_pid: String, _nx: int, _ny: int) -> void:
		_refresh_preview_texture()
		_sync_obj_bar()
	)
	_pixel_canvas.slot_selected.connect(func(placed_id: String) -> void:
		state.selected_placed_id = placed_id
		_sync_obj_bar()
		_rebuild_timeline()
		_rebuild_inspector()
		_pixel_canvas.queue_redraw()
	)

	# Collapsible floating live animated preview in top-right corner of canvas
	_preview_card = PanelContainer.new()
	_preview_card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_preview_card.offset_right = -10
	_preview_card.offset_top = 10
	_preview_card.offset_left = -106
	_preview_card.offset_bottom = 112
	ThemeFactory.style_panel(_preview_card, Color(0.06, 0.09, 0.16, 0.88), ThemeFactory.BORDER_BRIGHT, 10, 6, 6)
	_canvas_host.add_child(_preview_card)

	var p_vb: VBoxContainer = VBoxContainer.new()
	p_vb.add_theme_constant_override("separation", 3)
	_preview_card.add_child(p_vb)

	var preview_controls: HBoxContainer = HBoxContainer.new()
	preview_controls.add_theme_constant_override("separation", 3)
	p_vb.add_child(preview_controls)

	_preview_toggle_btn = Button.new()
	_preview_toggle_btn.text = "LIVE ▾"
	_preview_toggle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_toggle_btn.custom_minimum_size = Vector2(58, 22)
	_preview_toggle_btn.tooltip_text = "Collapse or expand the animated preview"
	ThemeFactory.style_button(_preview_toggle_btn, false, ThemeFactory.ACCENT, 10, 4, 2)
	_preview_toggle_btn.pressed.connect(func() -> void:
		_preview_collapsed = not _preview_collapsed
		_preview_tex.visible = not _preview_collapsed
		_preview_card.offset_bottom = 44 if _preview_collapsed else 112
		_refresh_preview_texture()
	)
	preview_controls.add_child(_preview_toggle_btn)

	var preview_sync_btn: Button = Button.new()
	preview_sync_btn.text = "↺"
	preview_sync_btn.custom_minimum_size = Vector2(28, 22)
	preview_sync_btn.tooltip_text = "Restart preview from the selected frame"
	ThemeFactory.style_button(preview_sync_btn, false, ThemeFactory.ACCENT, 12, 2, 2)
	preview_sync_btn.pressed.connect(func() -> void:
		_preview_frame = state.active_frame_idx
		_preview_accum = 0.0
		_refresh_preview_texture()
	)
	preview_controls.add_child(preview_sync_btn)

	_preview_tex = TextureRect.new()
	_preview_tex.custom_minimum_size = Vector2(68, 68)
	_preview_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_preview_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	p_vb.add_child(_preview_tex)

	# Floating Object Nudge Bar (shown when a placed slot is selected)
	_obj_bar = PanelContainer.new()
	_obj_bar.visible = false
	_obj_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_obj_bar.offset_left = -176
	_obj_bar.offset_right = 176
	_obj_bar.offset_bottom = -14
	_obj_bar.offset_top = -62
	ThemeFactory.style_panel(_obj_bar, Color(0.05, 0.08, 0.14, 0.94), ThemeFactory.WARN, 10, 6, 4)
	_canvas_host.add_child(_obj_bar)

	var ob_hb: HBoxContainer = HBoxContainer.new()
	ob_hb.add_theme_constant_override("separation", 4)
	_obj_bar.add_child(ob_hb)

	_obj_bar_lbl = ThemeFactory.make_label("Slot", 11, ThemeFactory.WARN)
	_obj_bar_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ob_hb.add_child(_obj_bar_lbl)

	for spec in [["←", Vector2i(-1, 0)], ["↑", Vector2i(0, -1)], ["↓", Vector2i(0, 1)], ["→", Vector2i(1, 0)]]:
		var nb: Button = Button.new()
		nb.text = str(spec[0])
		nb.custom_minimum_size = Vector2(32, 34)
		ThemeFactory.style_button(nb, false, ThemeFactory.ACCENT, 13, 2, 2)
		var dv: Vector2i = spec[1]
		nb.pressed.connect(func() -> void: _nudge_selected_slot(dv))
		ob_hb.add_child(nb)

	var ob_edit: Button = Button.new()
	ob_edit.text = "Edit"
	ob_edit.custom_minimum_size = Vector2(48, 34)
	ThemeFactory.style_button(ob_edit, false, ThemeFactory.WARN, 11, 3, 2)
	ob_edit.tooltip_text = "Edit the shared component or make an instance-specific variant"
	ob_edit.pressed.connect(func() -> void: _open_selected_component_edit_menu(ob_edit))
	ob_hb.add_child(ob_edit)

	var ob_done: Button = Button.new()
	ob_done.text = "Done"
	ob_done.custom_minimum_size = Vector2(46, 34)
	ThemeFactory.style_button(ob_done, true, ThemeFactory.SUCCESS, 11, 4, 2)
	ob_done.pressed.connect(func() -> void:
		state.selected_placed_id = ""
		if state.active_tool == "slot_move":
			state.active_tool = "brush"
		_sync_radials()
		_sync_obj_bar()
		_pixel_canvas.queue_redraw()
		_rebuild_inspector()
	)
	ob_hb.add_child(ob_done)

	# Floating corner radial buttons (Tools bottom-left, Palette bottom-right)
	_radial_tools = RadialButton.new()
	_radial_tools.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_radial_tools.offset_left = 12
	_radial_tools.offset_bottom = -12
	_radial_tools.offset_right = 72
	_radial_tools.offset_top = -72
	_radial_tools.action_triggered.connect(_on_radial_tool_action)
	_radial_tools.edit_shortcuts_requested.connect(func() -> void: radial_modal.open_modal("tools"))
	_canvas_host.add_child(_radial_tools)

	_radial_pal = RadialButton.new()
	_radial_pal.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_radial_pal.offset_right = -12
	_radial_pal.offset_bottom = -12
	_radial_pal.offset_left = -72
	_radial_pal.offset_top = -72
	_radial_pal.action_triggered.connect(_on_radial_palette_action)
	_radial_pal.edit_shortcuts_requested.connect(func() -> void: radial_modal.open_modal("palette"))
	_canvas_host.add_child(_radial_pal)

func _build_side_panel(parent: Control) -> void:
	_side_panel = PanelContainer.new()
	_side_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ThemeFactory.style_panel(_side_panel, ThemeFactory.BG_PANEL, ThemeFactory.BORDER, 10, 8, 8)
	parent.add_child(_side_panel)

	_side_vb = VBoxContainer.new()
	_side_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_side_vb.add_theme_constant_override("separation", 6)
	_side_panel.add_child(_side_vb)

	# Frame animation strip
	var f_row: HBoxContainer = HBoxContainer.new()
	f_row.add_theme_constant_override("separation", 5)
	_side_vb.add_child(f_row)

	_frame_play_btn = Button.new()
	_frame_play_btn.text = "▶"
	_frame_play_btn.custom_minimum_size = Vector2(44, 42)
	ThemeFactory.style_button(_frame_play_btn, false, ThemeFactory.SUCCESS, 15)
	_bind_btn(_frame_play_btn, "Play Frames", "Step through your real pixel frames at the selected FPS.", _toggle_anim_play)
	f_row.add_child(_frame_play_btn)

	_frame_scroll = ScrollContainer.new()
	_frame_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_frame_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_frame_scroll.custom_minimum_size = Vector2(0, 82)
	f_row.add_child(_frame_scroll)

	_frame_scroll_box = HBoxContainer.new()
	_frame_scroll_box.add_theme_constant_override("separation", 4)
	_frame_scroll.add_child(_frame_scroll_box)

	_frame_add_btn = Button.new()
	_frame_add_btn.text = "+"
	_frame_add_btn.custom_minimum_size = Vector2(42, 42)
	ThemeFactory.style_button(_frame_add_btn, false, ThemeFactory.ACCENT, 18)
	_bind_btn(_frame_add_btn, "Add Frame", "Append a blank frame right after the current frame.", func() -> void: state.add_frame(false))
	f_row.add_child(_frame_add_btn)

	_frame_more_btn = Button.new()
	_frame_more_btn.text = "⋯"
	_frame_more_btn.custom_minimum_size = Vector2(42, 42)
	ThemeFactory.style_button(_frame_more_btn, false, ThemeFactory.ACCENT, 16)
	_bind_btn(_frame_more_btn, "Frame Options", "FPS stepper, Onion Skin, Duplicate, Copy/Paste, Reorder, Delete frame.", _open_frame_menu)
	f_row.add_child(_frame_more_btn)

	# Layer-by-frame timeline: frame selection and cel selection are separate.
	var timeline_panel: PanelContainer = PanelContainer.new()
	ThemeFactory.style_panel(timeline_panel, ThemeFactory.BG_CARD, ThemeFactory.BORDER, 8, 5, 5)
	_side_vb.add_child(timeline_panel)
	_timeline_scroll = ScrollContainer.new()
	_timeline_scroll.custom_minimum_size = Vector2(0, 116)
	_timeline_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timeline_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_timeline_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	timeline_panel.add_child(_timeline_scroll)
	_timeline_rows = VBoxContainer.new()
	_timeline_rows.add_theme_constant_override("separation", 3)
	_timeline_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timeline_scroll.add_child(_timeline_rows)

	# Inspector tab switcher: Layers | Slots
	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	_side_vb.add_child(tabs)

	_tab_layers_btn = Button.new()
	_tab_layers_btn.text = "Layers"
	_tab_layers_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_layers_btn.custom_minimum_size = Vector2(0, 40)
	_bind_btn(_tab_layers_btn, "Layers Tab", "Generic reorderable pixel layers (Layer 1, Layer 2, ...).", func() -> void:
		_inspector_tab = "layers"
		_rebuild_inspector()
	)
	tabs.add_child(_tab_layers_btn)

	_tab_slots_btn = Button.new()
	_tab_slots_btn.text = "Slots"
	_tab_slots_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_slots_btn.custom_minimum_size = Vector2(0, 40)
	_bind_btn(_tab_slots_btn, "Slots Tab", "Tap Thruster, Gun, or Accessory directly to browse and attach parts.", func() -> void:
		_inspector_tab = "slots"
		_rebuild_inspector()
	)
	tabs.add_child(_tab_slots_btn)

	var list_scroll: ScrollContainer = ScrollContainer.new()
	list_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_side_vb.add_child(list_scroll)

	_inspector_list = VBoxContainer.new()
	_inspector_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector_list.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_inspector_list.add_theme_constant_override("separation", 6)
	list_scroll.add_child(_inspector_list)

func _build_toast() -> void:
	_toast_panel = PanelContainer.new()
	_toast_panel.visible = false
	_toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_toast_panel.offset_left = 40
	_toast_panel.offset_right = -40
	_toast_panel.offset_top = 64
	_toast_panel.offset_bottom = 104
	ThemeFactory.style_panel(_toast_panel, Color(0.05, 0.1, 0.18, 0.94), ThemeFactory.ACCENT, 10, 12, 6)
	add_child(_toast_panel)

	_toast_lbl = ThemeFactory.make_label("", 13, ThemeFactory.TEXT_MAIN)
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_panel.add_child(_toast_lbl)

func _apply_layout_orientation() -> void:
	if _workspace == null or _side_panel == null:
		return
	var is_land: bool = (size.x > size.y)
	if state.layout_override == "portrait":
		is_land = false
	elif state.layout_override == "landscape":
		is_land = true
	var layout_changed: bool = not _layout_initialized or is_land != _last_layout_is_land
	_layout_initialized = true
	_last_layout_is_land = is_land

	_workspace.vertical = not is_land
	if is_land:
		_side_panel.custom_minimum_size = Vector2(280, 0)
		_side_panel.size_flags_horizontal = Control.SIZE_FILL
		_side_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_canvas_host.size_flags_stretch_ratio = 1.0
	else:
		_side_panel.custom_minimum_size = Vector2(0, 290)
		_side_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_side_panel.size_flags_vertical = Control.SIZE_FILL
		_canvas_host.size_flags_stretch_ratio = 0.0
	if layout_changed:
		_pixel_canvas.call_deferred("fit_view")

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var key_event: InputEventKey = event
	if not key_event.pressed or key_event.echo or key_event.keycode != KEY_ESCAPE:
		return
	# Let the playtest overlay own Escape while it is active.
	if playtest != null and playtest._running:
		return
	ctx_menu.close_menu()
	_radial_tools.close_fan()
	_radial_pal.close_fan()
	slot_picker.close_modal()
	tpl_modal.close_modal()
	radial_modal.close_modal()
	io_modal.close_modal()
	studio_dialog.close_dialog()
	get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_panel.visible = false

	var asset: Dictionary = state.get_active_asset()
	var frames: Array = asset.get("frames", [])
	var fps: float = maxf(1.0, float(asset.get("fps", 8)))
	var step_s: float = 1.0 / fps

	if frames.is_empty():
		_preview_frame = 0
	else:
		_preview_frame = posmod(_preview_frame, frames.size())

	if _preview_open and not _preview_finished and frames.size() > 1:
		_preview_accum += delta
		var preview_advanced: bool = false
		var preview_guard: int = 0
		while _preview_accum >= step_s * float(state.get_frame_exposure_ticks(frames[_preview_frame])) and preview_guard < 512 and not _preview_finished:
			_preview_accum -= step_s * float(state.get_frame_exposure_ticks(frames[_preview_frame]))
			var preview_step: Dictionary = state.advance_animation_frame(_preview_frame, frames.size(), _preview_direction, state.animation_playback_mode)
			_preview_frame = int(preview_step.get("frame", _preview_frame))
			_preview_direction = int(preview_step.get("direction", _preview_direction))
			_preview_finished = bool(preview_step.get("finished", false))
			preview_advanced = true
			preview_guard += 1
		if preview_advanced:
			_refresh_preview_texture()

	if _anim_playing and frames.size() > 1:
		_anim_accum += delta
		var animation_advanced: bool = false
		var animation_finished: bool = false
		var animation_guard: int = 0
		while _anim_accum >= step_s * float(state.get_frame_exposure_ticks(frames[state.active_frame_idx])) and animation_guard < 512 and _anim_playing:
			_anim_accum -= step_s * float(state.get_frame_exposure_ticks(frames[state.active_frame_idx]))
			var animation_step: Dictionary = state.advance_animation_frame(state.active_frame_idx, frames.size(), _anim_direction, state.animation_playback_mode)
			var next_frame: int = int(animation_step.get("frame", state.active_frame_idx))
			_anim_direction = int(animation_step.get("direction", _anim_direction))
			animation_finished = bool(animation_step.get("finished", false))
			if next_frame != state.active_frame_idx:
				state.set_active_frame(next_frame, false)
				animation_advanced = true
			if animation_finished:
				_anim_playing = false
				_anim_accum = 0.0
			animation_guard += 1
		if animation_advanced:
			_pixel_canvas.refresh_textures()
		if animation_advanced or animation_finished:
			_update_frame_strip_selection()

func _queue_sync_all() -> void:
	if _sync_all_pending:
		return
	_sync_all_pending = true
	call_deferred("_flush_queued_sync_all")

func _flush_queued_sync_all() -> void:
	_sync_all_pending = false
	if is_inside_tree():
		_sync_all()

func _sync_all() -> void:
	var asset: Dictionary = state.get_active_asset()
	_undo_btn.disabled = not state.can_undo()
	_redo_btn.disabled = not state.can_redo()
	_profile_btn.text = "%s ▾" % str(asset.get("name", "Ship"))

	var non_def: bool = (state.get_asset_symmetry(asset, "x") or state.get_asset_symmetry(asset, "y") or state.layout_override != "auto")
	_top_more_btn.text = "⋯•" if non_def else "⋯"
	_frame_more_btn.text = "⋯•" if state.onion_skin else "⋯"

	_edit_banner.visible = state.is_editing_slot()
	if state.is_editing_slot():
		_edit_name_input.text = str(asset.get("name", ""))
		_edit_mode_lbl.text = "INSTANCE" if str(state.editing_slot.get("edit_mode", "library")) == "instance" else "LIBRARY"
		var st: String = str(state.editing_slot.get("slot_type", ""))
		_edit_bullet_chip.visible = (st == "gun")
		if st == "gun":
			var bid: String = str(asset.get("bullet_id", "pulse_orb"))
			var b_item: Dictionary = state.find_library_item("bullet", bid)
			_edit_bullet_chip.text = "Bullet: %s" % str(b_item.get("name", "Pulse"))

	_sync_radials()
	_sync_obj_bar()
	_rebuild_frame_strip()
	_rebuild_timeline()
	_rebuild_inspector()
	_pixel_canvas.refresh_textures()
	_refresh_preview_texture()
	_apply_layout_orientation()

func _sync_radials() -> void:
	var pal_items: Array = []
	for hex in state.palette:
		var h: String = str(hex)
		pal_items.append({"id": h, "label": h, "color": Color(h)})
	var dist: float = float(state.radial_config.get("swipe_distance", 38.0))
	var show_l: bool = bool(state.radial_config.get("show_labels", true))
	_radial_tools.configure("tools", "left", TOOL_ITEMS, state.radial_config.get("tools", {}), state.active_tool, dist, show_l)
	_radial_pal.configure("palette", "right", pal_items, state.radial_config.get("palette", {}), state.active_color, dist, show_l)

func _rebuild_frame_strip() -> void:
	for c in _frame_scroll_box.get_children():
		c.queue_free()
	_frame_buttons.clear()
	_frame_active_marks.clear()
	_frame_thumbnails.clear()
	_frame_panel_styles.clear()
	var asset: Dictionary = state.get_active_asset()
	var frames: Array = asset.get("frames", [])
	_update_frame_strip_playback_button()
	for i in range(frames.size()):
		var frame_data: Dictionary = frames[i]
		var exposure_ticks: int = state.get_frame_exposure_ticks(frame_data)
		var is_act: bool = (i == state.active_frame_idx)
		var shared_frame_indices: Array[int] = []
		if _inspector_tab == "layers" and state.active_layer_idx >= 0 and state.active_layer_idx < (asset.get("layers", []) as Array).size():
			var selected_layer_id: String = str(((asset.get("layers", []) as Array)[state.active_layer_idx] as Dictionary).get("id", ""))
			shared_frame_indices = state.get_shared_cel_frame_indices(asset, state.active_frame_idx, selected_layer_id)
		var is_shared_frame: bool = shared_frame_indices.has(i)

		# Every frame using this content resource is marked, not just a source frame.
		var frame_panel: PanelContainer = PanelContainer.new()
		frame_panel.custom_minimum_size = Vector2(76, 0)
		var frame_style: StyleBoxFlat = StyleBoxFlat.new()
		frame_style.bg_color = Color(0, 0, 0, 0)
		frame_style.border_color = ThemeFactory.ACCENT if is_shared_frame else Color(0, 0, 0, 0)
		frame_style.set_border_width_all(2 if is_shared_frame else 0)
		frame_style.set_corner_radius_all(5)
		frame_panel.add_theme_stylebox_override("panel", frame_style)
		_frame_panel_styles.append(frame_style)
		_frame_scroll_box.add_child(frame_panel)
		var frame_item: VBoxContainer = VBoxContainer.new()
		frame_item.add_theme_constant_override("separation", 2)
		frame_panel.add_child(frame_item)

		var fb: Button = Button.new()
		# The entire thumbnail is the frame selector; no numeric frame labels.
		fb.text = ""
		fb.custom_minimum_size = Vector2(76, 76)
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fb.tooltip_text = "Select frame"
		var frame_seconds: float = float(exposure_ticks) / maxf(1.0, float(asset.get("fps", 8)))
		fb.tooltip_text += " · %.3fs" % frame_seconds
		if exposure_ticks > 1:
			fb.tooltip_text += " (%d exposure ticks)" % exposure_ticks
		ThemeFactory.style_button(fb, is_act, ThemeFactory.ACCENT, 11, 3, 2)
		fb.pressed.connect(func() -> void:
			_on_frame_strip_pressed(i)
		)
		frame_item.add_child(fb)
		_frame_buttons.append(fb)

		var thumbnail: TextureRect = TextureRect.new()
		thumbnail.set_anchors_preset(Control.PRESET_FULL_RECT)
		thumbnail.offset_left = 3
		thumbnail.offset_top = 3
		thumbnail.offset_right = -3
		thumbnail.offset_bottom = -3
		thumbnail.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumbnail.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		thumbnail.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		thumbnail.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cache_key: String = _get_frame_thumbnail_cache_key(asset, frame_data)
		if _frame_thumbnail_cache.has(cache_key):
			thumbnail.texture = _frame_thumbnail_cache[cache_key] as Texture2D
		else:
			var frame_image: Image = state.render_asset_frame_image(asset, i)
			if frame_image != null and not frame_image.is_empty():
				var frame_texture: ImageTexture = ImageTexture.create_from_image(frame_image)
				_frame_thumbnail_cache[cache_key] = frame_texture
				thumbnail.texture = frame_texture
		fb.add_child(thumbnail)
		_frame_thumbnails.append(thumbnail)

		var active_mark: Label = ThemeFactory.make_label("▶", 11, ThemeFactory.ACCENT)
		active_mark.position = Vector2(5, 3)
		active_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		active_mark.visible = is_act
		fb.add_child(active_mark)
		_frame_active_marks.append(active_mark)

	# Keep the active frame visible after adding, switching, or reordering frames.
	if state.active_frame_idx >= 0 and state.active_frame_idx < _frame_buttons.size():
		_frame_scroll.call_deferred("ensure_control_visible", _frame_buttons[state.active_frame_idx])

func _update_frame_strip_playback_button() -> void:
	_frame_play_btn.text = "⏸" if _anim_playing else "▶"
	ThemeFactory.style_button(_frame_play_btn, _anim_playing, ThemeFactory.SUCCESS, 15)

func _update_frame_strip_selection() -> void:
	var asset: Dictionary = state.get_active_asset()
	var shared_frame_indices: Array[int] = []
	var layers: Array = asset.get("layers", [])
	if _inspector_tab == "layers" and state.active_layer_idx >= 0 and state.active_layer_idx < layers.size():
		var selected_layer_id: String = str((layers[state.active_layer_idx] as Dictionary).get("id", ""))
		shared_frame_indices = state.get_shared_cel_frame_indices(asset, state.active_frame_idx, selected_layer_id)
	for i in range(_frame_buttons.size()):
		var is_active: bool = (i == state.active_frame_idx)
		var active_mark: Label = _frame_active_marks[i]
		active_mark.visible = is_active
		var is_shared: bool = shared_frame_indices.has(i)
		var panel_style: StyleBoxFlat = _frame_panel_styles[i]
		panel_style.border_color = ThemeFactory.ACCENT if is_shared else Color(0, 0, 0, 0)
		panel_style.set_border_width_all(2 if is_shared else 0)
		ThemeFactory.style_button(_frame_buttons[i], is_active, ThemeFactory.ACCENT, 11, 3, 2)
	_update_timeline_selection()

func _get_timeline_structure_signature(asset: Dictionary) -> String:
	var frame_signature: Array = []
	for frame_variant in asset.get("frames", []):
		var frame: Dictionary = frame_variant
		frame_signature.append([
			str(frame.get("id", "")),
			hash(frame.get("cels", {}))
		])
	var layer_signature: Array = []
	for layer_variant in asset.get("layers", []):
		var layer: Dictionary = layer_variant
		layer_signature.append([
			str(layer.get("id", "")),
			str(layer.get("name", ""))
		])
	var component_signature: Array = []
	for slot_variant in asset.get("placed_slots", []):
		var slot: Dictionary = slot_variant
		var component_asset: Dictionary = state.get_placed_slot_asset(asset, slot)
		var component_frames: Array = component_asset.get("frames", [])
		component_signature.append([
			str(slot.get("id", "")),
			str(component_asset.get("id", "")),
			str(component_asset.get("name", slot.get("name", "Component"))),
			component_frames.size(),
			str(slot.get("animation_mode", "sync")),
			int(slot.get("frame_offset", 0))
		])
	return "%s:%d:%d:%d" % [
		str(asset.get("id", "")),
		hash(frame_signature),
		hash(layer_signature),
		hash(component_signature)
	]

func _rebuild_timeline() -> void:
	if _timeline_rows == null:
		return
	var asset: Dictionary = state.get_active_asset()
	var signature: String = _get_timeline_structure_signature(asset)
	if signature == _timeline_structure_signature:
		_update_timeline_selection()
		return
	_timeline_structure_signature = signature
	for child in _timeline_rows.get_children():
		child.queue_free()
	_timeline_frame_buttons.clear()
	_timeline_layer_buttons.clear()
	_timeline_cell_buttons.clear()
	_timeline_component_buttons.clear()
	var frames: Array = asset.get("frames", [])
	var layers: Array = asset.get("layers", [])

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 3)
	var layer_spacer: Label = ThemeFactory.make_label("Layer", 11, ThemeFactory.TEXT_MUTED)
	layer_spacer.custom_minimum_size = Vector2(104, 32)
	header.add_child(layer_spacer)
	for frame_index in range(frames.size()):
		var frame_label: Button = Button.new()
		frame_label.text = str(frame_index + 1)
		frame_label.custom_minimum_size = Vector2(44, 32)
		ThemeFactory.style_button(frame_label, frame_index == state.active_frame_idx, ThemeFactory.ACCENT, 10, 1, 1)
		frame_label.pressed.connect(func() -> void: _select_frame_for_edit(frame_index))
		header.add_child(frame_label)
		_timeline_frame_buttons.append(frame_label)
	_timeline_rows.add_child(header)

	for layer_index in range(layers.size()):
		var layer_data: Dictionary = layers[layer_index]
		var layer_id: String = str(layer_data.get("id", ""))
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 3)
		var layer_button: Button = Button.new()
		layer_button.text = str(layer_data.get("name", "Layer %d" % (layer_index + 1)))
		layer_button.custom_minimum_size = Vector2(104, 40)
		layer_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		layer_button.clip_text = true
		ThemeFactory.style_button(layer_button, layer_index == state.active_layer_idx, ThemeFactory.ACCENT, 10, 2, 1)
		layer_button.pressed.connect(func() -> void:
			state.active_layer_idx = layer_index
			_rebuild_timeline()
			_rebuild_inspector()
		)
		row.add_child(layer_button)
		_timeline_layer_buttons.append(layer_button)

		for frame_index in range(frames.size()):
			var linked: bool = state.is_cel_linked(asset, frame_index, layer_id)
			var populated: bool = state.has_cel_pixels(asset, frame_index, layer_id)
			var cell: Button = Button.new()
			cell.text = "↗" if linked else ("●" if populated else "·")
			cell.tooltip_text = ("Shared cel" if linked else ("Cel" if populated else "Empty cel")) + " · Layer %d · Frame %d" % [layer_index + 1, frame_index + 1]
			cell.custom_minimum_size = Vector2(44, 40)
			ThemeFactory.style_button(cell, frame_index == state.active_frame_idx and layer_index == state.active_layer_idx, ThemeFactory.ACCENT, 12, 1, 1)
			cell.pressed.connect(func() -> void:
				state.active_layer_idx = layer_index
				_select_frame_for_edit(frame_index)
				_rebuild_inspector()
			)
			row.add_child(cell)
			_timeline_cell_buttons.append({"button": cell, "frame": frame_index, "layer": layer_index})
		_timeline_rows.add_child(row)

	var placed_slots: Array = asset.get("placed_slots", [])
	if not placed_slots.is_empty():
		var attachment_header: HBoxContainer = HBoxContainer.new()
		attachment_header.add_theme_constant_override("separation", 3)
		var attachment_label: Label = ThemeFactory.make_label("Attachments", 11, ThemeFactory.TEXT_MUTED)
		attachment_label.custom_minimum_size = Vector2(104, 32)
		attachment_header.add_child(attachment_label)
		for _frame_index in range(frames.size()):
			var blank: Label = ThemeFactory.make_label("·", 10, ThemeFactory.TEXT_MUTED)
			blank.custom_minimum_size = Vector2(44, 32)
			blank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			attachment_header.add_child(blank)
		_timeline_rows.add_child(attachment_header)

		for slot_variant in placed_slots:
			var placed_slot: Dictionary = slot_variant
			var placed_id: String = str(placed_slot.get("id", ""))
			var component_asset: Dictionary = state.get_placed_slot_asset(asset, placed_slot)
			var component_name: String = str(component_asset.get("name", placed_slot.get("name", "Component")))
			var component_row: HBoxContainer = HBoxContainer.new()
			component_row.add_theme_constant_override("separation", 3)
			var component_button: Button = Button.new()
			component_button.text = component_name
			component_button.custom_minimum_size = Vector2(104, 40)
			component_button.clip_text = true
			component_button.tooltip_text = "Select %s mounted on this ship" % component_name
			ThemeFactory.style_button(component_button, placed_id == state.selected_placed_id, ThemeFactory.WARN, 10, 2, 1)
			component_button.pressed.connect(func() -> void:
				state.selected_placed_id = placed_id
				_sync_obj_bar()
				_rebuild_timeline()
				_rebuild_inspector()
				_pixel_canvas.queue_redraw()
			)
			component_row.add_child(component_button)
			for frame_index in range(frames.size()):
				var component_cell: Button = Button.new()
				var component_frames: Array = component_asset.get("frames", [])
				var component_frame_index: int = state.get_placed_component_frame_index(placed_slot, frame_index, component_frames.size())
				component_cell.text = str(component_frame_index + 1)
				component_cell.custom_minimum_size = Vector2(44, 40)
				var animation_mode: String = str(placed_slot.get("animation_mode", "sync"))
				var frame_offset: int = int(placed_slot.get("frame_offset", 0))
				component_cell.tooltip_text = "%s · ship frame %d → component frame %d · %s animation · offset %d" % [component_name, frame_index + 1, component_frame_index + 1, animation_mode.capitalize(), frame_offset]
				ThemeFactory.style_button(component_cell, placed_id == state.selected_placed_id and frame_index == state.active_frame_idx, ThemeFactory.WARN, 11, 1, 1)
				component_cell.pressed.connect(func() -> void:
					state.selected_placed_id = placed_id
					_select_frame_for_edit(frame_index)
					_sync_obj_bar()
					_rebuild_inspector()
					_pixel_canvas.queue_redraw()
				)
				component_row.add_child(component_cell)
				_timeline_component_buttons.append({"button": component_cell, "frame": frame_index, "placed_id": placed_id})
			_timeline_rows.add_child(component_row)
	_update_timeline_selection()

func _scroll_timeline_to_selection() -> void:
	if _timeline_scroll == null:
		return
	# When editing a mounted component, keep its exposure row visible rather
	# than returning early on the ship's active layer cel.
	if not state.selected_placed_id.is_empty():
		for component_data in _timeline_component_buttons:
			if str(component_data.get("placed_id", "")) == state.selected_placed_id and int(component_data.get("frame", -1)) == state.active_frame_idx:
				_timeline_scroll.call_deferred("ensure_control_visible", component_data["button"])
				return
	for cell_data in _timeline_cell_buttons:
		if int(cell_data.get("frame", -1)) == state.active_frame_idx and int(cell_data.get("layer", -1)) == state.active_layer_idx:
			_timeline_scroll.call_deferred("ensure_control_visible", cell_data["button"])
			return

func _update_timeline_selection() -> void:
	for frame_index in range(_timeline_frame_buttons.size()):
		var frame_button: Button = _timeline_frame_buttons[frame_index]
		ThemeFactory.style_button(frame_button, frame_index == state.active_frame_idx, ThemeFactory.ACCENT, 10, 1, 1)
	for layer_index in range(_timeline_layer_buttons.size()):
		var layer_button: Button = _timeline_layer_buttons[layer_index]
		ThemeFactory.style_button(layer_button, layer_index == state.active_layer_idx, ThemeFactory.ACCENT, 10, 2, 1)
	for cell_data in _timeline_cell_buttons:
		var cell: Button = cell_data["button"]
		var selected: bool = int(cell_data["frame"]) == state.active_frame_idx and int(cell_data["layer"]) == state.active_layer_idx
		ThemeFactory.style_button(cell, selected, ThemeFactory.ACCENT, 12, 1, 1)
	for component_data in _timeline_component_buttons:
		var component_cell: Button = component_data["button"]
		var selected_component: bool = str(component_data["placed_id"]) == state.selected_placed_id and int(component_data["frame"]) == state.active_frame_idx
		ThemeFactory.style_button(component_cell, selected_component, ThemeFactory.WARN, 11, 1, 1)
	_scroll_timeline_to_selection()

func _open_cel_share_menu(anchor: Control) -> void:
	var asset: Dictionary = state.get_active_asset()
	var frames: Array = asset.get("frames", [])
	var layer: Dictionary = state.get_active_layer_dict(asset)
	var layer_id: String = str(layer.get("id", ""))
	var shared_frames: Array[int] = state.get_shared_cel_frame_indices(asset, state.active_frame_idx, layer_id)
	var layer_locked: bool = state.is_layer_locked(asset, layer_id)
	var menu: PopupMenu = PopupMenu.new()
	add_child(menu)
	menu.add_item("Copy Cel", -4)
	menu.add_item("Paste Cel", -5)
	menu.set_item_disabled(1, state.clipboard_cel.is_empty() or state.is_active_layer_locked(asset))
	menu.add_separator()
	if frames.size() > 1:
		menu.add_item("Share this cel with all frames", -1)
		menu.set_item_disabled(menu.item_count - 1, layer_locked or shared_frames.size() >= frames.size() - 1)
		for frame_index in range(frames.size()):
			if frame_index == state.active_frame_idx:
				continue
			var already_shared: bool = shared_frames.has(frame_index)
			menu.add_item(("✓ " if already_shared else "") + "Share with Frame %d" % (frame_index + 1), frame_index + 1)
			menu.set_item_disabled(menu.item_count - 1, layer_locked or already_shared)
	if state.is_cel_linked(asset, state.active_frame_idx, layer_id):
		menu.add_separator()
		menu.add_item("Make Unique (preserve artwork)", -2)
		menu.set_item_disabled(menu.item_count - 1, layer_locked)
	menu.add_item("Clear Active Cel", -3)
	menu.set_item_disabled(menu.item_count - 1, layer_locked)
	menu.id_pressed.connect(func(choice: int) -> void:
		if choice == -4:
			_show_toast("Cel copied." if state.copy_active_cel() else "Could not copy this cel.")
		elif choice == -5:
			_show_toast("Cel pasted as independent artwork." if state.paste_active_cel() else "Could not paste this cel.")
		elif choice == -1:
			var targets: Array[int] = []
			for frame_index in range(frames.size()):
				if frame_index != state.active_frame_idx:
					targets.append(frame_index)
			var shared_count: int = state.share_active_cel_with_frames(targets)
			_show_toast("Cel shared with %d frame(s)." % shared_count if shared_count > 0 else "All frames already share this cel.")
		elif choice == -2:
			_show_toast("Cel made unique." if state.make_active_cel_unique() else "Could not make this cel unique.")
		elif choice == -3:
			_show_toast("Cel cleared." if state.clear_active_cel() else "Cel is already empty.")
		else:
			var target_frame: int = choice - 1
			var changed: int = state.share_active_cel_with_frames([target_frame])
			_show_toast("Cel shared with Frame %d." % (target_frame + 1) if changed > 0 else "That frame already shares this cel.")
		_rebuild_timeline()
		_rebuild_frame_strip()
		_rebuild_inspector()
		menu.queue_free()
	)
	menu.popup(Rect2i(Vector2i(anchor.get_global_rect().position), Vector2i.ZERO))

func _get_inspector_structure_signature(asset: Dictionary) -> String:
	var layer_signature: Array = []
	var cel_signature: Array = []
	if _inspector_tab == "layers":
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
	if _inspector_tab == "slots":
		for slot_variant in asset.get("placed_slots", []):
			var slot: Dictionary = slot_variant
			var slot_type: String = str(slot.get("slot_type", ""))
			var item_id: String = str(slot.get("item_id", ""))
			var library_item: Dictionary = state.find_library_item(slot_type, item_id)
			slot_signature.append([
				str(slot.get("id", "")),
				slot_type,
				item_id,
				str(library_item.get("name", slot.get("name", ""))),
				int(slot.get("x", 0)),
				int(slot.get("y", 0)),
				bool(slot.get("visible", true))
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
		_inspector_tab,
		state.active_layer_idx,
		state.active_frame_idx,
		str(state.selected_placed_id),
		layer_signature,
		cel_signature,
		slot_signature,
		library_signature
	]))

func _rebuild_inspector() -> void:
	ThemeFactory.style_button(_tab_layers_btn, _inspector_tab == "layers", ThemeFactory.ACCENT, 14)
	ThemeFactory.style_button(_tab_slots_btn, _inspector_tab == "slots", ThemeFactory.ACCENT, 14)
	var asset: Dictionary = state.get_active_asset()
	var signature: String = _get_inspector_structure_signature(asset)
	if signature == _inspector_structure_signature:
		return
	_inspector_structure_signature = signature
	for c in _inspector_list.get_children():
		c.queue_free()

	if _inspector_tab == "layers":
		_build_layers_list()
	else:
		_build_slots_list()

func _build_layers_list() -> void:
	var asset: Dictionary = state.get_active_asset()
	var layers: Array = asset.get("layers", [])
	var add_b: Button = Button.new()
	add_b.text = "+ Add Layer"
	add_b.custom_minimum_size = Vector2(0, 42)
	ThemeFactory.style_button(add_b, false, ThemeFactory.SUCCESS, 14)
	add_b.pressed.connect(func() -> void: state.add_layer())
	_inspector_list.add_child(add_b)

	for i in range(layers.size()):
		var ld: Dictionary = layers[i]
		var is_act: bool = (i == state.active_layer_idx)
		var row_panel: PanelContainer = PanelContainer.new()
		ThemeFactory.style_panel(row_panel, ThemeFactory.BG_CARD if is_act else ThemeFactory.BG_ELEVATED, ThemeFactory.ACCENT if is_act else ThemeFactory.BORDER, 8, 6, 4)
		_inspector_list.add_child(row_panel)

		var hb: HBoxContainer = HBoxContainer.new()
		hb.add_theme_constant_override("separation", 4)
		row_panel.add_child(hb)

		var eye_b: Button = Button.new()
		var vis: bool = bool(ld.get("visible", true))
		eye_b.text = "👁" if vis else "— "
		eye_b.custom_minimum_size = Vector2(40, 38)
		ThemeFactory.style_button(eye_b, vis, ThemeFactory.ACCENT, 13, 2, 2)
		eye_b.pressed.connect(func() -> void:
			state.push_undo()
			ld["visible"] = not bool(ld.get("visible", true))
			state.save_to_disk()
			state.state_changed.emit()
		)
		hb.add_child(eye_b)

		var lock_b: Button = Button.new()
		var layer_id: String = str(ld.get("id", ""))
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
			state.active_layer_idx = i
			_rebuild_frame_strip()
			_rebuild_timeline()
			_rebuild_inspector()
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
			state.active_layer_idx = i
			_open_cel_share_menu(link_b)
			_rebuild_frame_strip()
			_rebuild_timeline()
			_rebuild_inspector()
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
		more_b.pressed.connect(func() -> void: _open_layer_menu(more_b, i))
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
	_inspector_list.add_child(grid_row)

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
			tr_c.texture = _get_cached_asset_thumbnail(first_it, 0, false)
			cvb.add_child(tr_c)

		var cnt: int = int(counts.get(st, 0))
		var lbl_c: Label = ThemeFactory.make_label("%s%s" % [str(meta["label"]), " (%d)" % cnt if cnt > 0 else ""], 11, ThemeFactory.TEXT_MAIN)
		lbl_c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.add_child(lbl_c)

		_bind_btn(slot_card, "%s Slot" % str(meta["label"]), "Tap to browse premade/custom %ss and place or edit them." % str(meta["label"]).to_lower(), func() -> void:
			slot_picker.open_browser(st)
		)
		grid_row.add_child(slot_card)

	var hdr: Label = ThemeFactory.make_label("PLACED ON CANVAS (%d)" % placed.size(), 11, ThemeFactory.TEXT_MUTED)
	_inspector_list.add_child(hdr)

	if placed.is_empty():
		var hint: Label = ThemeFactory.make_label("Tap Thruster, Gun, or Accessory above to place parts.", 13, ThemeFactory.TEXT_DIM)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_inspector_list.add_child(hint)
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
		_inspector_list.add_child(card)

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
			tr.texture = _get_cached_asset_thumbnail(item, 0, false)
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
			state.selected_placed_id = pid
			state.active_tool = "slot_move"
			_sync_radials()
			_sync_obj_bar()
			_pixel_canvas.queue_redraw()
			_rebuild_inspector()
			_show_toast("Drag on canvas or use the nudge bar.")
		)
		hb.add_child(sel_b)

		var more_b: Button = Button.new()
		more_b.text = "⋯"
		more_b.custom_minimum_size = Vector2(38, 34)
		ThemeFactory.style_button(more_b, false, ThemeFactory.ACCENT, 15, 2, 2)
		more_b.pressed.connect(func() -> void: _open_placed_slot_menu(more_b, s_idx))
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
			var on_link_override: Callable = func(new_bid: String) -> void:
				sd["bullet_override_id"] = new_bid
				state.save_to_disk()
				_rebuild_inspector()
			b_chip.pressed.connect(func() -> void: slot_picker.open_bullet_linker("Bullet Override", on_link_override))
			vb.add_child(b_chip)

# ---------- CONTEXT MENUS ----------
func _open_profile_menu() -> void:
	var entries: Array = [{"type": "header", "label": "Asset Profiles"}]
	for pid in state.profile_order:
		var p: Dictionary = state.profiles.get(str(pid), {})
		var p_id_str: String = str(pid)
		var cb_select_profile: Callable = func() -> void:
			if state.activate_profile(p_id_str):
				_anim_playing = false
				_anim_accum = 0.0
				_preview_frame = state.active_frame_idx
				_preview_accum = 0.0
				_queue_sync_all()
		entries.append({
			"label": "%s  (%dx%d)" % [str(p.get("name", p_id_str)), int(p.get("width", 32)), int(p.get("height", 32))],
			"active": (not state.is_editing_slot() and state.active_profile_id == p_id_str),
			"callback": cb_select_profile,
		})
	var cb_rename_profile: Callable = func() -> void:
		var cur_pid: String = state.active_profile_id
		var cur_nm: String = str((state.profiles.get(cur_pid, {}) as Dictionary).get("name", "Asset"))
		var on_renamed: Callable = func(new_nm: String) -> void:
			state.rename_profile(cur_pid, new_nm)
			_show_toast("Renamed → %s" % new_nm)
		studio_dialog.open_rename("Rename Profile", cur_nm, on_renamed)
	var cb_new_profile: Callable = func() -> void:
		var on_created: Callable = func(nm: String, sz: int, fps_val: int) -> void:
			state.add_custom_profile(nm, sz, sz, fps_val)
			_show_toast("Created profile (%dx%d, %d FPS)" % [sz, sz, fps_val])
		studio_dialog.open_new_profile(on_created)
	entries.append({"type": "divider"})
	entries.append({
		"label": "Rename Active Profile...",
		"disabled": state.is_editing_slot(),
		"callback": cb_rename_profile,
	})
	entries.append({
		"label": "+ New Custom Profile...",
		"callback": cb_new_profile,
	})
	entries.append({
		"label": "+ New Bullet Library Item",
		"callback": func() -> void: slot_picker.open_browser("bullet")
	})
	ctx_menu.open_menu(_profile_btn.get_global_rect().end, entries)

func _open_top_menu() -> void:
	var asset: Dictionary = state.get_active_asset()
	var cb_sym_x: Callable = func() -> void:
		state.toggle_active_symmetry("x")
	var cb_sym_y: Callable = func() -> void:
		state.toggle_active_symmetry("y")
	var cb_grid: Callable = func() -> void:
		state.show_grid = not state.show_grid
		state.save_to_disk()
		_pixel_canvas.queue_redraw()
	var cb_preview: Callable = func() -> void:
		_preview_open = not _preview_open
		_preview_card.visible = _preview_open
		if _preview_open:
			_preview_frame = state.active_frame_idx
			_preview_accum = 0.0
			_preview_direction = 1
			_preview_finished = false
			_refresh_preview_texture()
	var cb_resize: Callable = func(v: String) -> void:
		var sz: int = int(v)
		state.resize_active_asset(sz, sz, "center")
	var cb_custom_resize: Callable = func() -> void:
		var on_resized: Callable = func(nw: int, nh: int, anc: String) -> void:
			state.resize_active_asset(nw, nh, anc)
			_show_toast("Resized to %dx%d (%s)" % [nw, nh, anc])
		studio_dialog.open_resize(int(asset.get("width", 32)), int(asset.get("height", 32)), on_resized)
	var cb_layout: Callable = func(v: String) -> void:
		state.layout_override = v
		state.save_to_disk()
		_queue_sync_all()
	var entries: Array = [
		{"type": "header", "label": "Studio Tools"},
		{"label": "Ship Templates (5 Premade)", "callback": func() -> void: tpl_modal.open_modal()},
		{"label": "Radial Swipe Shortcuts", "callback": func() -> void: radial_modal.open_modal("tools")},
		{"label": "Export / Import", "callback": func() -> void: io_modal.open_modal("export")},
		{"type": "divider"},
		{"type": "header", "label": "Canvas & View"},
		{"type": "toggle", "label": "Mirror X Symmetry", "value": state.get_asset_symmetry(asset, "x"), "callback": cb_sym_x},
		{"type": "toggle", "label": "Mirror Y Symmetry", "value": state.get_asset_symmetry(asset, "y"), "callback": cb_sym_y},
		{"type": "toggle", "label": "Show Pixel Grid", "value": state.show_grid, "callback": cb_grid},
		{"type": "toggle", "label": "Live Preview Card", "value": _preview_open, "callback": cb_preview},
		{"label": "Reset Zoom / Pan", "callback": func() -> void: _pixel_canvas.fit_view()},
		{"type": "divider"},
		{"type": "header", "label": "Canvas Size (%dx%d)" % [int(asset.get("width", 32)), int(asset.get("height", 32))]},
		{"type": "segment", "value": "%d" % int(asset.get("width", 32)), "options": [
			{"label": "16", "value": "16"},
			{"label": "32", "value": "32"},
			{"label": "48", "value": "48"},
			{"label": "64", "value": "64"},
		], "callback": cb_resize},
		{"label": "Custom Resize (W×H / Anchor)...", "callback": cb_custom_resize},
		{"type": "header", "label": "Android Layout"},
		{"type": "segment", "value": state.layout_override, "options": [
			{"label": "Auto", "value": "auto"},
			{"label": "Port", "value": "portrait"},
			{"label": "Land", "value": "landscape"},
		], "callback": cb_layout},
	]
	ctx_menu.open_menu(_top_more_btn.get_global_rect().end, entries)

func _open_frame_menu() -> void:
	var asset: Dictionary = state.get_active_asset()
	var frames: Array = asset.get("frames", [])
	if frames.is_empty():
		return
	var fi: int = clampi(state.active_frame_idx, 0, frames.size() - 1)
	state.active_frame_idx = fi
	var cb_fps: Callable = func(d: int) -> void:
		asset["fps"] = clampi(int(asset.get("fps", 8)) + d, 1, 24)
		state.save_to_disk()
		_show_toast("FPS: %d" % int(asset["fps"]))
	var cb_playback_mode: Callable = func(v: String) -> void:
		state.animation_playback_mode = v
		state.save_to_disk()
		_anim_direction = 1
		_preview_direction = 1
		_preview_finished = false
		_anim_accum = 0.0
		_preview_accum = 0.0
		_queue_sync_all()
	var cb_onion: Callable = func() -> void:
		state.onion_skin = not state.onion_skin
		state.save_to_disk()
		_queue_sync_all()
	var cb_onion_prev: Callable = func(d: int) -> void:
		state.onion_skin_prev_frames = clampi(state.onion_skin_prev_frames + d, 0, 4)
		state.save_to_disk()
		_queue_sync_all()
	var cb_onion_next: Callable = func(d: int) -> void:
		state.onion_skin_next_frames = clampi(state.onion_skin_next_frames + d, 0, 4)
		state.save_to_disk()
		_queue_sync_all()
	var cb_onion_opacity: Callable = func(d: int) -> void:
		state.onion_skin_opacity = clampf(state.onion_skin_opacity + float(d) * 0.05, 0.05, 0.8)
		state.save_to_disk()
		_queue_sync_all()
	var cb_exposure: Callable = func(d: int) -> void:
		var current_ticks: int = state.get_frame_exposure_ticks(frames[fi])
		if state.set_active_frame_exposure_ticks(current_ticks + d):
			_show_toast("Frame %d exposure: %d ticks" % [fi + 1, state.get_frame_exposure_ticks(frames[fi])])
	var cb_copy: Callable = func() -> void:
		var copied_layers: Dictionary = {}
		for layer_variant in asset.get("layers", []):
			var layer: Dictionary = layer_variant
			var layer_id: String = str(layer.get("id", ""))
			copied_layers[layer_id] = state._resolve_cel_map(asset, fi, layer_id).duplicate(true)
		state.clipboard_frame = {
			"layers": copied_layers,
			"duration_ticks": state.get_frame_exposure_ticks(frames[fi])
		}
		_show_toast("Frame copied.")
	var cb_copy_cel: Callable = func() -> void:
		_show_toast("Cel copied." if state.copy_active_cel() else "Could not copy this cel.")
	var cb_paste_cel: Callable = func() -> void:
		_show_toast("Cel pasted as independent artwork." if state.paste_active_cel() else "Could not paste this cel.")
	var cb_paste: Callable = func() -> void:
		var current_frames: Array = asset.get("frames", [])
		if current_frames.is_empty():
			return
		var target_index: int = clampi(fi, 0, current_frames.size() - 1)
		state.push_undo()
		var target_frame: Dictionary = current_frames[target_index]
		var copied_layers: Dictionary = state.clipboard_frame.get("layers", {})
		for layer_variant in asset.get("layers", []):
			var layer_data: Dictionary = layer_variant
			var layer_id: String = str(layer_data.get("id", ""))
			if not layer_id.is_empty() and not state.is_layer_locked(asset, layer_id):
				state._set_cel_pixels(asset, target_index, layer_id, copied_layers.get(layer_id, {}).duplicate(true))
		target_frame["duration_ticks"] = clampi(int(state.clipboard_frame.get("duration_ticks", 1)), 1, 24)
		state._prune_cel_contents(asset)
		state.ensure_frame_layers(asset)
		state.save_to_disk()
		state.state_changed.emit()
	var cb_link_previous: Callable = func() -> void:
		var targets: Array[int] = [fi - 1]
		if state.share_active_cel_with_frames(targets) > 0:
			_show_toast("Active cel shared with previous frame.")
		else:
			_show_toast("Previous frame already shares this cel.")
	var cb_unlink: Callable = func() -> void:
		if state.make_active_cel_unique():
			_show_toast("Cel is now independent.")
	var cb_clear_cel: Callable = func() -> void:
		if state.clear_active_cel():
			_show_toast("Active cel cleared.")
	var entries: Array = [
		{"type": "header", "label": "Frame %d / %d" % [fi + 1, frames.size()]},
		{"type": "stepper", "label": "FPS", "display": str(int(asset.get("fps", 8))), "callback": cb_fps},
		{"type": "segment", "label": "Playback", "value": state.animation_playback_mode, "options": [
			{"label": "Loop", "value": "loop"},
			{"label": "Once", "value": "once"},
			{"label": "Ping-Pong", "value": "pingpong"},
		], "callback": cb_playback_mode},
		{"type": "stepper", "label": "Exposure (ticks)", "display": str(state.get_frame_exposure_ticks(frames[fi])), "callback": cb_exposure},
		{"type": "toggle", "label": "Onion Skin", "value": state.onion_skin, "callback": cb_onion},
		{"type": "stepper", "label": "Previous Ghosts", "display": str(state.onion_skin_prev_frames), "disabled": not state.onion_skin, "callback": cb_onion_prev},
		{"type": "stepper", "label": "Next Ghosts", "display": str(state.onion_skin_next_frames), "disabled": not state.onion_skin, "callback": cb_onion_next},
		{"type": "stepper", "label": "Ghost Opacity", "display": "%d%%" % roundi(state.onion_skin_opacity * 100.0), "disabled": not state.onion_skin, "callback": cb_onion_opacity},
		{"type": "divider"},
		{"label": "Duplicate Frame", "callback": func() -> void: state.add_frame(true)},
		{"label": "Duplicate Entire Sequence", "callback": func() -> void: state.duplicate_frame_sequence()},
		{"label": "Reverse Frame Order", "disabled": frames.size() <= 1, "callback": func() -> void: state.reverse_frames()},
		{"label": "Share Active Layer with Previous Frame", "disabled": fi == 0, "callback": cb_link_previous},
		{"label": "Make Active Layer Cel Unique", "disabled": state.is_active_layer_locked(asset) or not state.is_cel_linked(asset, fi, str(state.get_active_layer_dict(asset).get("id", ""))), "callback": cb_unlink},
		{"label": "Clear Active Layer Cel", "disabled": state._resolve_cel_map(asset, fi, str(state.get_active_layer_dict(asset).get("id", ""))).is_empty() or state.is_active_layer_locked(asset), "callback": cb_clear_cel},
		{"label": "Copy Active Layer Cel", "callback": cb_copy_cel},
		{"label": "Paste Active Layer Cel", "disabled": state.clipboard_cel.is_empty() or state.is_active_layer_locked(asset), "callback": cb_paste_cel},
		{"label": "Copy Frame", "callback": cb_copy},
		{"label": "Paste Frame", "disabled": state.clipboard_frame.is_empty(), "callback": cb_paste},
		{"label": "Move Left ◄", "disabled": fi == 0, "callback": func() -> void: state.move_frame(fi, -1)},
		{"label": "Move Right ►", "disabled": fi >= frames.size() - 1, "callback": func() -> void: state.move_frame(fi, 1)},
		{"type": "divider"},
		{"type": "danger", "label": "Delete Frame", "disabled": frames.size() <= 1, "callback": func() -> void: state.delete_frame(fi)},
	]
	ctx_menu.open_menu(_frame_more_btn.get_global_rect().position, entries)

func _open_layer_menu(anchor: Control, idx: int) -> void:
	var asset: Dictionary = state.get_active_asset()
	var layers: Array = asset.get("layers", [])
	state.active_layer_idx = idx
	var cb_rename_layer: Callable = func() -> void:
		var cur_nm: String = str((layers[idx] as Dictionary).get("name", "Layer"))
		var on_layer_renamed: Callable = func(new_nm: String) -> void:
			state.rename_layer(idx, new_nm)
			_show_toast("Layer → %s" % new_nm)
		studio_dialog.open_rename("Rename Layer", cur_nm, on_layer_renamed)
	var layer_locked: bool = bool((layers[idx] as Dictionary).get("locked", false))
	var layer_blend_mode: String = str((layers[idx] as Dictionary).get("blend_mode", "normal"))
	var next_layer_merge_blocked: bool = idx < layers.size() - 1 and (
		bool((layers[idx + 1] as Dictionary).get("locked", false))
		or not is_equal_approx(float((layers[idx + 1] as Dictionary).get("opacity", 1.0)), 1.0)
		or str((layers[idx + 1] as Dictionary).get("blend_mode", "normal")) != "normal"
	)
	var merge_locked: bool = layer_locked or not is_equal_approx(float((layers[idx] as Dictionary).get("opacity", 1.0)), 1.0) or layer_blend_mode != "normal" or next_layer_merge_blocked
	var cb_opacity: Callable = func(d: int) -> void:
		var current_opacity: float = float((layers[idx] as Dictionary).get("opacity", 1.0))
		state.set_layer_opacity(str((layers[idx] as Dictionary).get("id", "")), clampf(current_opacity + float(d) * 0.05, 0.0, 1.0))
	var layer_opacity: float = clampf(float((layers[idx] as Dictionary).get("opacity", 1.0)), 0.0, 1.0)
	var current_blend_mode: String = str((layers[idx] as Dictionary).get("blend_mode", "normal"))
	var blend_mode_callback: Callable = func(mode: String) -> void:
		state.set_layer_blend_mode(str((layers[idx] as Dictionary).get("id", "")), mode)
	var entries: Array = [
		{"type": "header", "label": str((layers[idx] as Dictionary).get("name", "Layer"))},
		{"type": "stepper", "label": "Opacity", "display": "%d%%" % roundi(layer_opacity * 100.0), "callback": cb_opacity},
		{"type": "header", "label": "Blend Mode: %s" % current_blend_mode.capitalize()},
		{"label": ("✓ " if current_blend_mode == "normal" else "") + "Normal", "callback": func() -> void: blend_mode_callback.call("normal")},
		{"label": ("✓ " if current_blend_mode == "multiply" else "") + "Multiply", "callback": func() -> void: blend_mode_callback.call("multiply")},
		{"label": ("✓ " if current_blend_mode == "screen" else "") + "Screen", "callback": func() -> void: blend_mode_callback.call("screen")},
		{"label": ("✓ " if current_blend_mode == "add" else "") + "Add", "callback": func() -> void: blend_mode_callback.call("add")},
		{"label": "Rename Layer...", "callback": cb_rename_layer},
		{"label": "Duplicate Layer", "callback": func() -> void: state.duplicate_layer(idx)},
		{"label": "Merge Down", "disabled": idx >= layers.size() - 1 or merge_locked, "callback": func() -> void: state.merge_layer_down(idx)},
		{"label": "Flip Horizontal", "disabled": layer_locked, "callback": func() -> void: state.flip_active_layer(true)},
		{"label": "Flip Vertical", "disabled": layer_locked, "callback": func() -> void: state.flip_active_layer(false)},
		{"type": "header", "label": "Shift Layer 1px"},
		{"type": "dpad", "disabled": layer_locked, "callback": func(dv: Vector2i) -> void: state.shift_active_layer(dv.x, dv.y)},
		{"type": "divider"},
		{"type": "danger", "label": "Delete Layer", "disabled": layers.size() <= 1, "callback": func() -> void: state.delete_layer(idx)},
	]
	ctx_menu.open_menu(anchor.get_global_rect().position, entries)

func _open_placed_slot_menu(anchor: Control, s_idx: int) -> void:
	var asset: Dictionary = state.get_active_asset()
	var placed: Array = asset.get("placed_slots", [])
	if s_idx < 0 or s_idx >= placed.size():
		return
	var sd: Dictionary = placed[s_idx]
	var st: String = str(sd.get("slot_type", ""))
	var iid: String = str(sd.get("item_id", ""))
	var cb_nudge: Callable = func(dv: Vector2i) -> void:
		state.push_undo()
		var w: int = int(asset.get("width", 32))
		var h: int = int(asset.get("height", 32))
		sd["x"] = clampi(int(sd.get("x", 0)) + dv.x, 0, w - 1)
		sd["y"] = clampi(int(sd.get("y", 0)) + dv.y, 0, h - 1)
		state.save_to_disk()
		_pixel_canvas.refresh_textures()
		_refresh_preview_texture()
		_sync_obj_bar()
		_rebuild_inspector()
	var cb_mirror: Callable = func() -> void:
		state.push_undo()
		sd["mirror_x"] = not bool(sd.get("mirror_x", false))
		state.save_to_disk()
		_queue_sync_all()
	var cb_z: Callable = func(v: String) -> void:
		state.push_undo()
		sd["z_order"] = v
		state.save_to_disk()
		_queue_sync_all()
	var cb_rotation: Callable = func(v: String) -> void:
		state.push_undo()
		sd["rotation"] = posmod(int(v), 4)
		state.save_to_disk()
		_queue_sync_all()
	var cb_animation_mode: Callable = func(v: String) -> void:
		state.push_undo()
		sd["animation_mode"] = v
		state.save_to_disk()
		_queue_sync_all()
	var cb_frame_offset: Callable = func(d: int) -> void:
		var component_asset: Dictionary = state.get_placed_slot_asset(asset, sd)
		var component_frame_count: int = maxi(1, (component_asset.get("frames", []) as Array).size())
		state.push_undo()
		sd["frame_offset"] = posmod(int(sd.get("frame_offset", 0)) + d, component_frame_count)
		state.save_to_disk()
		_queue_sync_all()
	var cb_visible: Callable = func() -> void:
		state.push_undo()
		sd["visible"] = not bool(sd.get("visible", true))
		state.save_to_disk()
		_queue_sync_all()
	var cb_remove: Callable = func() -> void:
		state.push_undo()
		placed.remove_at(s_idx)
		state.selected_placed_id = ""
		state.save_to_disk()
		_queue_sync_all()
	var cb_swap: Callable = func() -> void:
		slot_picker.open_swap_browser(st, func(new_iid: String) -> void:
			state.swap_placed_slot(s_idx, new_iid)
			_show_toast("Swapped %s." % st.capitalize())
		)
	var cb_duplicate: Callable = func() -> void:
		state.push_undo()
		var copy: Dictionary = sd.duplicate(true)
		copy["id"] = state.next_id("pl")
		copy["x"] = clampi(int(copy.get("x", 0)) + 2, 0, int(asset.get("width", 32)) - 1)
		placed.append(copy)
		state.selected_placed_id = str(copy["id"])
		state.save_to_disk()
		_queue_sync_all()
	var cb_link_bullet: Callable = func() -> void:
		slot_picker.open_bullet_linker("Link Bullet → %s" % str(state.find_library_item("gun", iid).get("name", "Gun")), func(new_bid: String) -> void:
			state.push_undo()
			sd["bullet_override_id"] = new_bid
			state.save_to_disk()
			_queue_sync_all()
		)
	var entries: Array = [
		{"type": "header", "label": "Placed %s" % st.capitalize()},
		{"type": "dpad", "callback": cb_nudge},
		{"type": "toggle", "label": "Visible", "value": bool(sd.get("visible", true)), "callback": cb_visible},
		{"type": "toggle", "label": "Mirror X Pair", "value": bool(sd.get("mirror_x", false)), "callback": cb_mirror},
		{"type": "segment", "label": "Rotation", "value": str(posmod(int(sd.get("rotation", 0)), 4)), "options": [
			{"label": "0°", "value": "0"},
			{"label": "90°", "value": "1"},
			{"label": "180°", "value": "2"},
			{"label": "270°", "value": "3"},
		], "callback": cb_rotation},
		{"type": "segment", "label": "Animation", "value": str(sd.get("animation_mode", "sync")), "options": [
			{"label": "Follow", "value": "sync"},
			{"label": "Hold", "value": "hold"},
			{"label": "Reverse", "value": "reverse"},
		], "callback": cb_animation_mode},
		{"type": "stepper", "label": "Frame Offset", "display": str(int(sd.get("frame_offset", 0))), "callback": cb_frame_offset},
		{"type": "segment", "value": str(sd.get("z_order", "front")), "options": [
			{"label": "Back", "value": "back"},
			{"label": "Front", "value": "front"},
		], "callback": cb_z},
		{"label": "Edit Sprite", "callback": func() -> void: state.begin_edit_library_item(st, iid)},
		{"label": "Swap Part", "callback": cb_swap},
		{"label": "Duplicate Slot", "callback": cb_duplicate},
		{"label": "Link Bullet", "disabled": st != "gun", "callback": cb_link_bullet},
		{"label": "Bake to Active Layer", "callback": func() -> void: state.bake_placed_slot(str(sd.get("id", "")))},
		{"type": "divider"},
		{"type": "danger", "label": "Remove Slot", "callback": cb_remove},
	]
	ctx_menu.open_menu(anchor.get_global_rect().position, entries)

func _open_canvas_context_menu(global_pos: Vector2) -> void:
	var cb_grid: Callable = func() -> void:
		state.show_grid = not state.show_grid
		_pixel_canvas.queue_redraw()
	var asset: Dictionary = state.get_active_asset()
	var cb_sym_x: Callable = func() -> void:
		state.toggle_active_symmetry("x")
	var entries: Array = [
		{"type": "header", "label": "Canvas Quick Actions"},
		{"label": "Reset Zoom / Fit", "callback": func() -> void: _pixel_canvas.fit_view()},
		{"type": "toggle", "label": "Grid", "value": state.show_grid, "callback": cb_grid},
		{"type": "toggle", "label": "Mirror X", "value": state.get_asset_symmetry(asset, "x"), "callback": cb_sym_x},
		{"label": "Open Radial Shortcuts", "callback": func() -> void: radial_modal.open_modal("tools")},
	]
	ctx_menu.open_menu(global_pos, entries)

# ---------- ACTION CALLBACKS ----------
func _on_undo() -> void:
	if state.undo():
		_show_toast("Undone")

func _on_redo() -> void:
	if state.redo():
		_show_toast("Redone")

func _on_pixels_modified() -> void:
	# Cel dictionaries are edited in place, so their content IDs do not change
	# while drawing. Invalidate cached views and refresh every frame that shares
	# the edited layer's cel content, without rebuilding the frame-strip controls.
	_frame_thumbnail_cache.clear()
	_asset_thumbnail_cache.clear()
	if _inspector_tab == "slots":
		_inspector_structure_signature = ""
		_rebuild_inspector()
	var asset: Dictionary = state.get_active_asset()
	var frames: Array = asset.get("frames", [])
	if _frame_thumbnails.size() != frames.size():
		_rebuild_frame_strip()
	else:
		var affected_frames: Array[int] = [state.active_frame_idx]
		var active_layer: Dictionary = state.get_active_layer_dict(asset)
		var layer_id: String = str(active_layer.get("id", ""))
		if not layer_id.is_empty():
			for shared_index in state.get_shared_cel_frame_indices(asset, state.active_frame_idx, layer_id):
				if not affected_frames.has(shared_index):
					affected_frames.append(shared_index)
		for frame_index in affected_frames:
			_refresh_frame_thumbnail(frame_index)
	_timeline_structure_signature = ""
	_rebuild_timeline()
	_undo_btn.disabled = not state.can_undo()
	_redo_btn.disabled = not state.can_redo()
	_refresh_preview_texture()

func _refresh_frame_thumbnail(frame_index: int) -> void:
	var asset: Dictionary = state.get_active_asset()
	var frames: Array = asset.get("frames", [])
	if frame_index < 0 or frame_index >= frames.size() or frame_index >= _frame_thumbnails.size():
		return
	var frame_data: Dictionary = frames[frame_index]
	var cache_key: String = _get_frame_thumbnail_cache_key(asset, frame_data)
	var frame_texture: Texture2D = _frame_thumbnail_cache.get(cache_key) as Texture2D
	if frame_texture == null:
		var frame_image: Image = state.render_asset_frame_image(asset, frame_index)
		if frame_image == null or frame_image.is_empty():
			return
		frame_texture = ImageTexture.create_from_image(frame_image)
		_frame_thumbnail_cache[cache_key] = frame_texture
	_frame_thumbnails[frame_index].texture = frame_texture

func _get_frame_thumbnail_cache_key(asset: Dictionary, frame_data: Dictionary) -> String:
	return _get_asset_thumbnail_cache_key(asset, frame_data, true)

func _get_asset_thumbnail_cache_key(asset: Dictionary, frame_data: Dictionary, include_slots: bool) -> String:
	var layer_signature: Array = []
	for layer_variant in asset.get("layers", []):
		var layer: Dictionary = layer_variant
		layer_signature.append([
			str(layer.get("id", "")),
			bool(layer.get("visible", true)),
			float(layer.get("opacity", 1.0)),
			str(layer.get("blend_mode", "normal"))
		])
	var slot_signature: int = hash(asset.get("placed_slots", [])) if include_slots else 0
	return "%s:%s:%d:%d:%d:%d:%d:%d:%d" % [
		str(asset.get("id", "")),
		str(frame_data.get("id", "")),
		int(asset.get("width", 32)),
		int(asset.get("height", 32)),
		hash(frame_data.get("cels", {})),
		hash(layer_signature),
		slot_signature,
		hash(frame_data.get("duration_ticks", 1)),
		1 if include_slots else 0
	]

func _get_cached_asset_thumbnail(asset: Dictionary, frame_idx: int, include_slots: bool = false) -> Texture2D:
	var frames: Array = asset.get("frames", [])
	if frames.is_empty():
		return null
	var safe_frame_idx: int = clampi(frame_idx, 0, frames.size() - 1)
	var frame_data: Dictionary = frames[safe_frame_idx]
	var cache_key: String = _get_asset_thumbnail_cache_key(asset, frame_data, include_slots)
	if _asset_thumbnail_cache.has(cache_key):
		return _asset_thumbnail_cache[cache_key] as Texture2D
	var frame_image: Image = state.render_asset_frame_image(asset, safe_frame_idx, include_slots)
	if frame_image == null or frame_image.is_empty():
		return null
	if _asset_thumbnail_cache.size() >= 128:
		_asset_thumbnail_cache.clear()
	var frame_texture: ImageTexture = ImageTexture.create_from_image(frame_image)
	_asset_thumbnail_cache[cache_key] = frame_texture
	return frame_texture

func _on_radial_tool_action(tool_id: String) -> void:
	match tool_id:
		"undo":
			_on_undo()
			return
		"redo":
			_on_redo()
			return
		"sym_x":
			state.toggle_active_symmetry("x")
			_show_toast("Mirror X: %s" % ("ON" if state.get_asset_symmetry(state.get_active_asset(), "x") else "OFF"))
			return
		"sym_y":
			state.toggle_active_symmetry("y")
			_show_toast("Mirror Y: %s" % ("ON" if state.get_asset_symmetry(state.get_active_asset(), "y") else "OFF"))
			return
		"grid":
			state.show_grid = not state.show_grid
			state.save_to_disk()
			_pixel_canvas.queue_redraw()
			_show_toast("Grid: %s" % ("ON" if state.show_grid else "OFF"))
			return
		"prev_frame", "next_frame":
			var frames: Array = state.get_active_asset().get("frames", [])
			if frames.size() > 1:
				var step: int = -1 if tool_id == "prev_frame" else 1
				_select_frame_for_edit(posmod(state.active_frame_idx + step, frames.size()))
			return
		"play_pause":
			_toggle_anim_play()
			return
	var valid_tools: Array = ["brush", "erase", "fill", "pick", "line", "rect", "rect_fill", "pan", "slot_move"]
	if not valid_tools.has(tool_id):
		return
	state.active_tool = tool_id
	_radial_tools.set_active_id(tool_id)
	_show_toast("Tool: %s" % tool_id.capitalize())

func _on_radial_palette_action(shortcut_value: String) -> void:
	if shortcut_value.begins_with("action:"):
		var action: String = shortcut_value.trim_prefix("action:")
		match action:
			"prev_color":
				_cycle_active_color(-1)
			"next_color":
				_cycle_active_color(1)
			"swap_color":
				if not state.last_active_color.is_empty():
					state.set_active_color(state.last_active_color)
					_radial_pal.set_active_id(state.active_color)
					_show_toast("Color: %s" % state.active_color.to_upper())
			_:
				_on_radial_tool_action(action)
		return
	if not shortcut_value.begins_with("#"):
		return
	state.set_active_color(shortcut_value)
	_radial_pal.set_active_id(shortcut_value)
	_show_toast("Color: %s" % shortcut_value.to_upper())

func _cycle_active_color(delta: int) -> void:
	if state.palette.is_empty():
		return
	var current_idx: int = state.palette.find(state.active_color)
	var next_idx: int = posmod(current_idx + delta, state.palette.size())
	var next_color: String = str(state.palette[next_idx])
	state.set_active_color(next_color)
	_radial_pal.set_active_id(next_color)
	_show_toast("Color: %s" % next_color.to_upper())

func _on_edit_slot_item(slot_type: String, item_id: String) -> void:
	state.begin_edit_library_item(slot_type, item_id)

func _on_place_slot_item(slot_type: String, item_id: String) -> void:
	state.place_slot_on_active_asset(slot_type, item_id)
	_inspector_tab = "slots"
	_rebuild_inspector()
	_show_toast("Placed %s! Drag or nudge in Slots." % slot_type.capitalize())

func _on_pick_edit_gun_bullet() -> void:
	var gun: Dictionary = state.get_active_asset()
	slot_picker.open_bullet_linker("Link Bullet → %s" % str(gun.get("name", "Gun")), func(new_bid: String) -> void:
		gun["bullet_id"] = new_bid
		state.save_to_disk()
		_queue_sync_all()
	)

func _on_template_loaded() -> void:
	_show_toast("Ship template loaded.")
	_queue_sync_all()

func _on_frame_strip_pressed(frame_index: int) -> void:
	_select_frame_for_edit(frame_index)

func _select_frame_for_edit(frame_index: int) -> void:
	var asset: Dictionary = state.get_active_asset()
	var frames: Array = asset.get("frames", [])
	if frames.is_empty():
		return
	var selected_index: int = clampi(frame_index, 0, frames.size() - 1)
	_anim_playing = false
	_anim_accum = 0.0
	_preview_frame = selected_index
	_preview_accum = 0.0
	_preview_direction = 1
	_preview_finished = false
	state.set_active_frame(selected_index)
	_rebuild_inspector()
	_pixel_canvas.refresh_textures()
	_refresh_preview_texture()
	_update_frame_strip_selection()
	if state.active_frame_idx >= 0 and state.active_frame_idx < _frame_buttons.size():
		_frame_scroll.call_deferred("ensure_control_visible", _frame_buttons[state.active_frame_idx])

func _toggle_anim_play() -> void:
	_anim_playing = not _anim_playing
	# Start each playback session on a clean frame boundary; a leftover
	# accumulator can otherwise skip the first frame after resuming.
	_anim_accum = 0.0
	if _anim_playing:
		_anim_direction = 1
	else:
		state.save_to_disk()
	_update_frame_strip_playback_button()

func _open_selected_component_edit_menu(anchor: Control) -> void:
	var placed_id: String = str(state.selected_placed_id)
	if placed_id.is_empty():
		return
	var menu: PopupMenu = PopupMenu.new()
	add_child(menu)
	menu.add_item("Edit shared component", 0)
	menu.add_item("Make unique and edit this instance", 1)
	menu.id_pressed.connect(func(choice: int) -> void:
		var edited: Dictionary = state.begin_edit_placed_slot(placed_id, choice == 1)
		if edited.is_empty():
			_show_toast("Could not open this component for editing.")
		else:
			_show_toast("Editing %s in ship context." % str(edited.get("name", "component")))
		menu.queue_free()
	)
	menu.popup(Rect2i(Vector2i(anchor.get_global_rect().position), Vector2i.ZERO))

func _sync_obj_bar() -> void:
	if _obj_bar == null:
		return
	var sel_id: String = str(state.selected_placed_id)
	if sel_id.is_empty():
		_obj_bar.visible = false
		return
	var asset: Dictionary = state.get_active_asset()
	var sd: Dictionary = state.get_placed_slot(asset, sel_id)
	if sd.is_empty():
		_obj_bar.visible = false
		return
	var st: String = str(sd.get("slot_type", ""))
	var item: Dictionary = state.get_placed_slot_asset(asset, sd)
	var variant_mark: String = " • Variant" if sd.has("asset_override") else ""
	_obj_bar_lbl.text = "%s%s (%d,%d)" % [str(item.get("name", st.capitalize())), variant_mark, int(sd.get("x", 0)), int(sd.get("y", 0))]
	_obj_bar.visible = true

func _nudge_selected_slot(dv: Vector2i) -> void:
	var asset: Dictionary = state.get_active_asset()
	var sd: Dictionary = state.get_placed_slot(asset, str(state.selected_placed_id))
	if sd.is_empty():
		return
	var w: int = int(asset.get("width", 32))
	var h: int = int(asset.get("height", 32))
	state.push_undo()
	sd["x"] = clampi(int(sd.get("x", 0)) + dv.x, 0, w - 1)
	sd["y"] = clampi(int(sd.get("y", 0)) + dv.y, 0, h - 1)
	state.save_to_disk()
	_pixel_canvas.refresh_textures()
	_refresh_preview_texture()
	_sync_obj_bar()
	_rebuild_inspector()

func _refresh_preview_texture() -> void:
	var asset: Dictionary = state.get_active_asset()
	var preview_asset: Dictionary = asset
	var preview_frame: int = state.active_frame_idx
	var show_ship_context: bool = false
	if state.is_editing_slot() and state.editing_slot.has("placed_id"):
		var return_profile: String = str(state.editing_slot.get("return_profile", "ship"))
		var ship_asset: Dictionary = state.profiles.get(return_profile, {})
		if not ship_asset.is_empty():
			preview_asset = ship_asset
			preview_frame = int(ship_asset.get("frame_idx", 0))
			show_ship_context = true
	if _preview_toggle_btn != null:
		var arrow: String = "▸" if _preview_collapsed else "▾"
		_preview_toggle_btn.text = ("SHIP " + arrow) if show_ship_context else "%dx%d %s" % [int(asset.get("width", 32)), int(asset.get("height", 32)), arrow]
	if _preview_collapsed:
		return
	var frames: Array = preview_asset.get("frames", [])
	var fi: int = posmod(preview_frame, maxi(1, frames.size()))
	if not show_ship_context and frames.size() > 1:
		fi = posmod(_preview_frame, frames.size())
	_preview_tex.texture = _get_cached_asset_thumbnail(preview_asset, fi, true)

func _show_toast(msg: String) -> void:
	_toast_lbl.text = msg
	_toast_panel.visible = true
	_toast_timer = 1.9
