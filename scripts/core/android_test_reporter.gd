extends Node
## Captures rendered scenes and runtime diagnostics for device testing.
##
## Reports are written into the project checkout (res://) so Termux can collect
## them with ordinary Git commands. This reporter records evidence; it does not
## claim gameplay assertions passed.

const REPORT_DIR := "res://reports/android"
const REPORT_FILE := REPORT_DIR + "/latest_report.md"
const METRICS_SAMPLE_INTERVAL := 1.0

var _run_id: String = ""
var _run_started_at: String = ""
var _run_started_ticks: int = 0
var _tested_commit: String = "unavailable"
var _capture_request_id: int = 0
var _captured_scene_paths: Dictionary = {}
var _captures: Array[Dictionary] = []
var _startup_scene_status: String = "PENDING"
var _startup_scene_path: String = "unavailable"
var _scene_transition_count: int = 0
var _editor_startup_status: String = "NOT EXERCISED"
var _editor_startup_ms: float = -1.0
var _editor_startup_phases: Dictionary = {}
var _frame_count: int = 0
var _frame_time_total_ms: float = 0.0
var _frame_time_min_ms: float = INF
var _frame_time_max_ms: float = 0.0
var _metrics_sample_elapsed: float = 0.0
var _memory_current_bytes: float = 0.0
var _memory_peak_bytes: float = 0.0
var _object_count: float = 0.0


func _ready() -> void:
	_run_started_at = Time.get_datetime_string_from_system()
	_run_started_ticks = Time.get_ticks_msec()
	_run_id = _run_started_at.replace("-", "").replace(":", "").replace(" ", "_")
	if DisplayServer.get_name() == "headless":
		print("AndroidTestReporter: device report capture skipped in headless mode.")
		set_process(false)
		return
	_tested_commit = _read_git_commit()
	get_tree().scene_changed.connect(_on_scene_changed)
	_capture_startup_scene.call_deferred()


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	var frame_time_ms: float = delta * 1000.0
	_frame_count += 1
	_frame_time_total_ms += frame_time_ms
	_frame_time_min_ms = minf(_frame_time_min_ms, frame_time_ms)
	_frame_time_max_ms = maxf(_frame_time_max_ms, frame_time_ms)
	_metrics_sample_elapsed += delta
	if _metrics_sample_elapsed >= METRICS_SAMPLE_INTERVAL:
		_metrics_sample_elapsed = 0.0
		_sample_runtime_metrics()


func _exit_tree() -> void:
	if DisplayServer.get_name() != "headless" and _run_started_ticks > 0:
		_write_report()


func _sample_runtime_metrics() -> void:
	_memory_current_bytes = Performance.get_monitor(Performance.MEMORY_STATIC)
	_memory_peak_bytes = maxf(_memory_peak_bytes, _memory_current_bytes)
	_object_count = Performance.get_monitor(Performance.OBJECT_COUNT)


func _capture_startup_scene() -> void:
	await get_tree().process_frame
	var startup_scene: Node = get_tree().current_scene
	if startup_scene == null:
		_startup_scene_status = "FAIL"
		_write_report()
		return
	_startup_scene_path = startup_scene.scene_file_path
	var expected_startup_scene: String = str(
		ProjectSettings.get_setting("application/run/main_scene", "")
	)
	_startup_scene_status = "PASS"
	if _startup_scene_path != expected_startup_scene:
		_startup_scene_status = "FAIL"
	_request_scene_capture(startup_scene)


func _on_scene_changed() -> void:
	if _startup_scene_status == "PASS":
		_scene_transition_count += 1
	var current_scene: Node = get_tree().current_scene
	if current_scene != null:
		if current_scene.has_signal("startup_completed"):
			_editor_startup_status = "PENDING"
			var startup_callback: Callable = Callable(self, "_on_editor_startup_completed")
			if not current_scene.is_connected("startup_completed", startup_callback):
				current_scene.connect("startup_completed", startup_callback, CONNECT_ONE_SHOT)
			var diagnostics_callback: Callable = Callable(
				self, "_on_editor_startup_diagnostics_completed"
			)
			var has_diagnostics_signal: bool = current_scene.has_signal(
				"startup_diagnostics_completed"
			)
			var diagnostics_connected: bool = current_scene.is_connected(
				"startup_diagnostics_completed", diagnostics_callback
			)
			if has_diagnostics_signal and not diagnostics_connected:
				current_scene.connect(
					"startup_diagnostics_completed", diagnostics_callback, CONNECT_ONE_SHOT
				)
		_request_scene_capture(current_scene)


func _on_editor_startup_completed(duration_ms: float) -> void:
	_editor_startup_ms = duration_ms
	_editor_startup_status = "MEASURED"
	_write_report()


func _on_editor_startup_diagnostics_completed(phases: Dictionary) -> void:
	_editor_startup_phases = phases.duplicate()
	_write_report()


func _request_scene_capture(scene: Node) -> void:
	if not is_instance_valid(scene):
		return
	var scene_path: String = scene.scene_file_path
	if scene_path.is_empty():
		scene_path = str(scene.name)
	if _captured_scene_paths.has(scene_path):
		return

	_capture_request_id += 1
	var request_id: int = _capture_request_id
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw

	if request_id != _capture_request_id:
		return
	if not is_instance_valid(scene) or get_tree().current_scene != scene:
		return
	_capture_scene(scene_path)


func _capture_scene(scene_path: String) -> void:
	var absolute_report_dir: String = ProjectSettings.globalize_path(REPORT_DIR)
	var make_dir_error: Error = OK
	if not DirAccess.dir_exists_absolute(absolute_report_dir):
		make_dir_error = DirAccess.make_dir_recursive_absolute(absolute_report_dir)
	if make_dir_error != OK and make_dir_error != ERR_ALREADY_EXISTS:
		var directory_message: String = "AndroidTestReporter: cannot create report directory."
		var directory_error: String = "%s Error code: %d." % [directory_message, int(make_dir_error)]
		push_error(directory_error)
		return

	var scene_key: String = scene_path.get_file().get_basename().to_lower()
	if scene_key.is_empty():
		scene_key = "runtime"
	var screenshot_name: String = "latest_%s.png" % scene_key
	var screenshot_relative_path: String = REPORT_DIR + "/" + screenshot_name
	var screenshot_absolute_path: String = absolute_report_dir.path_join(screenshot_name)

	var captured_image: Image = get_viewport().get_texture().get_image()
	var capture_status: String = "CAPTURED"
	var capture_error: String = ""
	var image_size := Vector2i.ZERO
	if captured_image == null or captured_image.is_empty():
		capture_status = "FAILED"
		capture_error = "Viewport returned an empty image."
	else:
		image_size = captured_image.get_size()
		var save_error: Error = captured_image.save_png(screenshot_absolute_path)
		if save_error != OK:
			capture_status = "FAILED"
			capture_error = "PNG save failed with error code %d." % int(save_error)

	var capture: Dictionary = {
		"scene": scene_path,
		"screenshot": screenshot_relative_path,
		"captured_at": Time.get_datetime_string_from_system(),
		"status": capture_status,
		"resolution": "%dx%d" % [image_size.x, image_size.y],
		"error": capture_error,
	}
	_captures.append(capture)
	_captured_scene_paths[scene_path] = true
	_write_report()

	if capture_status == "CAPTURED":
		print("AndroidTestReporter: captured %s -> %s" % [scene_path, screenshot_relative_path])
	else:
		push_error("AndroidTestReporter: %s (%s)" % [capture_error, scene_path])


func _write_report() -> void:
	var absolute_report_dir: String = ProjectSettings.globalize_path(REPORT_DIR)
	if not DirAccess.dir_exists_absolute(absolute_report_dir):
		var make_dir_error: Error = DirAccess.make_dir_recursive_absolute(absolute_report_dir)
		if make_dir_error != OK and make_dir_error != ERR_ALREADY_EXISTS:
			var directory_error: String = "AndroidTestReporter: cannot create report directory."
			directory_error += " Error code: %d." % int(make_dir_error)
			push_error(directory_error)
			return

	var report_file: FileAccess = FileAccess.open(REPORT_FILE, FileAccess.WRITE)
	if report_file == null:
		var file_error: String = "AndroidTestReporter: cannot write %s." % REPORT_FILE
		file_error += " Error code: %d." % int(FileAccess.get_open_error())
		push_error(file_error)
		return

	_sample_runtime_metrics()
	var engine_info: Dictionary = Engine.get_version_info()
	var engine_version: String = str(engine_info.get("string", "unknown"))
	var project_name: String = str(ProjectSettings.get_setting("application/config/name", "DANKYANZ"))
	var viewport_size: Vector2i = Vector2i(get_viewport().get_visible_rect().size)
	var elapsed_seconds: float = float(Time.get_ticks_msec() - _run_started_ticks) / 1000.0
	var average_frame_ms: float = 0.0
	if _frame_count > 0:
		average_frame_ms = _frame_time_total_ms / float(_frame_count)
	var average_fps: float = float(_frame_count) / elapsed_seconds if elapsed_seconds > 0.0 else 0.0
	var min_fps: float = 1000.0 / _frame_time_max_ms if _frame_time_max_ms > 0.0 else 0.0
	var max_fps: float = 1000.0 / _frame_time_min_ms if _frame_time_min_ms < INF else 0.0
	var capture_failures: int = 0
	for capture: Dictionary in _captures:
		if str(capture.get("status", "")) != "CAPTURED":
			capture_failures += 1

	var report: String = "# Android Device Run Report\n\n"
	report += "- **Run ID:** %s\n" % _run_id
	report += "- **Started:** %s\n" % _run_started_at
	report += "- **Duration:** %.1f seconds\n" % elapsed_seconds
	report += "- **Project:** %s\n" % project_name
	report += "- **Godot:** %s\n" % engine_version
	report += "- **Platform:** %s\n" % OS.get_name()
	report += "- **Viewport:** %dx%d\n" % [viewport_size.x, viewport_size.y]
	report += "- **Git commit:** %s\n\n" % _tested_commit

	report += "## Automatic checks\n\n"
	report += "| Check | Result | Evidence |\n"
	report += "|---|---|---|\n"
	var expected_startup_scene: String = str(
		ProjectSettings.get_setting("application/run/main_scene", "")
	)
	var startup_evidence: String = "Loaded %s." % _startup_scene_path
	if _startup_scene_status != "PASS":
		startup_evidence = "Expected %s, got %s." % [
			expected_startup_scene, _startup_scene_path
		]
	report += "| Startup scene loaded | %s | %s |\n" % [
		_startup_scene_status, startup_evidence
	]
	var navigation_status: String = "PASS" if _scene_transition_count > 0 else "NOT EXERCISED"
	report += "| Scene navigation | %s | %d scene change signal(s). |\n" % [
		navigation_status, _scene_transition_count
	]
	var editor_startup_evidence: String = "Menu-to-usable-editor duration was not measured."
	if _editor_startup_status == "MEASURED":
		editor_startup_evidence = (
			"%.1f ms from R&D tap through canvas, timeline and inspector initialization."
			% _editor_startup_ms
		)
	report += "| Editor transition | %s | %s |\n" % [
		_editor_startup_status, editor_startup_evidence
	]
	var capture_status: String = "FAIL"
	if not _captures.is_empty() and capture_failures == 0:
		capture_status = "PASS"
	report += "| Screenshot capture | %s | %d captured, %d failed. |\n" % [
		capture_status, _captures.size() - capture_failures, capture_failures
	]
	report += "| Gameplay/editor behavior | NOT AUTOMATED | "
	report += "Requires interaction-level assertions; screenshots do not imply a pass. |\n"
	report += "| Engine debugger errors | NOT AVAILABLE | "
	report += "GDScript cannot read the complete Godot Output/Debugger log. |\n\n"

	if not _editor_startup_phases.is_empty():
		report += "## Editor startup phase timings\n\n"
		report += "| Phase | Duration |\n|---|---:|\n"
		var phase_order: Array[String] = [
			"theme",
			"state_load_and_normalize",
			"timers_and_signals",
			"overlay_construction",
			"workspace_construction",
			"performance_overlay",
			"layout_settle",
			"initial_controls",
			"canvas",
			"frame_strip",
			"timeline",
			"inspector",
			"preview",
		]
		var recorded_phase_total_ms: float = 0.0
		for phase_name in phase_order:
			if _editor_startup_phases.has(phase_name):
				var phase_duration_ms: float = float(_editor_startup_phases[phase_name])
				recorded_phase_total_ms += phase_duration_ms
				report += "| %s | %.1f ms |\n" % [
					phase_name.replace("_", " ").capitalize(),
					phase_duration_ms
				]
		var unaccounted_ms: float = maxf(
			0.0, _editor_startup_ms - recorded_phase_total_ms
		)
		report += "| Scene instantiation / unaccounted | %.1f ms |\n" % unaccounted_ms
		report += "\n"

	report += "## Runtime performance\n\n"
	report += "- **Frames observed:** %d\n" % _frame_count
	report += "- **Average FPS:** %.1f\n" % average_fps
	report += "- **Observed minimum FPS:** %.1f\n" % min_fps
	report += "- **Observed maximum FPS:** %.1f\n" % max_fps
	report += "- **Average frame time:** %.2f ms\n" % average_frame_ms
	report += "- **Longest observed frame:** %.2f ms\n" % _frame_time_max_ms
	report += "- **Current static memory:** %.1f MiB\n" % (_memory_current_bytes / 1048576.0)
	report += "- **Peak sampled static memory:** %.1f MiB\n" % (_memory_peak_bytes / 1048576.0)
	report += "- **Current object count:** %.0f\n\n" % _object_count
	report += "Performance values are observations, not pass/fail thresholds. "
	report += "Minimum/maximum FPS are derived from observed frame times.\n\n"

	report += "## Scene captures\n\n"
	if _captures.is_empty():
		report += "No scene screenshots were captured during this run.\n\n"
	for capture: Dictionary in _captures:
		report += "### %s\n\n" % str(capture.get("scene", "Unknown scene"))
		report += "- **Status:** %s\n" % str(capture.get("status", "UNKNOWN"))
		report += "- **Captured:** %s\n" % str(capture.get("captured_at", ""))
		report += "- **Image resolution:** %s\n" % str(capture.get("resolution", "unknown"))
		report += "- **Screenshot:** %s\n" % str(capture.get("screenshot", ""))
		var capture_error: String = str(capture.get("error", ""))
		if not capture_error.is_empty():
			report += "- **Error:** %s\n" % capture_error
		report += "\n"

	report += "## Interpretation\n\n"
	report += "A PASS confirms only the specific automatic check in its evidence column. "
	report += "It does not certify drawing, undo/redo, playback, persistence, touch accuracy, "
	report += "or overall gameplay.\n"
	report_file.store_string(report)
	report_file.close()


func _read_git_commit() -> String:
	var project_root: String = ProjectSettings.globalize_path("res://")
	var git_dir: String = project_root.path_join(".git")
	if FileAccess.file_exists(git_dir):
		var git_pointer: String = FileAccess.get_file_as_string(git_dir).strip_edges()
		if git_pointer.begins_with("gitdir: "):
			git_dir = git_pointer.trim_prefix("gitdir: ")
			if not git_dir.is_absolute_path():
				git_dir = project_root.path_join(git_dir)
			git_dir = git_dir.simplify_path()
	elif not DirAccess.dir_exists_absolute(git_dir):
		return "unavailable"

	var head_path: String = git_dir.path_join("HEAD")
	if not FileAccess.file_exists(head_path):
		return "unavailable"
	var head_value: String = FileAccess.get_file_as_string(head_path).strip_edges()
	if not head_value.begins_with("ref: "):
		return head_value if _looks_like_git_sha(head_value) else "unavailable"

	var ref_name: String = head_value.trim_prefix("ref: ")
	var loose_ref_path: String = git_dir.path_join(ref_name)
	if FileAccess.file_exists(loose_ref_path):
		var loose_value: String = FileAccess.get_file_as_string(loose_ref_path).strip_edges()
		if _looks_like_git_sha(loose_value):
			return loose_value

	var packed_refs_path: String = git_dir.path_join("packed-refs")
	if FileAccess.file_exists(packed_refs_path):
		for line: String in FileAccess.get_file_as_string(packed_refs_path).split("\n"):
			if line.is_empty() or line.begins_with("#") or line.begins_with("^"):
				continue
			var fields: PackedStringArray = line.split(" ", false, 2)
			if fields.size() == 2 and fields[1] == ref_name and _looks_like_git_sha(fields[0]):
				return fields[0]
	return "unavailable"


func _looks_like_git_sha(value: String) -> bool:
	return (value.length() == 40 or value.length() == 64) and value.is_valid_hex_number()
