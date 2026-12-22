extends SceneTree
## Verifies profile/library ownership, shared sources, instance overrides, and bundle round-trip.
## Run: godot --headless --path . --script res://tests/editor_v2_project_graph_smoke.gd

const StateScript = preload("res://scripts/core/state.gd")
const ProjectDtoAdapterScript = preload("res://editor_v2/services/project_dto_adapter.gd")

var passed: int = 0
var failed: int = 0

func _initialize() -> void:
	_test_project_graph_roundtrip_and_component_resolution()
	print("Editor v2 project graph smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _test_project_graph_roundtrip_and_component_resolution() -> void:
	var state: Variant = StateScript.new()
	state.set_save_scheduler(Callable(self, "_noop"))
	state.init_defaults()
	var custom_gun: Dictionary = state.create_new_library_item("gun", "Project Graph Gun")
	var gun_id: String = str(custom_gun.get("id", ""))
	var first_slot: Dictionary = state.place_slot_on_active_asset("gun", gun_id)
	var first_instance_id: String = str(first_slot.get("id", ""))
	var second_slot: Dictionary = state.place_slot_on_active_asset("gun", gun_id)
	var second_instance_id: String = str(second_slot.get("id", ""))
	_expect(not first_instance_id.is_empty() and not second_instance_id.is_empty(), "two mounted instances are created from one library source")

	var override_asset: Dictionary = state.begin_edit_placed_slot(first_instance_id, true)
	_expect(not override_asset.is_empty(), "first mounted instance enters isolated edit mode")
	var override_layer: Dictionary = state.get_active_layer_dict(override_asset)
	var override_layer_id: String = str(override_layer.get("id", ""))
	state.get_active_pixel_map(override_asset)["5,6"] = "#ff00ff"
	state.finish_edit_slot()
	var ship: Dictionary = state.get_active_asset()

	var bundle: Dictionary = _bundle_from_state(state)
	var adapter: RefCounted = ProjectDtoAdapterScript.new()
	var project: RefCounted = adapter.call(
		"from_current_bundle",
		bundle,
		Callable(state, "ensure_frame_layers")
	) as RefCounted
	_expect(project != null, "version-3 project bundle converts into the Editor v2 project graph")
	if project == null:
		return
	_expect((project.call("validate") as Array).is_empty(), "project graph validates all profile and component references")

	var override_document: RefCounted = project.call("resolve_mounted_asset", "ship", first_instance_id) as RefCounted
	var shared_document: RefCounted = project.call("resolve_mounted_asset", "ship", second_instance_id) as RefCounted
	var library_document: RefCounted = project.call("get_library_asset", "gun", gun_id) as RefCounted
	_expect(override_document != null and shared_document != null and library_document != null, "both instance and shared library sources resolve")
	_expect(override_document != library_document, "instance override has independent domain ownership")
	_expect(shared_document == library_document, "unmodified mounted instance resolves the shared library object")
	_expect(override_document.get_pixel(0, override_layer_id, 5, 6) == "#ff00ff", "instance override preserves its edited pixels")
	_expect(library_document.get_pixel(0, override_layer_id, 5, 6) == "", "instance edit does not modify the shared library source")

	var exported_bundle: Dictionary = adapter.call("to_current_bundle", project)
	_expect(not exported_bundle.is_empty(), "project graph exports to the production bundle structure")
	_expect(str(exported_bundle.get("format", "")) == "dankyanz.bundle.v2", "Editor v2 export uses the production JSON bundle format")
	_expect(int(exported_bundle.get("version", 0)) == 3, "Editor v2 export retains the current project schema version")

	var production_state: Variant = StateScript.new()
	production_state.set_save_scheduler(Callable(self, "_noop"))
	production_state.init_defaults()
	var production_import_result: String = production_state.import_json_text(JSON.stringify(exported_bundle))
	_expect(production_import_result == "Imported full project bundle.", "production StudioState imports the Editor v2 project export")
	var production_ship: Dictionary = production_state.get_active_asset()
	_expect(not production_ship.is_empty(), "production import restores the ship profile")
	for frame_index in range((ship.get("frames", []) as Array).size()):
		var expected_production_image: Image = state.render_asset_frame_image(ship, frame_index, true)
		var actual_production_image: Image = production_state.render_asset_frame_image(production_ship, frame_index, true)
		_expect(
			actual_production_image.get_data() == expected_production_image.get_data(),
			"production import preserves mounted component composition for frame %d" % (frame_index + 1)
		)

	var production_export_text: String = production_state.export_bundle_json()
	var production_export: Variant = JSON.parse_string(production_export_text)
	_expect(typeof(production_export) == TYPE_DICTIONARY, "production bundle export remains valid JSON")
	if typeof(production_export) == TYPE_DICTIONARY:
		_expect(str((production_export as Dictionary).get("format", "")) == "dankyanz.bundle.v2", "production bundle exports the current format marker")
		var editor_v2_from_production: RefCounted = adapter.call(
			"from_current_bundle",
			production_export as Dictionary,
			Callable(production_state, "ensure_frame_layers")
		) as RefCounted
		_expect(editor_v2_from_production != null, "Editor v2 adapter imports production JSON without an internal version field")
		if editor_v2_from_production != null:
			_expect((editor_v2_from_production.call("validate") as Array).is_empty(), "production JSON returns to a valid Editor v2 graph")

	var unsupported_bundle: Dictionary = exported_bundle.duplicate(true)
	unsupported_bundle["version"] = 4
	_expect(
		adapter.call("from_current_bundle", unsupported_bundle, Callable(state, "ensure_frame_layers")) == null,
		"project adapter rejects an unsupported future schema version"
	)
	var exported_ship: Dictionary = exported_bundle["profiles"]["ship"]
	var exported_slots: Array = exported_ship.get("placed_slots", [])
	var exported_override_found: bool = false
	for raw_slot in exported_slots:
		var slot: Dictionary = raw_slot
		if str(slot.get("id", "")) == first_instance_id:
			var raw_override: Variant = slot.get("asset_override", {})
			exported_override_found = typeof(raw_override) == TYPE_DICTIONARY and str((raw_override as Dictionary).get("id", "")) == str(override_document.get("id"))
	_expect(exported_override_found, "project export retains the mounted instance override document")
	var exported_library_found: bool = false
	for raw_item in exported_bundle["libraries"]["gun"]:
		if str((raw_item as Dictionary).get("id", "")) == gun_id:
			exported_library_found = true
			break
	_expect(exported_library_found, "project export retains the reusable library source")

	var restored_project: RefCounted = adapter.call(
		"from_current_bundle",
		exported_bundle,
		Callable(state, "ensure_frame_layers")
	) as RefCounted
	_expect(restored_project != null, "exported project bundle reloads into a fresh project graph")
	if restored_project != null:
		var restored_override: RefCounted = restored_project.call("resolve_mounted_asset", "ship", first_instance_id) as RefCounted
		var restored_shared: RefCounted = restored_project.call("resolve_mounted_asset", "ship", second_instance_id) as RefCounted
		_expect(restored_override.get_pixel(0, override_layer_id, 5, 6) == "#ff00ff", "bundle round-trip preserves instance override pixels")
		_expect(restored_shared == restored_project.call("get_library_asset", "gun", gun_id), "bundle round-trip preserves shared library identity")

	var invalid_bundle: Dictionary = exported_bundle.duplicate(true)
	var invalid_ship: Dictionary = invalid_bundle["profiles"]["ship"]
	for raw_slot in invalid_ship["placed_slots"]:
		var slot: Dictionary = raw_slot
		if str(slot.get("id", "")) == second_instance_id:
			slot["item_id"] = "missing_library_item"
	var invalid_project: RefCounted = adapter.call(
		"from_current_bundle",
		invalid_bundle,
		Callable(state, "ensure_frame_layers")
	) as RefCounted
	_expect(invalid_project == null, "project graph rejects unresolved shared library references")


func _bundle_from_state(state: Variant) -> Dictionary:
	return {
		"format": "dankyanz.bundle.v2",
		"version": 3,
		"profiles": (state.profiles as Dictionary).duplicate(true),
		"profile_order": (state.profile_order as Array).duplicate(),
		"active_profile_id": str(state.active_profile_id),
		"libraries": (state.libraries as Dictionary).duplicate(true),
		"custom_templates": (state.custom_templates as Array).duplicate(true),
		"palette": (state.palette as Array).duplicate(true),
		"active_color": str(state.active_color),
		"sym_x": bool(state.sym_x),
		"sym_y": bool(state.sym_y),
		"show_grid": bool(state.show_grid),
		"onion_skin": bool(state.onion_skin),
		"layout_override": str(state.layout_override),
		"radial_config": (state.radial_config as Dictionary).duplicate(true),
	}


func _noop() -> void:
	pass


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
