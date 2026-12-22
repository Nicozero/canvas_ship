extends ScrollContainer
## Horizontal frame selector. Rebuilds buttons only when frame structure changes.

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")

@onready var _frame_buttons: HBoxContainer = %FrameButtons

var session: RefCounted
var _structure_signature: String = ""
var _buttons_by_frame_id: Dictionary = {}


func _ready() -> void:
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	follow_focus = false


func bind_session(next_session: RefCounted) -> void:
	if session != null and session.changed.is_connected(_on_session_changed):
		session.changed.disconnect(_on_session_changed)
	session = next_session
	if session != null and not session.changed.is_connected(_on_session_changed):
		session.changed.connect(_on_session_changed)
	refresh()


func get_frame_button(frame_id: String) -> Button:
	return _buttons_by_frame_id.get(frame_id) as Button


func refresh() -> void:
	if session == null or _frame_buttons == null:
		return
	var asset: RefCounted = session.call("get_active_asset") as RefCounted
	if asset == null:
		return
	var frames: Array = asset.get("frames")
	var signature_parts: PackedStringArray = []
	for frame in frames:
		signature_parts.append("%s:%d" % [str((frame as Object).get("id")), int((frame as Object).get("duration_ticks"))])
	var next_signature: String = "|".join(signature_parts)
	if next_signature != _structure_signature:
		_rebuild(frames, next_signature)
	_update_selection()


func _rebuild(frames: Array, signature: String) -> void:
	_structure_signature = signature
	for child in _frame_buttons.get_children():
		child.queue_free()
	_buttons_by_frame_id.clear()
	for index in range(frames.size()):
		var frame: Object = frames[index] as Object
		var frame_id: String = str(frame.get("id"))
		var duration: int = int(frame.get("duration_ticks"))
		var button: Button = Button.new()
		button.text = "FRAME %02d\n%d TICKS" % [index + 1, duration]
		button.custom_minimum_size = Vector2(92.0, 76.0)
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		ThemeFactory.style_button(button, false, ThemeFactory.ACCENT, 11, 8, 6)
		button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
		button.focus_mode = Control.FOCUS_ALL
		button.pressed.connect(_on_frame_pressed.bind(frame_id))
		_frame_buttons.add_child(button)
		_buttons_by_frame_id[frame_id] = button


func _update_selection() -> void:
	if session == null:
		return
	var selected_id: String = str(session.get("active_frame_id"))
	for frame_id_variant in _buttons_by_frame_id.keys():
		var frame_id: String = str(frame_id_variant)
		var button: Button = _buttons_by_frame_id[frame_id] as Button
		var selected: bool = frame_id == selected_id
		button.button_pressed = selected
		ThemeFactory.style_button(button, selected, ThemeFactory.ACCENT, 11, 8, 6)
		button.focus_mode = Control.FOCUS_ALL


func _on_frame_pressed(frame_id: String) -> void:
	if session != null:
		session.call("select_frame", frame_id)


func _on_session_changed() -> void:
	refresh()
