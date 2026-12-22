extends PanelContainer
## Vertical layer selector for the ship artwork workspace.

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")

@onready var _layer_buttons: VBoxContainer = %LayerButtons

var session: RefCounted
var _structure_signature: String = ""
var _buttons_by_layer_id: Dictionary = {}


func _ready() -> void:
	ThemeFactory.style_panel(self, ThemeFactory.BG_PANEL, ThemeFactory.BORDER, 10, 8, 8)


func bind_session(next_session: RefCounted) -> void:
	if session != null and session.changed.is_connected(_on_session_changed):
		session.changed.disconnect(_on_session_changed)
	session = next_session
	if session != null and not session.changed.is_connected(_on_session_changed):
		session.changed.connect(_on_session_changed)
	refresh()


func get_layer_button(layer_id: String) -> Button:
	return _buttons_by_layer_id.get(layer_id) as Button


func get_scroll_container() -> ScrollContainer:
	return %LayerScroll as ScrollContainer


func refresh() -> void:
	if session == null or _layer_buttons == null:
		return
	var asset: RefCounted = session.call("get_active_asset") as RefCounted
	if asset == null:
		return
	var layers: Array = asset.get("layers")
	var signature_parts: PackedStringArray = []
	for layer in layers:
		var layer_object: Object = layer as Object
		signature_parts.append("%s:%s:%s" % [
			str(layer_object.get("id")),
			str(layer_object.get("name")),
			str(layer_object.get("locked")),
		])
	var next_signature: String = "|".join(signature_parts)
	if next_signature != _structure_signature:
		_rebuild(layers, next_signature)
	_update_selection()


func _rebuild(layers: Array, signature: String) -> void:
	_structure_signature = signature
	for child in _layer_buttons.get_children():
		child.queue_free()
	_buttons_by_layer_id.clear()
	for layer in layers:
		var layer_object: Object = layer as Object
		var layer_id: String = str(layer_object.get("id"))
		var layer_name: String = str(layer_object.get("name"))
		var is_locked: bool = bool(layer_object.get("locked"))
		var button: Button = Button.new()
		button.text = layer_name + ("  ·  LOCKED" if is_locked else "")
		button.custom_minimum_size = Vector2(0.0, 54.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.clip_text = true
		ThemeFactory.style_button(button, false, ThemeFactory.ACCENT, 12, 8, 8)
		button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
		button.focus_mode = Control.FOCUS_ALL
		button.pressed.connect(_on_layer_pressed.bind(layer_id))
		_layer_buttons.add_child(button)
		_buttons_by_layer_id[layer_id] = button


func _update_selection() -> void:
	if session == null:
		return
	var selected_id: String = str(session.get("active_layer_id"))
	for layer_id_variant in _buttons_by_layer_id.keys():
		var layer_id: String = str(layer_id_variant)
		var button: Button = _buttons_by_layer_id[layer_id] as Button
		var selected: bool = layer_id == selected_id
		button.button_pressed = selected
		ThemeFactory.style_button(button, selected, ThemeFactory.ACCENT, 12, 8, 8)
		button.focus_mode = Control.FOCUS_ALL


func _on_layer_pressed(layer_id: String) -> void:
	if session != null:
		session.call("select_layer", layer_id)


func _on_session_changed() -> void:
	refresh()
