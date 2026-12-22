extends Control
## First isolated Editor v2 workspace slice for ship artwork.
## It provides a read-only canvas projection, frame/layer selection, and viewport zoom.
## Weapon profiles and mounted-component editing are deliberately not part of this view.

signal exit_requested

const EditorSessionScript = preload("res://editor_v2/application/editor_session.gd")
const ThemeFactory = preload("res://scripts/core/theme_factory.gd")

@onready var _back_button: Button = %BackButton
@onready var _zoom_out_button: Button = %ZoomOutButton
@onready var _zoom_in_button: Button = %ZoomInButton
@onready var _zoom_label: Label = %ZoomLabel
@onready var _canvas_view: Control = %CanvasView
@onready var _timeline_view: ScrollContainer = %TimelineView
@onready var _layer_panel: PanelContainer = %LayerPanel

var session: RefCounted


func _ready() -> void:
	theme = ThemeFactory.make_app_theme()
	ThemeFactory.style_panel(%TopBar as PanelContainer, ThemeFactory.BG_PANEL, ThemeFactory.BORDER, 10, 8, 6)
	ThemeFactory.style_panel(%CanvasPanel as PanelContainer, ThemeFactory.BG_PANEL, ThemeFactory.BORDER, 10, 8, 8)
	ThemeFactory.style_panel(%TimelinePanel as PanelContainer, ThemeFactory.BG_PANEL, ThemeFactory.BORDER, 10, 8, 6)
	ThemeFactory.style_button(_back_button, false, ThemeFactory.TEXT_DIM, 13, 10, 8)
	ThemeFactory.style_button(_zoom_out_button, false, ThemeFactory.ACCENT, 18, 8, 6)
	ThemeFactory.style_button(_zoom_in_button, false, ThemeFactory.ACCENT, 18, 8, 6)
	for button in [_back_button, _zoom_out_button, _zoom_in_button]:
		button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
		button.focus_mode = Control.FOCUS_ALL
	_back_button.pressed.connect(_on_back_pressed)
	_zoom_out_button.pressed.connect(_on_zoom_out_pressed)
	_zoom_in_button.pressed.connect(_on_zoom_in_pressed)
	_back_button.grab_focus()


## Binds only the ship profile. Other profile categories and mounted components are
## intentionally excluded from this first workspace to keep its scope narrow.
func bind_project(project: RefCounted) -> bool:
	if project == null or project.call("get_profile", "ship") == null:
		return false
	var next_session: RefCounted = EditorSessionScript.new()
	if not bool(next_session.call("bind_project", project)):
		return false
	if str(next_session.get("active_profile_id")) != "ship":
		if not bool(next_session.call("select_profile", "ship")):
			return false
	session = next_session
	session.changed.connect(_on_session_changed)
	_canvas_view.call("bind_session", session)
	_timeline_view.call("bind_session", session)
	_layer_panel.call("bind_session", session)
	_on_session_changed()
	return true


func get_session() -> RefCounted:
	return session


func _on_session_changed() -> void:
	if session == null:
		return
	_canvas_view.call("refresh_preview")
	_timeline_view.call("refresh")
	_layer_panel.call("refresh")
	_zoom_label.text = "%d%%" % roundi(float(session.get("zoom")) * 100.0)


func _on_back_pressed() -> void:
	exit_requested.emit()


func _on_zoom_out_pressed() -> void:
	if session != null:
		session.call("set_zoom", float(session.get("zoom")) / 1.25)


func _on_zoom_in_pressed() -> void:
	if session != null:
		session.call("set_zoom", float(session.get("zoom")) * 1.25)
