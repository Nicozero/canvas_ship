extends Control
## First Editor v2 workspace shell. Controls are created once; only timeline structure
## rebuilds when stable frame/layer IDs change. Document pixels rerender only on frame changes
## or explicit command completion, not on zoom, pan, or tool selection.

signal document_changed

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")
const AssetCompositorScript = preload("res://editor_v2/services/asset_compositor.gd")
const ProjectCompositorScript = preload("res://editor_v2/services/project_compositor.gd")
const CanvasInputControllerScript = preload("res://editor_v2/input/canvas_input_controller.gd")
const CanvasGridOverlayScript = preload("res://editor_v2/views/canvas_grid_overlay.gd")
const AddFrameCommandScript = preload("res://editor_v2/commands/add_frame_command.gd")
const AddLayerCommandScript = preload("res://editor_v2/commands/add_layer_command.gd")
const MakeCelUniqueCommandScript = preload("res://editor_v2/commands/make_cel_unique_command.gd")
const SetLayerFlagCommandScript = preload("res://editor_v2/commands/set_layer_flag_command.gd")
const SetLayerPropertyCommandScript = preload("res://editor_v2/commands/set_layer_property_command.gd")
const SetMountedComponentPositionCommandScript = preload("res://editor_v2/commands/set_mounted_component_position_command.gd")
const SetMountedComponentOverrideCommandScript = preload("res://editor_v2/commands/set_mounted_component_override_command.gd")
const SetMountedComponentTransformCommandScript = preload("res://editor_v2/commands/set_mounted_component_transform_command.gd")
const SetMountedComponentPlaybackCommandScript = preload("res://editor_v2/commands/set_mounted_component_playback_command.gd")
const RemoveFrameCommandScript = preload("res://editor_v2/commands/remove_frame_command.gd")
const RemoveLayerCommandScript = preload("res://editor_v2/commands/remove_layer_command.gd")
const MoveFrameCommandScript = preload("res://editor_v2/commands/move_frame_command.gd")
const MoveLayerCommandScript = preload("res://editor_v2/commands/move_layer_command.gd")
const DuplicateFrameCommandScript = preload("res://editor_v2/commands/duplicate_frame_command.gd")
const SetFrameDurationCommandScript = preload("res://editor_v2/commands/set_frame_duration_command.gd")

const TOOL_DEFINITIONS: Array[Dictionary] = [
	{"id": "brush", "label": "Draw"},
	{"id": "erase", "label": "Erase"},
	{"id": "fill", "label": "Fill"},
	{"id": "pick", "label": "Pick"},
	{"id": "hand", "label": "Hand"},
]

var session: RefCounted
var history: RefCounted
var _compositor: RefCounted = AssetCompositorScript.new()
var _project_compositor: RefCounted = ProjectCompositorScript.new()
var _canvas_input: RefCounted = CanvasInputControllerScript.new()

var _root_vbox: VBoxContainer
var _header_panel: PanelContainer
var _header_row: HBoxContainer
var _toolbar_panel: PanelContainer
var _toolbar_scroll: ScrollContainer
var _toolbar_row: HBoxContainer
var _workspace: BoxContainer
var _canvas_panel: PanelContainer
var _canvas_viewport: Control
var _canvas_grid_overlay: Control
var _side_panel: PanelContainer
var _side_scroll: ScrollContainer
var _timeline_panel: PanelContainer
var _timeline_heading: HBoxContainer
var _frame_scroll: ScrollContainer
var _compact_controls_in_toolbar: bool = false
var _compact_header_controls_in_toolbar: bool = false
var _canvas_texture: TextureRect
var _onion_previous_texture: TextureRect
var _onion_next_texture: TextureRect
var _canvas_placeholder: Label
var _status_label: Label
var _frame_row: HBoxContainer
var _duration_spinbox: SpinBox
var _onion_skin_button: Button
var _play_button: Button
var _timeline_title_label: Label
var _zoom_out_button: Button
var _zoom_in_button: Button
var _zoom_fit_button: Button
var _zoom_label: Label
var _grid_button: Button
var _updating_duration_spin: bool = false
var _playback_elapsed_seconds: float = 0.0
var _playback_cycle_duration: float = 0.0
var _frame_texture_cache: Dictionary = {}
var _mounted_component_list: VBoxContainer
var _mounted_component_empty_label: Label
var _mounted_component_inspector: VBoxContainer
var _mounted_component_context_label: Label
var _mounted_component_x_spinbox: SpinBox
var _mounted_component_y_spinbox: SpinBox
var _mounted_component_override_button: Button
var _mounted_component_rotation_option: OptionButton
var _mounted_component_mirror_button: CheckButton
var _mounted_component_z_order_option: OptionButton
var _mounted_component_animation_option: OptionButton
var _mounted_component_frame_offset_spinbox: SpinBox
var _updating_mounted_component_inspector: bool = false
var _mounted_component_signature: String = ""
var _mounted_component_buttons: Dictionary = {}
var _layer_list: VBoxContainer
var _layer_name_edit: LineEdit
var _layer_opacity_spinbox: SpinBox
var _layer_blend_option: OptionButton
var _updating_layer_properties: bool = false
var _layer_name_edit_target_id: String = ""
var _undo_button: Button
var _redo_button: Button
var _add_frame_button: Button
var _add_layer_button: Button
var _make_unique_button: Button
var _export_button: Button
var _project_menu_button: MenuButton
var _color_picker_button: ColorPickerButton
var _profile_label: Label
var _project_repository: RefCounted
var _project_adapter: RefCounted
var _asset_normalizer: Callable
var _id_sequence: int = 0

var _tool_buttons: Dictionary = {}
var _frame_buttons: Dictionary = {}
var _frame_menu_buttons: Dictionary = {}
var _layer_buttons: Dictionary = {}
var _layer_menu_buttons: Dictionary = {}
var _layer_visibility_buttons: Dictionary = {}
var _layer_lock_buttons: Dictionary = {}
var _frame_signature: String = ""
var _layer_signature: String = ""
var _last_render_key: String = ""
var _pending_frame_start_usec: int = 0
var _last_input_to_frame_post_draw_usec: int = -1
var _session_changed_callable: Callable


func _ready() -> void:
	theme = ThemeFactory.make_app_theme()
	_build_ui()
	resized.connect(_apply_responsive_layout)
	_apply_responsive_layout()


func bind(editor_session: RefCounted, command_history: RefCounted) -> bool:
	if editor_session == null or editor_session.call("get_active_asset") == null:
		return false
	if session != null and _session_changed_callable.is_valid() and session.is_connected("changed", _session_changed_callable):
		session.disconnect("changed", _session_changed_callable)
	session = editor_session
	history = command_history
	_canvas_input.bind(session, history)
	_session_changed_callable = Callable(self, "_on_session_changed")
	session.connect("changed", _session_changed_callable)
	_refresh_ui(true)
	var brush_button: Button = get_tool_button("brush")
	if brush_button != null:
		brush_button.grab_focus()
	return true


func refresh_document() -> void:
	_refresh_ui(true)


## Injects persistence services at the composition boundary; the editor view never owns legacy normalization.
func configure_project_persistence(repository: RefCounted, adapter: RefCounted, normalize_asset: Callable) -> bool:
	if repository == null or adapter == null or not normalize_asset.is_valid():
		return false
	_project_repository = repository
	_project_adapter = adapter
	_asset_normalizer = normalize_asset
	_project_menu_button.disabled = false
	return true


func get_default_project_path() -> String:
	return "user://projects/dankyanz_project.json"


## Saves the current ProjectDocument through the injected repository and DTO adapter.
func save_project_to_path(path: String) -> Dictionary:
	if session == null or _project_repository == null or _project_adapter == null:
		return {"ok": false, "error": "Project persistence is not configured."}
	var project: RefCounted = session.get("project") as RefCounted
	var result: Dictionary = _project_repository.call("save_project", path, project, _project_adapter)
	_set_project_status("SAVED", path, result)
	return result


## Loads a fresh project graph and clears history so commands cannot target the replaced document.
func load_project_from_path(path: String) -> Dictionary:
	if session == null or _project_repository == null or _project_adapter == null or not _asset_normalizer.is_valid():
		return {"ok": false, "error": "Project persistence is not configured."}
	var result: Dictionary = _project_repository.call("load_project", path, _project_adapter, _asset_normalizer)
	if not bool(result.get("ok", false)):
		_set_project_status("OPEN FAILED", path, result)
		return result
	var loaded_project: RefCounted = result.get("project") as RefCounted
	_last_render_key = ""
	_frame_texture_cache.clear()
	if loaded_project == null or not bool(session.call("bind_project", loaded_project)):
		result["ok"] = false
		result["error"] = "Loaded project could not be bound to the editor session."
		_set_project_status("OPEN FAILED", path, result)
		return result
	if history != null:
		history.call("clear")
	_canvas_input.bind(session, history)
	_refresh_ui(false)
	_set_project_status("OPENED", path, result)
	document_changed.emit()
	return result


func get_undo_button() -> Button:
	return _undo_button


func get_redo_button() -> Button:
	return _redo_button


func get_add_frame_button() -> Button:
	return _add_frame_button


func get_add_layer_button() -> Button:
	return _add_layer_button


func get_make_unique_button() -> Button:
	return _make_unique_button


func get_export_button() -> Button:
	return _export_button


func get_project_menu_button() -> MenuButton:
	return _project_menu_button


func get_color_picker_button() -> ColorPickerButton:
	return _color_picker_button


func get_tool_button(tool_id: String) -> Button:
	return _tool_buttons.get(tool_id) as Button


func get_frame_button(frame_id: String) -> Button:
	return _frame_buttons.get(frame_id) as Button


func get_frame_menu_button(frame_id: String) -> MenuButton:
	return _frame_menu_buttons.get(frame_id) as MenuButton


func get_frame_duration_spinbox() -> SpinBox:
	return _duration_spinbox


func get_onion_skin_button() -> Button:
	return _onion_skin_button


func get_play_button() -> Button:
	return _play_button


func get_onion_previous_texture() -> TextureRect:
	return _onion_previous_texture


func get_onion_next_texture() -> TextureRect:
	return _onion_next_texture


func get_layer_button(layer_id: String) -> Button:
	return _layer_buttons.get(layer_id) as Button


func get_mounted_component_button(instance_id: String) -> Button:
	return _mounted_component_buttons.get(instance_id) as Button


func get_project_compositor() -> RefCounted:
	return _project_compositor


func get_layer_menu_button(layer_id: String) -> MenuButton:
	return _layer_menu_buttons.get(layer_id) as MenuButton


func get_layer_visibility_button(layer_id: String) -> Button:
	return _layer_visibility_buttons.get(layer_id) as Button


func get_layer_lock_button(layer_id: String) -> Button:
	return _layer_lock_buttons.get(layer_id) as Button


func get_layer_name_edit() -> LineEdit:
	return _layer_name_edit


func get_layer_opacity_spinbox() -> SpinBox:
	return _layer_opacity_spinbox


func get_layer_blend_option() -> OptionButton:
	return _layer_blend_option


func get_workspace() -> BoxContainer:
	return _workspace


func get_canvas_panel() -> PanelContainer:
	return _canvas_panel


## Exposes the canvas Control for focused input tests and accessibility tooling.
func get_canvas_control() -> Control:
	return _canvas_viewport


func get_canvas_texture() -> TextureRect:
	return _canvas_texture


func get_canvas_grid_overlay() -> Control:
	return _canvas_grid_overlay


func get_zoom_in_button() -> Button:
	return _zoom_in_button


func get_zoom_out_button() -> Button:
	return _zoom_out_button


func get_zoom_fit_button() -> Button:
	return _zoom_fit_button


func get_grid_button() -> Button:
	return _grid_button


func get_canvas_input_metrics() -> Dictionary:
	var metrics: Dictionary = _canvas_input.get_metrics()
	metrics["input_to_frame_post_draw_usec"] = _last_input_to_frame_post_draw_usec
	metrics["frame_measurement_pending"] = _pending_frame_start_usec > 0
	return metrics


func get_side_panel() -> PanelContainer:
	return _side_panel


func get_timeline_panel() -> PanelContainer:
	return _timeline_panel


func get_header_panel() -> PanelContainer:
	return _header_panel

func get_header_row() -> Control:
	return _header_row


func get_toolbar_panel() -> PanelContainer:
	return _toolbar_panel

func get_side_scroll() -> ScrollContainer:
	return _side_scroll


func get_timeline_heading() -> Control:
	return _timeline_heading


func get_toolbar_row() -> Control:
	return _toolbar_row

func get_toolbar_scroll() -> ScrollContainer:
	return _toolbar_scroll


func get_frame_scroll() -> ScrollContainer:
	return _frame_scroll


func _build_ui() -> void:
	var background: ColorRect = ColorRect.new()
	background.color = ThemeFactory.BG_ROOT
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	add_child(margin)

	_root_vbox = VBoxContainer.new()
	_root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root_vbox.add_theme_constant_override("separation", 6)
	margin.add_child(_root_vbox)

	_build_header()
	_build_toolbar()
	_build_workspace()
	_build_timeline()


func _build_header() -> void:
	_header_panel = PanelContainer.new()
	_header_panel.custom_minimum_size = Vector2(0, 54)
	ThemeFactory.style_panel(_header_panel, ThemeFactory.BG_PANEL)
	_root_vbox.add_child(_header_panel)

	_header_row = HBoxContainer.new()
	_header_row.add_theme_constant_override("separation", 6)
	_header_panel.add_child(_header_row)
	_profile_label = ThemeFactory.make_label("DANKYANZ / EDITOR V2", 15, ThemeFactory.ACCENT)
	_profile_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_row.add_child(_profile_label)

	_undo_button = _make_button("Undo", Vector2(68, 44))
	_undo_button.pressed.connect(_on_undo_pressed)
	_header_row.add_child(_undo_button)
	_redo_button = _make_button("Redo", Vector2(68, 44))
	_redo_button.pressed.connect(_on_redo_pressed)
	_header_row.add_child(_redo_button)
	_export_button = _make_button("Export", Vector2(82, 44))
	_export_button.pressed.connect(_on_export_pressed)
	_header_row.add_child(_export_button)
	_project_menu_button = MenuButton.new()
	_project_menu_button.text = "File"
	_project_menu_button.custom_minimum_size = Vector2(54, 44)
	_project_menu_button.focus_mode = Control.FOCUS_ALL
	_project_menu_button.disabled = true
	_project_menu_button.get_popup().add_item("Save Project", 1)
	_project_menu_button.get_popup().add_item("Open Project", 2)
	_project_menu_button.get_popup().id_pressed.connect(_on_project_menu_item_pressed)
	ThemeFactory.style_button(_project_menu_button, false, ThemeFactory.ACCENT, 12, 8, 4)
	_header_row.add_child(_project_menu_button)


func _build_toolbar() -> void:
	_toolbar_panel = PanelContainer.new()
	_toolbar_panel.custom_minimum_size = Vector2(0, 50)
	ThemeFactory.style_panel(_toolbar_panel, ThemeFactory.BG_PANEL)
	_root_vbox.add_child(_toolbar_panel)

	_toolbar_scroll = ScrollContainer.new()
	_toolbar_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_toolbar_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_toolbar_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_toolbar_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_toolbar_panel.add_child(_toolbar_scroll)
	_toolbar_row = HBoxContainer.new()
	_toolbar_row.add_theme_constant_override("separation", 5)
	_toolbar_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_toolbar_scroll.add_child(_toolbar_row)
	for definition in TOOL_DEFINITIONS:
		var tool_id: String = str(definition["id"])
		var button: Button = _make_button(str(definition["label"]), Vector2(76, 44))
		button.toggle_mode = true
		button.pressed.connect(_on_tool_pressed.bind(tool_id))
		_toolbar_row.add_child(button)
		_tool_buttons[tool_id] = button
	_color_picker_button = ColorPickerButton.new()
	_color_picker_button.color = Color("#ffffff")
	_color_picker_button.custom_minimum_size = Vector2(48, 44)
	_color_picker_button.tooltip_text = "Active drawing color"
	_color_picker_button.focus_mode = Control.FOCUS_ALL
	_color_picker_button.color_changed.connect(_on_color_picker_changed)
	_toolbar_row.add_child(_color_picker_button)


func _build_workspace() -> void:
	_workspace = BoxContainer.new()
	_workspace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_workspace.add_theme_constant_override("separation", 6)
	_root_vbox.add_child(_workspace)

	_canvas_panel = PanelContainer.new()
	_canvas_panel.custom_minimum_size = Vector2(180, 180)
	_canvas_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ThemeFactory.style_panel(_canvas_panel, ThemeFactory.BG_INPUT, ThemeFactory.BORDER_BRIGHT)
	_workspace.add_child(_canvas_panel)

	var canvas_column: VBoxContainer = VBoxContainer.new()
	canvas_column.add_theme_constant_override("separation", 4)
	_canvas_panel.add_child(canvas_column)
	var canvas_heading: HBoxContainer = HBoxContainer.new()
	canvas_heading.add_theme_constant_override("separation", 4)
	canvas_column.add_child(canvas_heading)
	var canvas_title: Label = ThemeFactory.make_label("CANVAS", 12, ThemeFactory.TEXT_DIM)
	canvas_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas_heading.add_child(canvas_title)
	_zoom_out_button = _make_button("−", Vector2(40, 40))
	_zoom_out_button.tooltip_text = "Zoom out"
	_zoom_out_button.pressed.connect(_on_zoom_out_pressed)
	canvas_heading.add_child(_zoom_out_button)
	_zoom_label = ThemeFactory.make_label("100%", 11, ThemeFactory.TEXT_DIM)
	_zoom_label.custom_minimum_size = Vector2(44, 40)
	_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zoom_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	canvas_heading.add_child(_zoom_label)
	_zoom_in_button = _make_button("+", Vector2(40, 40))
	_zoom_in_button.tooltip_text = "Zoom in"
	_zoom_in_button.pressed.connect(_on_zoom_in_pressed)
	canvas_heading.add_child(_zoom_in_button)
	_zoom_fit_button = _make_button("Fit", Vector2(44, 40))
	_zoom_fit_button.tooltip_text = "Fit canvas and reset pan"
	_zoom_fit_button.pressed.connect(_on_zoom_fit_pressed)
	canvas_heading.add_child(_zoom_fit_button)
	_grid_button = _make_button("Grid", Vector2(48, 40))
	_grid_button.toggle_mode = true
	_grid_button.tooltip_text = "Show pixel grid at high zoom"
	_grid_button.pressed.connect(_on_grid_pressed)
	canvas_heading.add_child(_grid_button)

	_canvas_viewport = Control.new()
	_canvas_viewport.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas_viewport.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_canvas_viewport.clip_contents = true
	_canvas_viewport.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas_viewport.gui_input.connect(_on_canvas_gui_input)
	_canvas_viewport.resized.connect(_apply_canvas_transform)
	canvas_column.add_child(_canvas_viewport)

	_onion_previous_texture = _make_onion_texture(Color(1.0, 0.25, 0.25, 0.28))
	_canvas_viewport.add_child(_onion_previous_texture)
	_onion_next_texture = _make_onion_texture(Color(0.25, 0.55, 1.0, 0.28))
	_canvas_viewport.add_child(_onion_next_texture)
	_canvas_texture = TextureRect.new()
	_canvas_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_canvas_texture.stretch_mode = TextureRect.STRETCH_SCALE
	_canvas_texture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_canvas_texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas_viewport.add_child(_canvas_texture)
	_canvas_grid_overlay = CanvasGridOverlayScript.new()
	_canvas_grid_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas_viewport.add_child(_canvas_grid_overlay)
	_canvas_input.stroke_committed.connect(_on_canvas_stroke_committed)
	_canvas_placeholder = ThemeFactory.make_label("CREATE OR OPEN A SHIP", 14, ThemeFactory.TEXT_MUTED)
	_canvas_placeholder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas_placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_canvas_placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_canvas_placeholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas_viewport.add_child(_canvas_placeholder)

	_side_panel = PanelContainer.new()
	_side_panel.custom_minimum_size = Vector2(224, 180)
	_side_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ThemeFactory.style_panel(_side_panel, ThemeFactory.BG_PANEL)
	_workspace.add_child(_side_panel)

	# The side panel content can exceed the available height on compact devices.
	# A plain Control viewport prevents the scroll content's minimum size from
	# propagating back into the workspace and forcing the canvas off-screen.
	var side_viewport: Control = Control.new()
	side_viewport.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_viewport.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_viewport.clip_contents = true
	_side_panel.add_child(side_viewport)
	_side_scroll = ScrollContainer.new()
	_side_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_side_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	side_viewport.add_child(_side_scroll)
	var side_column: VBoxContainer = VBoxContainer.new()
	side_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_column.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	side_column.add_theme_constant_override("separation", 6)
	_side_scroll.add_child(side_column)

	var mounted_heading: HBoxContainer = HBoxContainer.new()
	mounted_heading.add_theme_constant_override("separation", 4)
	side_column.add_child(mounted_heading)
	var mounted_title: Label = ThemeFactory.make_label("MOUNTED COMPONENTS", 12, ThemeFactory.TEXT_DIM)
	mounted_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mounted_heading.add_child(mounted_title)
	_mounted_component_list = VBoxContainer.new()
	_mounted_component_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mounted_component_list.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_mounted_component_list.add_theme_constant_override("separation", 4)
	side_column.add_child(_mounted_component_list)
	_mounted_component_empty_label = ThemeFactory.make_label("No mounted components", 11, ThemeFactory.TEXT_MUTED)
	_mounted_component_list.add_child(_mounted_component_empty_label)
	_mounted_component_inspector = VBoxContainer.new()
	_mounted_component_inspector.add_theme_constant_override("separation", 4)
	_mounted_component_inspector.visible = false
	side_column.add_child(_mounted_component_inspector)
	var component_inspector_title: Label = ThemeFactory.make_label("COMPONENT ANCHOR", 11, ThemeFactory.TEXT_DIM)
	_mounted_component_inspector.add_child(component_inspector_title)
	_mounted_component_context_label = ThemeFactory.make_label("SHARED LIBRARY", 10, ThemeFactory.TEXT_MUTED)
	_mounted_component_inspector.add_child(_mounted_component_context_label)
	var component_x_row: HBoxContainer = HBoxContainer.new()
	component_x_row.add_theme_constant_override("separation", 6)
	_mounted_component_inspector.add_child(component_x_row)
	var component_x_label: Label = ThemeFactory.make_label("X", 10, ThemeFactory.TEXT_MUTED)
	component_x_label.custom_minimum_size = Vector2(32, 40)
	component_x_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	component_x_row.add_child(component_x_label)
	_mounted_component_x_spinbox = SpinBox.new()
	_mounted_component_x_spinbox.min_value = -4096.0
	_mounted_component_x_spinbox.max_value = 4096.0
	_mounted_component_x_spinbox.step = 1.0
	_mounted_component_x_spinbox.custom_minimum_size = Vector2(0, 40)
	_mounted_component_x_spinbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mounted_component_x_spinbox.focus_mode = Control.FOCUS_ALL
	_mounted_component_x_spinbox.value_changed.connect(_on_mounted_component_x_changed)
	component_x_row.add_child(_mounted_component_x_spinbox)
	var component_y_row: HBoxContainer = HBoxContainer.new()
	component_y_row.add_theme_constant_override("separation", 6)
	_mounted_component_inspector.add_child(component_y_row)
	var component_y_label: Label = ThemeFactory.make_label("Y", 10, ThemeFactory.TEXT_MUTED)
	component_y_label.custom_minimum_size = Vector2(32, 40)
	component_y_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	component_y_row.add_child(component_y_label)
	_mounted_component_y_spinbox = SpinBox.new()
	_mounted_component_y_spinbox.min_value = -4096.0
	_mounted_component_y_spinbox.max_value = 4096.0
	_mounted_component_y_spinbox.step = 1.0
	_mounted_component_y_spinbox.custom_minimum_size = Vector2(0, 40)
	_mounted_component_y_spinbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mounted_component_y_spinbox.focus_mode = Control.FOCUS_ALL
	_mounted_component_y_spinbox.value_changed.connect(_on_mounted_component_y_changed)
	component_y_row.add_child(_mounted_component_y_spinbox)
	_mounted_component_override_button = _make_button("Make Unique", Vector2(0, 44))
	_mounted_component_override_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mounted_component_override_button.pressed.connect(_on_mounted_component_override_pressed)
	_mounted_component_inspector.add_child(_mounted_component_override_button)

	var transform_heading: Label = ThemeFactory.make_label("TRANSFORM", 10, ThemeFactory.TEXT_DIM)
	_mounted_component_inspector.add_child(transform_heading)
	var rotation_row: HBoxContainer = HBoxContainer.new()
	rotation_row.add_theme_constant_override("separation", 6)
	_mounted_component_inspector.add_child(rotation_row)
	var rotation_label: Label = ThemeFactory.make_label("ROTATION", 10, ThemeFactory.TEXT_MUTED)
	rotation_label.custom_minimum_size = Vector2(56, 44)
	rotation_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rotation_row.add_child(rotation_label)
	_mounted_component_rotation_option = OptionButton.new()
	_mounted_component_rotation_option.custom_minimum_size = Vector2(0, 44)
	_mounted_component_rotation_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mounted_component_rotation_option.focus_mode = Control.FOCUS_ALL
	for rotation_degrees in [0, 90, 180, 270]:
		_mounted_component_rotation_option.add_item("%d°" % rotation_degrees)
		_mounted_component_rotation_option.set_item_metadata(
			_mounted_component_rotation_option.item_count - 1,
			int(rotation_degrees / 90)
		)
	_mounted_component_rotation_option.item_selected.connect(_on_mounted_component_rotation_selected)
	rotation_row.add_child(_mounted_component_rotation_option)

	var mirror_row: HBoxContainer = HBoxContainer.new()
	mirror_row.add_theme_constant_override("separation", 6)
	_mounted_component_inspector.add_child(mirror_row)
	_mounted_component_mirror_button = CheckButton.new()
	_mounted_component_mirror_button.text = "Mirror Pair"
	_mounted_component_mirror_button.custom_minimum_size = Vector2(0, 44)
	_mounted_component_mirror_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mounted_component_mirror_button.toggled.connect(_on_mounted_component_mirror_toggled)
	mirror_row.add_child(_mounted_component_mirror_button)

	var z_order_row: HBoxContainer = HBoxContainer.new()
	z_order_row.add_theme_constant_override("separation", 6)
	_mounted_component_inspector.add_child(z_order_row)
	var z_order_label: Label = ThemeFactory.make_label("DRAW ORDER", 10, ThemeFactory.TEXT_MUTED)
	z_order_label.custom_minimum_size = Vector2(56, 44)
	z_order_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	z_order_row.add_child(z_order_label)
	_mounted_component_z_order_option = OptionButton.new()
	_mounted_component_z_order_option.custom_minimum_size = Vector2(0, 44)
	_mounted_component_z_order_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mounted_component_z_order_option.focus_mode = Control.FOCUS_ALL
	_mounted_component_z_order_option.add_item("Behind")
	_mounted_component_z_order_option.set_item_metadata(0, "back")
	_mounted_component_z_order_option.add_item("Front")
	_mounted_component_z_order_option.set_item_metadata(1, "front")
	_mounted_component_z_order_option.item_selected.connect(_on_mounted_component_z_order_selected)
	z_order_row.add_child(_mounted_component_z_order_option)

	var playback_heading: Label = ThemeFactory.make_label("ANIMATION MAPPING", 10, ThemeFactory.TEXT_DIM)
	_mounted_component_inspector.add_child(playback_heading)
	var animation_row: HBoxContainer = HBoxContainer.new()
	animation_row.add_theme_constant_override("separation", 6)
	_mounted_component_inspector.add_child(animation_row)
	var animation_label: Label = ThemeFactory.make_label("MODE", 10, ThemeFactory.TEXT_MUTED)
	animation_label.custom_minimum_size = Vector2(56, 44)
	animation_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	animation_row.add_child(animation_label)
	_mounted_component_animation_option = OptionButton.new()
	_mounted_component_animation_option.custom_minimum_size = Vector2(0, 44)
	_mounted_component_animation_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mounted_component_animation_option.focus_mode = Control.FOCUS_ALL
	_mounted_component_animation_option.add_item("Follow")
	_mounted_component_animation_option.set_item_metadata(0, "sync")
	_mounted_component_animation_option.add_item("Hold")
	_mounted_component_animation_option.set_item_metadata(1, "hold")
	_mounted_component_animation_option.add_item("Reverse")
	_mounted_component_animation_option.set_item_metadata(2, "reverse")
	_mounted_component_animation_option.item_selected.connect(_on_mounted_component_animation_selected)
	animation_row.add_child(_mounted_component_animation_option)

	var offset_row: HBoxContainer = HBoxContainer.new()
	offset_row.add_theme_constant_override("separation", 6)
	_mounted_component_inspector.add_child(offset_row)
	var offset_label: Label = ThemeFactory.make_label("FRAME OFFSET", 10, ThemeFactory.TEXT_MUTED)
	offset_label.custom_minimum_size = Vector2(56, 44)
	offset_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	offset_row.add_child(offset_label)
	_mounted_component_frame_offset_spinbox = SpinBox.new()
	_mounted_component_frame_offset_spinbox.min_value = -4096.0
	_mounted_component_frame_offset_spinbox.max_value = 4096.0
	_mounted_component_frame_offset_spinbox.step = 1.0
	_mounted_component_frame_offset_spinbox.custom_minimum_size = Vector2(0, 40)
	_mounted_component_frame_offset_spinbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mounted_component_frame_offset_spinbox.focus_mode = Control.FOCUS_ALL
	_mounted_component_frame_offset_spinbox.value_changed.connect(_on_mounted_component_frame_offset_changed)
	offset_row.add_child(_mounted_component_frame_offset_spinbox)

	var mounted_separator: HSeparator = HSeparator.new()
	side_column.add_child(mounted_separator)
	var layer_heading: HBoxContainer = HBoxContainer.new()
	layer_heading.add_theme_constant_override("separation", 4)
	side_column.add_child(layer_heading)
	var side_title: Label = ThemeFactory.make_label("LAYERS", 12, ThemeFactory.TEXT_DIM)
	side_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layer_heading.add_child(side_title)
	_add_layer_button = _make_button("+ Layer", Vector2(76, 44))
	_add_layer_button.pressed.connect(_on_add_layer_pressed)
	layer_heading.add_child(_add_layer_button)
	_make_unique_button = _make_button("Unique", Vector2(68, 44))
	_make_unique_button.tooltip_text = "Make selected cel unique"
	_make_unique_button.pressed.connect(_on_make_unique_pressed)
	layer_heading.add_child(_make_unique_button)
	_layer_list = VBoxContainer.new()
	_layer_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_layer_list.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_layer_list.add_theme_constant_override("separation", 4)
	side_column.add_child(_layer_list)

	var inspector_separator: HSeparator = HSeparator.new()
	side_column.add_child(inspector_separator)
	var inspector_column: VBoxContainer = VBoxContainer.new()
	inspector_column.add_theme_constant_override("separation", 4)
	side_column.add_child(inspector_column)
	var inspector_title: Label = ThemeFactory.make_label("LAYER PROPERTIES", 11, ThemeFactory.TEXT_DIM)
	inspector_column.add_child(inspector_title)
	var name_label: Label = ThemeFactory.make_label("NAME", 10, ThemeFactory.TEXT_MUTED)
	inspector_column.add_child(name_label)
	_layer_name_edit = LineEdit.new()
	_layer_name_edit.placeholder_text = "Layer name"
	_layer_name_edit.max_length = 48
	_layer_name_edit.focus_mode = Control.FOCUS_ALL
	_layer_name_edit.custom_minimum_size = Vector2(0, 40)
	_layer_name_edit.text_submitted.connect(_on_layer_name_submitted)
	_layer_name_edit.focus_entered.connect(_on_layer_name_focus_entered)
	_layer_name_edit.focus_exited.connect(_on_layer_name_focus_exited)
	inspector_column.add_child(_layer_name_edit)
	var opacity_row: HBoxContainer = HBoxContainer.new()
	opacity_row.add_theme_constant_override("separation", 6)
	inspector_column.add_child(opacity_row)
	var opacity_label: Label = ThemeFactory.make_label("OPACITY", 10, ThemeFactory.TEXT_MUTED)
	opacity_label.custom_minimum_size = Vector2(54, 40)
	opacity_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	opacity_row.add_child(opacity_label)
	_layer_opacity_spinbox = SpinBox.new()
	_layer_opacity_spinbox.min_value = 0.0
	_layer_opacity_spinbox.max_value = 100.0
	_layer_opacity_spinbox.step = 5.0
	_layer_opacity_spinbox.value = 100.0
	_layer_opacity_spinbox.format = "%d%%"
	_layer_opacity_spinbox.select_all_on_focus = true
	_layer_opacity_spinbox.focus_mode = Control.FOCUS_ALL
	_layer_opacity_spinbox.custom_minimum_size = Vector2(0, 40)
	_layer_opacity_spinbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_layer_opacity_spinbox.value_changed.connect(_on_layer_opacity_changed)
	opacity_row.add_child(_layer_opacity_spinbox)
	var blend_row: HBoxContainer = HBoxContainer.new()
	blend_row.add_theme_constant_override("separation", 6)
	inspector_column.add_child(blend_row)
	var blend_label: Label = ThemeFactory.make_label("BLEND", 10, ThemeFactory.TEXT_MUTED)
	blend_label.custom_minimum_size = Vector2(54, 40)
	blend_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	blend_row.add_child(blend_label)
	_layer_blend_option = OptionButton.new()
	_layer_blend_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_layer_blend_option.custom_minimum_size = Vector2(0, 40)
	for blend_mode in ["normal", "multiply", "screen", "add"]:
		var option_index: int = _layer_blend_option.item_count
		_layer_blend_option.add_item(blend_mode.capitalize())
		_layer_blend_option.set_item_metadata(option_index, blend_mode)
	_layer_blend_option.item_selected.connect(_on_layer_blend_mode_selected)
	blend_row.add_child(_layer_blend_option)


func _build_timeline() -> void:
	_timeline_panel = PanelContainer.new()
	_timeline_panel.custom_minimum_size = Vector2(0, 164)
	ThemeFactory.style_panel(_timeline_panel, ThemeFactory.BG_PANEL)
	_root_vbox.add_child(_timeline_panel)

	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	_timeline_panel.add_child(column)
	_timeline_heading = HBoxContainer.new()
	_timeline_heading.add_theme_constant_override("separation", 4)
	column.add_child(_timeline_heading)
	_timeline_title_label = ThemeFactory.make_label("TIMELINE / FRAMES", 12, ThemeFactory.TEXT_DIM)
	_timeline_heading.add_child(_timeline_title_label)
	_status_label = ThemeFactory.make_label("No project", 11, ThemeFactory.TEXT_MUTED)
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_timeline_heading.add_child(_status_label)
	_duration_spinbox = SpinBox.new()
	_duration_spinbox.min_value = 1.0
	_duration_spinbox.max_value = 24.0
	_duration_spinbox.step = 1.0
	_duration_spinbox.value = 1.0
	_duration_spinbox.focus_mode = Control.FOCUS_ALL
	_duration_spinbox.custom_minimum_size = Vector2(76, 44)
	_duration_spinbox.tooltip_text = "Selected frame duration in ticks"
	_duration_spinbox.value_changed.connect(_on_frame_duration_changed)
	_timeline_heading.add_child(_duration_spinbox)
	_onion_skin_button = _make_button("Onion", Vector2(60, 44))
	_onion_skin_button.toggle_mode = true
	_onion_skin_button.tooltip_text = "Show adjacent frames as editing guides"
	_onion_skin_button.pressed.connect(_on_onion_skin_pressed)
	_timeline_heading.add_child(_onion_skin_button)
	_play_button = _make_button("Play", Vector2(56, 44))
	_play_button.toggle_mode = true
	_play_button.pressed.connect(_on_play_pressed)
	_timeline_heading.add_child(_play_button)
	_add_frame_button = _make_button("+ Frame", Vector2(92, 44))
	_add_frame_button.pressed.connect(_on_add_frame_pressed)
	_timeline_heading.add_child(_add_frame_button)

	_frame_scroll = ScrollContainer.new()
	_frame_scroll.custom_minimum_size = Vector2(0, 92)
	_frame_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_frame_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_frame_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_frame_scroll)
	_frame_row = HBoxContainer.new()
	_frame_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_frame_row.add_theme_constant_override("separation", 5)
	_frame_scroll.add_child(_frame_row)


func _make_button(label: String, minimum_size: Vector2) -> Button:
	var button: Button = Button.new()
	button.text = label
	button.custom_minimum_size = minimum_size
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	button.focus_mode = Control.FOCUS_ALL
	ThemeFactory.style_button(button, false, ThemeFactory.ACCENT, 12, 8, 4)
	button.focus_mode = Control.FOCUS_ALL
	return button


func _apply_responsive_layout() -> void:
	if _workspace == null:
		return
	var viewport_size: Vector2 = get_viewport_rect().size
	var portrait: bool = viewport_size.y > viewport_size.x
	var compact_header: bool = viewport_size.x < 520.0
	var compact_portrait: bool = portrait and viewport_size.x < 520.0
	var compact_landscape: bool = not portrait and viewport_size.y < 400.0
	_profile_label.visible = viewport_size.x >= 340.0 and not compact_landscape
	_timeline_title_label.text = "FRAMES" if compact_header else "TIMELINE / FRAMES"
	_status_label.visible = not compact_header
	_duration_spinbox.custom_minimum_size = Vector2(60 if compact_header else 76, 44)
	_onion_skin_button.custom_minimum_size = Vector2(50 if compact_header else 60, 44)
	_play_button.custom_minimum_size = Vector2(48 if compact_header else 56, 44)
	_add_frame_button.custom_minimum_size = Vector2(76 if compact_header else 92, 44)
	_undo_button.custom_minimum_size = Vector2(54 if compact_header else 68, 44)
	_redo_button.custom_minimum_size = Vector2(54 if compact_header else 68, 44)
	_export_button.custom_minimum_size = Vector2(68 if compact_header else 82, 44)
	_project_menu_button.custom_minimum_size = Vector2(50 if compact_header else 54, 44)
	_zoom_out_button.custom_minimum_size = Vector2(32 if compact_header else 40, 40)
	_zoom_in_button.custom_minimum_size = Vector2(32 if compact_header else 40, 40)
	_zoom_label.custom_minimum_size = Vector2(36 if compact_header else 44, 40)
	_zoom_fit_button.custom_minimum_size = Vector2(38 if compact_header else 44, 40)
	_grid_button.custom_minimum_size = Vector2(44 if compact_header else 48, 40)
	for tool_button_variant in _tool_buttons.values():
		var tool_button: Button = tool_button_variant as Button
		tool_button.custom_minimum_size = Vector2(64 if compact_header else 76, 44)
	_color_picker_button.custom_minimum_size = Vector2(44 if compact_header else 48, 44)

	# On compact screens the timeline controls move into the horizontally
	# scrolling toolbar, leaving the frame strip visible without a wide heading.
	var compact_controls_in_toolbar: bool = compact_header or compact_landscape
	if compact_controls_in_toolbar != _compact_controls_in_toolbar:
		var timeline_controls: Array[Control] = [
			_duration_spinbox,
			_onion_skin_button,
			_play_button,
			_add_frame_button,
		]
		var target_parent: Control = _toolbar_row if compact_controls_in_toolbar else _timeline_heading
		for timeline_control in timeline_controls:
			if timeline_control.get_parent() != target_parent:
				var old_parent: Node = timeline_control.get_parent()
				if old_parent != null:
					old_parent.remove_child(timeline_control)
				target_parent.add_child(timeline_control)
		_compact_controls_in_toolbar = compact_controls_in_toolbar
	_timeline_heading.visible = not compact_controls_in_toolbar
	if compact_landscape != _compact_header_controls_in_toolbar:
		var header_controls: Array[Control] = [
			_undo_button,
			_redo_button,
			_export_button,
			_project_menu_button,
		]
		var header_target: Control = _toolbar_row if compact_landscape else _header_row
		for header_control in header_controls:
			if header_control.get_parent() != header_target:
				var old_header_parent: Node = header_control.get_parent()
				if old_header_parent != null:
					old_header_parent.remove_child(header_control)
				header_target.add_child(header_control)
		_compact_header_controls_in_toolbar = compact_landscape
	_header_panel.visible = not compact_landscape

	if compact_landscape:
		_frame_scroll.custom_minimum_size.y = 56.0
		_timeline_panel.custom_minimum_size.y = 72.0
		_canvas_panel.custom_minimum_size = Vector2(180, 80 if viewport_size.y < 340.0 else 120)
	elif compact_portrait:
		_frame_scroll.custom_minimum_size.y = 56.0
		_timeline_panel.custom_minimum_size.y = 72.0
		_canvas_panel.custom_minimum_size = Vector2(180, 180)
	else:
		_frame_scroll.custom_minimum_size.y = 92.0
		_timeline_panel.custom_minimum_size.y = 164.0
		_canvas_panel.custom_minimum_size = Vector2(180, 180)

	_workspace.vertical = portrait
	if portrait:
		_side_panel.custom_minimum_size = Vector2(0, 84 if compact_portrait else 332)
		_side_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_side_panel.size_flags_vertical = Control.SIZE_FILL
		_canvas_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_canvas_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		_side_panel.custom_minimum_size = Vector2(224, 0)
		_side_panel.size_flags_horizontal = Control.SIZE_FILL
		_side_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_canvas_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_canvas_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL


func _on_session_changed() -> void:
	if session != null and not bool(session.get("is_playing")):
		_playback_elapsed_seconds = 0.0
		_playback_cycle_duration = 0.0
	_refresh_ui(false)


func _refresh_ui(force_canvas: bool) -> void:
	if session == null:
		return
	if force_canvas:
		_frame_texture_cache.clear()
	var asset: RefCounted = session.call("get_active_asset") as RefCounted
	if asset == null:
		return
	_profile_label.text = "DANKYANZ" if get_viewport_rect().size.x < 520.0 else "DANKYANZ / %s" % str(session.get("active_profile_id")).to_upper()
	_ensure_frame_buttons(asset)
	_ensure_layer_buttons(asset)
	_update_button_selection(asset)
	_refresh_mounted_component_inspector(asset)
	var active_frame_index: int = int(session.call("get_active_frame_index"))
	var active_layer_id: String = str(session.get("active_layer_id"))
	_make_unique_button.disabled = int(asset.call("get_cel_reference_count", active_frame_index, active_layer_id)) <= 1
	var active_layer_index: int = int(asset.call("get_layer_index", active_layer_id))
	var active_layer: Object = null
	if active_layer_index >= 0:
		active_layer = (asset.get("layers") as Array)[active_layer_index] as Object
	var has_active_layer: bool = active_layer != null
	_layer_name_edit.editable = has_active_layer
	_layer_opacity_spinbox.editable = has_active_layer
	_layer_blend_option.disabled = not has_active_layer
	_updating_layer_properties = true
	if has_active_layer:
		if not _layer_name_edit.has_focus():
			_layer_name_edit.text = str(active_layer.get("name"))
		_layer_opacity_spinbox.set_value_no_signal(roundi(float(active_layer.get("opacity")) * 100.0))
		var selected_blend_index: int = 0
		for blend_index in range(_layer_blend_option.item_count):
			if str(_layer_blend_option.get_item_metadata(blend_index)) == str(active_layer.get("blend_mode")):
				selected_blend_index = blend_index
				break
		_layer_blend_option.select(selected_blend_index)
	else:
		if not _layer_name_edit.has_focus():
			_layer_name_edit.text = ""
		_layer_opacity_spinbox.set_value_no_signal(0.0)
		_layer_blend_option.select(0)
	_updating_layer_properties = false
	_updating_duration_spin = true
	_duration_spinbox.value = float(asset.call("get_frame_duration", str(session.get("active_frame_id"))))
	_updating_duration_spin = false
	var active_color: Color = Color(str(session.get("active_color")))
	if _color_picker_button.color != active_color:
		_color_picker_button.color = active_color
	_undo_button.disabled = history == null or not bool(history.call("can_undo"))
	_redo_button.disabled = history == null or not bool(history.call("can_redo"))
	var is_playing: bool = bool(session.get("is_playing"))
	_play_button.button_pressed = is_playing
	_play_button.text = "Pause" if is_playing else "Play"
	_play_button.disabled = (asset.get("frames") as Array).size() <= 1
	_onion_skin_button.disabled = (asset.get("frames") as Array).size() <= 1
	_onion_skin_button.button_pressed = bool(session.get("onion_skin_enabled"))
	_grid_button.button_pressed = bool(session.get("grid_enabled"))
	_zoom_label.text = "%d%%" % roundi(float(session.get("zoom")) * 100.0)
	_status_label.text = "%d × %d  ·  %d FPS" % [
		int(asset.get("width")),
		int(asset.get("height")),
		int(asset.get("fps"))
	]
	var render_key: String = "%s|%s" % [
		str(session.get("active_profile_id")),
		str(session.get("active_frame_id"))
	]
	if force_canvas or render_key != _last_render_key:
		_last_render_key = render_key
		_render_active_frame(asset)
	_render_onion_skin(asset)
	_apply_canvas_transform()
	queue_redraw()


func _ensure_frame_buttons(asset: RefCounted) -> void:
	var frames: Array = asset.get("frames")
	var ids: Array[String] = []
	for frame in frames:
		ids.append(str((frame as Object).get("id")))
	var signature: String = ",".join(ids)
	if signature == _frame_signature:
		return
	_frame_signature = signature
	_frame_texture_cache.clear()
	for child in _frame_row.get_children():
		child.queue_free()
	_frame_buttons.clear()
	_frame_menu_buttons.clear()
	for index in range(frames.size()):
		var frame_id: String = ids[index]
		var frame_row: HBoxContainer = HBoxContainer.new()
		frame_row.add_theme_constant_override("separation", 2)
		_frame_row.add_child(frame_row)
		var button: Button = _make_button("F%d" % (index + 1), Vector2(58, 44))
		button.toggle_mode = true
		button.tooltip_text = "Select frame %d" % (index + 1)
		button.pressed.connect(_on_frame_pressed.bind(frame_id))
		frame_row.add_child(button)
		_frame_buttons[frame_id] = button
		var menu_button: MenuButton = _make_menu_button("⋯", Vector2(38, 44))
		menu_button.get_popup().add_item("Move Earlier", 1)
		menu_button.get_popup().add_item("Move Later", 2)
		menu_button.get_popup().add_item("Duplicate Frame", 3)
		menu_button.get_popup().add_separator()
		menu_button.get_popup().add_item("Remove Frame", 4)
		menu_button.get_popup().id_pressed.connect(_on_frame_menu_item_pressed.bind(frame_id))
		frame_row.add_child(menu_button)
		_frame_menu_buttons[frame_id] = menu_button


func _ensure_layer_buttons(asset: RefCounted) -> void:
	var layers: Array = asset.get("layers")
	var ids: Array[String] = []
	for layer in layers:
		ids.append(str((layer as Object).get("id")))
	var signature: String = ",".join(ids)
	if signature == _layer_signature:
		return
	_layer_signature = signature
	for child in _layer_list.get_children():
		child.queue_free()
	_layer_buttons.clear()
	_layer_menu_buttons.clear()
	_layer_visibility_buttons.clear()
	_layer_lock_buttons.clear()
	for layer in layers:
		var layer_id: String = str((layer as Object).get("id"))
		var layer_row: HBoxContainer = HBoxContainer.new()
		layer_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		layer_row.add_theme_constant_override("separation", 4)
		_layer_list.add_child(layer_row)
		var button: Button = _make_button(str((layer as Object).get("name")), Vector2(0, 44))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.pressed.connect(_on_layer_pressed.bind(layer_id))
		layer_row.add_child(button)
		_layer_buttons[layer_id] = button
		var visibility_button: Button = _make_button("Vis", Vector2(44, 44))
		visibility_button.toggle_mode = true
		visibility_button.tooltip_text = "Toggle layer visibility"
		visibility_button.pressed.connect(_on_layer_flag_pressed.bind(layer_id, "visible"))
		layer_row.add_child(visibility_button)
		_layer_visibility_buttons[layer_id] = visibility_button
		var lock_button: Button = _make_button("Edit", Vector2(48, 44))
		lock_button.toggle_mode = true
		lock_button.tooltip_text = "Toggle layer edit lock"
		lock_button.pressed.connect(_on_layer_flag_pressed.bind(layer_id, "locked"))
		layer_row.add_child(lock_button)
		_layer_lock_buttons[layer_id] = lock_button
		var menu_button: MenuButton = _make_menu_button("⋯", Vector2(38, 44))
		menu_button.get_popup().add_item("Move Up", 1)
		menu_button.get_popup().add_item("Move Down", 2)
		menu_button.get_popup().add_separator()
		menu_button.get_popup().add_item("Remove Layer", 3)
		menu_button.get_popup().id_pressed.connect(_on_layer_menu_item_pressed.bind(layer_id))
		layer_row.add_child(menu_button)
		_layer_menu_buttons[layer_id] = menu_button


func _update_button_selection(asset: RefCounted) -> void:
	for frame_id in _frame_buttons.keys():
		var button: Button = _frame_buttons[frame_id] as Button
		var frame_index: int = int(asset.call("get_frame_index", str(frame_id)))
		var duration_ticks: int = int(asset.call("get_frame_duration", str(frame_id)))
		button.text = "F%d\n%dt" % [frame_index + 1, duration_ticks]
		button.tooltip_text = "Frame %d · %d ticks" % [frame_index + 1, duration_ticks]
		var selected: bool = str(session.get("active_frame_id")) == str(frame_id)
		if button.button_pressed != selected:
			button.button_pressed = selected
			ThemeFactory.style_button(button, selected, ThemeFactory.ACCENT, 12, 8, 4)
			button.focus_mode = Control.FOCUS_ALL
	for layer_id in _layer_buttons.keys():
		var button: Button = _layer_buttons[layer_id] as Button
		var layer_index: int = int(asset.call("get_layer_index", str(layer_id)))
		if layer_index >= 0:
			var layer: Object = (asset.get("layers") as Array)[layer_index] as Object
			button.text = str(layer.get("name"))
			button.tooltip_text = "Layer %d · %s" % [layer_index + 1, str(layer.get("name"))]
		var selected: bool = str(session.get("active_layer_id")) == str(layer_id)
		if button.button_pressed != selected:
			button.button_pressed = selected
			ThemeFactory.style_button(button, selected, ThemeFactory.ACCENT, 12, 8, 4)
			button.focus_mode = Control.FOCUS_ALL
	for frame_id in _frame_menu_buttons.keys():
		var frame_index: int = int(asset.call("get_frame_index", str(frame_id)))
		var popup: PopupMenu = (_frame_menu_buttons[frame_id] as MenuButton).get_popup()
		popup.set_item_disabled(0, frame_index <= 0)
		popup.set_item_disabled(1, frame_index >= (asset.get("frames") as Array).size() - 1)
		popup.set_item_disabled(4, (asset.get("frames") as Array).size() <= 1)
	for layer in (asset.get("layers") as Array):
		var layer_id: String = str((layer as Object).get("id"))
		var visibility_button: Button = _layer_visibility_buttons.get(layer_id) as Button
		var is_visible: bool = bool((layer as Object).get("visible"))
		if visibility_button != null:
			visibility_button.button_pressed = is_visible
			visibility_button.text = "Vis" if is_visible else "Off"
			ThemeFactory.style_button(visibility_button, is_visible, ThemeFactory.ACCENT, 11, 6, 4)
		var lock_button: Button = _layer_lock_buttons.get(layer_id) as Button
		var is_locked: bool = bool((layer as Object).get("locked"))
		if lock_button != null:
			lock_button.button_pressed = is_locked
			lock_button.text = "Lock" if is_locked else "Edit"
			ThemeFactory.style_button(lock_button, is_locked, ThemeFactory.ACCENT, 11, 6, 4)
		var layer_menu: MenuButton = _layer_menu_buttons.get(layer_id) as MenuButton
		if layer_menu != null:
			var layer_index: int = int(asset.call("get_layer_index", layer_id))
			layer_menu.get_popup().set_item_disabled(0, layer_index <= 0)
			layer_menu.get_popup().set_item_disabled(1, layer_index >= (asset.get("layers") as Array).size() - 1)
			layer_menu.get_popup().set_item_disabled(3, (asset.get("layers") as Array).size() <= 1)
	for tool_id in _tool_buttons.keys():
		var button: Button = _tool_buttons[tool_id] as Button
		var selected: bool = str(session.get("active_tool")) == str(tool_id)
		if button.button_pressed != selected:
			button.button_pressed = selected
			ThemeFactory.style_button(button, selected, ThemeFactory.ACCENT, 12, 8, 4)
			button.focus_mode = Control.FOCUS_ALL


func _render_active_frame(asset: RefCounted) -> void:
	var frame_index: int = int(session.call("get_active_frame_index"))
	var texture: Texture2D = _get_frame_texture(asset, frame_index)
	if texture == null:
		_canvas_texture.texture = null
		_canvas_placeholder.visible = true
		return
	_canvas_texture.texture = texture
	_canvas_texture.visible = true
	_canvas_placeholder.visible = false


## Reuses frame textures during playback and onion-skin updates; force refresh clears this cache.
func _get_frame_texture(asset: RefCounted, frame_index: int) -> Texture2D:
	var frames: Array = asset.get("frames")
	if frame_index < 0 or frame_index >= frames.size():
		return null
	var frame_id: String = str((frames[frame_index] as Object).get("id"))
	var cache_key: String = "%s|%s" % [str(session.get("active_profile_id")), frame_id]
	if _frame_texture_cache.has(cache_key):
		return _frame_texture_cache[cache_key] as Texture2D
	var project: RefCounted = session.get("project") as RefCounted
	var profile_id: String = str(session.get("active_profile_id"))
	var image: Image = _project_compositor.call("render_project_frame", project, profile_id, frame_index) as Image
	if image == null:
		image = _compositor.call("render_frame", asset, frame_index) as Image
	if image == null:
		return null
	var texture: Texture2D = ImageTexture.create_from_image(image)
	_frame_texture_cache[cache_key] = texture
	return texture


func _render_onion_skin(asset: RefCounted) -> void:
	var frames: Array = asset.get("frames")
	var frame_index: int = int(session.call("get_active_frame_index"))
	var enabled: bool = bool(session.get("onion_skin_enabled"))
	var previous_texture: Texture2D = _get_frame_texture(asset, frame_index - 1) if enabled and frame_index > 0 else null
	var next_texture: Texture2D = _get_frame_texture(asset, frame_index + 1) if enabled and frame_index >= 0 and frame_index + 1 < frames.size() else null
	_onion_previous_texture.texture = previous_texture
	_onion_previous_texture.visible = previous_texture != null
	_onion_next_texture.texture = next_texture
	_onion_next_texture.visible = next_texture != null


func _make_onion_texture(tint: Color) -> TextureRect:
	var texture: TextureRect = TextureRect.new()
	texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	texture.custom_minimum_size = Vector2.ZERO
	texture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture.modulate = tint
	texture.visible = false
	return texture


func _process(delta: float) -> void:
	if session == null or not bool(session.get("is_playing")):
		return
	var asset: RefCounted = session.call("get_active_asset") as RefCounted
	if asset == null:
		_stop_playback()
		return
	var frames: Array = asset.get("frames")
	var fps: int = int(asset.get("fps"))
	if frames.size() <= 1 or fps <= 0:
		_stop_playback()
		return
	if _playback_cycle_duration <= 0.0:
		_playback_cycle_duration = _calculate_playback_cycle_duration(asset)
	if _playback_cycle_duration <= 0.0:
		_stop_playback()
		return
	_playback_elapsed_seconds += maxf(delta, 0.0)
	if _playback_elapsed_seconds >= _playback_cycle_duration:
		_playback_elapsed_seconds = fposmod(_playback_elapsed_seconds, _playback_cycle_duration)
	var steps: int = 0
	while steps < frames.size():
		var frame_index: int = int(session.call("get_active_frame_index"))
		if frame_index < 0:
			_stop_playback()
			return
		var duration_seconds: float = float((frames[frame_index] as Object).get("duration_ticks")) / float(fps)
		if _playback_elapsed_seconds < duration_seconds:
			break
		_playback_elapsed_seconds -= duration_seconds
		session.call("step_frame", 1)
		steps += 1


func _calculate_playback_cycle_duration(asset: RefCounted) -> float:
	var frames: Array = asset.get("frames")
	var fps: int = int(asset.get("fps"))
	if fps <= 0:
		return 0.0
	var total_seconds: float = 0.0
	for frame in frames:
		total_seconds += float((frame as Object).get("duration_ticks")) / float(fps)
	return total_seconds


func _stop_playback() -> void:
	_playback_elapsed_seconds = 0.0
	_playback_cycle_duration = 0.0
	if session != null and bool(session.get("is_playing")):
		session.call("set_playing", false)
	elif _play_button != null:
		_play_button.button_pressed = false
		_play_button.text = "Play"


func _on_play_pressed() -> void:
	if session == null:
		return
	var should_play: bool = _play_button.button_pressed
	var asset: RefCounted = session.call("get_active_asset") as RefCounted
	if not should_play or asset == null or (asset.get("frames") as Array).size() <= 1:
		_stop_playback()
		return
	_playback_elapsed_seconds = 0.0
	_playback_cycle_duration = _calculate_playback_cycle_duration(asset)
	if _playback_cycle_duration <= 0.0:
		_stop_playback()
		return
	session.call("set_playing", true)


func _on_onion_skin_pressed() -> void:
	if session != null:
		session.call("set_onion_skin_enabled", _onion_skin_button.button_pressed)


func _on_undo_pressed() -> void:
	_stop_playback()
	var asset: RefCounted = session.call("get_active_asset") as RefCounted
	if history == null or asset == null:
		return
	var pending_command: RefCounted = history.call("get_undo_command") as RefCounted
	var should_render: bool = _command_affects_rendering(pending_command)
	if bool(history.call("undo", asset)):
		if should_render:
			_frame_texture_cache.clear()
			_last_render_key = ""
		_reconcile_session_selection(asset)
		_refresh_ui(false)
		document_changed.emit()


func _on_redo_pressed() -> void:
	_stop_playback()
	var asset: RefCounted = session.call("get_active_asset") as RefCounted
	if history == null or asset == null:
		return
	var pending_command: RefCounted = history.call("get_redo_command") as RefCounted
	var should_render: bool = _command_affects_rendering(pending_command)
	if bool(history.call("redo", asset)):
		if should_render:
			_frame_texture_cache.clear()
			_last_render_key = ""
		_reconcile_session_selection(asset)
		_refresh_ui(false)
		document_changed.emit()


func _command_affects_rendering(command: RefCounted) -> bool:
	if command == null:
		return true
	if command.has_method("affects_rendering"):
		return bool(command.call("affects_rendering"))
	return true


## Timeline undo can remove the selected frame/layer; restore a valid selection before drawing.
func _reconcile_session_selection(asset: RefCounted) -> bool:
	var selection_changed: bool = false
	var frames: Array = asset.get("frames")
	var active_frame_id: String = str(session.get("active_frame_id"))
	var frame_exists: bool = false
	for frame in frames:
		if str((frame as Object).get("id")) == active_frame_id:
			frame_exists = true
			break
	if not frame_exists and not frames.is_empty():
		session.call("select_frame", str((frames[0] as Object).get("id")))
		selection_changed = true

	var layers: Array = asset.get("layers")
	var active_layer_id: String = str(session.get("active_layer_id"))
	var layer_exists: bool = false
	for layer in layers:
		if str((layer as Object).get("id")) == active_layer_id:
			layer_exists = true
			break
	if not layer_exists and not layers.is_empty():
		session.call("select_layer", str((layers[0] as Object).get("id")))
		selection_changed = true
	return selection_changed


func _on_tool_pressed(tool_id: String) -> void:
	session.call("set_tool", tool_id)


func _on_frame_pressed(frame_id: String) -> void:
	session.call("select_frame", frame_id)


func _refresh_mounted_component_inspector(asset: RefCounted) -> void:
	var project: RefCounted = session.get("project") as RefCounted
	var profile_id: String = str(session.get("active_profile_id"))
	var slots: Array = asset.get("placed_slots")
	var signature_parts: Array[String] = []
	for raw_slot in slots:
		if typeof(raw_slot) != TYPE_DICTIONARY:
			continue
		var slot: Dictionary = raw_slot
		var instance_id: String = str(slot.get("id", ""))
		var slot_type: String = str(slot.get("slot_type", ""))
		var item_id: String = str(slot.get("item_id", ""))
		var resolved_asset: RefCounted = null
		var has_override: bool = false
		if project != null and not instance_id.is_empty():
			resolved_asset = project.call("resolve_mounted_asset", profile_id, instance_id) as RefCounted
			has_override = bool(project.call("has_mounted_override", profile_id, instance_id))
		var source_name: String = str(resolved_asset.get("name")) if resolved_asset != null else item_id
		signature_parts.append("%s:%s:%s:%s:%s" % [instance_id, slot_type, item_id, source_name, has_override])
	var signature: String = ";".join(signature_parts)
	if signature != _mounted_component_signature:
		_mounted_component_signature = signature
		for child in _mounted_component_list.get_children():
			if child != _mounted_component_empty_label:
				child.queue_free()
		_mounted_component_buttons.clear()
		_mounted_component_empty_label.visible = slots.is_empty()
		for raw_slot in slots:
			if typeof(raw_slot) != TYPE_DICTIONARY:
				continue
			var slot: Dictionary = raw_slot
			var instance_id: String = str(slot.get("id", ""))
			if instance_id.is_empty():
				continue
			var slot_type: String = str(slot.get("slot_type", "component"))
			var resolved_asset: RefCounted = project.call("resolve_mounted_asset", profile_id, instance_id) as RefCounted if project != null else null
			var source_name: String = str(resolved_asset.get("name")) if resolved_asset != null else str(slot.get("item_id", "Missing Component"))
			var button: Button = _make_button("%s · %s" % [source_name, slot_type.capitalize()], Vector2(0, 44))
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.toggle_mode = true
			button.pressed.connect(_on_mounted_component_selected.bind(instance_id))
			_mounted_component_list.add_child(button)
			_mounted_component_buttons[instance_id] = button

	var selected_instance_id: String = str(session.get("selected_instance_id"))
	for instance_id_variant in _mounted_component_buttons.keys():
		var instance_id: String = str(instance_id_variant)
		var button: Button = _mounted_component_buttons[instance_id] as Button
		var selected: bool = instance_id == selected_instance_id
		if button.button_pressed != selected:
			button.button_pressed = selected
			ThemeFactory.style_button(button, selected, ThemeFactory.ACCENT, 12, 8, 4)

	var selected_slot: Dictionary = {}
	if project != null and not selected_instance_id.is_empty():
		selected_slot = project.call("get_mounted_slot", profile_id, selected_instance_id) as Dictionary
	var has_selected_component: bool = not selected_slot.is_empty() and asset.call("has_placed_slot", selected_instance_id)
	_mounted_component_inspector.visible = has_selected_component
	_updating_mounted_component_inspector = true
	if has_selected_component:
		var position: Vector2i = asset.call("get_placed_slot_position", selected_instance_id)
		_mounted_component_x_spinbox.set_value_no_signal(float(position.x))
		_mounted_component_y_spinbox.set_value_no_signal(float(position.y))
		var transform: Dictionary = asset.call("get_placed_slot_transform", selected_instance_id)
		_select_option_metadata(_mounted_component_rotation_option, int(transform.get("rotation", 0)))
		_mounted_component_mirror_button.button_pressed = bool(transform.get("mirror_x", false))
		_select_option_metadata(_mounted_component_z_order_option, str(transform.get("z_order", "front")))
		var playback: Dictionary = asset.call("get_placed_slot_playback", selected_instance_id)
		_select_option_metadata(_mounted_component_animation_option, str(playback.get("animation_mode", "sync")))
		_mounted_component_frame_offset_spinbox.set_value_no_signal(float(playback.get("frame_offset", 0)))
		var has_override: bool = bool(project.call("has_mounted_override", profile_id, selected_instance_id))
		var resolved_asset: RefCounted = project.call("resolve_mounted_asset", profile_id, selected_instance_id) as RefCounted
		var source_name: String = str(resolved_asset.get("name")) if resolved_asset != null else str(selected_slot.get("item_id", "Component"))
		_mounted_component_context_label.text = "%s · %s" % [
			"INSTANCE OVERRIDE" if has_override else "SHARED LIBRARY",
			source_name
		]
		_mounted_component_override_button.text = "Use Shared" if has_override else "Make Unique"
	else:
		_mounted_component_x_spinbox.set_value_no_signal(0.0)
		_mounted_component_y_spinbox.set_value_no_signal(0.0)
		_select_option_metadata(_mounted_component_rotation_option, 0)
		_mounted_component_mirror_button.button_pressed = false
		_select_option_metadata(_mounted_component_z_order_option, "front")
		_select_option_metadata(_mounted_component_animation_option, "sync")
		_mounted_component_frame_offset_spinbox.set_value_no_signal(0.0)
		_mounted_component_context_label.text = "Select a mounted component"
		_mounted_component_override_button.text = "Make Unique"
		_mounted_component_override_button.disabled = true
	_updating_mounted_component_inspector = false
	_mounted_component_override_button.disabled = not has_selected_component


func _on_mounted_component_selected(instance_id: String) -> void:
	if session != null:
		session.call("select_instance", instance_id)


func _on_mounted_component_x_changed(_value: float) -> void:
	_commit_mounted_component_position()


func _on_mounted_component_y_changed(_value: float) -> void:
	_commit_mounted_component_position()


func _commit_mounted_component_position() -> void:
	if _updating_mounted_component_inspector or session == null or history == null:
		return
	var asset: RefCounted = session.call("get_active_asset") as RefCounted
	var instance_id: String = str(session.get("selected_instance_id"))
	if asset == null or instance_id.is_empty() or not bool(asset.call("has_placed_slot", instance_id)):
		return
	var next_position: Vector2i = Vector2i(
		roundi(_mounted_component_x_spinbox.value),
		roundi(_mounted_component_y_spinbox.value)
	)
	var command: RefCounted = SetMountedComponentPositionCommandScript.new()
	if not bool(command.call("configure", instance_id, next_position)):
		return
	if bool(history.call("execute", command, asset)):
		_refresh_ui(true)
		document_changed.emit()
	else:
		_refresh_mounted_component_inspector(asset)


func _select_option_metadata(option: OptionButton, value: Variant) -> void:
	if option == null:
		return
	for index in range(option.item_count):
		if option.get_item_metadata(index) == value:
			option.select(index)
			return
	option.select(-1)


func _on_mounted_component_rotation_selected(_index: int) -> void:
	_commit_mounted_component_transform()


func _on_mounted_component_mirror_toggled(_enabled: bool) -> void:
	_commit_mounted_component_transform()


func _on_mounted_component_z_order_selected(_index: int) -> void:
	_commit_mounted_component_transform()


func _commit_mounted_component_transform() -> void:
	if _updating_mounted_component_inspector or session == null or history == null:
		return
	var asset: RefCounted = session.call("get_active_asset") as RefCounted
	var instance_id: String = str(session.get("selected_instance_id"))
	if asset == null or instance_id.is_empty():
		return
	var rotation_value: Variant = _mounted_component_rotation_option.get_selected_metadata()
	var z_order_value: Variant = _mounted_component_z_order_option.get_selected_metadata()
	if rotation_value == null or z_order_value == null:
		return
	var command: RefCounted = SetMountedComponentTransformCommandScript.new()
	if not bool(command.call(
		"configure",
		instance_id,
		int(rotation_value),
		_mounted_component_mirror_button.button_pressed,
		str(z_order_value)
	)):
		return
	if bool(history.call("execute", command, asset)):
		_refresh_ui(true)
		document_changed.emit()
	else:
		_refresh_mounted_component_inspector(asset)


func _on_mounted_component_animation_selected(_index: int) -> void:
	_commit_mounted_component_playback()


func _on_mounted_component_frame_offset_changed(_value: float) -> void:
	_commit_mounted_component_playback()


func _commit_mounted_component_playback() -> void:
	if _updating_mounted_component_inspector or session == null or history == null:
		return
	var asset: RefCounted = session.call("get_active_asset") as RefCounted
	var instance_id: String = str(session.get("selected_instance_id"))
	var mode_value: Variant = _mounted_component_animation_option.get_selected_metadata()
	if asset == null or instance_id.is_empty() or mode_value == null:
		return
	var command: RefCounted = SetMountedComponentPlaybackCommandScript.new()
	if not bool(command.call(
		"configure",
		instance_id,
		str(mode_value),
		roundi(_mounted_component_frame_offset_spinbox.value)
	)):
		return
	if bool(history.call("execute", command, asset)):
		_refresh_ui(true)
		document_changed.emit()
	else:
		_refresh_mounted_component_inspector(asset)


func _on_mounted_component_override_pressed() -> void:
	if session == null or history == null:
		return
	var project: RefCounted = session.get("project") as RefCounted
	var profile_id: String = str(session.get("active_profile_id"))
	var instance_id: String = str(session.get("selected_instance_id"))
	if project == null or instance_id.is_empty():
		return
	var use_override: bool = not bool(project.call("has_mounted_override", profile_id, instance_id))
	var command: RefCounted = SetMountedComponentOverrideCommandScript.new()
	if not bool(command.call("configure", profile_id, instance_id, use_override)):
		return
	if bool(history.call("execute", command, project)):
		_refresh_ui(true)
		document_changed.emit()


func _on_layer_pressed(layer_id: String) -> void:
	session.call("select_layer", layer_id)



func _on_canvas_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_button: InputEventMouseButton = event as InputEventMouseButton
		if mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at_position(mouse_button.position, 1.25)
			_canvas_viewport.accept_event()
			return
		if mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at_position(mouse_button.position, 0.8)
			_canvas_viewport.accept_event()
			return
	if _canvas_input.handle_input(event, _canvas_viewport):
		_canvas_viewport.accept_event()


func _apply_canvas_transform() -> void:
	if _canvas_viewport == null or _canvas_texture == null or _canvas_grid_overlay == null:
		return
	var asset: RefCounted = null
	var zoom: float = 1.0
	var pan_offset: Vector2 = Vector2.ZERO
	var grid_enabled: bool = false
	if session != null:
		asset = session.call("get_active_asset") as RefCounted
		zoom = float(session.get("zoom"))
		pan_offset = session.get("pan")
		grid_enabled = bool(session.get("grid_enabled"))
	var document_width: int = int(asset.get("width")) if asset != null else 8
	var document_height: int = int(asset.get("height")) if asset != null else 8
	if document_width <= 0 or document_height <= 0 or _canvas_viewport.size.x <= 0.0 or _canvas_viewport.size.y <= 0.0:
		return
	var base_scale: float = minf(
		_canvas_viewport.size.x / float(document_width),
		_canvas_viewport.size.y / float(document_height)
	)
	var scale_factor: float = base_scale * zoom
	var rendered_size: Vector2 = Vector2(document_width, document_height) * scale_factor
	var image_origin: Vector2 = (_canvas_viewport.size - rendered_size) * 0.5 + pan_offset
	for canvas_item in [_onion_previous_texture, _onion_next_texture, _canvas_texture, _canvas_grid_overlay]:
		canvas_item.position = image_origin
		canvas_item.size = rendered_size
	_canvas_grid_overlay.call("configure", document_width, document_height, scale_factor, grid_enabled)


func _zoom_at_position(position: Vector2, factor: float) -> void:
	if session == null:
		return
	var old_zoom: float = float(session.get("zoom"))
	var next_zoom: float = clampf(old_zoom * factor, 0.25, 16.0)
	if is_equal_approx(old_zoom, next_zoom):
		return
	var pan_offset: Vector2 = session.get("pan")
	var center: Vector2 = _canvas_viewport.size * 0.5
	var local_from_center: Vector2 = position - center - pan_offset
	var next_pan: Vector2 = pan_offset - local_from_center * (next_zoom / old_zoom - 1.0)
	session.call("set_view", next_zoom, next_pan)


func _on_zoom_in_pressed() -> void:
	if session != null:
		session.call("set_zoom", float(session.get("zoom")) * 1.25)


func _on_zoom_out_pressed() -> void:
	if session != null:
		session.call("set_zoom", float(session.get("zoom")) / 1.25)


func _on_zoom_fit_pressed() -> void:
	if session != null:
		session.call("set_view", 1.0, Vector2.ZERO)


func _on_grid_pressed() -> void:
	if session != null:
		session.call("set_grid_enabled", _grid_button.button_pressed)


func _on_canvas_stroke_committed(_pixel_count: int, _input_callback_usec: int, _command_usec: int) -> void:
	_refresh_ui(true)
	var input_metrics: Dictionary = _canvas_input.get_metrics()
	_pending_frame_start_usec = int(input_metrics.get("stroke_started_usec", 0))
	if _pending_frame_start_usec > 0 and not RenderingServer.frame_post_draw.is_connected(_on_canvas_frame_post_draw):
		RenderingServer.frame_post_draw.connect(_on_canvas_frame_post_draw, CONNECT_ONE_SHOT)
	document_changed.emit()


## Measures from pointer-down through the first completed render frame after the canvas refresh.
## This is a renderer completion proxy, not physical display scan-out/presentation latency.
func _on_canvas_frame_post_draw() -> void:
	if _pending_frame_start_usec <= 0:
		return
	_last_input_to_frame_post_draw_usec = Time.get_ticks_usec() - _pending_frame_start_usec
	_pending_frame_start_usec = 0


## Global release handling keeps a stroke from remaining active when the pointer leaves the canvas.
func _input(event: InputEvent) -> void:
	if not _canvas_input.is_gesture_active():
		return
	var is_pointer_release: bool = false
	if event is InputEventMouseButton:
		var mouse_button: InputEventMouseButton = event as InputEventMouseButton
		is_pointer_release = mouse_button.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE] and not mouse_button.pressed
	elif event is InputEventScreenTouch:
		var screen_touch: InputEventScreenTouch = event as InputEventScreenTouch
		is_pointer_release = not screen_touch.pressed and screen_touch.index >= 0
	if is_pointer_release and _canvas_input.handle_input(event, _canvas_viewport):
		get_viewport().set_input_as_handled()


## Keyboard shortcuts are processed only after focused GUI controls get first refusal.
func _shortcut_input(event: InputEvent) -> void:
	if handle_shortcut(event):
		get_viewport().set_input_as_handled()


## Public dispatcher keeps the real shortcut path directly testable.
func handle_shortcut(event: InputEvent) -> bool:
	if not event is InputEventKey:
		return false
	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo or key_event.alt_pressed or has_text_input_focus():
		return false
	var keycode: Key = key_event.keycode
	var command_modifier: bool = key_event.is_command_or_control_pressed()
	if command_modifier:
		if keycode == KEY_Z:
			if key_event.shift_pressed:
				_on_redo_pressed()
			else:
				_on_undo_pressed()
			return true
		if keycode == KEY_Y:
			_on_redo_pressed()
			return true
		return false
	if key_event.ctrl_pressed or key_event.meta_pressed:
		return false

	match keycode:
		KEY_B:
			_select_tool_shortcut("brush")
		KEY_E:
			_select_tool_shortcut("erase")
		KEY_F:
			_select_tool_shortcut("fill")
		KEY_I:
			_select_tool_shortcut("pick")
		KEY_H:
			_select_tool_shortcut("hand")
		KEY_LEFT:
			_step_frame_shortcut(-1)
		KEY_RIGHT:
			_step_frame_shortcut(1)
		KEY_SPACE:
			_toggle_playback_shortcut()
		KEY_EQUAL, KEY_KP_ADD:
			_on_zoom_in_pressed()
		KEY_MINUS, KEY_KP_SUBTRACT:
			_on_zoom_out_pressed()
		KEY_0, KEY_KP_0:
			_on_zoom_fit_pressed()
		KEY_G:
			_grid_button.button_pressed = not _grid_button.button_pressed
			_on_grid_pressed()
		KEY_O:
			_onion_skin_button.button_pressed = not _onion_skin_button.button_pressed
			_on_onion_skin_pressed()
		_:
			return false
	return true


func has_text_input_focus() -> bool:
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	return focus_owner is LineEdit or focus_owner is TextEdit or focus_owner is SpinBox


func _select_tool_shortcut(tool_id: String) -> void:
	if session != null:
		session.call("set_tool", tool_id)


func _step_frame_shortcut(direction: int) -> void:
	if session == null:
		return
	_stop_playback()
	session.call("step_frame", direction)


func _toggle_playback_shortcut() -> void:
	if session == null:
		return
	_play_button.button_pressed = not bool(session.get("is_playing"))
	_on_play_pressed()



## Creates a blank exposure with independent cel IDs, then selects it as one undoable action.
func _on_add_frame_pressed() -> void:
	if session == null or history == null:
		return
	var asset: RefCounted = session.call("get_active_asset") as RefCounted
	if asset == null:
		return
	var layers: Array = asset.get("layers")
	if layers.is_empty():
		return
	var frame_id: String = _make_document_id(asset, "frame")
	var content_ids_by_layer: Dictionary = {}
	for layer in layers:
		var layer_id: String = str((layer as Object).get("id"))
		content_ids_by_layer[layer_id] = _make_document_id(asset, "cel")
	var command: RefCounted = AddFrameCommandScript.new()
	if not bool(command.call("configure", frame_id, content_ids_by_layer, -1, 1)):
		return
	if bool(history.call("execute", command, asset)):
		session.call("select_frame", frame_id)
		document_changed.emit()


## Adds one persistent layer and creates a separate empty cel for every existing frame.
func _on_add_layer_pressed() -> void:
	if session == null or history == null:
		return
	var asset: RefCounted = session.call("get_active_asset") as RefCounted
	if asset == null:
		return
	var frames: Array = asset.get("frames")
	var layers: Array = asset.get("layers")
	if frames.is_empty() or layers.is_empty():
		return
	var layer_id: String = _make_document_id(asset, "layer")
	var content_ids_by_frame: Array[String] = []
	for _frame in frames:
		content_ids_by_frame.append(_make_document_id(asset, "cel"))
	var layer_dto: Dictionary = {
		"id": layer_id,
		"name": "Layer %d" % (layers.size() + 1),
		"visible": true,
		"locked": false,
		"opacity": 1.0,
		"blend_mode": "normal",
	}
	var command: RefCounted = AddLayerCommandScript.new()
	if not bool(command.call("configure", layer_dto, content_ids_by_frame, -1)):
		return
	if bool(history.call("execute", command, asset)):
		session.call("select_layer", layer_id)
		document_changed.emit()


## IDs are stable after creation and unique within the relevant document collection.
func _make_document_id(asset: RefCounted, prefix: String) -> String:
	var candidate: String = ""
	var collision: bool = true
	while collision:
		_id_sequence += 1
		candidate = "%s_%d_%d" % [prefix, Time.get_ticks_usec(), _id_sequence]
		collision = false
		match prefix:
			"frame":
				for frame in (asset.get("frames") as Array):
					if str((frame as Object).get("id")) == candidate:
						collision = true
						break
			"layer":
				for layer in (asset.get("layers") as Array):
					if str((layer as Object).get("id")) == candidate:
						collision = true
						break
			"cel":
				collision = (asset.get("cel_contents") as Dictionary).has(candidate)
	return candidate



## Exports the selected frame through the same compositor used by the canvas preview.
func export_active_frame(path: String) -> Error:
	if session == null or path.is_empty():
		return ERR_INVALID_PARAMETER
	var asset: RefCounted = session.call("get_active_asset") as RefCounted
	if asset == null:
		return ERR_INVALID_PARAMETER
	var frame_index: int = int(session.call("get_active_frame_index"))
	if frame_index < 0:
		return ERR_INVALID_PARAMETER
	var directory_path: String = path.get_base_dir()
	if not directory_path.is_empty():
		var directory_error: Error = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory_path))
		if directory_error != OK and directory_error != ERR_ALREADY_EXISTS:
			return directory_error
	var export_error: Error = int(_compositor.call("export_frame_png", path, asset, frame_index))
	if export_error == OK and _status_label != null:
		_status_label.text = "EXPORTED · %s" % path.get_file()
	return export_error


func get_default_export_path() -> String:
	if session == null:
		return ""
	var asset: RefCounted = session.call("get_active_asset") as RefCounted
	var frame_index: int = int(session.call("get_active_frame_index"))
	if asset == null or frame_index < 0:
		return ""
	return "user://editor_v2_exports/%s_frame_%03d.png" % [
		str(asset.get("id")),
		frame_index + 1,
	]


func _on_export_pressed() -> void:
	var export_path: String = get_default_export_path()
	if export_path.is_empty():
		return
	var export_error: Error = export_active_frame(export_path)
	if export_error != OK and _status_label != null:
		_status_label.text = "EXPORT FAILED · %d" % int(export_error)



func _on_project_menu_item_pressed(item_id: int) -> void:
	var path: String = get_default_project_path()
	if item_id == 1:
		save_project_to_path(path)
	elif item_id == 2:
		load_project_from_path(path)


func _set_project_status(action: String, path: String, result: Dictionary) -> void:
	if _status_label == null:
		return
	if bool(result.get("ok", false)):
		_status_label.text = "%s · %s" % [action, path.get_file()]
	else:
		_status_label.text = "%s · %s" % [action, str(result.get("error", "Unknown error"))]



func _on_color_picker_changed(color: Color) -> void:
	if session != null:
		session.call("set_active_color", "#" + color.to_html(false))



## Detaches only the selected exposure and records the stable reference change as one command.
func _on_make_unique_pressed() -> void:
	_stop_playback()
	if session == null or history == null:
		return
	var asset: RefCounted = session.call("get_active_asset") as RefCounted
	if asset == null:
		return
	var frame_index: int = int(session.call("get_active_frame_index"))
	var layer_id: String = str(session.get("active_layer_id"))
	if int(asset.call("get_cel_reference_count", frame_index, layer_id)) <= 1:
		return
	var command: RefCounted = MakeCelUniqueCommandScript.new()
	if not bool(command.call("configure", frame_index, layer_id, _make_document_id(asset, "cel"))):
		return
	if bool(history.call("execute", command, asset)):
		_refresh_ui(true)
		document_changed.emit()



## Layer flags are document commands; visibility refreshes pixels, lock only refreshes controls.
func _on_layer_flag_pressed(layer_id: String, flag_name: String) -> void:
	_stop_playback()
	if session == null or history == null:
		return
	var asset: RefCounted = session.call("get_active_asset") as RefCounted
	if asset == null:
		return
	var next_value: bool = not bool(asset.call("get_layer_flag", layer_id, flag_name))
	var command: RefCounted = SetLayerFlagCommandScript.new()
	if not bool(command.call("configure", layer_id, flag_name, next_value)):
		return
	if bool(history.call("execute", command, asset)):
		_refresh_ui(flag_name == "visible")
		document_changed.emit()


func _on_layer_name_focus_entered() -> void:
	_layer_name_edit_target_id = str(session.get("active_layer_id")) if session != null else ""


func _on_layer_name_submitted(value: String) -> void:
	if _updating_layer_properties:
		return
	_layer_name_edit.text = value.strip_edges()
	var target_layer_id: String = _layer_name_edit_target_id
	if target_layer_id.is_empty() and session != null:
		target_layer_id = str(session.get("active_layer_id"))
	_commit_layer_property(target_layer_id, "name", _layer_name_edit.text)


func _on_layer_name_focus_exited() -> void:
	if _updating_layer_properties:
		return
	var target_layer_id: String = _layer_name_edit_target_id
	if target_layer_id.is_empty() and session != null:
		target_layer_id = str(session.get("active_layer_id"))
	_commit_layer_property(target_layer_id, "name", _layer_name_edit.text.strip_edges())
	_layer_name_edit_target_id = ""


func _on_layer_opacity_changed(value: float) -> void:
	if _updating_layer_properties or session == null:
		return
	_commit_layer_property(str(session.get("active_layer_id")), "opacity", value / 100.0)


func _on_layer_blend_mode_selected(index: int) -> void:
	if _updating_layer_properties or session == null or index < 0 or index >= _layer_blend_option.item_count:
		return
	var blend_mode: String = str(_layer_blend_option.get_item_metadata(index))
	_commit_layer_property(str(session.get("active_layer_id")), "blend_mode", blend_mode)


## Name changes refresh only labels; opacity and blend mode invalidate the pixel compositor cache.
func _commit_layer_property(target_layer_id: String, property_name: String, value: Variant) -> void:
	if target_layer_id.is_empty() or session == null or history == null:
		return
	_stop_playback()
	var asset: RefCounted = session.call("get_active_asset") as RefCounted
	if asset == null:
		return
	var command: RefCounted = SetLayerPropertyCommandScript.new()
	if not bool(command.call("configure", target_layer_id, property_name, value)):
		_refresh_ui(false)
		return
	if bool(history.call("execute", command, asset)):
		_refresh_ui(property_name in ["opacity", "blend_mode"])
		document_changed.emit()
	else:
		_refresh_ui(false)



func _make_menu_button(label: String, minimum_size: Vector2) -> MenuButton:
	var button: MenuButton = MenuButton.new()
	button.text = label
	button.custom_minimum_size = minimum_size
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	button.focus_mode = Control.FOCUS_ALL
	ThemeFactory.style_button(button, false, ThemeFactory.ACCENT, 12, 6, 4)
	return button


func _on_frame_menu_item_pressed(item_id: int, frame_id: String) -> void:
	_stop_playback()
	var asset: RefCounted = session.call("get_active_asset") as RefCounted
	if asset == null or history == null:
		return
	var frame_index: int = int(asset.call("get_frame_index", frame_id))
	if item_id == 1 or item_id == 2:
		var target_index: int = frame_index + (-1 if item_id == 1 else 1)
		var command: RefCounted = MoveFrameCommandScript.new()
		if bool(command.call("configure", frame_id, target_index)) and bool(history.call("execute", command, asset)):
			_refresh_ui(false)
			document_changed.emit()
	elif item_id == 3:
		var duplicate_id: String = _make_document_id(asset, "frame")
		var command: RefCounted = DuplicateFrameCommandScript.new()
		if bool(command.call("configure", frame_id, duplicate_id, frame_index + 1)) and bool(history.call("execute", command, asset)):
			session.call("select_frame", duplicate_id)
			_refresh_ui(false)
			document_changed.emit()
	elif item_id == 4:
		var command: RefCounted = RemoveFrameCommandScript.new()
		if bool(command.call("configure", frame_id)) and bool(history.call("execute", command, asset)):
			_reconcile_session_selection(asset)
			_refresh_ui(false)
			document_changed.emit()


func _on_layer_menu_item_pressed(item_id: int, layer_id: String) -> void:
	_stop_playback()
	var asset: RefCounted = session.call("get_active_asset") as RefCounted
	if asset == null or history == null:
		return
	var layer_index: int = int(asset.call("get_layer_index", layer_id))
	if item_id == 1 or item_id == 2:
		var target_index: int = layer_index + (-1 if item_id == 1 else 1)
		var command: RefCounted = MoveLayerCommandScript.new()
		if bool(command.call("configure", layer_id, target_index)) and bool(history.call("execute", command, asset)):
			_last_render_key = ""
			_frame_texture_cache.clear()
			_refresh_ui(false)
			document_changed.emit()
	elif item_id == 3:
		var command: RefCounted = RemoveLayerCommandScript.new()
		if bool(command.call("configure", layer_id)) and bool(history.call("execute", command, asset)):
			_reconcile_session_selection(asset)
			_last_render_key = ""
			_frame_texture_cache.clear()
			_refresh_ui(false)
			document_changed.emit()



func _on_frame_duration_changed(value: float) -> void:
	if _updating_duration_spin or session == null or history == null:
		return
	_stop_playback()
	var frame_id: String = str(session.get("active_frame_id"))
	var command: RefCounted = SetFrameDurationCommandScript.new()
	if not bool(command.call("configure", frame_id, int(value))):
		return
	var asset: RefCounted = session.call("get_active_asset") as RefCounted
	if asset != null and bool(history.call("execute", command, asset)):
		_refresh_ui(false)
		document_changed.emit()
