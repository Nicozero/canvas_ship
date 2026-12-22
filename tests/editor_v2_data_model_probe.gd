extends SceneTree
## Compares Resource and RefCounted document-container semantics.
## This is an architecture probe, not production editor code.
## Run: godot --headless --path . --script res://tests/editor_v2_data_model_probe.gd

const ResourceDocument = preload("res://editor_v2/prototype/resource_document_probe.gd")
const RefCountedDocument = preload("res://editor_v2/prototype/refcounted_document_probe.gd")

var failed: int = 0

func _initialize() -> void:
	var resource_doc: Resource = ResourceDocument.new()
	var ref_doc: RefCounted = RefCountedDocument.new()
	_populate_document(resource_doc)
	_populate_document(ref_doc)

	var resource_copy: Resource = resource_doc.duplicate(true)
	var ref_copy: RefCounted = ref_doc.call("duplicate_document") as RefCounted
	_expect(resource_copy != null, "Resource supports deep document duplication")
	_expect(ref_copy != null, "RefCounted document exposes an explicit deep-copy operation")
	if resource_copy != null:
		_verify_copy_isolated(resource_doc, resource_copy, "Resource")
	if ref_copy != null:
		_verify_copy_isolated(ref_doc, ref_copy, "RefCounted")

	_verify_json_roundtrip(resource_doc, ResourceDocument, "Resource")
	_verify_json_roundtrip(ref_doc, RefCountedDocument, "RefCounted")

	var resource_started: int = Time.get_ticks_usec()
	for _iteration in range(20):
		var copy: Resource = resource_doc.duplicate(true)
		copy.free()
	var resource_clone_ms: float = float(Time.get_ticks_usec() - resource_started) / 1000.0

	var ref_started: int = Time.get_ticks_usec()
	for _iteration in range(20):
		var copy: RefCounted = ref_doc.call("duplicate_document") as RefCounted
		copy = null
	var ref_clone_ms: float = float(Time.get_ticks_usec() - ref_started) / 1000.0

	var dto: Dictionary = resource_doc.call("to_dto")
	var json_text: String = JSON.stringify(dto)
	print("Editor v2 data-model probe: Resource 20 deep copies %.3f ms; RefCounted 20 deep copies %.3f ms; JSON DTO %d bytes" % [resource_clone_ms, ref_clone_ms, json_text.to_utf8_buffer().size()])
	print("Editor v2 data-model probe: %d failed" % failed)
	quit(1 if failed > 0 else 0)

func _populate_document(document: Object) -> void:
	var pixels: Dictionary = {}
	for y in range(64):
		for x in range(64):
			pixels["%d,%d" % [x, y]] = "#22d3ee"
	document.set("schema_version", 1)
	document.set("cel_contents", {"cel_shared": pixels})
	document.set("exposures", {
		"frame_a": {"layer_hull": "cel_shared"},
		"frame_b": {"layer_hull": "cel_shared"},
	})

func _verify_copy_isolated(source: Object, copy: Object, label: String) -> void:
	var source_contents: Dictionary = source.get("cel_contents")
	var copy_contents: Dictionary = copy.get("cel_contents")
	var copy_pixels: Dictionary = copy_contents.get("cel_shared", {})
	copy_pixels["0,0"] = "#ff0000"
	_expect(str((source_contents["cel_shared"] as Dictionary).get("0,0", "")) == "#22d3ee", "%s deep copy isolates nested pixel data" % label)
	var copy_exposures: Dictionary = copy.get("exposures")
	var frame_a: Dictionary = copy_exposures.get("frame_a", {})
	var frame_b: Dictionary = copy_exposures.get("frame_b", {})
	_expect(str(frame_a.get("layer_hull", "")) == str(frame_b.get("layer_hull", "")), "%s preserves shared cel identity through frame references" % label)

func _verify_json_roundtrip(source: Object, script: Script, label: String) -> void:
	var dto: Dictionary = source.call("to_dto")
	var encoded: String = JSON.stringify(dto)
	var parsed: Variant = JSON.parse_string(encoded)
	_expect(typeof(parsed) == TYPE_DICTIONARY, "%s emits a JSON-compatible DTO" % label)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var restored: Object = script.new()
	restored.call("load_dto", parsed)
	var contents: Dictionary = restored.get("cel_contents")
	var pixels: Dictionary = contents.get("cel_shared", {})
	_expect(pixels.size() == 4096, "%s JSON round-trip restores pixel payload" % label)
	var exposures: Dictionary = restored.get("exposures")
	var frame_a: Dictionary = exposures.get("frame_a", {})
	var frame_b: Dictionary = exposures.get("frame_b", {})
	_expect(frame_a.get("layer_hull", "") == frame_b.get("layer_hull", ""), "%s JSON round-trip preserves shared reference IDs" % label)

func _expect(condition: bool, label: String) -> void:
	if not condition:
		failed += 1
		push_error("FAIL: " + label)
