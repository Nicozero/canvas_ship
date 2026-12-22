extends RefCounted
## Project-level ownership for profiles and reusable component-library assets.
## UI selection, tool state, and viewport state belong to EditorSession, not here.

var profiles: Dictionary = {} # profile key -> AssetDocument
var profile_order: Array[String] = []
var active_profile_id: String = "ship"
var libraries: Dictionary = {} # slot type -> {asset ID -> AssetDocument}
var library_order: Dictionary = {} # slot type -> ordered asset IDs
var custom_templates: Array = []
var project_settings: Dictionary = {}
var mounted_overrides: Dictionary = {} # profile key -> {placed instance ID -> AssetDocument}

func get_profile(profile_id: String) -> RefCounted:
	return profiles.get(profile_id) as RefCounted

func get_library_asset(slot_type: String, item_id: String) -> RefCounted:
	var category: Dictionary = libraries.get(slot_type, {})
	return category.get(item_id) as RefCounted


## Finds a mounted slot in a profile by its stable instance ID.
func get_mounted_slot(profile_id: String, instance_id: String) -> Dictionary:
	var profile: RefCounted = get_profile(profile_id)
	if profile == null or instance_id.is_empty():
		return {}
	return profile.call("get_placed_slot", instance_id) as Dictionary


func has_mounted_override(profile_id: String, instance_id: String) -> bool:
	var overrides: Dictionary = mounted_overrides.get(profile_id, {})
	return overrides.has(instance_id)


func get_mounted_override(profile_id: String, instance_id: String) -> RefCounted:
	var overrides: Dictionary = mounted_overrides.get(profile_id, {})
	return overrides.get(instance_id) as RefCounted


## Attaches an instance-local document and marks the slot as overridden.
## The DTO adapter replaces this small marker with the complete asset DTO at save time.
func set_mounted_override(profile_id: String, instance_id: String, override_document: RefCounted) -> bool:
	if override_document == null or has_mounted_override(profile_id, instance_id):
		return false
	var slot: Dictionary = get_mounted_slot(profile_id, instance_id)
	var override_id: String = str(override_document.get("id"))
	if slot.is_empty() or override_id.is_empty():
		return false
	var overrides: Dictionary = mounted_overrides.get(profile_id, {})
	overrides[instance_id] = override_document
	mounted_overrides[profile_id] = overrides
	slot["asset_override"] = {"id": override_id}
	return true


## Removes and returns an instance override, restoring the shared-library reference.
func clear_mounted_override(profile_id: String, instance_id: String) -> RefCounted:
	if not has_mounted_override(profile_id, instance_id):
		return null
	var slot: Dictionary = get_mounted_slot(profile_id, instance_id)
	if slot.is_empty():
		return null
	var overrides: Dictionary = mounted_overrides.get(profile_id, {})
	var removed: RefCounted = overrides.get(instance_id) as RefCounted
	overrides.erase(instance_id)
	if overrides.is_empty():
		mounted_overrides.erase(profile_id)
	else:
		mounted_overrides[profile_id] = overrides
	slot.erase("asset_override")
	return removed


## Deterministic per-profile/per-instance identity for a detached component document.
func make_mounted_override_id(profile_id: String, instance_id: String, source_id: String) -> String:
	if profile_id.is_empty() or instance_id.is_empty() or source_id.is_empty():
		return ""
	return "%s__override__%s__%s" % [source_id, profile_id, instance_id]

## Resolves an instance override first, otherwise the shared library source.
func resolve_mounted_asset(profile_id: String, instance_id: String) -> RefCounted:
	var profile: RefCounted = get_profile(profile_id)
	if profile == null:
		return null
	var overrides: Dictionary = mounted_overrides.get(profile_id, {})
	if overrides.has(instance_id):
		return overrides[instance_id] as RefCounted
	var placed_slots: Array = profile.get("placed_slots")
	for raw_slot in placed_slots:
		if typeof(raw_slot) != TYPE_DICTIONARY:
			continue
		var slot: Dictionary = raw_slot
		if str(slot.get("id", "")) != instance_id:
			continue
		return get_library_asset(str(slot.get("slot_type", "")), str(slot.get("item_id", "")))
	return null

## Validates all document IDs and every mounted reference before serialization.
func validate() -> Array[String]:
	var errors: Array[String] = []
	if profiles.is_empty():
		errors.append("Project must contain at least one profile.")
	if profile_order.size() != profiles.size():
		errors.append("Profile order must contain every profile exactly once.")
	var seen_profiles: Dictionary = {}
	for profile_id in profile_order:
		if seen_profiles.has(profile_id) or not profiles.has(profile_id):
			errors.append("Profile order contains a duplicate or unknown profile ID.")
		seen_profiles[profile_id] = true
	if not profiles.has(active_profile_id):
		errors.append("Active profile ID must reference an existing profile.")

	for profile_id_variant in profiles.keys():
		var profile_id: String = str(profile_id_variant)
		var profile: RefCounted = profiles[profile_id] as RefCounted
		if profile == null:
			errors.append("Profile entries must be AssetDocument objects.")
			continue
		errors.append_array(profile.call("validate"))
		var overrides: Dictionary = mounted_overrides.get(profile_id, {})
		var used_override_ids: Dictionary = {}
		var seen_instance_ids: Dictionary = {}
		var profile_width: int = int(profile.get("width"))
		var profile_height: int = int(profile.get("height"))
		for raw_slot in (profile.get("placed_slots") as Array):
			if typeof(raw_slot) != TYPE_DICTIONARY:
				errors.append("Placed instances must be dictionaries.")
				continue
			var slot: Dictionary = raw_slot
			var instance_id: String = str(slot.get("id", ""))
			if instance_id.is_empty():
				errors.append("Mounted instance IDs must be non-empty.")
				continue
			if seen_instance_ids.has(instance_id):
				errors.append("Mounted instance IDs must be unique within a profile.")
				continue
			seen_instance_ids[instance_id] = true
			var slot_x: int = int(slot.get("x", 0))
			var slot_y: int = int(slot.get("y", 0))
			if slot_x < 0 or slot_x >= profile_width or slot_y < 0 or slot_y >= profile_height:
				errors.append("Mounted instance placement must stay inside its parent profile.")
			var raw_override: Variant = slot.get("asset_override", {})
			if typeof(raw_override) == TYPE_DICTIONARY and not (raw_override as Dictionary).is_empty():
				if not overrides.has(instance_id):
					errors.append("Mounted instance override is missing from the project document.")
				else:
					var override_document: RefCounted = overrides[instance_id] as RefCounted
					if override_document == null:
						errors.append("Mounted instance override must be an AssetDocument.")
					else:
						errors.append_array(override_document.call("validate"))
				used_override_ids[instance_id] = true
			else:
				var source: RefCounted = get_library_asset(
					str(slot.get("slot_type", "")),
					str(slot.get("item_id", ""))
				)
				if source == null:
					errors.append("Mounted instance references a missing library asset.")
		for override_id_variant in overrides.keys():
			if not used_override_ids.has(str(override_id_variant)):
				errors.append("Project contains an orphan mounted-instance override.")

	for slot_type_variant in libraries.keys():
		var slot_type: String = str(slot_type_variant)
		var category: Dictionary = libraries[slot_type]
		var order: Array = library_order.get(slot_type, [])
		if order.size() != category.size():
			errors.append("Library order must contain every item exactly once.")
		var seen_items: Dictionary = {}
		for item_id_variant in order:
			var item_id: String = str(item_id_variant)
			if seen_items.has(item_id) or not category.has(item_id):
				errors.append("Library order contains a duplicate or unknown item ID.")
			seen_items[item_id] = true
		for item_id_variant in category.keys():
			var item_id: String = str(item_id_variant)
			var item: RefCounted = category[item_id] as RefCounted
			if item == null:
				errors.append("Library entries must be AssetDocument objects.")
			else:
				errors.append_array(item.call("validate"))
	return errors
