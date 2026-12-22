extends SceneTree
## Verifies Editor v2 compositing against the production renderer and all reference fixtures.
## Run: godot --headless --path . --script res://tests/editor_v2_compositor_smoke.gd

const StateScript = preload("res://scripts/core/state.gd")
const AdapterScript = preload("res://editor_v2/services/asset_dto_adapter.gd")
const CompositorScript = preload("res://editor_v2/services/asset_compositor.gd")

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
	_test_blend_modes_match_production()
	print("Editor v2 compositor smoke: %d fixtures, %d passed, %d failed" % [fixture_count, passed, failed])
	quit(1 if failed > 0 else 0)


func _new_state() -> Variant:
	var state: Variant = StateScript.new()
	state.set_save_scheduler(Callable(self, "_noop"))
	state.init_defaults()
	return state


func _read_fixture(name: String) -> Dictionary:
	var path: String = "res://tests/fixtures/editor_v1/%s.json" % name
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		_expect(false, "%s fixture opens" % name)
		return {}
	var raw: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		_expect(false, "%s fixture parses" % name)
		return {}
	return parsed as Dictionary


func _verify_fixture(name: String, source_kind: String) -> void:
	var state: Variant = _new_state()
	var fixture: Dictionary = _read_fixture(name)
	if fixture.is_empty():
		return
	var result: String = state.import_json_text(JSON.stringify(fixture))
	if source_kind == "current":
		_expect(result == "Imported asset (v2).", "%s current asset imports" % name)
	elif source_kind == "legacy_asset":
		_expect(result == "Imported legacy HTML asset.", "%s legacy asset migrates" % name)
	else:
		_expect(result == "Imported legacy HTML project bundle.", "%s legacy bundle migrates" % name)
	var asset: Dictionary = state.get_active_asset()
	var current_dto: Variant = JSON.parse_string(state.export_asset_json(asset))
	_expect(typeof(current_dto) == TYPE_DICTIONARY, "%s exports a current DTO" % name)
	if typeof(current_dto) != TYPE_DICTIONARY:
		return
	var adapter: RefCounted = AdapterScript.new()
	var document: RefCounted = adapter.call("from_current_dto", current_dto as Dictionary, str(asset.get("id", name))) as RefCounted
	_expect(document != null, "%s converts to the domain graph" % name)
	if document == null:
		return
	var compositor: RefCounted = CompositorScript.new()
	var frames: Array = asset.get("frames", [])
	for frame_index in range(frames.size()):
		var expected: Image = state.render_asset_frame_image(asset, frame_index, false)
		var actual: Image = compositor.call("render_frame", document, frame_index) as Image
		_expect(actual != null, "%s frame %d renders" % [name, frame_index + 1])
		if actual != null:
			_expect(
				actual.get_data() == expected.get_data(),
				"%s frame %d matches production renderer pixel-for-pixel" % [name, frame_index + 1]
			)
	fixture_count += 1


func _test_blend_modes_match_production() -> void:
	for blend_mode in ["normal", "multiply", "screen", "add"]:
		var dto: Dictionary = {
			"format": "dankyanz.asset.v2",
			"name": "Blend %s" % blend_mode,
			"width": 16,
			"height": 16,
			"fps": 8,
			"frame_idx": 0,
			"sym_x": false,
			"sym_y": false,
			"layers": [
				{"id": "layer_top", "name": "Top", "visible": true, "locked": false, "opacity": 0.55, "blend_mode": blend_mode},
				{"id": "layer_base", "name": "Base", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}
			],
			"frames": [
				{"id": "frame_1", "duration_ticks": 1, "cels": {"layer_top": "cel_top", "layer_base": "cel_base"}}
			],
			"cel_contents": {
				"cel_top": {"4,4": "#20a0f0", "5,4": "#f0a020"},
				"cel_base": {"4,4": "#804020", "5,4": "#3060a0"}
			},
			"placed_slots": []
		}
		var state: Variant = _new_state()
		var import_result: String = state.import_json_text(JSON.stringify(dto))
		_expect(import_result == "Imported asset (v2).", "%s blend-mode fixture imports" % blend_mode)
		var asset: Dictionary = state.get_active_asset()
		var exported: Variant = JSON.parse_string(state.export_asset_json(asset))
		var adapter: RefCounted = AdapterScript.new()
		var document: RefCounted = adapter.call("from_current_dto", exported as Dictionary, "blend_%s" % blend_mode) as RefCounted
		_expect(document != null, "%s blend-mode document converts" % blend_mode)
		if document == null:
			continue
		var expected_image: Image = state.render_asset_frame_image(asset, 0, false)
		var compositor: RefCounted = CompositorScript.new()
		var actual_image: Image = compositor.call("render_frame", document, 0) as Image
		_expect(actual_image.get_data() == expected_image.get_data(), "%s blend output matches production pixels" % blend_mode)


func _noop() -> void:
	pass


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
