extends SceneTree
## Proves the Editor v2 vertical slice without changing the production editor UI.
## Covers production DTO import, typed document creation, stroke, undo/redo,
## JSON save/reload, production DTO export, production rendering, and PNG export.
## Run: godot --headless --path . --script res://tests/editor_v2_vertical_slice_smoke.gd

const StateScript = preload("res://scripts/core/state.gd")
const AssetDtoAdapterScript = preload("res://editor_v2/services/asset_dto_adapter.gd")
const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const PixelStrokeCommandScript = preload("res://editor_v2/commands/pixel_stroke_command.gd")
const CommandHistoryScript = preload("res://editor_v2/commands/command_history.gd")
const ProjectRepositoryScript = preload("res://editor_v2/services/project_repository.gd")

const DOCUMENT_PATH: String = "user://editor_v2_vertical_slice.json"
const PNG_PATH: String = "user://editor_v2_vertical_slice.png"

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	_cleanup_files()
	_test_create_draw_undo_redo_save_reload_export()
	_cleanup_files()
	print("Editor v2 vertical slice smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _new_state() -> RefCounted:
	var state: RefCounted = StateScript.new()
	state.call("set_save_scheduler", Callable(self, "_noop"))
	state.call("init_defaults")
	return state


func _test_create_draw_undo_redo_save_reload_export() -> void:
	# Start from the production asset format so this tests the real migration boundary.
	var source_state: RefCounted = _new_state()
	var source_asset: Dictionary = source_state.call("get_active_asset")
	var source_json: String = str(source_state.call("export_asset_json", source_asset))
	var source_variant: Variant = JSON.parse_string(source_json)
	_expect(typeof(source_variant) == TYPE_DICTIONARY, "production asset exports to a JSON object")
	if typeof(source_variant) != TYPE_DICTIONARY:
		return

	var asset_id: String = str(source_asset.get("id", ""))
	var layers: Array = source_asset.get("layers", [])
	if asset_id.is_empty() or layers.is_empty():
		_expect(false, "production starter asset has an ID and at least one layer")
		return
	var layer_id: String = str((layers[0] as Dictionary).get("id", ""))
	_expect(not layer_id.is_empty(), "starter layer has a stable ID")
	if layer_id.is_empty():
		return

	var adapter: RefCounted = AssetDtoAdapterScript.new()
	var document: RefCounted = adapter.call("from_current_dto", source_variant as Dictionary, asset_id) as RefCounted
	_expect(document != null, "production DTO creates an Editor v2 domain document")
	if document == null:
		return
	_expect((document.call("validate") as Array).is_empty(), "new domain document satisfies graph invariants")

	# A stroke is one reversible command, not a sequence of independent pixel writes.
	var before_color: String = str(document.call("get_pixel", 0, layer_id, 0, 0))
	var after_color: String = "#ff00ff" if before_color != "#ff00ff" else "#00ffff"
	var command: RefCounted = PixelStrokeCommandScript.new()
	var configured: bool = bool(command.call("configure", [{
		"frame_index": 0,
		"layer_id": layer_id,
		"x": 0,
		"y": 0,
		"color": after_color,
	}]))
	_expect(configured, "one-pixel drawing stroke configures")
	if not configured:
		return

	var history: RefCounted = CommandHistoryScript.new()
	_expect(bool(history.call("execute", command, document)), "drawing stroke executes")
	_expect(str(document.call("get_pixel", 0, layer_id, 0, 0)) == after_color, "drawing changes the selected pixel")
	_expect(bool(history.call("undo", document)), "drawing stroke undoes")
	_expect(str(document.call("get_pixel", 0, layer_id, 0, 0)) == before_color, "undo restores the exact original pixel")
	_expect(bool(history.call("redo", document)), "drawing stroke redoes")
	_expect(str(document.call("get_pixel", 0, layer_id, 0, 0)) == after_color, "redo restores the drawn pixel")

	# Persist the edited domain graph, then reload a fresh graph from disk.
	var repository: RefCounted = ProjectRepositoryScript.new()
	var save_result: Dictionary = repository.call("save_document", DOCUMENT_PATH, document)
	_expect(bool(save_result.get("ok", false)), "edited document saves through the repository")
	if not bool(save_result.get("ok", false)):
		return
	var load_result: Dictionary = repository.call("load_document", DOCUMENT_PATH)
	_expect(bool(load_result.get("ok", false)), "saved document reloads")
	if not bool(load_result.get("ok", false)):
		return
	var reloaded_document: RefCounted = load_result.get("document") as RefCounted
	_expect(reloaded_document != null, "repository returns a fresh domain document")
	if reloaded_document == null:
		return
	_expect(
		str(reloaded_document.call("get_pixel", 0, layer_id, 0, 0)) == after_color,
		"save/reload preserves the committed pixel edit"
	)
	_expect(
		JSON.stringify(reloaded_document.call("to_dto")) == JSON.stringify(document.call("to_dto")),
		"save/reload preserves the complete domain DTO"
	)

	# Export through the production DTO adapter and prove the existing loader/render path accepts it.
	var exported_dto: Dictionary = adapter.call("to_current_dto", reloaded_document)
	_expect(str(exported_dto.get("format", "")) == "dankyanz.asset.v2", "domain document exports the production asset format")
	var restored_state: RefCounted = _new_state()
	var import_result: String = str(restored_state.call("import_json_text", JSON.stringify(exported_dto)))
	_expect(import_result == "Imported asset (v2).", "production loader accepts the Editor v2 export")
	if import_result != "Imported asset (v2).":
		return
	var restored_asset: Dictionary = restored_state.call("get_active_asset")
	_expect(
		str(restored_state.call("get_active_pixel_map", restored_asset).get("0,0", "")) == after_color,
		"production import retains the edited pixel"
	)

	var rendered_image: Image = restored_state.call("render_asset_frame_image", restored_asset, 0, true) as Image
	_expect(rendered_image != null and not rendered_image.is_empty(), "production renderer produces an exportable frame")
	if rendered_image == null or rendered_image.is_empty():
		return
	var png_error: Error = rendered_image.save_png(PNG_PATH)
	_expect(png_error == OK and FileAccess.file_exists(PNG_PATH), "rendered frame exports to a PNG file")
	if png_error != OK or not FileAccess.file_exists(PNG_PATH):
		return
	var png_file: FileAccess = FileAccess.open(PNG_PATH, FileAccess.READ)
	_expect(png_file != null, "exported PNG can be reopened")
	if png_file != null:
		var signature: PackedByteArray = png_file.get_buffer(8)
		png_file.close()
		_expect(
			signature == PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10]),
			"exported file has the PNG signature"
		)


func _cleanup_files() -> void:
	for path in [DOCUMENT_PATH, DOCUMENT_PATH + ".tmp", DOCUMENT_PATH + ".bak", PNG_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _noop() -> void:
	pass


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
