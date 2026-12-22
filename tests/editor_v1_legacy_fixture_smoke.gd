extends SceneTree
## Verifies legacy asset and bundle fixtures against the real v3 migration path.
## Run: godot --headless --path . --script res://tests/editor_v1_legacy_fixture_smoke.gd

const StateScript = preload("res://scripts/core/state.gd")

var failed: int = 0
var fixture_count: int = 0

func _initialize() -> void:
	_test_legacy_linked_frames()
	_test_malformed_link_recovery()
	_test_component_assembly_migration()
	print("Editor v1 legacy fixture smoke: %d fixtures, %d failed" % [fixture_count, failed])
	quit(1 if failed > 0 else 0)


func _new_state() -> Variant:
	var state: Variant = StateScript.new()
	# Prevent fixture imports from writing to the user's persistent project file.
	state.set_save_scheduler(Callable(self, "_noop"))
	state.init_defaults()
	return state


func _read_fixture(fixture_name: String) -> Dictionary:
	var path: String = "res://tests/fixtures/editor_v1/%s.json" % fixture_name
	if not FileAccess.file_exists(path):
		_expect(false, "%s fixture exists" % fixture_name)
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		_expect(false, "%s fixture opens" % fixture_name)
		return {}
	var raw: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		_expect(false, "%s fixture parses as an object" % fixture_name)
		return {}
	return parsed as Dictionary


func _test_legacy_linked_frames() -> void:
	var state: Variant = _new_state()
	var fixture: Dictionary = _read_fixture("legacy_linked_frames")
	if fixture.is_empty():
		return
	var result: String = state.import_json_text(JSON.stringify(fixture))
	_expect(result == "Imported legacy HTML asset.", "legacy linked-frame asset imports")
	var asset: Dictionary = state.get_active_asset()
	var first_id: String = state._get_cel_content_id(asset, 0, "layer_1")
	var second_id: String = state._get_cel_content_id(asset, 1, "layer_1")
	_expect(not first_id.is_empty() and first_id == second_id, "legacy frame link becomes one shared cel-content ID")
	_expect(
		str(state._resolve_cel_map(asset, 1, "layer_1").get("3,4", "")) == "#22d3ee",
		"linked exposure resolves the source frame pixels"
	)
	var image: Image = state.render_asset_frame_image(asset, 1, false)
	_expect(image.get_pixel(3, 4).is_equal_approx(Color("#22d3ee")), "linked exposure renders the source pixels")
	fixture_count += 1


func _test_malformed_link_recovery() -> void:
	var state: Variant = _new_state()
	var fixture: Dictionary = _read_fixture("malformed_legacy_links")
	if fixture.is_empty():
		return
	var result: String = state.import_json_text(JSON.stringify(fixture))
	_expect(result == "Imported legacy HTML asset.", "cyclic legacy-link asset imports")
	var asset: Dictionary = state.get_active_asset()
	var first_id: String = state._get_cel_content_id(asset, 0, "layer_1")
	var second_id: String = state._get_cel_content_id(asset, 1, "layer_1")
	print("Cycle recovery diagnostic: ids=%s/%s frame0=%s frame1=%s contents=%s" % [
		first_id,
		second_id,
		state._resolve_cel_map(asset, 0, "layer_1"),
		state._resolve_cel_map(asset, 1, "layer_1"),
		asset.get("cel_contents", {}),
	])
	_expect(not first_id.is_empty() and first_id == second_id, "cyclic references recover to one deterministic cel")
	_expect(
		str(state._resolve_cel_map(asset, 0, "layer_1").get("8,8", "")) == "#00ff00",
		"cycle recovery keeps the deterministic recovery frame's local pixels"
	)
	_expect(
		not (asset["frames"][1] as Dictionary).get("links", {}).has("layer_1"),
		"cycle-closing legacy link is removed during normalization"
	)
	fixture_count += 1


func _test_component_assembly_migration() -> void:
	var state: Variant = _new_state()
	var fixture: Dictionary = _read_fixture("component_assembly")
	if fixture.is_empty():
		return
	var result: String = state.import_json_text(JSON.stringify(fixture))
	_expect(result == "Imported legacy HTML project bundle.", "legacy component assembly bundle imports")
	var asset: Dictionary = state.get_active_asset()
	var placed_slots: Array = asset.get("placed_slots", [])
	_expect(placed_slots.size() == 1, "legacy attachment becomes one mounted instance")
	if placed_slots.size() == 1:
		var placed: Dictionary = placed_slots[0]
		_expect(str(placed.get("id", "")) == "mounted_fixture_cannon", "mounted instance keeps its stable ID")
		_expect(str(placed.get("item_id", "")) == "fixture_cannon", "mounted instance keeps its source asset reference")
		_expect(str(placed.get("bullet_override_id", "")) == "rail_slug", "legacy bullet override alias is migrated")
		_expect(str(placed.get("z_order", "")) == "back", "legacy attachment z-order is migrated")
		_expect(bool(placed.get("mirror_x", false)), "legacy attachment mirror setting is migrated")
	var found_custom_source: bool = false
	for raw_item in state.libraries.get("gun", []):
		if str((raw_item as Dictionary).get("id", "")) == "fixture_cannon":
			found_custom_source = true
			break
	_expect(found_custom_source, "custom mounted source remains available in the migrated gun library")
	fixture_count += 1


func _noop() -> void:
	pass


func _expect(condition: bool, label: String) -> void:
	if condition:
		return
	failed += 1
	push_error("FAIL: " + label)
