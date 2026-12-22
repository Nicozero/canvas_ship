extends RefCounted
## Owns disk I/O and serialized save scheduling for StudioState.
## The scene tree injects the debounce callback; this service itself owns no timers.

var state: RefCounted
var save_path: String
var legacy_save_paths: Array
var schema_version: int

func setup(studio_state: RefCounted, stable_path: String, fallback_paths: Array, current_schema_version: int) -> void:
	state = studio_state
	save_path = stable_path
	legacy_save_paths = fallback_paths.duplicate()
	schema_version = current_schema_version

func set_save_scheduler(scheduler: Callable) -> void:
	state._save_scheduler = scheduler

## Marks the project dirty and asks the UI scheduler to restart its debounce timer.
## A missing scheduler deliberately falls back to an immediate write.
func save_to_disk() -> void:
	state._save_pending = true
	if state._save_scheduler.is_valid():
		state._save_scheduler.call()
		return
	flush_save_to_disk()

## Writes the latest canonical state, including every edit since the last save request.
## Call on application pause and window close to flush a queued debounce.
func flush_save_to_disk() -> void:
	if not state._save_pending:
		return
	var payload: Dictionary = {
		"version": schema_version,
		"id_counter": state._id_counter,
		"profiles": state.profiles,
		"profile_order": state.profile_order,
		"active_profile_id": state.active_profile_id,
		"libraries": state.libraries,
		"custom_templates": state.custom_templates,
		"palette": state.palette,
		"active_color": state.active_color,
		"sym_x": state.sym_x,
		"sym_y": state.sym_y,
		"show_grid": state.show_grid,
		"onion_skin": state.onion_skin,
		"layout_override": state.layout_override,
		"radial_config": state.radial_config,
	}
	var file: FileAccess = FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		push_warning("Unable to open project save file: %s" % save_path)
		return
	file.store_string(JSON.stringify(payload))
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if write_error == OK:
		state._save_pending = false
	else:
		push_warning("Project save did not complete (error %d)." % write_error)

func load_from_disk() -> void:
	var source_path: String = save_path
	if not FileAccess.file_exists(source_path):
		for legacy_path in legacy_save_paths:
			if FileAccess.file_exists(legacy_path):
				source_path = legacy_path
				break
	if not FileAccess.file_exists(source_path):
		return
	var file: FileAccess = FileAccess.open(source_path, FileAccess.READ)
	if file == null:
		return
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	state._apply_bundle(parsed)
	# Move older filenames forward after a successful load. The data schema
	# version remains independent from the filename and is written by save_to_disk().
	if source_path != save_path:
		state.save_to_disk()
