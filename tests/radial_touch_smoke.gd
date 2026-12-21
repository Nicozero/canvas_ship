extends SceneTree

const RadialButton = preload("res://scripts/ui/radial_button.gd")

func _initialize() -> void:
	var radial: Control = RadialButton.new()
	root.add_child(radial)
	radial.size = Vector2(60, 60)
	radial.configure("tools", "left", [], {"right": "brush"}, "", 20.0, true)
	var actions: Array[String] = []
	radial.action_triggered.connect(func(value: String) -> void: actions.append(value))

	# The second finger must not replace or finish the first finger's swipe.
	var first_down := InputEventScreenTouch.new()
	first_down.index = 0
	first_down.pressed = true
	first_down.position = Vector2(30, 30)
	radial.call("_gui_input", first_down)

	var second_down := InputEventScreenTouch.new()
	second_down.index = 1
	second_down.pressed = true
	second_down.position = Vector2(30, 30)
	radial.call("_gui_input", second_down)

	var second_drag := InputEventScreenDrag.new()
	second_drag.index = 1
	second_drag.position = Vector2(58, 30)
	radial.call("_gui_input", second_drag)
	if bool(radial.get("_swiping")):
		push_error("Radial touch smoke: secondary finger initiated a swipe.")
		quit(1)
		return

	var first_drag := InputEventScreenDrag.new()
	first_drag.index = 0
	first_drag.position = Vector2(58, 30)
	radial.call("_gui_input", first_drag)
	second_down.pressed = false
	radial.call("_gui_input", second_down)
	if not bool(radial.get("_pressing")):
		push_error("Radial touch smoke: secondary release ended the active gesture.")
		quit(1)
		return

	first_down.pressed = false
	first_down.position = first_drag.position
	radial.call("_gui_input", first_down)
	if actions.size() != 1 or actions[0] != "brush":
		push_error("Radial touch smoke: active finger did not trigger its swipe shortcut.")
		quit(1)
		return

	# A secondary finger must not turn a primary tap into an early open/close.
	first_down.pressed = true
	first_down.position = Vector2(30, 30)
	radial.call("_gui_input", first_down)
	second_down.pressed = true
	second_down.position = Vector2(30, 30)
	radial.call("_gui_input", second_down)
	second_down.pressed = false
	radial.call("_gui_input", second_down)
	if not bool(radial.get("_pressing")):
		push_error("Radial touch smoke: secondary release cancelled the primary tap.")
		quit(1)
		return
	first_down.pressed = false
	radial.call("_gui_input", first_down)
	if not bool(radial.get("_fan_open")):
		push_error("Radial touch smoke: primary tap did not open the radial fan.")
		quit(1)
		return

	# Palette fan buttons must have separate tap targets instead of overlapping.
	var host: Control = Control.new()
	host.size = Vector2(720, 1280)
	root.add_child(host)
	var palette_radial: Control = RadialButton.new()
	host.add_child(palette_radial)
	palette_radial.size = Vector2(60, 60)
	var palette_items: Array = []
	for i in range(12):
		palette_items.append({"id": "#22d3ee", "label": "Color", "color": Color.CYAN})
	palette_radial.call("configure", "palette", "right", palette_items, {}, "#22d3ee", 38.0, true)
	palette_radial.set("_fan_open", true)
	palette_radial.call("_rebuild_fan_buttons")
	var fan_buttons: Array = palette_radial.get("_fan_buttons")
	for i in range(fan_buttons.size()):
		var button_a: Control = fan_buttons[i]
		var center_a: Vector2 = button_a.position + button_a.size * 0.5
		for j in range(i + 1, fan_buttons.size()):
			var button_b: Control = fan_buttons[j]
			var center_b: Vector2 = button_b.position + button_b.size * 0.5
			if center_a.distance_to(center_b) < 39.0:
				push_error("Radial touch smoke: palette fan tap targets overlap.")
				quit(1)
				return

	radial.queue_free()
	host.queue_free()
	await process_frame
	print("Radial touch smoke: 0 failed")
	quit(0)
