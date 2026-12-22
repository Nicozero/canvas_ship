extends SceneTree

const PerformanceOverlay = preload("res://scripts/ui/performance_overlay.gd")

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
	overlay.toggle_overlay()
	_expect(not panel.visible, "performance overlay toggles off")
	overlay.queue_free()
	await process_frame
	print("Performance overlay smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)
