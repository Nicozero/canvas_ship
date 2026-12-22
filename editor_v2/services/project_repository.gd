extends RefCounted
## JSON persistence boundary for Editor v2 asset and project documents.
## Writes use a flushed temporary file and backup rename. Loads can recover from a valid backup.

const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")

func save_document(path: String, document: RefCounted) -> Dictionary:
	if path.is_empty() or document == null:
		return {"ok": false, "error": "A destination path and document are required."}
	var validation_errors: Array = document.call("validate")
	if not validation_errors.is_empty():
		return {"ok": false, "error": "Document validation failed: %s" % str(validation_errors)}
	return _save_json_payload(path, document.call("to_dto"), str(document.get("id")))


func load_document(path: String) -> Dictionary:
	if path.is_empty():
		return {"ok": false, "error": "A source path is required."}
	var candidates: Array[String] = _existing_candidates(path)
	if candidates.is_empty():
		return {"ok": false, "error": "Document file does not exist."}
	var last_error: String = "Document could not be loaded."
	for candidate in candidates:
		var read_result: Dictionary = _read_json_payload(candidate)
		if not bool(read_result.get("ok", false)):
			last_error = str(read_result.get("error", last_error))
			continue
		var document: RefCounted = AssetDocumentScript.new()
		if not bool(document.call("load_dto", read_result["payload"] as Dictionary)):
			last_error = "Document graph or DTO version is invalid."
			continue
		return {
			"ok": true,
			"document": document,
			"recovered_from_backup": candidate == path + ".bak",
		}
	return {"ok": false, "error": last_error}


func save_project(path: String, project: RefCounted, adapter: RefCounted) -> Dictionary:
	if path.is_empty() or project == null or adapter == null:
		return {"ok": false, "error": "A destination path, project, and DTO adapter are required."}
	var validation_errors: Array = project.call("validate")
	if not validation_errors.is_empty():
		return {"ok": false, "error": "Project validation failed: %s" % str(validation_errors)}
	var bundle: Dictionary = adapter.call("to_current_bundle", project)
	if bundle.is_empty():
		return {"ok": false, "error": "Project could not be converted to the current bundle format."}
	return _save_json_payload(path, bundle, "project")


func load_project(path: String, adapter: RefCounted, normalize_asset: Callable) -> Dictionary:
	if path.is_empty() or adapter == null or not normalize_asset.is_valid():
		return {"ok": false, "error": "A source path, project adapter, and asset normalizer are required."}
	var candidates: Array[String] = _existing_candidates(path)
	if candidates.is_empty():
		return {"ok": false, "error": "Project file does not exist."}
	var last_error: String = "Project could not be loaded."
	for candidate in candidates:
		var read_result: Dictionary = _read_json_payload(candidate)
		if not bool(read_result.get("ok", false)):
			last_error = str(read_result.get("error", last_error))
			continue
		var project: RefCounted = adapter.call(
			"from_current_bundle",
			read_result["payload"] as Dictionary,
			normalize_asset
		) as RefCounted
		if project == null:
			last_error = "Project bundle, profile graph, or mounted references are invalid."
			continue
		return {
			"ok": true,
			"project": project,
			"recovered_from_backup": candidate == path + ".bak",
		}
	return {"ok": false, "error": last_error}


func _save_json_payload(path: String, payload: Dictionary, document_id: String) -> Dictionary:
	var json_text: String = JSON.stringify(payload)
	var temp_path: String = path + ".tmp"
	var backup_path: String = path + ".bak"
	var directory_path: String = path.get_base_dir()
	if not directory_path.is_empty():
		var directory_error: Error = DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory_path))
		if directory_error != OK and directory_error != ERR_ALREADY_EXISTS:
			return {"ok": false, "error": "Could not create destination directory (%d)." % directory_error}

	if not _remove_file_if_present(temp_path):
		return {"ok": false, "error": "Could not clear the previous temporary file."}
	var file: FileAccess = FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "Could not open temporary file (%d)." % FileAccess.get_open_error()}
	file.store_string(json_text)
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if write_error != OK:
		_remove_file_if_present(temp_path)
		return {"ok": false, "error": "Writing the temporary document failed (%d)." % write_error}

	var had_primary: bool = FileAccess.file_exists(path)
	if had_primary:
		if not _remove_file_if_present(backup_path):
			_remove_file_if_present(temp_path)
			return {"ok": false, "error": "Could not clear the previous backup."}
		var backup_error: Error = _rename_file(path, backup_path)
		if backup_error != OK:
			_remove_file_if_present(temp_path)
			return {"ok": false, "error": "Could not preserve the previous document (%d)." % backup_error}

	var replace_error: Error = _rename_file(temp_path, path)
	if replace_error != OK:
		if had_primary and FileAccess.file_exists(backup_path):
			_rename_file(backup_path, path)
		_remove_file_if_present(temp_path)
		return {"ok": false, "error": "Could not install the saved document (%d)." % replace_error}

	_remove_file_if_present(backup_path)
	return {
		"ok": true,
		"bytes": json_text.to_utf8_buffer().size(),
		"document_id": document_id,
	}


func _read_json_payload(path: String) -> Dictionary:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "error": "Could not open document (%d)." % FileAccess.get_open_error()}
	var json_text: String = file.get_as_text()
	file.close()
	var parser: JSON = JSON.new()
	var parse_error: Error = parser.parse(json_text)
	if parse_error != OK:
		return {
			"ok": false,
			"error": "Invalid JSON at line %d: %s" % [parser.get_error_line(), parser.get_error_message()]
		}
	if typeof(parser.data) != TYPE_DICTIONARY:
		return {"ok": false, "error": "Document root must be a JSON object."}
	return {"ok": true, "payload": parser.data as Dictionary}


func _existing_candidates(path: String) -> Array[String]:
	var candidates: Array[String] = []
	if FileAccess.file_exists(path):
		candidates.append(path)
	if FileAccess.file_exists(path + ".bak"):
		candidates.append(path + ".bak")
	return candidates


func _remove_file_if_present(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return true
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK


func _rename_file(source_path: String, target_path: String) -> Error:
	return DirAccess.rename_absolute(
		ProjectSettings.globalize_path(source_path),
		ProjectSettings.globalize_path(target_path)
	)
