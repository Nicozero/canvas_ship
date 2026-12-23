extends SceneTree

const RadialButton = preload("res://scripts/ui/radial_button.gd")

var _watchdog: SceneTreeTimer

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_watchdog = create_timer(20.0)
	_watchdog.timeout.connect(_on_watchdog_timeout)
	await _run_checks()


func _on_watchdog_timeout() -> void:
	push_error("Radial touch smoke: watchdog timeout before completion.")
	quit(1)


func _run_checks() -> void:
	print("Radial smoke: begin")
	var host := Control.new()
	host.size = Vector2(720, 1280)
	root.add_child(host)
	var radial: Control = RadialButton.new()
	radial.position = Vector2(12, 1208)
	host.add_child(radial)
	radial.configure("tools", "left", [
		{"id": "brush", "label": "Draw"},
		{"id": "erase", "label": "Erase"},
		{"id": "fill", "label": "Fill"},
		{"id": "pick", "label": "Pick"},
		{"id": "line", "label": "Line"},
		{"id": "rect", "label": "Rect"}
	], {}, "brush", 28.0, true)
	var actions: Array[String] = []
	radial.action_triggered.connect(func(value: String) -> void: actions.append(value))

	print("Radial smoke: direct swipe")
	# A direct swipe uses the same fan layout as a tap-open radial menu.
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.pressed = true
	down.position = Vector2(30, 30)
	radial.call("_gui_input", down)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = Vector2(30, -65)
	radial.call("_gui_input", drag)
	if not bool(radial.get("_swiping")):
		push_error("Radial smoke: swipe did not enter selection mode.")
		quit(1)
		return
	down.pressed = false
	down.position = drag.position
	radial.call("_gui_input", down)
	if actions.size() != 1 or actions[0] != "brush":
		push_error("Radial smoke: upward swipe did not select the top fan item.")
		quit(1)
		return

	print("Radial smoke: multi-touch ownership")
	# Secondary fingers cannot steal or finish the active gesture.
	down.pressed = true
	down.position = Vector2(30, 30)
	radial.call("_gui_input", down)
	var second := InputEventScreenTouch.new()
	second.index = 1
	second.pressed = true
	second.position = Vector2(30, 30)
	radial.call("_gui_input", second)
	second.pressed = false
	radial.call("_gui_input", second)
	if not bool(radial.get("_pressing")):
		push_error("Radial smoke: secondary release ended the primary gesture.")
		quit(1)
		return
	down.pressed = false
	radial.call("_gui_input", down)

	print("Radial smoke: palette tap and hold")
	# A short tap selects; the actual swatch Timer fires the hold-edit signal.
	var palette := RadialButton.new()
	palette.position = Vector2(648, 1208)
	host.add_child(palette)
	palette.configure("palette", "right", [
		{"id": "#22d3ee", "label": "#22d3ee", "color": Color("#22d3ee")},
		{"id": "#ff0000", "label": "#ff0000", "color": Color("#ff0000")}
	], {}, "#22d3ee", 28.0, true)
	palette.set("_fan_open", true)
	palette.call("_rebuild_fan_buttons")
	var swatch_buttons: Array = palette.get("_fan_buttons")
	if swatch_buttons.size() != 2:
		push_error("Radial smoke: palette fan did not build all swatches.")
		quit(1)
		return
	var edits: Array[String] = []
	var palette_actions: Array[String] = []
	palette.color_edit_requested.connect(func(value: String) -> void: edits.append(value))
	palette.action_triggered.connect(func(value: String) -> void: palette_actions.append(value))
	var tap_button: Button = swatch_buttons[0]
	tap_button.button_down.emit()
	tap_button.button_up.emit()
	tap_button.pressed.emit()
	if palette_actions.size() != 1 or palette_actions[0] != "#22d3ee" or not edits.is_empty():
		push_error("Radial smoke: a short swatch tap did not select the color.")
		quit(1)
		return
	palette.set("_fan_open", true)
	palette.call("_rebuild_fan_buttons")
	swatch_buttons = palette.get("_fan_buttons")
	var hold_button: Button = swatch_buttons[1]
	var hold_timer: Timer = hold_button.get_child(0) as Timer
	hold_timer.wait_time = 0.01
	hold_button.button_down.emit()
	await hold_timer.timeout
	palette.call("_on_swatch_tapped", hold_button, "#ff0000")
	if edits.size() != 1 or edits[0] != "#ff0000" or palette_actions.size() != 1:
		push_error("Radial smoke: holding a swatch did not edit without also selecting.")
		quit(1)
		return

	print("Radial smoke: palette layout")
	# All palette buttons remain distinct hit targets.
	var layout := Control.new()
	layout.size = Vector2(720, 1280)
	root.add_child(layout)
	var layout_radial: Control = RadialButton.new()
	layout_radial.position = Vector2(648, 1208)
	layout.add_child(layout_radial)
	var colors: Array = []
	for index in range(12):
		var hex := "#%06x" % (0x220000 + index * 0x101)
		colors.append({"id": hex, "label": hex, "color": Color(hex)})
	layout_radial.configure("palette", "right", colors, {}, "#220000", 28.0, true)
	layout_radial.set("_fan_open", true)
	layout_radial.call("_rebuild_fan_buttons")
	var buttons: Array = layout_radial.get("_fan_buttons")
	for i in range(buttons.size()):
		var rect_a := Rect2((buttons[i] as Control).position, (buttons[i] as Control).size)
		for j in range(i + 1, buttons.size()):
			var rect_b := Rect2((buttons[j] as Control).position, (buttons[j] as Control).size)
			if rect_a.intersects(rect_b):
				push_error("Radial smoke: palette fan hit targets overlap.")
				quit(1)
				return

	# The SceneTree owns these temporary controls and releases them at process exit.
	# Do not wait for a cleanup frame in this headless runner.
	print("Radial touch smoke: assertions complete")
	print("Radial touch smoke: 0 failed")
	quit(0)
