extends RefCounted
## JSON persistence boundary for Editor v2 asset documents.
## Saves through a temporary file and backup rename; loads fall back to the backup
## if the primary file is missing, malformed, or fails domain validation.

const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const ProjectDocumentScript = preload("res://editor_v2/domain/project_document.gd")

const ASSET_DTO_FORMAT: String = "dankyanz.editor_v2.asset.v1"
const PROJECT_DTO_FORMAT: String = "dankyanz.editor_v2.project.v1"

func save_document(path: String, document: RefCounted) -> Dictionary:
	if path.is_empty() or document == null:
		return {"ok": false, "error": "A destination path and document are required."}
	var validation_errors: Array = document.call("validate")
	if not validation_errors.is_empty():
		return {"ok": false, "error": "Document validation failed: %s" % str(validation_errors)}

	var dto: Dictionary = document.call("to_dto")
	if dto.is_empty():
		return {"ok": false, "error": "Document did not produce a valid DTO."}
	var document_format: String = str(dto.get("format", ""))
	if document_format not in [ASSET_DTO_FORMAT, PROJECT_DTO_FORMAT]:
		return {"ok": false, "error": "Unsupported Editor v2 document format."}
	var json_text: String = JSON.stringify(dto)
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
		"document_id": str(dto.get("id", "")),
		"document_format": document_format,
	}


func load_document(path: String) -> Dictionary:
	if path.is_empty():
		return {"ok": false, "error": "A source path is required."}
	var backup_path: String = path + ".bak"
	var candidates: Array[String] = []
	if FileAccess.file_exists(path):
		candidates.append(path)
	if FileAccess.file_exists(backup_path):
		candidates.append(backup_path)
	if candidates.is_empty():
		return {"ok": false, "error": "Document file does not exist."}

	var last_error: String = "Document could not be loaded."
	for candidate in candidates:
		var result: Dictionary = _load_from_path(candidate)
		if bool(result.get("ok", false)):
			result["recovered_from_backup"] = candidate == backup_path
			return result
		last_error = str(result.get("error", last_error))
	return {"ok": false, "error": last_error}


func _load_from_path(path: String) -> Dictionary:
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

	var dto: Dictionary = parser.data as Dictionary
	var document_format: String = str(dto.get("format", ""))
	var document: RefCounted
	match document_format:
		ASSET_DTO_FORMAT:
			document = AssetDocumentScript.new()
		PROJECT_DTO_FORMAT:
			document = ProjectDocumentScript.new()
		_:
			return {"ok": false, "error": "Unsupported Editor v2 document format."}
	if not bool(document.call("load_dto", dto)):
		return {"ok": false, "error": "Document graph or DTO version is invalid."}
	return {
		"ok": true,
		"document": document,
		"document_format": document_format,
	}


func _remove_file_if_present(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return true
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK


func _rename_file(source_path: String, target_path: String) -> Error:
	return DirAccess.rename_absolute(
		ProjectSettings.globalize_path(source_path),
		ProjectSettings.globalize_path(target_path)
	)
