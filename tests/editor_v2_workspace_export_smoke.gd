extends SceneTree
## Verifies the workspace Export button writes the selected frame's compositor output.
## Run: godot --headless --path . --script res://tests/editor_v2_workspace_export_smoke.gd

const WorkspaceScene: PackedScene = preload("res://editor_v2/views/editor_workspace.tscn")
const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const ProjectDocumentScript = preload("res://editor_v2/domain/project_document.gd")
const EditorSessionScript = preload("res://editor_v2/application/editor_session.gd")
const CommandHistoryScript = preload("res://editor_v2/commands/command_history.gd")
const AssetCompositorScript = preload("res://editor_v2/services/asset_compositor.gd")

const EXPORT_PATH: String = "user://editor_v2_exports/workspace_export_custom.png"

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	_cleanup()
	await _verify_selected_frame_export()
	_cleanup()
	print("Editor v2 workspace export smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _verify_selected_frame_export() -> void:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = Vector2i(720, 1280)
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var workspace: Control = WorkspaceScene.instantiate() as Control
	workspace.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(workspace)
	await process_frame
	await process_frame

	var document: RefCounted = _make_document()
	var project: RefCounted = ProjectDocumentScript.new()
	project.set("profiles", {"ship": document})
	var profile_order: Array[String] = ["ship"]
	project.set("profile_order", profile_order)
	project.set("active_profile_id", "ship")
	var session: RefCounted = EditorSessionScript.new()
	_expect(bool(session.call("bind_project", project)), "export session binds project")
	var history: RefCounted = CommandHistoryScript.new()
	_expect(bool(workspace.call("bind", session, history)), "export workspace binds session")
	_expect(bool(session.call("select_frame", "frame_b")), "export selects a non-default frame")
	await process_frame

	var expected_compositor: RefCounted = AssetCompositorScript.new()
	var expected_image: Image = expected_compositor.call("render_frame", document, 1) as Image
	var default_path: String = str(workspace.call("get_default_export_path"))
	_expect(default_path.ends_with("workspace_export_smoke_frame_002.png"), "default export path follows the selected stable frame index")
	var export_button: Button = workspace.call("get_export_button") as Button
	_expect(export_button != null and export_button.custom_minimum_size.y >= 44.0, "export action meets the touch target minimum")
	export_button.pressed.emit()
	await process_frame
	_expect(FileAccess.file_exists(default_path), "workspace Export button writes a PNG")
	var exported_image: Image = Image.load_from_file(default_path)
	_expect(exported_image != null, "exported PNG can be loaded")
	if expected_image != null and exported_image != null:
		_expect(exported_image.get_size() == expected_image.get_size(), "export preserves document dimensions")
		_expect(exported_image.get_data() == expected_image.get_data(), "exported pixels exactly match AssetCompositor output")
		_expect(exported_image.get_pixel(2, 2).is_equal_approx(Color("#00ff00")), "selected frame content is exported, not the previous frame")

	_expect(workspace.call("export_active_frame", EXPORT_PATH) == OK, "workspace exports to an explicit caller-supplied path")
	_expect(FileAccess.file_exists(EXPORT_PATH), "explicit export path is created")

	workspace.queue_free()
	viewport.queue_free()
	await process_frame


func _make_document() -> RefCounted:
	var dto: Dictionary = {
		"format": "dankyanz.editor_v2.asset.v1",
		"id": "workspace_export_smoke",
		"name": "Workspace Export Smoke",
		"width": 16,
		"height": 16,
		"fps": 8,
		"layers": [{"id": "layer_hull", "name": "Hull", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}],
		"frames": [
			{"id": "frame_a", "duration_ticks": 1, "cels": {"layer_hull": "cel_a"}},
			{"id": "frame_b", "duration_ticks": 1, "cels": {"layer_hull": "cel_b"}}
		],
		"cel_contents": {
			"cel_a": {"1,1": "#ff0000"},
			"cel_b": {"2,2": "#00ff00"}
		},
		"placed_slots": []
	}
	var document: RefCounted = AssetDocumentScript.new()
	if not bool(document.call("load_dto", dto)):
		return null
	return document


func _cleanup() -> void:
	var default_path: String = "user://editor_v2_exports/workspace_export_smoke_frame_002.png"
	for path in [default_path, EXPORT_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
