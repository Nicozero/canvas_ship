extends SceneTree
## Verifies current and migrated legacy asset DTOs round-trip through the Editor v2 domain.
## Run: godot --headless --path . --script res://tests/editor_v2_dto_adapter_smoke.gd

const StateScript = preload("res://scripts/core/state.gd")
const AssetDtoAdapterScript = preload("res://editor_v2/services/asset_dto_adapter.gd")

var passed: int = 0
var failed: int = 0
var fixture_count: int = 0

func _initialize() -> void:
	_verify_fixture("minimal_animation", "current")
	_verify_fixture("layered_animation", "current")
	_verify_fixture("shared_exposures", "current")
	_verify_fixture("legacy_linked_frames", "legacy_asset")
	_verify_fixture("malformed_legacy_links", "legacy_asset")
	_verify_fixture("component_assembly", "legacy_bundle")
	print("Editor v2 DTO adapter smoke: %d fixtures, %d passed, %d failed" % [fixture_count, passed, failed])
	quit(1 if failed > 0 else 0)


func _new_state() -> Variant:
	var state: Variant = StateScript.new()
	state.set_save_scheduler(Callable(self, "_noop"))
	state.init_defaults()
	return state


func _read_fixture(fixture_name: String) -> Dictionary:
	var path: String = "res://tests/fixtures/editor_v1/%s.json" % fixture_name
	if not FileAccess.file_exists(path):
		_expect(false, "%s reference fixture exists" % fixture_name)
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		_expect(false, "%s reference fixture opens" % fixture_name)
		return {}
	var raw: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		_expect(false, "%s reference fixture parses" % fixture_name)
		return {}
	return parsed as Dictionary


func _verify_fixture(fixture_name: String, source_kind: String) -> void:
	var source_state: Variant = _new_state()
	var fixture: Dictionary = _read_fixture(fixture_name)
	if fixture.is_empty():
		return

	var import_result: String = source_state.import_json_text(JSON.stringify(fixture))
	if source_kind == "current":
		_expect(import_result == "Imported asset (v2).", "%s current-format fixture imports" % fixture_name)
	elif source_kind == "legacy_asset":
		_expect(import_result == "Imported legacy HTML asset.", "%s legacy asset fixture migrates" % fixture_name)
	else:
		_expect(import_result == "Imported legacy HTML project bundle.", "%s legacy project fixture migrates" % fixture_name)

	var source_asset: Dictionary = source_state.get_active_asset()
	var asset_id: String = str(source_asset.get("id", fixture_name))
	var exported_text: String = source_state.export_asset_json(source_asset)
	var exported_variant: Variant = JSON.parse_string(exported_text)
	_expect(typeof(exported_variant) == TYPE_DICTIONARY, "%s exports through the production asset DTO" % fixture_name)
	if typeof(exported_variant) != TYPE_DICTIONARY:
		return
	var current_dto: Dictionary = exported_variant

	var expected_images: Array[PackedByteArray] = []
	for frame_index in range((source_asset.get("frames", []) as Array).size()):
		var source_image: Image = source_state.render_asset_frame_image(source_asset, frame_index, true)
		expected_images.append(source_image.get_data())

	var adapter: RefCounted = AssetDtoAdapterScript.new()
	var document: RefCounted = adapter.call("from_current_dto", current_dto, asset_id) as RefCounted
	_expect(document != null, "%s converts to the typed Editor v2 document" % fixture_name)
	if document == null:
		return
	var validation_errors: Array = document.call("validate")
	_expect(validation_errors.is_empty(), "%s domain graph satisfies all invariants" % fixture_name)

	var converted_dto: Dictionary = adapter.call("to_current_dto", document)
	var expected_dto: Dictionary = current_dto.duplicate(true)
	for frame_variant in (expected_dto.get("frames", []) as Array):
		(frame_variant as Dictionary).erase("layers")
	var actual_json_dto: Variant = JSON.parse_string(JSON.stringify(converted_dto))
	var expected_json_dto: Variant = JSON.parse_string(JSON.stringify(expected_dto))
	var dto_fields_match: bool = actual_json_dto == expected_json_dto
	if not dto_fields_match:
		for field_variant in (expected_json_dto as Dictionary).keys():
			var field: String = str(field_variant)
			if (actual_json_dto as Dictionary).get(field) != (expected_json_dto as Dictionary)[field]:
				print("%s DTO field mismatch %s: expected=%s actual=%s" % [
					fixture_name, field,
					str((expected_json_dto as Dictionary)[field]),
					str((actual_json_dto as Dictionary).get(field, "<missing>"))
				])
	_expect(dto_fields_match, "%s JSON-normalized DTO round-trip preserves all current asset fields and references" % fixture_name)

	var domain_dto: Dictionary = document.call("to_dto")
	var frame_payloads: Array = domain_dto.get("frames", [])
	var frames_are_id_only: bool = true
	for frame_variant in frame_payloads:
		if (frame_variant as Dictionary).has("layers"):
			frames_are_id_only = false
	_expect(frames_are_id_only, "%s domain frame payloads store cel IDs without pixel-map duplication" % fixture_name)

	var restored_state: Variant = _new_state()
	# Mounted-instance rendering needs the same component library source records.
	restored_state.libraries = (source_state.libraries as Dictionary).duplicate(true)
	var restored_result: String = restored_state.import_json_text(JSON.stringify(converted_dto))
	_expect(restored_result == "Imported asset (v2).", "%s converted DTO imports through the production loader" % fixture_name)
	var restored_asset: Dictionary = restored_state.get_active_asset()
	for frame_index in range(expected_images.size()):
		var restored_image: Image = restored_state.render_asset_frame_image(restored_asset, frame_index, true)
		_expect(
			restored_image.get_data() == expected_images[frame_index],
			"%s frame %d render is unchanged after domain conversion" % [fixture_name, frame_index + 1]
		)
	fixture_count += 1


func _noop() -> void:
	pass


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
