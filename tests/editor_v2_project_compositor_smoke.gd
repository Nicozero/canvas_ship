extends SceneTree
## Verifies project-level mounted component composition against the production renderer.
## Covers z-order, animation mapping, rotation, mirror, clipping, and per-instance overrides.

const StateScript = preload("res://scripts/core/state.gd")
const ProjectDtoAdapterScript = preload("res://editor_v2/services/project_dto_adapter.gd")
const ProjectCompositorScript = preload("res://editor_v2/services/project_compositor.gd")

var passed: int = 0
var failed: int = 0

func _initialize() -> void:
	_test_mounted_component_composition_matches_production()
	print("Editor v2 project compositor smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _test_mounted_component_composition_matches_production() -> void:
	var state: Variant = StateScript.new()
	state.set_save_scheduler(Callable(self, "_noop"))
	state.init_defaults()
	var source: Dictionary = state.create_new_library_item("gun", "Compositor Gun")
	var source_id: String = str(source.get("id", ""))
	source = state.find_library_item("gun", source_id)
	state.ensure_frame_layers(source)
	var source_layer_id: String = str((source["layers"][0] as Dictionary).get("id", ""))
	var source_frames: Array = source.get("frames", [])
	(source_frames[0]["layers"][source_layer_id] as Dictionary)["1,1"] = "#ff0000"
	(source_frames[0]["layers"][source_layer_id] as Dictionary)["2,1"] = "#00ff00"
	(source_frames[1]["layers"][source_layer_id] as Dictionary)["1,1"] = "#0000ff"
	(source_frames[1]["layers"][source_layer_id] as Dictionary)["1,2"] = "#ffffff"

	var first: Dictionary = state.place_slot_on_active_asset("gun", source_id)
	var second: Dictionary = state.place_slot_on_active_asset("gun", source_id)
	var third: Dictionary = state.place_slot_on_active_asset("gun", source_id)
	_configure_slot(state.get_active_asset(), str(first.get("id", "")), 4, 8, 1, true, "back", "sync", 1)
	_configure_slot(state.get_active_asset(), str(second.get("id", "")), 24, 12, 3, false, "front", "hold", 1)
	_configure_slot(state.get_active_asset(), str(third.get("id", "")), 16, 24, 2, true, "front", "reverse", 1)

	var override_asset: Dictionary = state.begin_edit_placed_slot(str(first.get("id", "")), true)
	_expect(not override_asset.is_empty(), "back component enters instance override editing")
	if override_asset.is_empty():
		return
	var override_layer: Dictionary = state.get_active_layer_dict(override_asset)
	var override_layer_id: String = str(override_layer.get("id", ""))
	state.get_active_pixel_map(override_asset)["5,5"] = "#ff00ff"
	state.finish_edit_slot()

	var ship: Dictionary = state.get_active_asset()
	var bundle: Dictionary = _bundle_from_state(state)
	var adapter: RefCounted = ProjectDtoAdapterScript.new()
	var project: RefCounted = adapter.call(
		"from_current_bundle",
		bundle,
		Callable(state, "ensure_frame_layers")
	) as RefCounted
	_expect(project != null, "component project bundle converts to the Editor v2 project graph")
	if project == null:
		return
	_expect((project.call("validate") as Array).is_empty(), "mounted component graph validates")
	var resolved_override: RefCounted = project.call("resolve_mounted_asset", "ship", str(first.get("id", ""))) as RefCounted
	_expect(resolved_override != null and resolved_override.get_pixel(0, override_layer_id, 5, 5) == "#ff00ff", "compositor receives the instance-specific override source")

	var compositor: RefCounted = ProjectCompositorScript.new()
	for ship_frame_index in range((ship.get("frames", []) as Array).size()):
		var expected: Image = state.render_asset_frame_image(ship, ship_frame_index, true)
		var actual: Image = compositor.call("render_project_frame", project, "ship", ship_frame_index) as Image
		_expect(actual != null, "project compositor renders ship frame %d" % (ship_frame_index + 1))
		if actual != null:
			_expect(
				actual.get_data() == expected.get_data(),
				"project frame %d matches production mounted-component pixels" % (ship_frame_index + 1)
			)


func _configure_slot(
	asset: Dictionary,
	instance_id: String,
	x: int,
	y: int,
	rotation: int,
	mirror_x: bool,
	z_order: String,
	animation_mode: String,
	frame_offset: int
) -> void:
	for raw_slot in (asset.get("placed_slots", []) as Array):
		var slot: Dictionary = raw_slot
		if str(slot.get("id", "")) == instance_id:
			slot["x"] = x
			slot["y"] = y
			slot["rotation"] = rotation
			slot["mirror_x"] = mirror_x
			slot["z_order"] = z_order
			slot["animation_mode"] = animation_mode
			slot["frame_offset"] = frame_offset
			return


func _bundle_from_state(state: Variant) -> Dictionary:
	return {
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
