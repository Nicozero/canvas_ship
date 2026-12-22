extends "res://editor_v2/commands/editor_command.gd"
## Reversible switch between a shared library component and a per-instance asset override.

var profile_id: String = ""
var instance_id: String = ""
var use_instance_override: bool = false
var _override_document: RefCounted
var _removed_document: RefCounted
var _is_applied: bool = false


func configure(target_profile_id: String, target_instance_id: String, use_override: bool) -> bool:
	if _is_applied or target_profile_id.is_empty() or target_instance_id.is_empty():
		return false
	profile_id = target_profile_id
	instance_id = target_instance_id
	use_instance_override = use_override
	label = "Make Component Unique" if use_override else "Use Shared Component"
	return true


func apply(project: RefCounted) -> bool:
	if project == null or _is_applied:
		return false
	if bool(project.call("has_mounted_override", profile_id, instance_id)) == use_instance_override:
		return false
	if use_instance_override:
		if _override_document == null:
			var source: RefCounted = project.call("resolve_mounted_asset", profile_id, instance_id) as RefCounted
			if source == null:
				return false
			_override_document = source.call("duplicate_document") as RefCounted
			if _override_document == null:
				return false
			var override_id: String = project.call(
				"make_mounted_override_id",
				profile_id,
				instance_id,
				str(source.get("id"))
			)
			if override_id.is_empty():
				return false
			_override_document.set("id", override_id)
		if not bool(project.call("set_mounted_override", profile_id, instance_id, _override_document)):
			return false
	else:
		_removed_document = project.call("clear_mounted_override", profile_id, instance_id) as RefCounted
		if _removed_document == null:
			return false
	_is_applied = true
	return true


func undo(project: RefCounted) -> bool:
	if project == null or not _is_applied:
		return false
	if use_instance_override:
		if project.call("clear_mounted_override", profile_id, instance_id) == null:
			return false
	else:
		if _removed_document == null or not bool(project.call("set_mounted_override", profile_id, instance_id, _removed_document)):
			return false
	_is_applied = false
	return true


func affects_rendering() -> bool:
	return true
