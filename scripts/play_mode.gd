extends Control
## Standalone entry point for the Play menu. Uses the existing sandbox without building the editor.

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")
const StudioState = preload("res://scripts/core/state.gd")
const PlaytestOverlay = preload("res://scripts/ui/playtest_overlay.gd")

var _loading_layer: CanvasLayer
var _studio_state: StudioState
var _playtest: PlaytestOverlay

func _ready() -> void:
	_show_loading()
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_studio_state = StudioState.new()
	_playtest = PlaytestOverlay.new()
	_playtest.name = "PlaytestOverlay"
	_playtest.exit_button_text = "← Menu"
	add_child(_playtest)
	_playtest.setup(_studio_state)
	_playtest.exited.connect(_return_to_menu)
	_loading_layer.queue_free()
	_playtest.open_playtest()

func _show_loading() -> void:
	_loading_layer = CanvasLayer.new()
	_loading_layer.layer = 120
	add_child(_loading_layer)
	var shade := ColorRect.new()
	shade.color = ThemeFactory.BG_ROOT
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_layer.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading_layer.add_child(center)
	var label := ThemeFactory.make_label("LOADING PLAY MODE...", 14, ThemeFactory.ACCENT)
	center.add_child(label)

func _return_to_menu() -> void:
	var error: Error = get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
	if error != OK:
		push_error("Could not return to main menu. Error code: %s" % error)
