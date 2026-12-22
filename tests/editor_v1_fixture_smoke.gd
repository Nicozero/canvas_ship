extends SceneTree
## Rebuilds deterministic Editor v1 pixel-animation fixtures and verifies committed JSON parity.
## Run: godot --headless --path . --script res://tests/editor_v1_fixture_smoke.gd

const StateScript = preload("res://scripts/core/state.gd")
const ProjectPersistenceScript = preload("res://scripts/core/project_persistence.gd")

var failed: int = 0
var fixture_count: int = 0

func _initialize() -> void:
	_build_fixture(
		"minimal_animation",
		[{"id": "layer_base", "name": "Base", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}],
		[
			{"id": "frame_1", "duration_ticks": 2, "cels": {"layer_base": "cel_a"}},
			{"id": "frame_2", "duration_ticks": 3, "cels": {"layer_base": "cel_b"}}
		],
		{
			"cel_a": {"2,3": "#22d3ee", "3,3": "#22d3ee", "4,3": "#22d3ee"},
			"cel_b": {"2,4": "#f59e0b", "3,4": "#f59e0b", "4,4": "#f59e0b"}
		}
	)
	_build_fixture(
		"layered_animation",
		[
			{"id": "layer_detail", "name": "Detail", "visible": true, "locked": false, "opacity": 0.8, "blend_mode": "normal"},
			{"id": "layer_base", "name": "Base", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}
		],
		[
			{"id": "frame_1", "duration_ticks": 1, "cels": {"layer_detail": "detail_a", "layer_base": "base_a"}},
			{"id": "frame_2", "duration_ticks": 2, "cels": {"layer_detail": "detail_b", "layer_base": "base_b"}}
		],
		{
			"detail_a": {"4,4": "#f8fafc"},
			"detail_b": {"5,4": "#f8fafc"},
			"base_a": {"3,5": "#2563eb", "4,5": "#2563eb", "5,5": "#2563eb"},
			"base_b": {"3,6": "#2563eb", "4,6": "#2563eb", "5,6": "#2563eb"}
		}
	)
	_build_fixture(
		"shared_exposures",
		[{"id": "layer_base", "name": "Base", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}],
		[
			{"id": "frame_1", "duration_ticks": 1, "cels": {"layer_base": "cel_shared"}},
			{"id": "frame_2", "duration_ticks": 1, "cels": {"layer_base": "cel_shared"}}
		],
		{"cel_shared": {"6,6": "#22c55e", "7,6": "#22c55e", "6,7": "#22c55e", "7,7": "#22c55e"}}
	)
	print("Editor v1 fixture smoke: %d fixtures, %d failed" % [fixture_count, failed])
	quit(1 if failed > 0 else 0)

func _build_fixture(fixture_name: String, layers: Array, frames: Array, cel_contents: Dictionary) -> void:
	var state: RefCounted = StateScript.new()
	state.set_save_scheduler(Callable(self, "_noop"))
	state.init_defaults()
	var asset: Dictionary = state.get_active_asset()
	asset["name"] = fixture_name
	asset["width"] = 16
	asset["height"] = 16
	asset["fps"] = 8
	asset["frame_idx"] = 0
	asset["sym_x"] = false
	asset["sym_y"] = false
	asset["layers"] = layers.duplicate(true)
	asset["frames"] = frames.duplicate(true)
	asset["cel_contents"] = cel_contents.duplicate(true)
	asset["placed_slots"] = []
	state.active_layer_idx = 0
	state.active_frame_idx = 0
	state.ensure_frame_layers(asset)

	var expected_images: Array[PackedByteArray] = []
	for frame_index in range(frames.size()):
		var image: Image = state.render_asset_frame_image(asset, frame_index, false)
		expected_images.append(image.get_data())

	var generated_json: String = state.export_asset_json(asset)
	var fixture_path: String = "res://tests/fixtures/editor_v1/%s.json" % fixture_name
	if not FileAccess.file_exists(fixture_path):
		_expect(false, "%s committed reference fixture exists" % fixture_name)
		return
	var fixture_file: FileAccess = FileAccess.open(fixture_path, FileAccess.READ)
	if fixture_file == null:
		_expect(false, "%s committed reference fixture can be opened" % fixture_name)
		return
	var json_text: String = fixture_file.get_as_text()
	fixture_file.close()
	_expect(json_text == generated_json, "%s committed JSON exactly matches deterministic state export" % fixture_name)
	var parsed: Variant = JSON.parse_string(json_text)
	_expect(typeof(parsed) == TYPE_DICTIONARY, "%s committed fixture is a JSON object" % fixture_name)
	if typeof(parsed) != TYPE_DICTIONARY:
		return

	var restored_state: RefCounted = StateScript.new()
	restored_state.set_save_scheduler(Callable(self, "_noop"))
	restored_state.init_defaults()
	var import_result: String = restored_state.import_json_text(json_text)
	_expect(import_result == "Imported asset (v2).", "%s imports through the current public JSON API" % fixture_name)
	var restored_asset: Dictionary = restored_state.get_active_asset()
	for frame_index in range(expected_images.size()):
		var restored_image: Image = restored_state.render_asset_frame_image(restored_asset, frame_index, false)
		_expect(restored_image.get_data() == expected_images[frame_index], "%s frame %d render survives JSON round-trip" % [fixture_name, frame_index + 1])

	_verify_disk_roundtrip(state, asset, expected_images, fixture_name)
	fixture_count += 1
	return


func _verify_disk_roundtrip(source_state: RefCounted, source_asset: Dictionary, expected_images: Array[PackedByteArray], fixture_name: String) -> void:
	# Persist only the generic document fixture, not the default application libraries.
	source_state.set("profiles", {"ship": source_asset})
	source_state.set("profile_order", ["ship"])
	source_state.set("active_profile_id", "ship")
	source_state.set("libraries", {})
	source_state.set("custom_templates", [])
	source_state.set("_save_pending", true)

	var save_path: String = "user://editor_v2_fixture_roundtrip_%s.json" % fixture_name
	var writer: RefCounted = ProjectPersistenceScript.new()
	writer.call("setup", source_state, save_path, [], 3)
	writer.call("flush_save_to_disk")
	_expect(FileAccess.file_exists(save_path), "%s full document save creates a file" % fixture_name)

	var loaded_state: RefCounted = StateScript.new()
	loaded_state.call("set_save_scheduler", Callable(self, "_noop"))
	loaded_state.call("init_defaults")
	var reader: RefCounted = ProjectPersistenceScript.new()
	reader.call("setup", loaded_state, save_path, [], 3)
	reader.call("load_from_disk")
	var loaded_asset: Dictionary = loaded_state.call("get_active_asset")
	_expect(str(loaded_state.get("active_profile_id")) == "ship", "%s full document load restores active profile" % fixture_name)
	_expect(loaded_asset.size() > 0, "%s full document load restores the asset" % fixture_name)
	if loaded_asset.is_empty():
		return
	_expect(
		str(loaded_state.call("export_asset_json", loaded_asset)) == str(source_state.call("export_asset_json", source_asset)),
		"%s full document save/load preserves exported asset data" % fixture_name
	)
	for frame_index in range(expected_images.size()):
		var loaded_image: Image = loaded_state.call("render_asset_frame_image", loaded_asset, frame_index, false)
		_expect(loaded_image.get_data() == expected_images[frame_index], "%s frame %d render survives disk round-trip" % [fixture_name, frame_index + 1])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))

func _noop() -> void:
	pass

func _expect(condition: bool, label: String) -> void:
	if not condition:
		failed += 1
		push_error("FAIL: " + label)
