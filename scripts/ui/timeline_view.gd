extends ScrollContainer
## Layer-by-frame timeline view.
## Owns timeline controls and selection presentation; editor actions are supplied by callbacks.

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")

var state: RefCounted = null
var on_frame_selected: Callable
var on_layer_selected: Callable
var on_cel_selected: Callable
var on_component_selected: Callable
var on_component_frame_selected: Callable

var _rows: VBoxContainer
var _structure_signature: String = ""
var _frame_buttons: Array[Button] = []
var _layer_buttons: Array[Button] = []
var _cell_buttons: Array[Dictionary] = []
var _component_buttons: Array[Dictionary] = []

## Timeline rows can be wider than the inspector; keep that width in the scroll
## content rather than propagating it as a minimum width to the parent layout.
func _get_minimum_size() -> Vector2:
	return Vector2(0.0, custom_minimum_size.y)


func _init() -> void:
	custom_minimum_size = Vector2(0, 116)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 3)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_rows)

## Connects the view to the authoritative state and editor-owned actions.
func setup(
	studio_state: RefCounted,
	frame_selected: Callable,
	layer_selected: Callable,
	cel_selected: Callable,
	component_selected: Callable,
	component_frame_selected: Callable
) -> void:
	state = studio_state
	on_frame_selected = frame_selected
	on_layer_selected = layer_selected
	on_cel_selected = cel_selected
	on_component_selected = component_selected
	on_component_frame_selected = component_frame_selected

func invalidate_structure() -> void:
	_structure_signature = ""

func _get_structure_signature(asset: Dictionary) -> String:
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

func rebuild() -> void:
	if state == null or _rows == null:
		return
	var asset: Dictionary = state.get_active_asset()
	var signature: String = _get_structure_signature(asset)
	if signature == _structure_signature:
		update_selection()
		return
	_structure_signature = signature
	for child in _rows.get_children():
		child.queue_free()
	_frame_buttons.clear()
	_layer_buttons.clear()
	_cell_buttons.clear()
	_component_buttons.clear()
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
		frame_label.pressed.connect(func() -> void:
			if on_frame_selected.is_valid():
				on_frame_selected.call(frame_index)
		)
		header.add_child(frame_label)
		_frame_buttons.append(frame_label)
	_rows.add_child(header)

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
			if on_layer_selected.is_valid():
				on_layer_selected.call(layer_index)
		)
		row.add_child(layer_button)
		_layer_buttons.append(layer_button)

		for frame_index in range(frames.size()):
			var linked: bool = state.is_cel_linked(asset, frame_index, layer_id)
			var populated: bool = state.has_cel_pixels(asset, frame_index, layer_id)
			var cell: Button = Button.new()
			cell.text = "↗" if linked else ("●" if populated else "·")
			cell.custom_minimum_size = Vector2(44, 40)
			ThemeFactory.style_button(cell, frame_index == state.active_frame_idx and layer_index == state.active_layer_idx, ThemeFactory.ACCENT, 12, 1, 1)
			cell.pressed.connect(func() -> void:
				if on_cel_selected.is_valid():
					on_cel_selected.call(layer_index, frame_index)
			)
			row.add_child(cell)
			_cell_buttons.append({"button": cell, "frame": frame_index, "layer": layer_index})
		_rows.add_child(row)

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
		_rows.add_child(attachment_header)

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
			ThemeFactory.style_button(component_button, placed_id == state.selected_placed_id, ThemeFactory.WARN, 10, 2, 1)
			component_button.pressed.connect(func() -> void:
				if on_component_selected.is_valid():
					on_component_selected.call(placed_id)
			)
			component_row.add_child(component_button)
			var component_frames: Array = component_asset.get("frames", [])
			for frame_index in range(frames.size()):
				var component_cell: Button = Button.new()
				var component_frame_index: int = state.get_placed_component_frame_index(placed_slot, frame_index, component_frames.size())
				component_cell.text = str(component_frame_index + 1)
				component_cell.custom_minimum_size = Vector2(44, 40)
				ThemeFactory.style_button(component_cell, placed_id == state.selected_placed_id and frame_index == state.active_frame_idx, ThemeFactory.WARN, 11, 1, 1)
				component_cell.pressed.connect(func() -> void:
					if on_component_frame_selected.is_valid():
						on_component_frame_selected.call(placed_id, frame_index)
				)
				component_row.add_child(component_cell)
				_component_buttons.append({"button": component_cell, "frame": frame_index, "placed_id": placed_id})
			_rows.add_child(component_row)
	update_selection()

func _scroll_to_selection() -> void:
	if not state.selected_placed_id.is_empty():
		for component_data in _component_buttons:
			if str(component_data.get("placed_id", "")) == state.selected_placed_id and int(component_data.get("frame", -1)) == state.active_frame_idx:
				call_deferred("ensure_control_visible", component_data["button"])
				return
	for cell_data in _cell_buttons:
		if int(cell_data.get("frame", -1)) == state.active_frame_idx and int(cell_data.get("layer", -1)) == state.active_layer_idx:
			call_deferred("ensure_control_visible", cell_data["button"])
			return

## Refreshes pixel-presence indicators without rebuilding timeline controls.
## Pixel edits do not change the timeline structure or cel relationships.
func refresh_pixel_state() -> void:
	if state == null:
		return
	var asset: Dictionary = state.get_active_asset()
	var layers: Array = asset.get("layers", [])
	var frames: Array = asset.get("frames", [])
	for cell_data in _cell_buttons:
		var frame_index: int = int(cell_data.get("frame", -1))
		var layer_index: int = int(cell_data.get("layer", -1))
		if frame_index < 0 or frame_index >= frames.size() or layer_index < 0 or layer_index >= layers.size():
			continue
		var layer: Dictionary = layers[layer_index]
		var layer_id: String = str(layer.get("id", ""))
		var cell: Button = cell_data.get("button") as Button
		if cell == null or not is_instance_valid(cell):
			continue
		var linked: bool = state.is_cel_linked(asset, frame_index, layer_id)
		var populated: bool = state.has_cel_pixels(asset, frame_index, layer_id)
		cell.text = "↗" if linked else ("●" if populated else "·")

func update_selection() -> void:
	if state == null:
		return
	for frame_index in range(_frame_buttons.size()):
		ThemeFactory.style_button(_frame_buttons[frame_index], frame_index == state.active_frame_idx, ThemeFactory.ACCENT, 10, 1, 1)
	for layer_index in range(_layer_buttons.size()):
		ThemeFactory.style_button(_layer_buttons[layer_index], layer_index == state.active_layer_idx, ThemeFactory.ACCENT, 10, 2, 1)
	for cell_data in _cell_buttons:
		var cell: Button = cell_data["button"]
		var selected: bool = int(cell_data["frame"]) == state.active_frame_idx and int(cell_data["layer"]) == state.active_layer_idx
		ThemeFactory.style_button(cell, selected, ThemeFactory.ACCENT, 12, 1, 1)
	for component_data in _component_buttons:
		var component_cell: Button = component_data["button"]
		var selected_component: bool = str(component_data["placed_id"]) == state.selected_placed_id and int(component_data["frame"]) == state.active_frame_idx
		ThemeFactory.style_button(component_cell, selected_component, ThemeFactory.WARN, 11, 1, 1)
	_scroll_to_selection()
