extends SceneTree
## End-to-end domain slice: create, draw, timeline edit, undo/redo, save/reload, and PNG export.
## Run: godot --headless --path . --script res://tests/editor_v2_vertical_slice_smoke.gd

const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const PixelStrokeCommandScript = preload("res://editor_v2/commands/pixel_stroke_command.gd")
const AddFrameCommandScript = preload("res://editor_v2/commands/add_frame_command.gd")
const AddLayerCommandScript = preload("res://editor_v2/commands/add_layer_command.gd")
const CommandHistoryScript = preload("res://editor_v2/commands/command_history.gd")
const RepositoryScript = preload("res://editor_v2/services/project_repository.gd")
const CompositorScript = preload("res://editor_v2/services/asset_compositor.gd")

const SAVE_PATH: String = "user://editor_v2_vertical_slice.json"
const PNG_PATH: String = "user://editor_v2_vertical_slice.png"

var passed: int = 0
var failed: int = 0

func _initialize() -> void:
	_cleanup()
	var document: Variant = _make_document()
	_expect(document != null and document.validate().is_empty(), "new asset document is valid")
	if document == null:
		_finish()
		return

	var history: Variant = CommandHistoryScript.new()
	var stroke: Variant = PixelStrokeCommandScript.new()
	_expect(stroke.configure([
		{"frame_index": 0, "layer_id": "layer_hull", "x": 2, "y": 2, "color": "#ff00ff"},
		{"frame_index": 0, "layer_id": "layer_hull", "x": 3, "y": 2, "color": "#ff00ff"}
	]), "drawing stroke configures")
	_expect(history.execute(stroke, document), "drawing stroke commits")
	var add_frame: Variant = AddFrameCommandScript.new()
	_expect(add_frame.configure("frame_c", {"layer_hull": "cel_c"}, -1, 2), "new frame command configures")
	_expect(history.execute(add_frame, document), "new frame commits")
	var add_layer: Variant = AddLayerCommandScript.new()
	_expect(add_layer.configure(
		{"id": "layer_detail", "name": "Detail", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"},
		["cel_detail_a", "cel_detail_b", "cel_detail_c"]
	), "new layer command configures")
	_expect(history.execute(add_layer, document), "new layer commits")
	_expect(document.frames.size() == 3 and document.layers.size() == 2, "document contains the edited timeline")

	_expect(history.undo(document), "undo removes the new layer")
	_expect(history.undo(document), "undo removes the new frame")
	_expect(history.undo(document), "undo removes the drawing stroke")
	_expect(document.get_pixel(0, "layer_hull", 2, 2) == "", "undo restores the initial pixels")
	_expect(document.frames.size() == 2 and document.layers.size() == 1, "undo restores the initial timeline")
	_expect(history.redo(document), "redo restores the drawing stroke")
	_expect(history.redo(document), "redo restores the new frame")
	_expect(history.redo(document), "redo restores the new layer")
	_expect(document.validate().is_empty(), "redo sequence preserves graph invariants")

	var repository: RefCounted = RepositoryScript.new()
	var save_result: Dictionary = repository.call("save_document", SAVE_PATH, document)
	_expect(bool(save_result.get("ok", false)), "edited document saves")
	var load_result: Dictionary = repository.call("load_document", SAVE_PATH)
	_expect(bool(load_result.get("ok", false)), "edited document reloads")
	var restored: Variant = load_result.get("document")
	if restored == null:
		_finish()
		return
	var expected_dto: Variant = JSON.parse_string(JSON.stringify(document.to_dto()))
	var actual_dto: Variant = JSON.parse_string(JSON.stringify(restored.to_dto()))
	_expect(actual_dto == expected_dto, "save/reload preserves the complete domain DTO")
	_expect(restored.get_pixel(0, "layer_hull", 2, 2) == "#ff00ff", "saved drawing pixels survive reload")
	_expect(restored.get_cel_content_id(2, "layer_detail") == "cel_detail_c", "saved timeline references survive reload")

	var compositor: RefCounted = CompositorScript.new()
	var image: Image = compositor.call("render_frame", restored, 0) as Image
	_expect(image != null and image.get_width() == 16 and image.get_height() == 16, "reloaded frame composites at the document dimensions")
	if image != null:
		_expect(image.get_pixel(2, 2).is_equal_approx(Color("#ff00ff")), "compositor renders the saved stroke pixels")
		var export_error: Error = compositor.call("export_frame_png", PNG_PATH, restored, 0)
		_expect(export_error == OK and FileAccess.file_exists(PNG_PATH), "frame exports to PNG")
		var exported_image: Image = Image.load_from_file(PNG_PATH)
		_expect(exported_image != null and exported_image.get_data() == image.get_data(), "exported PNG reloads with identical pixels")
	_finish()


func _make_document() -> Variant:
	var dto: Dictionary = {
		"format": "dankyanz.editor_v2.asset.v1",
		"id": "vertical_slice_ship",
		"name": "Vertical Slice Ship",
		"width": 16,
		"height": 16,
		"fps": 8,
		"layers": [{"id": "layer_hull", "name": "Hull", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}],
		"frames": [
			{"id": "frame_a", "duration_ticks": 1, "cels": {"layer_hull": "cel_a"}},
			{"id": "frame_b", "duration_ticks": 1, "cels": {"layer_hull": "cel_b"}}
		],
		"cel_contents": {"cel_a": {}, "cel_b": {}},
		"placed_slots": []
	}
	var document: Variant = AssetDocumentScript.new()
	if not document.load_dto(dto):
		return null
	return document


func _cleanup() -> void:
	for path in [SAVE_PATH, SAVE_PATH + ".tmp", SAVE_PATH + ".bak", PNG_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _finish() -> void:
	_cleanup()
	print("Editor v2 vertical slice smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
