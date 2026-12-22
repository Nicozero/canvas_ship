extends SceneTree
## Tests Editor v2's UI-independent asset graph and stable-ID invariants.
## Run: godot --headless --path . --script res://tests/editor_v2_domain_smoke.gd

const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")

var passed: int = 0
var failed: int = 0

func _initialize() -> void:
	_test_shared_cel_and_make_unique()
	_test_dto_roundtrip_and_copy_isolation()
	_test_invalid_graph_is_rejected_atomically()
	_test_empty_document_is_invalid()
	print("Editor v2 domain smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _make_shared_document_dto() -> Dictionary:
	return {
		"format": "dankyanz.editor_v2.asset.v1",
		"id": "asset_ship",
		"name": "Domain Test Ship",
		"width": 16,
		"height": 16,
		"fps": 8,
		"frame_idx": 0,
		"sym_x": false,
		"sym_y": false,
		"layers": [
			{"id": "layer_hull", "name": "Hull", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}
		],
		"frames": [
			{"id": "frame_a", "duration_ticks": 2, "cels": {"layer_hull": "cel_shared"}},
			{"id": "frame_b", "duration_ticks": 3, "cels": {"layer_hull": "cel_shared"}}
		],
		"cel_contents": {
			"cel_shared": {"2,3": "#22d3ee", "3,3": "#22d3ee"}
		},
		"placed_slots": []
	}


func _test_shared_cel_and_make_unique() -> void:
	var document: Variant = AssetDocumentScript.new()
	_expect(document.load_dto(_make_shared_document_dto()), "valid shared-cel DTO loads")
	_expect(document.validate().is_empty(), "loaded document satisfies graph invariants")
	var first_id: String = document.get_cel_content_id(0, "layer_hull")
	var second_id: String = document.get_cel_content_id(1, "layer_hull")
	_expect(first_id == "cel_shared" and first_id == second_id, "two exposures retain one stable cel ID")
	_expect(document.make_cel_unique(1, "layer_hull", "cel_unique"), "Make Unique detaches the selected exposure")
	_expect(document.get_cel_content_id(0, "layer_hull") == "cel_shared", "source exposure keeps its original cel ID")
	_expect(document.get_cel_content_id(1, "layer_hull") == "cel_unique", "selected exposure receives the new cel ID")
	_expect(document.get_pixel(1, "layer_hull", 2, 3) == "#22d3ee", "Make Unique copies the original pixel payload")
	_expect(document.set_pixel(1, "layer_hull", 2, 3, "#00ff00"), "pixel edit succeeds inside the asset bounds")
	_expect(document.get_pixel(0, "layer_hull", 2, 3) == "#22d3ee", "unique exposure edit does not modify the source exposure")
	_expect(document.get_pixel(1, "layer_hull", 2, 3) == "#00ff00", "unique exposure stores its edited pixel")
	_expect(not document.set_pixel(1, "layer_hull", 16, 3, "#ffffff"), "out-of-bounds pixel edit is rejected")


func _test_dto_roundtrip_and_copy_isolation() -> void:
	var document: Variant = AssetDocumentScript.new()
	_expect(document.load_dto(_make_shared_document_dto()), "round-trip source DTO loads")
	var encoded: String = JSON.stringify(document.to_dto())
	var parsed: Variant = JSON.parse_string(encoded)
	_expect(typeof(parsed) == TYPE_DICTIONARY, "domain DTO is JSON-compatible")
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var restored: Variant = AssetDocumentScript.new()
	_expect(restored.load_dto(parsed as Dictionary), "domain DTO restores into a fresh document")
	_expect(restored.validate().is_empty(), "restored document satisfies graph invariants")
	_expect(restored.get_cel_content_id(0, "layer_hull") == restored.get_cel_content_id(1, "layer_hull"), "JSON round-trip preserves shared references")
	var duplicate: Variant = document.duplicate_document()
	_expect(duplicate != null, "document supports an explicit deep copy")
	if duplicate != null:
		_expect(duplicate.set_pixel(0, "layer_hull", 2, 3, "#ff0000"), "duplicate accepts independent edits")
		_expect(document.get_pixel(0, "layer_hull", 2, 3) == "#22d3ee", "document copy isolates nested pixel payloads")


func _test_invalid_graph_is_rejected_atomically() -> void:
	var document: Variant = AssetDocumentScript.new()
	_expect(document.load_dto(_make_shared_document_dto()), "atomic-load source document loads")
	var original_pixel: String = document.get_pixel(0, "layer_hull", 2, 3)
	var invalid_dto: Dictionary = document.to_dto()
	(invalid_dto["frames"][0] as Dictionary)["cels"]["layer_hull"] = "missing_cel"
	_expect(not document.load_dto(invalid_dto), "missing cel references are rejected")
	_expect(document.get_pixel(0, "layer_hull", 2, 3) == original_pixel, "failed load leaves the existing document unchanged")
	var orphan_dto: Dictionary = document.to_dto()
	(orphan_dto["cel_contents"] as Dictionary)["orphan_cel"] = {}
	_expect(not document.load_dto(orphan_dto), "unreferenced cel payloads are rejected")


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)

func _test_empty_document_is_invalid() -> void:
	var empty_document: RefCounted = AssetDocumentScript.new()
	_expect(not empty_document.validate().is_empty(), "empty document cannot pass domain validation")
