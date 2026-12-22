extends SceneTree

const PerformanceOverlay = preload("res://scripts/ui/performance_overlay.gd")
const ContextMenu = preload("res://scripts/ui/context_menu.gd")

var failed: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(condition: bool, label: String) -> void:
	if not condition:
		failed += 1
		push_error("FAIL: " + label)

func _run() -> void:
	var overlay: CanvasLayer = PerformanceOverlay.new()
	root.add_child(overlay)
	overlay.setup(func() -> Dictionary:
		return {
			"full_sync_count": 3,
			"scoped_sync_count": 12,
			"last_sync_ms": 1.25,
			"max_sync_ms": 4.5,
			"input_to_callback_count": 4,
			"last_input_to_callback_ms": 0.35,
			"max_input_to_callback_ms": 1.2,
			"button_action_count": 5,
			"last_button_action_ms": 2.3,
			"max_button_action_ms": 8.1,
			"domain_last_ms": {"frame_strip": 0.3, "timeline": 0.4, "inspector": 0.5, "canvas": 0.6, "preview": 0.7},
			"domain_counts": {"frame_strip": 2, "timeline": 3, "inspector": 4}
		}
	)
	var panel: PanelContainer = overlay.get("_panel")
	var label: Label = panel.get_child(0)
	_expect(not panel.visible, "performance overlay is hidden by default")
	overlay.toggle_overlay()
	await process_frame
	_expect(panel.visible, "performance overlay toggles on")
	_expect(label.text.contains("FPS"), "performance overlay displays frame rate")
	_expect(label.text.contains("Memory"), "performance overlay displays memory usage")
	_expect(label.text.contains("Full sync 3"), "performance overlay displays editor sync counters")
	_expect(label.text.contains("scoped sync 12"), "performance overlay displays scoped sync counters")
	_expect(label.text.contains("View ms: strip 0.30"), "performance overlay displays per-view refresh timings")
	_expect(label.text.contains("Input→callback 4"), "performance overlay displays input-to-callback count")
	_expect(label.text.contains("last 0.35 ms"), "performance overlay displays input-to-callback latency")
	_expect(label.text.contains("Button callbacks 5"), "performance overlay displays button callback count")
	_expect(label.text.contains("last 2.30 ms"), "performance overlay displays last button callback duration")
	var menu: Node = ContextMenu.new()
	root.add_child(menu)
	var observed: Dictionary = {"action_value": 0, "duration_ms": -1.0}
	menu.set("action_timing_callback", func(duration_ms: float) -> void: observed["duration_ms"] = duration_ms)
	var action: Callable = func(value: int) -> void: observed["action_value"] = value
	menu.call("_invoke_callback", action, [7])
	_expect(int(observed["action_value"]) == 7, "context menu callback receives its arguments")
	_expect(float(observed["duration_ms"]) >= 0.0, "context menu reports callback duration")
	menu.queue_free()
	overlay.toggle_overlay()
	_expect(not panel.visible, "performance overlay toggles off")
	overlay.queue_free()
	await process_frame
	print("Performance overlay smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)
