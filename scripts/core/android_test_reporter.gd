extends Node
## Captures rendered scenes and writes a Git-friendly Android device report.
##
## This runs in the Godot editor and writes into the project checkout (res://),
## so Termux can collect the output with ordinary git commands.

const REPORT_DIR := "res://reports/android"
const REPORT_FILE := REPORT_DIR + "/latest_report.md"

var _run_id: String = ""
var _run_started_at: String = ""
var _tested_commit: String = "unavailable"
var _capture_request_id: int = 0
var _captured_scene_paths: Dictionary = {}
var _captures: Array[Dictionary] = []

func _ready() -> void:
	_run_started_at = Time.get_datetime_string_from_system()
	_run_id = _run_started_at.replace("-", "").replace(":", "").replace(" ", "_")
	if DisplayServer.get_name() == "headless":
		print("AndroidTestReporter: visual capture skipped in headless mode.")
		return
	_tested_commit = _read_git_commit()
	get_tree().scene_changed.connect(_on_scene_changed)
	_capture_startup_scene.call_deferred()


func _capture_startup_scene() -> void:
	await get_tree().process_frame
	var startup_scene: Node = get_tree().current_scene
	if startup_scene != null:
		_request_scene_capture(startup_scene)


func _on_scene_changed() -> void:
	var current_scene: Node = get_tree().current_scene
	if current_scene != null:
		_request_scene_capture(current_scene)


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
	_ensure_manual_checklist()
	var report_file: FileAccess = FileAccess.open(REPORT_FILE, FileAccess.WRITE)
	if report_file == null:
		var file_error: String = "AndroidTestReporter: cannot write %s." % REPORT_FILE
		file_error += " Error code: %d." % int(FileAccess.get_open_error())
		push_error(file_error)
		return

	var engine_info: Dictionary = Engine.get_version_info()
	var engine_version: String = str(engine_info.get("string", "unknown"))
	var project_name: String = str(ProjectSettings.get_setting("application/config/name", "DANKYANZ"))
	var viewport_size: Vector2i = Vector2i(get_viewport().get_visible_rect().size)
	var report: String = "# Android Device Run Report\n\n"
	report += "- **Run ID:** %s\n" % _run_id
	report += "- **Started:** %s\n" % _run_started_at
	report += "- **Project:** %s\n" % project_name
	report += "- **Godot:** %s\n" % engine_version
	report += "- **Platform:** %s\n" % OS.get_name()
	report += "- **Viewport:** %dx%d\n" % [viewport_size.x, viewport_size.y]
	report += "- **Git commit:** %s\n\n" % _tested_commit
	report += "## Scene captures\n\n"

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

	report += "## Verification notes\n\n"
	report += "- **Result:** Visual captures only; gameplay and editor assertions are not evaluated.\n"
	report += ("- **Runtime errors:** GDScript cannot read the complete engine log. "
		+ "Check Godot Output and Debugger for script errors.\n")
	report += "- **Manual checks:** See [manual_checks.md](manual_checks.md); this file is preserved between runs.\n"
	report_file.store_string(report)
	report_file.close()


func _ensure_manual_checklist() -> void:
	var checklist_path: String = REPORT_DIR + "/manual_checks.md"
	if FileAccess.file_exists(checklist_path):
		return

	var checklist_file: FileAccess = FileAccess.open(checklist_path, FileAccess.WRITE)
	if checklist_file == null:
		var checklist_error: String = "AndroidTestReporter: cannot create %s." % checklist_path
		checklist_error += " Error code: %d." % int(FileAccess.get_open_error())
		push_error(checklist_error)
		return

	var checklist: String = "# Android Manual Test Checklist\n\n"
	checklist += "Keep this file alongside latest_report.md. It is created once and is not overwritten on later runs.\n"
	checklist += "Before testing, write the device/model and test date below. Change each result from NOT TESTED to PASS or FAIL, and add reproduction details for failures.\n\n"
	checklist += "- **Device / Android version:** NOT RECORDED\n"
	checklist += "- **Tester:** NOT RECORDED\n"
	checklist += "- **Test date:** NOT RECORDED\n"
	checklist += "- **Tested build / commit:** See latest_report.md\n\n"
	checklist += "| Area | Result | Notes / reproduction steps |\n"
	checklist += "|---|---|---|\n"
	checklist += "| App launches to Main Menu | NOT TESTED | |\n"
	checklist += "| Main Menu opens Asset Studio without a long freeze | NOT TESTED | |\n"
	checklist += "| Draw, erase and fill work | NOT TESTED | |\n"
	checklist += "| Fast strokes and repeated taps remain responsive | NOT TESTED | |\n"
	checklist += "| Undo and redo restore the expected pixels | NOT TESTED | |\n"
	checklist += "| Preview playback runs independently of editor canvas playback | NOT TESTED | |\n"
	checklist += "| Frame selection and timeline editing work | NOT TESTED | |\n"
	checklist += "| Layer selection and layer operations work | NOT TESTED | |\n"
	checklist += "| Touch gestures and toolbar buttons respond correctly | NOT TESTED | |\n"
	checklist += "| Save, close/reopen and load preserve the project | NOT TESTED | |\n"
	checklist += "| No script errors appear in Godot Output / Debugger | NOT TESTED | |\n\n"
	checklist += "## Additional observations\n\n"
	checklist += "Record unexpected behavior, steps to reproduce, and whether the issue is repeatable.\n"
	checklist_file.store_string(checklist)
	checklist_file.close()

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
