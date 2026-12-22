extends SceneTree
## Checks that editor and context-menu pointer latency instrumentation records callbacks.
## Run with: godot --headless --path . --script res://tests/button_latency_smoke.gd

const EDITOR_SCENE: PackedScene = preload("res://scenes/main.tscn")

var failed: int = 0

func _initialize() -> void:
	await process_frame
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(720, 1280)
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)

	var editor: Control = EDITOR_SCENE.instantiate() as Control
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(editor)
	await process_frame
	await process_frame

	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.index = 0
	touch.pressed = true
	touch.position = Vector2(20, 20)
	editor.call("_input", touch)
	var undo_button: Button = editor.get("_undo_btn") as Button
	undo_button.emit_signal("pressed")
	var metrics: Dictionary = editor.call("_get_performance_snapshot")
	_expect(int(metrics.get("input_to_callback_count", 0)) == 1, "toolbar input-to-callback event is counted")
	_expect(float(metrics.get("last_input_to_callback_ms", -1.0)) >= 0.0, "toolbar input-to-callback duration is recorded")
	_expect(undo_button.action_mode == BaseButton.ACTION_MODE_BUTTON_PRESS, "toolbar action is configured for pointer-down")

	# A completed long-press tooltip must not swallow the next tap on that button.
	var tooltip_button: Button = Button.new()
	root.add_child(tooltip_button)
	var tooltip_manager: Node = editor.get("tooltips") as Node
	editor.call("_bind_btn", tooltip_button, "Test", "Long-press help", Callable(self, "_record_test_button_action"))
	tooltip_manager.call("_start_hold", tooltip_button, "Test", "Long-press help", Vector2.ZERO)
	tooltip_manager.call("_process", 0.5)
	tooltip_manager.call("_release_hold", tooltip_button)
	tooltip_button.press()
	_expect(_test_button_action_count == 1, "tap after long-press tooltip still invokes its action")
	tooltip_button.queue_free()

	var menu: Node = editor.get("ctx_menu") as Node
	menu.call("_input", touch)
	menu.call("_invoke_callback", Callable(self, "_noop"), [])
	metrics = editor.call("_get_performance_snapshot")
	_expect(int(metrics.get("input_to_callback_count", 0)) == 2, "context-menu input-to-callback event is counted")

	editor.queue_free()
	viewport.queue_free()
	await process_frame
	print("Button latency smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)

var _test_button_action_count: int = 0

func _record_test_button_action() -> void:
	_test_button_action_count += 1

func _noop() -> void:
	pass

func _expect(condition: bool, label: String) -> void:
	if not condition:
		failed += 1
		push_error("FAIL: " + label)
