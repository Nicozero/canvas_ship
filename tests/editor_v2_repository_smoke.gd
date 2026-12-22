extends SceneTree
## Verifies Editor v2 repository save/reload, replacement recovery, and invalid-file rejection.
## Run: godot --headless --path . --script res://tests/editor_v2_repository_smoke.gd

const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const ProjectRepositoryScript = preload("res://editor_v2/services/project_repository.gd")

const TEST_PATH: String = "user://editor_v2_repository_smoke.json"

var passed: int = 0
var failed: int = 0

func _initialize() -> void:
	_cleanup_files()
	_test_save_reload_and_replace()
	_test_backup_recovery()
	_test_invalid_documents_are_rejected()
	_cleanup_files()
	print("Editor v2 repository smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _make_document() -> Variant:
	var dto: Dictionary = {
		"format": "dankyanz.editor_v2.asset.v1",
		"id": "asset_repository_test",
		"name": "Repository Test",
		"width": 16,
		"height": 16,
		"fps": 8,
		"layers": [{"id": "layer_hull", "name": "Hull", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}],
		"frames": [
			{"id": "frame_a", "duration_ticks": 1, "cels": {"layer_hull": "cel_shared"}},
			{"id": "frame_b", "duration_ticks": 2, "cels": {"layer_hull": "cel_shared"}}
		],
		"cel_contents": {"cel_shared": {"1,1": "#222222"}},
		"placed_slots": []
	}
	var document: Variant = AssetDocumentScript.new()
	if not document.load_dto(dto):
		return null
	return document


func _test_save_reload_and_replace() -> void:
	var repository: RefCounted = ProjectRepositoryScript.new()
	var document: Variant = _make_document()
	var saved: Dictionary = repository.call("save_document", TEST_PATH, document)
	_expect(bool(saved.get("ok", false)), "valid document saves to disk")
	_expect(int(saved.get("bytes", 0)) > 0, "save reports serialized byte count")
	var loaded: Dictionary = repository.call("load_document", TEST_PATH)
	_expect(bool(loaded.get("ok", false)), "saved document reloads")
	var restored: Variant = loaded.get("document")
	_expect(restored != null and str(restored.get("id")) == "asset_repository_test", "reload preserves document identity")
	_expect(restored.get_cel_content_id(0, "layer_hull") == restored.get_cel_content_id(1, "layer_hull"), "reload preserves shared cel references")
	_expect(restored.get_pixel(1, "layer_hull", 1, 1) == "#222222", "reload preserves pixel payload")
	_expect(not bool(loaded.get("recovered_from_backup", true)), "normal load does not report backup recovery")

	_expect(document.set_pixel(1, "layer_hull", 1, 1, "#00ff00"), "document accepts an edit before replacement save")
	var replaced: Dictionary = repository.call("save_document", TEST_PATH, document)
	_expect(bool(replaced.get("ok", false)), "second save replaces the existing document")
	var reloaded: Dictionary = repository.call("load_document", TEST_PATH)
	var reloaded_document: Variant = reloaded.get("document")
	_expect(bool(reloaded.get("ok", false)), "replaced document reloads")
	_expect(reloaded_document.get_pixel(0, "layer_hull", 1, 1) == "#00ff00", "replacement contains the newest pixel value")
	_expect(not FileAccess.file_exists(TEST_PATH + ".bak"), "successful replacement removes the backup")


func _test_backup_recovery() -> void:
	var repository: RefCounted = ProjectRepositoryScript.new()
	var document: Variant = _make_document()
	_expect(bool(repository.call("save_document", TEST_PATH, document).get("ok", false)), "backup-recovery source saves")
	var absolute_path: String = ProjectSettings.globalize_path(TEST_PATH)
	var backup_absolute_path: String = ProjectSettings.globalize_path(TEST_PATH + ".bak")
	_expect(DirAccess.rename_absolute(absolute_path, backup_absolute_path) == OK, "saved document can be moved to backup for recovery simulation")
	var corrupt_file: FileAccess = FileAccess.open(TEST_PATH, FileAccess.WRITE)
	_expect(corrupt_file != null, "corrupt primary file can be created for recovery simulation")
	if corrupt_file != null:
		corrupt_file.store_string("{ invalid json")
		corrupt_file.close()
	var recovered: Dictionary = repository.call("load_document", TEST_PATH)
	_expect(bool(recovered.get("ok", false)), "repository falls back to valid backup after primary parse failure")
	_expect(bool(recovered.get("recovered_from_backup", false)), "fallback load identifies backup recovery")
	var recovered_document: Variant = recovered.get("document")
	_expect(recovered_document.get_pixel(0, "layer_hull", 1, 1) == "#222222", "backup recovery returns the previous valid pixel data")
	_expect(bool(repository.call("save_document", TEST_PATH, recovered_document).get("ok", false)), "recovered document can replace the corrupt primary")
	_expect(not FileAccess.file_exists(TEST_PATH + ".bak"), "successful recovery save clears the old backup")


func _test_invalid_documents_are_rejected() -> void:
	var repository: RefCounted = ProjectRepositoryScript.new()
	var empty_document: RefCounted = AssetDocumentScript.new()
	var invalid_save: Dictionary = repository.call("save_document", TEST_PATH, empty_document)
	_expect(not bool(invalid_save.get("ok", false)), "invalid empty domain document is not saved")
	var invalid_load: Dictionary = repository.call("load_document", "user://editor_v2_missing_document.json")
	_expect(not bool(invalid_load.get("ok", false)), "missing document path returns a structured error")


func _cleanup_files() -> void:
	for suffix in ["", ".tmp", ".bak"]:
		var path: String = TEST_PATH + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
