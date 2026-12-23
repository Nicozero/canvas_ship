extends Node
## Godot 4.8 Android reporter: screenshots, native errors, frame pacing,
## memory/object deltas, UI geometry audits, and editor performance snapshots.

const REPORT_DIR := "res://reports/android"
const FALLBACK_DIR := "user://reports/android"
const SAMPLE_INTERVAL := 1.0
const FLUSH_INTERVAL := 5.0
const SPIKE_COOLDOWN := 0.75
const SAMPLE_CAPACITY := 2000
const AUDIT_CAPACITY := 20
const MIB := 1048576.0


class RuntimeLogger extends Logger:
	const CAPACITY := 50
	var _mutex := Mutex.new()
	var _errors: Array[Dictionary] = []
	var _warnings: Array[Dictionary] = []
	var _dropped_errors: int = 0
	var _dropped_warnings: int = 0

	func _log_error(
		function: String, file: String, line: int, code: String,
		rationale: String, _editor_notify: bool, error_type: int,
		script_backtraces: Array[ScriptBacktrace]
	) -> void:
		var trace: String = ""
		for backtrace: ScriptBacktrace in script_backtraces:
			trace = backtrace.format()
			if not trace.is_empty():
				break
		var entry: Dictionary = {
			"type": _type_name(error_type),
			"message": rationale if not rationale.is_empty() else code,
			"code": code,
			"location": "%s:%d (%s)" % [file, line, function],
			"backtrace": trace.left(600)
		}
		_mutex.lock()
		if error_type == ERROR_TYPE_WARNING:
			if _warnings.size() < CAPACITY:
				_warnings.append(entry)
			else:
				_dropped_warnings += 1
		else:
			if _errors.size() < CAPACITY:
				_errors.append(entry)
			else:
				_dropped_errors += 1
		_mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		# Routine print output is intentionally excluded; never recurse from Logger.
		pass

	func snapshot() -> Dictionary:
		_mutex.lock()
		var result: Dictionary = {
			"errors": _errors.duplicate(true),
			"warnings": _warnings.duplicate(true),
			"dropped_errors": _dropped_errors,
			"dropped_warnings": _dropped_warnings
		}
		_mutex.unlock()
		return result

	func _type_name(error_type: int) -> String:
		match error_type:
			ERROR_TYPE_ERROR:
				return "ERROR"
			ERROR_TYPE_WARNING:
				return "WARNING"
			ERROR_TYPE_SCRIPT:
				return "SCRIPT"
			ERROR_TYPE_SHADER:
				return "SHADER"
			_:
				return "UNKNOWN_%d" % error_type


var _logger: RuntimeLogger
var _logger_installed: bool = false
var _active: bool = false
var _report_dir: String = REPORT_DIR
var _using_fallback: bool = false
var _run_id: String = ""
var _started_utc: String = ""
var _started_ticks: int = 0
var _git_commit: String = "unavailable"
var _capture_id: int = 0
var _captured: Dictionary = {}
var _captures: Array[Dictionary] = []
var _custom_checks: Array[Dictionary] = []
var _scene_metrics: Dictionary = {}
var _ui_audits: Dictionary = {}
var _editor_snapshot: Dictionary = {}
var _startup_status: String = "PENDING"
var _startup_path: String = "unavailable"
var _transition_count: int = 0
var _editor_startup_status: String = "NOT EXERCISED"
var _editor_startup_ms: float = -1.0
var _editor_startup_phases: Dictionary = {}
var _frame_count: int = 0
var _frame_total_ms: float = 0.0
var _frame_min_ms: float = INF
var _frame_max_ms: float = 0.0
var _steady := PackedFloat32Array()
var _steady_index: int = 0
var _steady_count: int = 0
var _cooldown: float = SPIKE_COOLDOWN
var _sample_elapsed: float = 0.0
var _flush_elapsed: float = 0.0
var _memory: float = 0.0
var _memory_peak: float = 0.0
var _objects: float = 0.0
var _nodes: float = 0.0
var _orphans: float = 0.0
var _orphan_peak: float = 0.0
var _base_memory: float = 0.0
var _base_objects: float = 0.0
var _base_nodes: float = 0.0
var _base_orphans: float = 0.0
var _has_baseline: bool = false


func _init() -> void:
	# Register before scene _ready callbacks to capture startup diagnostics.
	_logger = RuntimeLogger.new()
	OS.add_logger(_logger)
	_logger_installed = true


func _ready() -> void:
	_started_utc = Time.get_datetime_string_from_system(true)
	_started_ticks = Time.get_ticks_msec()
	_run_id = _started_utc.replace("-", "").replace(":", "").replace("T", "_")
	if DisplayServer.get_name() == "headless":
		print("AndroidTestReporter: device capture skipped in headless mode.")
		set_process(false)
		return
	_active = true
	_steady.resize(SAMPLE_CAPACITY)
	_git_commit = _read_git_commit()
	_resolve_report_dir()
	get_tree().scene_changed.connect(_on_scene_changed)
	_capture_startup.call_deferred()


func _process(delta: float) -> void:
	if not _active or delta <= 0.0:
		return
	var frame_ms: float = delta * 1000.0
	_frame_count += 1
	_frame_total_ms += frame_ms
	_frame_min_ms = minf(_frame_min_ms, frame_ms)
	_frame_max_ms = maxf(_frame_max_ms, frame_ms)
	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - delta)
	else:
		_record_steady(frame_ms)
	_sample_elapsed += delta
	if _sample_elapsed >= SAMPLE_INTERVAL:
		_sample_elapsed = fmod(_sample_elapsed, SAMPLE_INTERVAL)
		_sample_runtime()
	_flush_elapsed += delta
	if _flush_elapsed >= FLUSH_INTERVAL:
		_flush_elapsed = fmod(_flush_elapsed, FLUSH_INTERVAL)
		_write_report()


func _notification(what: int) -> void:
	if not _active:
		return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		_cooldown = SPIKE_COOLDOWN
		_write_report()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_cooldown = SPIKE_COOLDOWN


func _exit_tree() -> void:
	if _active:
		_write_report()
	if _logger_installed and _logger != null:
		OS.remove_logger(_logger)
		_logger_installed = false


## Optional hook for explicit device-side assertions.
func record_check(check_name: String, passed: bool, evidence: String = "") -> void:
	_custom_checks.append({
		"name": check_name,
		"result": "PASS" if passed else "FAIL",
		"evidence": evidence
	})
	_write_report()


func _resolve_report_dir() -> void:
	var primary: String = ProjectSettings.globalize_path(REPORT_DIR)
	if _ensure_dir(primary):
		_report_dir = REPORT_DIR
		return
	var fallback: String = ProjectSettings.globalize_path(FALLBACK_DIR)
	if _ensure_dir(fallback):
		_report_dir = FALLBACK_DIR
		_using_fallback = true


func _ensure_dir(path: String) -> bool:
	if not DirAccess.dir_exists_absolute(path):
		var error: Error = DirAccess.make_dir_recursive_absolute(path)
		if error != OK and error != ERR_ALREADY_EXISTS:
			return false
	var probe_path: String = path.path_join(".android_report_write_test")
	var probe: FileAccess = FileAccess.open(probe_path, FileAccess.WRITE)
	if probe == null:
		return false
	probe.close()
	DirAccess.remove_absolute(probe_path)
	return true


func _record_steady(frame_ms: float) -> void:
	_steady[_steady_index] = frame_ms
	_steady_index = (_steady_index + 1) % SAMPLE_CAPACITY
	if _steady_count < SAMPLE_CAPACITY:
		_steady_count += 1


func _sample_runtime() -> void:
	_memory = Performance.get_monitor(Performance.MEMORY_STATIC)
	_memory_peak = maxf(_memory_peak, _memory)
	_objects = Performance.get_monitor(Performance.OBJECT_COUNT)
	_nodes = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	_orphans = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	_orphan_peak = maxf(_orphan_peak, _orphans)
	if not _has_baseline:
		_base_memory = _memory
		_base_objects = _objects
		_base_nodes = _nodes
		_base_orphans = _orphans
		_has_baseline = true
	var scene: Node = get_tree().current_scene
	if is_instance_valid(scene) and scene.has_method("_get_performance_snapshot"):
		var value: Variant = scene.call("_get_performance_snapshot")
		if value is Dictionary:
			_editor_snapshot = (value as Dictionary).duplicate(true)


func _capture_startup() -> void:
	await get_tree().process_frame
	var scene: Node = get_tree().current_scene
	if scene == null:
		_startup_status = "FAIL"
		_write_report()
		return
	_startup_path = scene.scene_file_path
	var expected: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
	_startup_status = "PASS" if _startup_path == expected else "FAIL"
	_request_capture(scene)


func _on_scene_changed() -> void:
	_cooldown = SPIKE_COOLDOWN
	if _startup_status == "PASS":
		_transition_count += 1
	var scene: Node = get_tree().current_scene
	if scene != null:
		if scene.has_signal("startup_completed"):
			_editor_startup_status = "PENDING"
			var startup_callback: Callable = Callable(self, "_on_editor_startup_completed")
			if not scene.is_connected("startup_completed", startup_callback):
				scene.connect("startup_completed", startup_callback, CONNECT_ONE_SHOT)
			var diagnostics_callback: Callable = Callable(
				self, "_on_editor_startup_diagnostics_completed"
			)
			if (
				scene.has_signal("startup_diagnostics_completed")
				and not scene.is_connected("startup_diagnostics_completed", diagnostics_callback)
			):
				scene.connect(
					"startup_diagnostics_completed", diagnostics_callback, CONNECT_ONE_SHOT
				)
		_request_capture(scene)


func _on_editor_startup_completed(duration_ms: float) -> void:
	_editor_startup_ms = duration_ms
	_editor_startup_status = "MEASURED"
	_write_report()


func _on_editor_startup_diagnostics_completed(phases: Dictionary) -> void:
	_editor_startup_phases = phases.duplicate(true)
	_write_report()


func _request_capture(scene: Node) -> void:
	if not is_instance_valid(scene):
		return
	var path: String = scene.scene_file_path
	if path.is_empty():
		path = str(scene.name)
	if _captured.has(path):
		return
	_capture_id += 1
	var request: int = _capture_id
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if request != _capture_id or not is_instance_valid(scene):
		return
	if get_tree().current_scene != scene:
		return
	_sample_runtime()
	_record_scene_metrics(path)
	_ui_audits[path] = _audit_ui(scene)
	_capture_scene(path)


func _record_scene_metrics(path: String) -> void:
	_scene_metrics[path] = {
		"static_memory_mib": snappedf(_memory / MIB, 0.1),
		"static_memory_available": _memory > 0.0,
		"memory_delta_mib": snappedf((_memory - _base_memory) / MIB, 0.1),
		"object_count": int(_objects),
		"object_delta": int(_objects - _base_objects),
		"node_count": int(_nodes),
		"node_delta": int(_nodes - _base_nodes),
		"orphan_node_count": int(_orphans),
		"orphan_delta": int(_orphans - _base_orphans)
	}


func _capture_scene(path: String) -> void:
	var absolute_dir: String = ProjectSettings.globalize_path(_report_dir)
	if not _ensure_dir(absolute_dir):
		return
	var key: String = path.get_file().get_basename().to_lower()
	if key.is_empty():
		key = "runtime"
	var filename: String = "latest_%s.png" % key
	var relative_path: String = _report_dir.path_join(filename)
	var absolute_path: String = absolute_dir.path_join(filename)
	_cooldown = SPIKE_COOLDOWN
	var started_usec: int = Time.get_ticks_usec()
	var captured: Image = get_viewport().get_texture().get_image()
	var status: String = "CAPTURED"
	var failure: String = ""
	var dimensions := Vector2i.ZERO
	if captured == null or captured.is_empty():
		status = "FAILED"
		failure = "Viewport returned an empty image."
	else:
		dimensions = captured.get_size()
		var save_error: Error = captured.save_png(absolute_path)
		if save_error != OK:
			status = "FAILED"
			failure = "PNG save failed with error %d." % int(save_error)
	_captures.append({
		"scene": path,
		"screenshot": relative_path,
		"captured_at": Time.get_datetime_string_from_system(true),
		"status": status,
		"resolution": "%dx%d" % [dimensions.x, dimensions.y],
		"capture_ms": snappedf(float(Time.get_ticks_usec() - started_usec) / 1000.0, 0.1),
		"error": failure
	})
	_captured[path] = true
	_write_report()


func _audit_ui(root_node: Node) -> Dictionary:
	var viewport: Rect2 = get_viewport().get_visible_rect()
	var safe: Rect2 = _safe_viewport_rect(viewport)
	var dpi: float = float(DisplayServer.screen_get_dpi())
	var window_size: Vector2i = DisplayServer.window_get_size()
	var scale_x: float = float(window_size.x) / maxf(1.0, viewport.size.x)
	var minimum_px: float = 48.0
	if dpi > 0.0:
		minimum_px = (48.0 * dpi / 160.0) / maxf(0.1, scale_x)
	var nested: Array[String] = []
	var small: Array[String] = []
	var clipped: Array[String] = []
	_walk_controls(root_node, safe, minimum_px, nested, small, clipped)
	return {
		"nested_v_scrollbars": nested,
		"small_touch_targets": small,
		"safe_area_clips": clipped,
		"minimum_target_px": snappedf(minimum_px, 0.1),
		"screen_dpi": int(dpi)
	}


func _safe_viewport_rect(viewport: Rect2) -> Rect2:
	if OS.get_name() != "Android" and OS.get_name() != "iOS":
		return viewport
	var window_size: Vector2i = DisplayServer.window_get_size()
	var safe_area: Rect2i = DisplayServer.get_display_safe_area()
	if window_size.x <= 0 or window_size.y <= 0 or safe_area.size.x <= 0 or safe_area.size.y <= 0:
		return viewport
	var sx: float = viewport.size.x / float(window_size.x)
	var sy: float = viewport.size.y / float(window_size.y)
	return Rect2(
		Vector2(safe_area.position.x * sx, safe_area.position.y * sy),
		Vector2(safe_area.size.x * sx, safe_area.size.y * sy)
	)


func _walk_controls(
	node: Node, safe: Rect2, minimum_px: float,
	nested: Array[String], small: Array[String], clipped: Array[String]
) -> void:
	if node is Control:
		var control: Control = node as Control
		if not control.is_visible_in_tree():
			return
		if control is ScrollContainer:
			_check_nested_scroll(control as ScrollContainer, nested)
		if control is BaseButton or control is LineEdit:
			var rect: Rect2 = control.get_global_rect()
			if rect.size.x > 0.0 and rect.size.y > 0.0:
				if minf(rect.size.x, rect.size.y) < minimum_px and small.size() < AUDIT_CAPACITY:
					small.append("%s (%.0fx%.0f)" % [str(control.get_path()), rect.size.x, rect.size.y])
				if not safe.encloses(rect) and clipped.size() < AUDIT_CAPACITY:
					clipped.append("%s (%.0f,%.0f %.0fx%.0f)" % [
						str(control.get_path()), rect.position.x, rect.position.y,
						rect.size.x, rect.size.y
					])
	for child: Node in node.get_children():
		_walk_controls(child, safe, minimum_px, nested, small, clipped)


func _check_nested_scroll(scroll: ScrollContainer, findings: Array[String]) -> void:
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	if bar == null or not bar.is_visible_in_tree() or bar.max_value <= bar.page:
		return
	var ancestor: Node = scroll.get_parent()
	while ancestor != null:
		if ancestor is ScrollContainer:
			var parent_scroll: ScrollContainer = ancestor as ScrollContainer
			var parent_bar: VScrollBar = parent_scroll.get_v_scroll_bar()
			if parent_bar != null and parent_bar.is_visible_in_tree() and parent_bar.max_value > parent_bar.page:
				if findings.size() < 10:
					findings.append("%s inside %s" % [
						str(scroll.get_path()), str(parent_scroll.get_path())
					])
				return
		ancestor = ancestor.get_parent()


func _steady_stats() -> Dictionary:
	if _steady_count == 0:
		return {"count": 0, "p50_ms": 0.0, "p95_ms": 0.0, "p99_ms": 0.0, "max_ms": 0.0}
	var samples: Array[float] = []
	samples.resize(_steady_count)
	for index: int in _steady_count:
		samples[index] = _steady[index]
	samples.sort()
	return {
		"count": _steady_count,
		"p50_ms": snappedf(_percentile(samples, 0.50), 0.01),
		"p95_ms": snappedf(_percentile(samples, 0.95), 0.01),
		"p99_ms": snappedf(_percentile(samples, 0.99), 0.01),
		"max_ms": snappedf(samples[_steady_count - 1], 0.01)
	}


func _percentile(samples: Array[float], percentile: float) -> float:
	if samples.is_empty():
		return 0.0
	var index: int = int(ceil(float(samples.size()) * percentile)) - 1
	return samples[clampi(index, 0, samples.size() - 1)]


func _write_report() -> void:
	var absolute_dir: String = ProjectSettings.globalize_path(_report_dir)
	if not _ensure_dir(absolute_dir):
		return
	_sample_runtime()
	var steady: Dictionary = _steady_stats()
	var logs: Dictionary = _logger.snapshot()
	var payload: Dictionary = _build_payload(steady, logs)
	_write_atomic(_report_dir.path_join("latest_report.md"), _build_markdown(payload, steady, logs))
	_write_atomic(_report_dir.path_join("latest_report.json"), JSON.stringify(payload, "\t"))


func _capture_failures() -> int:
	var failures: int = 0
	for capture: Dictionary in _captures:
		if str(capture.get("status", "")) != "CAPTURED":
			failures += 1
	return failures


func _stale_screenshots() -> Array[String]:
	var stale: Array[String] = []
	var directory: DirAccess = DirAccess.open(_report_dir)
	if directory == null:
		return stale
	var current_files: Dictionary = {}
	for capture: Dictionary in _captures:
		current_files[str(capture.get("screenshot", "")).get_file()] = true
	for filename: String in directory.get_files():
		if (
			filename.begins_with("latest_") and filename.ends_with(".png")
			and not current_files.has(filename)
		):
			stale.append(filename)
	stale.sort()
	return stale


func _build_payload(steady: Dictionary, logs: Dictionary) -> Dictionary:
	var version: Dictionary = Engine.get_version_info()
	var viewport: Vector2i = Vector2i(get_viewport().get_visible_rect().size)
	var elapsed: float = float(Time.get_ticks_msec() - _started_ticks) / 1000.0
	var average_ms: float = _frame_total_ms / float(_frame_count) if _frame_count > 0 else 0.0
	var wall_fps: float = float(_frame_count) / elapsed if elapsed > 0.0 else 0.0
	var min_fps: float = 1000.0 / _frame_max_ms if _frame_max_ms > 0.0 else 0.0
	var max_fps: float = 1000.0 / _frame_min_ms if _frame_min_ms < INF else 0.0
	var errors: Array = logs.get("errors", [])
	var warnings: Array = logs.get("warnings", [])
	var error_count: int = errors.size() + int(logs.get("dropped_errors", 0))
	var warning_count: int = warnings.size() + int(logs.get("dropped_warnings", 0))
	return {
		"run_id": _run_id,
		"started_utc": _started_utc,
		"duration_seconds": snappedf(elapsed, 0.1),
		"project": str(ProjectSettings.get_setting("application/config/name", "DANKYANZ")),
		"godot_version": str(version.get("string", "unknown")),
		"platform": OS.get_name(),
		"report_dir": _report_dir,
		"used_fallback_dir": _using_fallback,
		"viewport": [viewport.x, viewport.y],
		"git_commit": _git_commit,
		"checks": {
			"startup_scene": _startup_status,
			"scene_navigation": "PASS" if _transition_count > 0 else "NOT EXERCISED",
			"editor_transition": _editor_startup_status,
			"screenshot_capture": "PASS" if not _captures.is_empty() and _capture_failures() == 0 else "FAIL",
			"runtime_errors": "PASS" if error_count == 0 else "FAIL",
			"custom": _custom_checks
		},
		"editor_startup": {
			"duration_ms": _editor_startup_ms,
			"phases_ms": _editor_startup_phases.duplicate(true)
		},
		"performance": {
			"frames": _frame_count,
			"wall_avg_fps": snappedf(wall_fps, 0.1),
			"frame_delta_total_s": snappedf(_frame_total_ms / 1000.0, 0.1),
			"avg_frame_ms": snappedf(average_ms, 0.01),
			"min_fps": snappedf(min_fps, 0.1),
			"max_fps": snappedf(max_fps, 0.1),
			"max_frame_ms": snappedf(_frame_max_ms, 0.01),
			"steady_state": steady,
			"static_memory_mib": snappedf(_memory / MIB, 0.1),
			"static_memory_available": _memory > 0.0,
			"peak_static_memory_mib": snappedf(_memory_peak / MIB, 0.1),
			"memory_delta_mib": snappedf((_memory - _base_memory) / MIB, 0.1),
			"object_count": int(_objects),
			"object_delta": int(_objects - _base_objects),
			"node_count": int(_nodes),
			"node_delta": int(_nodes - _base_nodes),
			"orphan_node_count": int(_orphans),
			"orphan_monitor_available": OS.is_debug_build(),
			"orphan_peak_count": int(_orphan_peak),
			"orphan_delta": int(_orphans - _base_orphans)
		},
		"scene_metrics": _scene_metrics,
		"ui_audits": _ui_audits,
		"editor_snapshot": _editor_snapshot,
		"stale_screenshots": _stale_screenshots(),
		"logs": {
			"error_count": error_count,
			"warning_count": warning_count,
			"dropped_errors": int(logs.get("dropped_errors", 0)),
			"dropped_warnings": int(logs.get("dropped_warnings", 0)),
			"errors": errors,
			"warnings": warnings
		},
		"captures": _captures
	}


func _build_markdown(payload: Dictionary, steady: Dictionary, logs: Dictionary) -> String:
	var checks: Dictionary = payload.get("checks", {})
	var perf: Dictionary = payload.get("performance", {})
	var report: String = "# Android Device Run Report\n\n"
	report += "- **Run ID:** %s\n" % str(payload.get("run_id", ""))
	report += "- **Started UTC:** %s\n" % str(payload.get("started_utc", ""))
	report += "- **Duration:** %.1f s; accumulated frame deltas %.1f s\n" % [
		float(payload.get("duration_seconds", 0.0)),
		float(perf.get("frame_delta_total_s", 0.0))
	]
	report += "- **Godot:** %s (%s)\n" % [
		str(payload.get("godot_version", "")), str(payload.get("platform", ""))
	]
	var viewport: Array = payload.get("viewport", [0, 0])
	report += "- **Viewport:** %dx%d\n" % [int(viewport[0]), int(viewport[1])]
	report += "- **Git commit:** %s\n" % str(payload.get("git_commit", ""))
	report += "- **Report directory:** %s%s\n\n" % [
		str(payload.get("report_dir", "")),
		" (user:// fallback)" if bool(payload.get("used_fallback_dir", false)) else ""
	]
	report += "## Automatic checks\n\n| Check | Result | Evidence |\n|---|---|---|\n"
	report += "| Startup scene | %s | %s |\n" % [str(checks.get("startup_scene", "")), _startup_path]
	report += "| Scene navigation | %s | %d transition(s) |\n" % [
		str(checks.get("scene_navigation", "")), _transition_count
	]
	var startup_evidence: String = "Menu-to-editor duration was not measured."
	if _editor_startup_status == "MEASURED":
		startup_evidence = "%.1f ms to usable editor" % _editor_startup_ms
	report += "| Editor transition | %s | %s |\n" % [
		_editor_startup_status, startup_evidence
	]
	report += "| Screenshot capture | %s | %d captured, %d failed |\n" % [
		str(checks.get("screenshot_capture", "")), _captures.size() - _capture_failures(),
		_capture_failures()
	]
	report += "| Runtime Logger | %s | %d errors, %d warnings |\n" % [
		str(checks.get("runtime_errors", "")),
		int(payload.get("logs", {}).get("error_count", 0)),
		int(payload.get("logs", {}).get("warning_count", 0))
	]
	for check: Dictionary in _custom_checks:
		report += "| %s | %s | %s |\n" % [
			str(check.get("name", "")), str(check.get("result", "")), str(check.get("evidence", ""))
		]
	report += "| Gameplay/editor behavior | NOT AUTOMATED | Use tests/ smoke suites and device interaction. |\n\n"
	if not _editor_startup_phases.is_empty():
		report += "## Editor startup phase timings\n\n"
		report += "| Phase | Duration |\n|---|---:|\n"
		var phase_order: Array[String] = [
			"theme", "state_load_and_normalize", "timers_and_signals",
			"overlay_construction", "workspace_construction", "performance_overlay",
			"layout_settle", "initial_controls", "canvas", "frame_strip",
			"timeline", "inspector", "preview"
		]
		var recorded_phase_total_ms: float = 0.0
		for phase_name: String in phase_order:
			if _editor_startup_phases.has(phase_name):
				var phase_duration_ms: float = float(_editor_startup_phases[phase_name])
				recorded_phase_total_ms += phase_duration_ms
				report += "| %s | %.1f ms |\n" % [
					phase_name.replace("_", " ").capitalize(), phase_duration_ms
				]
		var unaccounted_ms: float = maxf(0.0, _editor_startup_ms - recorded_phase_total_ms)
		report += "| Scene instantiation / unaccounted | %.1f ms |\n\n" % unaccounted_ms
	report += "## Performance\n\n"
	report += "- **Frames:** %d; wall average %.1f FPS; average delta %.2f ms\n" % [
		int(perf.get("frames", 0)), float(perf.get("wall_avg_fps", 0.0)),
		float(perf.get("avg_frame_ms", 0.0))
	]
	report += "- **Steady state (%d frames):** p50 %.2f ms, p95 %.2f ms, p99 %.2f ms, max %.2f ms\n" % [
		int(steady.get("count", 0)), float(steady.get("p50_ms", 0.0)),
		float(steady.get("p95_ms", 0.0)), float(steady.get("p99_ms", 0.0)),
		float(steady.get("max_ms", 0.0))
	]
	report += "- **All-frame max:** %.2f ms (%.1f minimum FPS)\n" % [
		float(perf.get("max_frame_ms", 0.0)), float(perf.get("min_fps", 0.0))
	]
	report += "- **Static memory:** %.1f MiB current, %.1f MiB peak, delta %.1f MiB\n" % [
		float(perf.get("static_memory_mib", 0.0)),
		float(perf.get("peak_static_memory_mib", 0.0)),
		float(perf.get("memory_delta_mib", 0.0))
	]
	report += "- **Objects:** %d (%+d); **nodes:** %d (%+d); **orphans:** %d (%+d, %d peak)\n\n" % [
		int(perf.get("object_count", 0)), int(perf.get("object_delta", 0)),
		int(perf.get("node_count", 0)), int(perf.get("node_delta", 0)),
		int(perf.get("orphan_node_count", 0)), int(perf.get("orphan_delta", 0)),
		int(perf.get("orphan_peak_count", 0))
	]
	if not bool(perf.get("static_memory_available", false)) or not bool(perf.get("orphan_monitor_available", false)):
		report += "> Static memory and/or orphan-node monitoring is unavailable in this build (expected in release exports).\n\n"
	if not _editor_snapshot.is_empty():
		report += "## Editor performance snapshot\n\n"
		report += "- **Syncs:** %s full, %s scoped; last %.2f ms, max %.2f ms\n" % [
			str(_editor_snapshot.get("full_sync_count", 0)),
			str(_editor_snapshot.get("scoped_sync_count", 0)),
			float(_editor_snapshot.get("last_sync_ms", 0.0)),
			float(_editor_snapshot.get("max_sync_ms", 0.0))
		]
		report += "- **Input latency:** last %.2f ms, max %.2f ms\n" % [
			float(_editor_snapshot.get("last_input_to_callback_ms", 0.0)),
			float(_editor_snapshot.get("max_input_to_callback_ms", 0.0))
		]
		report += "- **Button action:** last %.2f ms, max %.2f ms\n" % [
			float(_editor_snapshot.get("last_button_action_ms", 0.0)),
			float(_editor_snapshot.get("max_button_action_ms", 0.0))
		]
		report += "- **Domain counts:** %s\n" % JSON.stringify(_editor_snapshot.get("domain_counts", {}))
		report += "- **Domain last ms:** %s\n" % JSON.stringify(_editor_snapshot.get("domain_last_ms", {}))
		report += "- **Canvas render:** %s\n\n" % JSON.stringify(_editor_snapshot.get("canvas_render", {}))
	report += "## Per-scene diagnostics\n\n"
	for scene_path: String in _scene_metrics:
		var metrics: Dictionary = _scene_metrics[scene_path]
		var audit: Dictionary = _ui_audits.get(scene_path, {})
		report += "### %s\n\n" % scene_path
		report += "- Memory: %.1f MiB (%+.1f MiB from startup); objects %d (%+d); nodes %d (%+d); orphans %d (%+d)\n" % [
			float(metrics.get("static_memory_mib", 0.0)),
			float(metrics.get("memory_delta_mib", 0.0)),
			int(metrics.get("object_count", 0)), int(metrics.get("object_delta", 0)),
			int(metrics.get("node_count", 0)), int(metrics.get("node_delta", 0)),
			int(metrics.get("orphan_node_count", 0)), int(metrics.get("orphan_delta", 0))
		]
		report += "- UI findings: %d nested scrolls, %d small targets, %d safe-area clips\n\n" % [
			(audit.get("nested_v_scrollbars", []) as Array).size(),
			(audit.get("small_touch_targets", []) as Array).size(),
			(audit.get("safe_area_clips", []) as Array).size()
		]
	report += "## Captures\n\n"
	for capture: Dictionary in _captures:
		report += "- **%s:** %s, %s, %.1f ms (%s)\n" % [
			str(capture.get("scene", "")), str(capture.get("status", "")),
			str(capture.get("resolution", "")), float(capture.get("capture_ms", 0.0)),
			str(capture.get("screenshot", ""))
		]
	var stale_files: Array = payload.get("stale_screenshots", [])
	if not stale_files.is_empty():
		report += "\n## Stale screenshots from unvisited scenes\n\n"
		for filename: String in stale_files:
			report += "- %s\n" % filename
		report += "\nThese files were left untouched; they are not evidence from this run.\n"
	var errors: Array = logs.get("errors", [])
	var warnings: Array = logs.get("warnings", [])
	if not errors.is_empty():
		report += "\n## Captured errors\n\n"
		for entry: Dictionary in errors:
			report += "- **[%s]** %s (%s)\n" % [
				str(entry.get("type", "")), str(entry.get("message", "")),
				str(entry.get("location", ""))
			]
	if not warnings.is_empty():
		report += "\n## Captured warnings (%d shown)\n\n" % warnings.size()
		for entry: Dictionary in warnings.slice(0, 10):
			report += "- %s (%s)\n" % [
				str(entry.get("message", "")), str(entry.get("location", ""))
			]
	report += "\nA PASS applies only to its named automatic check. UI audits are diagnostic "
	report += "findings, not full accessibility certification. Gameplay still requires "
	report += "interaction tests and real-device exercise.\n"
	return report


func _write_atomic(path: String, content: String) -> void:
	var temporary: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(content)
	file.flush()
	file.close()
	var error: Error = DirAccess.rename_absolute(
		ProjectSettings.globalize_path(temporary),
		ProjectSettings.globalize_path(path)
	)
	if error != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))


func _read_git_commit() -> String:
	var root_path: String = ProjectSettings.globalize_path("res://")
	var git_dir: String = root_path.path_join(".git")
	if FileAccess.file_exists(git_dir):
		var pointer: String = FileAccess.get_file_as_string(git_dir).strip_edges()
		if pointer.begins_with("gitdir: "):
			git_dir = pointer.trim_prefix("gitdir: ")
			if not git_dir.is_absolute_path():
				git_dir = root_path.path_join(git_dir)
			git_dir = git_dir.simplify_path()
	elif not DirAccess.dir_exists_absolute(git_dir):
		return "unavailable"
	var head_path: String = git_dir.path_join("HEAD")
	if not FileAccess.file_exists(head_path):
		return "unavailable"
	var head: String = FileAccess.get_file_as_string(head_path).strip_edges()
	if not head.begins_with("ref: "):
		return head if _valid_sha(head) else "unavailable"
	var ref_name: String = head.trim_prefix("ref: ")
	var loose: String = git_dir.path_join(ref_name)
	if FileAccess.file_exists(loose):
		var value: String = FileAccess.get_file_as_string(loose).strip_edges()
		if _valid_sha(value):
			return value
	var packed: String = git_dir.path_join("packed-refs")
	if FileAccess.file_exists(packed):
		for line: String in FileAccess.get_file_as_string(packed).split("\n"):
			if line.is_empty() or line.begins_with("#") or line.begins_with("^"):
				continue
			var fields: PackedStringArray = line.split(" ", false, 2)
			if fields.size() == 2 and fields[1] == ref_name and _valid_sha(fields[0]):
				return fields[0]
	return "unavailable"


func _valid_sha(value: String) -> bool:
	return (value.length() == 40 or value.length() == 64) and value.is_valid_hex_number()
