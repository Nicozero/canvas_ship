extends SceneTree
## Exercises the complete reference ship across Editor v2, production JSON, PNG, and spritesheet paths.
## Run: godot --headless --path . --script res://tests/editor_v2_reference_ship_smoke.gd

const StateScript = preload("res://scripts/core/state.gd")
const ProjectDtoAdapterScript = preload("res://editor_v2/services/project_dto_adapter.gd")
const ProjectRepositoryScript = preload("res://editor_v2/services/project_repository.gd")
const ProjectCompositorScript = preload("res://editor_v2/services/project_compositor.gd")

const FIXTURE_PATH: String = "res://tests/fixtures/editor_v2/reference_ship.json"
const PROJECT_PATH: String = "user://reference_ship_project_roundtrip.json"
const FRAME_PNG_PATHS: Array[String] = [
	"user://reference_ship_frame_1.png",
	"user://reference_ship_frame_2.png",
	"user://reference_ship_frame_3.png",
]
const SHEET_PNG_PATH: String = "user://reference_ship_sheet_2x.png"

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	_cleanup()
	var completed: Variant = await call("_run_reference_ship")
	if completed != true:
		failed += 1
		push_error("FAIL: reference ship round-trip scenario did not complete")
	_cleanup()
	print("Editor v2 reference ship smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _run_reference_ship() -> bool:
	var fixture_file: FileAccess = FileAccess.open(FIXTURE_PATH, FileAccess.READ)
	_expect(fixture_file != null, "committed reference ship fixture opens")
	if fixture_file == null:
		return false
	var fixture_text: String = fixture_file.get_as_text()
	fixture_file.close()
	var parsed: Variant = JSON.parse_string(fixture_text)
	_expect(typeof(parsed) == TYPE_DICTIONARY, "reference ship fixture parses as JSON")
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var fixture: Dictionary = parsed as Dictionary
	_expect(str(fixture.get("format", "")) == "dankyanz.bundle.v2", "fixture uses the production bundle format")
	_expect(int(fixture.get("version", 0)) == 3, "fixture declares the current schema version")

	var state: RefCounted = _new_state()
	var adapter: RefCounted = ProjectDtoAdapterScript.new()
	var project: RefCounted = adapter.call(
		"from_current_bundle",
		fixture,
		Callable(state, "ensure_frame_layers")
	) as RefCounted
	_expect(project != null, "reference ship converts into the Editor v2 project graph")
	if project == null:
		return false
	_expect((project.call("validate") as Array).is_empty(), "reference ship project graph validates")

	var ship: RefCounted = project.call("get_profile", "ship") as RefCounted
	var gun: RefCounted = project.call("get_library_asset", "gun", "gun_primary") as RefCounted
	var thruster: RefCounted = project.call("get_library_asset", "thruster", "thruster_main") as RefCounted
	var accessory: RefCounted = project.call("get_library_asset", "accessory", "core_module") as RefCounted
	var bullet: RefCounted = project.call("get_library_asset", "bullet", "bullet_pulse") as RefCounted
	var fast_bullet: RefCounted = project.call("get_library_asset", "bullet", "bullet_fast") as RefCounted
	_expect(ship != null and gun != null and thruster != null and accessory != null, "ship and mounted component sources resolve")
	_expect(bullet != null and fast_bullet != null, "both linked bullet assets resolve")
	if ship == null or gun == null or thruster == null or accessory == null or bullet == null or fast_bullet == null:
		return false
	_expect(str(gun.get("bullet_id")) == "bullet_pulse", "shared gun keeps its reusable bullet link")
	var left_override: RefCounted = project.call("resolve_mounted_asset", "ship", "mount_gun_left") as RefCounted
	var right_shared: RefCounted = project.call("resolve_mounted_asset", "ship", "mount_gun_right") as RefCounted
	_expect(left_override != null and left_override != gun, "left gun resolves to its instance-local override")
	_expect(right_shared == gun, "right gun resolves to the shared library source")
	if left_override == null or right_shared == null:
		return false
	_expect(str(left_override.get("bullet_id")) == "bullet_fast", "instance override can link a different bullet asset")
	_expect(str(ship.call("get_placed_slot", "mount_gun_left").get("bullet_override_id", "")) == "bullet_fast", "mounted instance preserves its bullet override reference")

	var ship_frames: Array = ship.get("frames") as Array
	_expect(ship_frames.size() == 3, "reference ship has three animated exposures")
	if ship_frames.size() == 3:
		var first_hull_cel: String = str(ship_frames[0].call("get_cel_id", "layer_hull"))
		var second_hull_cel: String = str(ship_frames[1].call("get_cel_id", "layer_hull"))
		var third_hull_cel: String = str(ship_frames[2].call("get_cel_id", "layer_hull"))
		_expect(not first_hull_cel.is_empty() and first_hull_cel == second_hull_cel and second_hull_cel == third_hull_cel, "hull exposure shares one stable cel across all ship frames")
	_expect(ship.call("get_placed_slot_transform", "mount_gun_left").get("rotation", -1) == 1, "left gun keeps its quarter-turn rotation")
	_expect(bool(ship.call("get_placed_slot_transform", "mount_gun_left").get("mirror_x", false)), "left gun keeps its mirror-pair setting")
	_expect(str(ship.call("get_placed_slot_playback", "mount_thruster").get("animation_mode", "")) == "hold", "thruster keeps its Hold animation mapping")

	var repository: RefCounted = ProjectRepositoryScript.new()
	var save_result: Dictionary = repository.call("save_project", PROJECT_PATH, project, adapter)
	_expect(bool(save_result.get("ok", false)), "reference ship saves through Editor v2 project persistence")
	var load_result: Dictionary = repository.call(
		"load_project",
		PROJECT_PATH,
		adapter,
		Callable(state, "ensure_frame_layers")
	)
	_expect(bool(load_result.get("ok", false)), "reference ship reloads through Editor v2 project persistence")
	if bool(load_result.get("ok", false)):
		var loaded_project: RefCounted = load_result.get("project") as RefCounted
		_expect(loaded_project != null, "project repository returns a loaded Editor v2 graph")
		if loaded_project == null:
			return false
		_expect((loaded_project.call("validate") as Array).is_empty(), "reloaded Editor v2 reference ship validates")
		_expect(loaded_project.call("has_mounted_override", "ship", "mount_gun_left"), "Editor v2 persistence retains the left-gun override")

	var editor_bundle: Dictionary = adapter.call("to_current_bundle", project)
	_expect(str(editor_bundle.get("format", "")) == "dankyanz.bundle.v2", "Editor v2 emits the production import format")
	_expect(int(editor_bundle.get("version", 0)) == 3, "Editor v2 emits the current project version")
	var production_state: RefCounted = _new_state()
	var import_result: String = production_state.call("import_json_text", JSON.stringify(editor_bundle))
	_expect(import_result == "Imported full project bundle.", "production StudioState imports the Editor v2 project bundle")
	var production_ship: Dictionary = production_state.call("get_active_asset")
	_expect(not production_ship.is_empty(), "production import restores the reference ship")
	if production_ship.is_empty():
		return false

	var compositor: RefCounted = ProjectCompositorScript.new()
	var frame_images: Array[Image] = []
	for frame_index in range(ship_frames.size()):
		var production_image: Image = production_state.call(
			"render_asset_frame_image",
			production_ship,
			frame_index,
			true
		) as Image
		var editor_v2_image: Image = compositor.call(
			"render_project_frame",
			project,
			"ship",
			frame_index
		) as Image
		_expect(production_image != null and not production_image.is_empty(), "production renderer renders ship frame %d" % (frame_index + 1))
		_expect(editor_v2_image != null and not editor_v2_image.is_empty(), "Editor v2 compositor renders ship frame %d" % (frame_index + 1))
		if production_image == null or editor_v2_image == null:
			continue
		_expect(
			production_image.get_data() == editor_v2_image.get_data(),
			"Editor v2 and production composite pixels match on ship frame %d" % (frame_index + 1)
		)
		frame_images.append(production_image)
		var png_path: String = FRAME_PNG_PATHS[frame_index]
		var png_error: Error = production_image.save_png(png_path)
		_expect(png_error == OK, "ship frame %d exports as PNG" % (frame_index + 1))
		if png_error == OK:
			var restored_png: Image = Image.load_from_file(ProjectSettings.globalize_path(png_path))
			_expect(restored_png != null and restored_png.get_data() == production_image.get_data(), "ship frame %d PNG round-trip preserves pixels" % (frame_index + 1))

	_expect(frame_images.size() == 3, "all three reference ship frames rendered")
	if frame_images.size() != 3:
		return false
	var spritesheet: Image = production_state.call("render_spritesheet_image", production_ship, 2) as Image
	_expect(spritesheet != null and spritesheet.get_width() == 192 and spritesheet.get_height() == 64, "2x spritesheet has the expected three-frame strip dimensions")
	if spritesheet == null or spritesheet.is_empty():
		return false
	if spritesheet != null and not spritesheet.is_empty():
		var sheet_error: Error = spritesheet.save_png(SHEET_PNG_PATH)
		_expect(sheet_error == OK, "reference ship exports as a spritesheet PNG")
		if sheet_error == OK:
			var restored_sheet: Image = Image.load_from_file(ProjectSettings.globalize_path(SHEET_PNG_PATH))
			_expect(restored_sheet != null and restored_sheet.get_data() == spritesheet.get_data(), "spritesheet PNG round-trip preserves every frame pixel")

	var metadata: Dictionary = production_state.call("export_animation_metadata", production_ship)
	_expect(int(metadata.get("frame_count", 0)) == 3, "animation metadata describes all ship frames")
	_expect((metadata.get("placed_components", []) as Array).size() == 4, "animation metadata describes all mounted components")
	var metadata_components: Array = metadata.get("placed_components", [])
	var found_override_link: bool = false
	for raw_component in metadata_components:
		var component: Dictionary = raw_component
		if str(component.get("id", "")) == "mount_gun_left":
			found_override_link = str(component.get("bullet_override_id", "")) == "bullet_fast"
	_expect(found_override_link, "animation metadata preserves the instance bullet override link")

	var production_json: String = production_state.call("export_bundle_json")
	var production_bundle: Variant = JSON.parse_string(production_json)
	_expect(typeof(production_bundle) == TYPE_DICTIONARY, "production bundle exports as valid JSON")
	if typeof(production_bundle) == TYPE_DICTIONARY:
		var bundle_dict: Dictionary = production_bundle as Dictionary
		_expect(str(bundle_dict.get("format", "")) == "dankyanz.bundle.v2", "production export retains its format marker")
		_expect(not bundle_dict.has("version"), "production export keeps the established format-version contract")
		var editor_v2_roundtrip: RefCounted = adapter.call(
			"from_current_bundle",
			bundle_dict,
			Callable(production_state, "ensure_frame_layers")
		) as RefCounted
		_expect(editor_v2_roundtrip != null, "Editor v2 adapter accepts the production bundle without a version field")
		if editor_v2_roundtrip != null:
			_expect((editor_v2_roundtrip.call("validate") as Array).is_empty(), "production JSON round-trip returns a valid Editor v2 graph")
			var roundtrip_ship: RefCounted = editor_v2_roundtrip.call("get_profile", "ship") as RefCounted
			for frame_index in range(ship_frames.size()):
				var roundtrip_image: Image = compositor.call("render_project_frame", editor_v2_roundtrip, "ship", frame_index) as Image
				_expect(roundtrip_image != null and roundtrip_image.get_data() == frame_images[frame_index].get_data(), "production JSON round-trip preserves frame %d composite" % (frame_index + 1))
			_expect(roundtrip_ship.call("get_placed_slot_position", "mount_gun_left") == Vector2i(9, 12), "production JSON round-trip preserves mounted coordinates")
			_expect(editor_v2_roundtrip.call("has_mounted_override", "ship", "mount_gun_left"), "production JSON round-trip preserves instance override ownership")

	var restored_state: RefCounted = _new_state()
	var restored_import_result: String = restored_state.call("import_json_text", production_json)
	_expect(restored_import_result == "Imported full project bundle.", "production JSON reimports into a fresh StudioState")
	var restored_ship: Dictionary = restored_state.call("get_active_asset")
	_expect(not restored_ship.is_empty(), "production JSON round-trip restores the active ship")
	if restored_ship.is_empty():
		return false
	for frame_index in range(ship_frames.size()):
		var restored_image: Image = restored_state.call("render_asset_frame_image", restored_ship, frame_index, true) as Image
		_expect(restored_image != null and restored_image.get_data() == frame_images[frame_index].get_data(), "production JSON round-trip preserves frame %d render" % (frame_index + 1))
	var restored_sheet: Image = restored_state.call("render_spritesheet_image", restored_ship, 2) as Image
	_expect(restored_sheet != null and restored_sheet.get_data() == spritesheet.get_data(), "production JSON round-trip preserves spritesheet pixels")

	return true


func _new_state() -> RefCounted:
	var state: RefCounted = StateScript.new()
	state.call("set_save_scheduler", Callable(self, "_noop"))
	state.call("init_defaults")
	return state


func _cleanup() -> void:
	var paths: Array[String] = [PROJECT_PATH, PROJECT_PATH + ".tmp", PROJECT_PATH + ".bak", SHEET_PNG_PATH]
	paths.append_array(FRAME_PNG_PATHS)
	for path in paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _noop() -> void:
	pass


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
