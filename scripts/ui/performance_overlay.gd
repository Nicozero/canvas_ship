extends CanvasLayer
## Debug-only performance readout. Hidden by default and refreshed four times per second.

var metrics_provider: Callable
var _panel: PanelContainer
var _label: Label
var _refresh_accumulator: float = 0.0

func _init() -> void:
	layer = 100
	_panel = PanelContainer.new()
	_panel.position = Vector2(12, 12)
	_panel.custom_minimum_size = Vector2(500, 0)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.035, 0.045, 0.065, 0.92)
	panel_style.border_color = Color(0.35, 0.48, 0.62, 0.85)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(5)
	panel_style.content_margin_left = 9
	panel_style.content_margin_right = 9
	panel_style.content_margin_top = 7
	panel_style.content_margin_bottom = 7
	_panel.add_theme_stylebox_override("panel", panel_style)
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_color_override("font_color", Color("#e8edf5"))
	_label.add_theme_font_size_override("font_size", 11)
	_label.text = "Performance diagnostics"
	_panel.add_child(_label)
	_panel.visible = false
	add_child(_panel)

func setup(provider: Callable) -> void:
	metrics_provider = provider

func toggle_overlay() -> void:
	_panel.visible = not _panel.visible
	_refresh_accumulator = 1.0
	if _panel.visible:
		_refresh_text()

func _process(delta: float) -> void:
	if not _panel.visible:
		return
	_refresh_accumulator += delta
	if _refresh_accumulator < 0.25:
		return
	_refresh_accumulator = 0.0
	_refresh_text()

func _refresh_text() -> void:
	var fps: int = Engine.get_frames_per_second()
	var process_ms: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var physics_ms: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var memory_mb: float = float(Performance.get_monitor(Performance.MEMORY_STATIC)) / (1024.0 * 1024.0)
	var objects: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var nodes: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var draw_calls: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var primitives: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var metrics: Dictionary = metrics_provider.call() if metrics_provider.is_valid() else {}
	var domain_last: Dictionary = metrics.get("domain_last_ms", {})
	var domain_counts: Dictionary = metrics.get("domain_counts", {})
	var canvas_render: Dictionary = metrics.get("canvas_render", {})
	_label.text = "FPS %d  |  frame %.1f ms\nCPU %.2f ms  |  physics %.2f ms\nMemory %.1f MiB  |  objects %d  |  nodes %d\nDraw calls %d  |  primitives %d\nFull sync %d  |  scoped sync %d  |  last %.2f ms  |  max %.2f ms\nView ms: strip %.2f  timeline %.2f  inspector %.2f\nCanvas %.2f ms  |  preview %.2f ms  |  updates F%d T%d I%d\nCanvas CPU %.3f ms  |  texture update %.3f ms  |  dirty %d px\nCanvas refreshes incremental %d  |  full %d\nInput→callback %d  |  last %.2f ms  |  max %.2f ms\nButton callbacks %d  |  last %.2f ms  |  max %.2f ms" % [
		fps,
		1000.0 / maxf(1.0, float(fps)),
		process_ms,
		physics_ms,
		memory_mb,
		objects,
		nodes,
		draw_calls,
		primitives,
		int(metrics.get("full_sync_count", 0)),
		int(metrics.get("scoped_sync_count", 0)),
		float(metrics.get("last_sync_ms", 0.0)),
		float(metrics.get("max_sync_ms", 0.0)),
		float(domain_last.get("frame_strip", 0.0)),
		float(domain_last.get("timeline", 0.0)),
		float(domain_last.get("inspector", 0.0)),
		float(domain_last.get("canvas", 0.0)),
		float(domain_last.get("preview", 0.0)),
		int(domain_counts.get("frame_strip", 0)),
		int(domain_counts.get("timeline", 0)),
		int(domain_counts.get("inspector", 0)),
		float(canvas_render.get("last_composite_ms", 0.0)),
		float(canvas_render.get("last_texture_upload_ms", 0.0)),
		int(canvas_render.get("last_dirty_pixel_count", 0)),
		int(canvas_render.get("incremental_refresh_count", 0)),
		int(canvas_render.get("full_refresh_count", 0)),
		int(metrics.get("input_to_callback_count", 0)),
		float(metrics.get("last_input_to_callback_ms", 0.0)),
		float(metrics.get("max_input_to_callback_ms", 0.0)),
		int(metrics.get("button_action_count", 0)),
		float(metrics.get("last_button_action_ms", 0.0)),
		float(metrics.get("max_button_action_ms", 0.0))
	]
