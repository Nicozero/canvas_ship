extends RefCounted
## Project-level ownership for profiles and reusable component-library assets.
## UI selection, tool state, and viewport state belong to EditorSession, not here.
## The versioned project DTO stores nested asset DTOs once and keeps mounted overrides
## separate from shared library sources.

const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const DTO_FORMAT: String = "dankyanz.editor_v2.project.v1"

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


## Loads the complete project graph atomically from its Editor v2 DTO.
## Failed nested assets, malformed order arrays, or broken mounted references leave
## the current ProjectDocument untouched.
func load_dto(dto: Dictionary) -> bool:
	if str(dto.get("format", "")) != DTO_FORMAT:
		return false
	var raw_profiles: Variant = dto.get("profiles", null)
	var raw_profile_order: Variant = dto.get("profile_order", null)
	var raw_libraries: Variant = dto.get("libraries", null)
	var raw_library_order: Variant = dto.get("library_order", null)
	var raw_overrides: Variant = dto.get("mounted_overrides", {})
	var raw_templates: Variant = dto.get("custom_templates", [])
	var raw_settings: Variant = dto.get("project_settings", {})
	if typeof(raw_profiles) != TYPE_DICTIONARY or typeof(raw_profile_order) != TYPE_ARRAY:
		return false
	if typeof(raw_libraries) != TYPE_DICTIONARY or typeof(raw_library_order) != TYPE_DICTIONARY:
		return false
	if typeof(raw_overrides) != TYPE_DICTIONARY or typeof(raw_templates) != TYPE_ARRAY:
		return false
	if typeof(raw_settings) != TYPE_DICTIONARY or (raw_profiles as Dictionary).is_empty():
		return false

	var next_profiles: Dictionary = {}
	for raw_profile_id in (raw_profiles as Dictionary).keys():
		var profile_id: String = str(raw_profile_id)
		var raw_asset: Variant = (raw_profiles as Dictionary)[raw_profile_id]
		if profile_id.is_empty() or typeof(raw_asset) != TYPE_DICTIONARY:
			return false
		var asset: RefCounted = AssetDocumentScript.new()
		if not bool(asset.call("load_dto", raw_asset as Dictionary)):
			return false
		next_profiles[profile_id] = asset

	var next_profile_order: Array[String] = []
	for raw_profile_id in raw_profile_order:
		next_profile_order.append(str(raw_profile_id))

	var next_libraries: Dictionary = {}
	for raw_slot_type in (raw_libraries as Dictionary).keys():
		var slot_type: String = str(raw_slot_type)
		var raw_category: Variant = (raw_libraries as Dictionary)[raw_slot_type]
		if slot_type.is_empty() or typeof(raw_category) != TYPE_DICTIONARY:
			return false
		var next_category: Dictionary = {}
		for raw_item_id in (raw_category as Dictionary).keys():
			var item_id: String = str(raw_item_id)
			var raw_asset: Variant = (raw_category as Dictionary)[raw_item_id]
			if item_id.is_empty() or typeof(raw_asset) != TYPE_DICTIONARY:
				return false
			var asset: RefCounted = AssetDocumentScript.new()
			if not bool(asset.call("load_dto", raw_asset as Dictionary)):
				return false
			next_category[item_id] = asset
		next_libraries[slot_type] = next_category

	var next_library_order: Dictionary = {}
	for raw_slot_type in (raw_library_order as Dictionary).keys():
		var slot_type: String = str(raw_slot_type)
		var raw_order: Variant = (raw_library_order as Dictionary)[raw_slot_type]
		if slot_type.is_empty() or typeof(raw_order) != TYPE_ARRAY:
			return false
		var ordered_ids: Array[String] = []
		for raw_item_id in raw_order:
			ordered_ids.append(str(raw_item_id))
		next_library_order[slot_type] = ordered_ids

	var next_overrides: Dictionary = {}
	for raw_profile_id in (raw_overrides as Dictionary).keys():
		var profile_id: String = str(raw_profile_id)
		var raw_profile_overrides: Variant = (raw_overrides as Dictionary)[raw_profile_id]
		if not next_profiles.has(profile_id) or typeof(raw_profile_overrides) != TYPE_DICTIONARY:
			return false
		var profile_overrides: Dictionary = {}
		for raw_instance_id in (raw_profile_overrides as Dictionary).keys():
			var instance_id: String = str(raw_instance_id)
			var raw_asset: Variant = (raw_profile_overrides as Dictionary)[raw_instance_id]
			if instance_id.is_empty() or typeof(raw_asset) != TYPE_DICTIONARY:
				return false
			var asset: RefCounted = AssetDocumentScript.new()
			if not bool(asset.call("load_dto", raw_asset as Dictionary)):
				return false
			profile_overrides[instance_id] = asset
		next_overrides[profile_id] = profile_overrides

	var candidate: Object = get_script().new()
	candidate.set("profiles", next_profiles)
	candidate.set("profile_order", next_profile_order)
	candidate.set("active_profile_id", str(dto.get("active_profile_id", "")))
	candidate.set("libraries", next_libraries)
	candidate.set("library_order", next_library_order)
	candidate.set("custom_templates", (raw_templates as Array).duplicate(true))
	candidate.set("project_settings", (raw_settings as Dictionary).duplicate(true))
	candidate.set("mounted_overrides", next_overrides)
	var errors: Array = candidate.call("validate")
	if not errors.is_empty():
		return false

	profiles = next_profiles
	profile_order = next_profile_order
	active_profile_id = str(dto.get("active_profile_id", ""))
	libraries = next_libraries
	library_order = next_library_order
	custom_templates = (raw_templates as Array).duplicate(true)
	project_settings = (raw_settings as Dictionary).duplicate(true)
	mounted_overrides = next_overrides
	return true


## Emits a JSON-compatible DTO. Invalid graphs return an empty dictionary.
func to_dto() -> Dictionary:
	if not validate().is_empty():
		return {}
	var profile_dtos: Dictionary = {}
	for profile_id in profile_order:
		var profile: RefCounted = profiles[profile_id] as RefCounted
		profile_dtos[profile_id] = profile.call("to_dto")

	var library_dtos: Dictionary = {}
	for slot_type_variant in libraries.keys():
		var slot_type: String = str(slot_type_variant)
		var category: Dictionary = libraries[slot_type]
		var item_dtos: Dictionary = {}
		for item_id_variant in (library_order.get(slot_type, []) as Array):
			var item_id: String = str(item_id_variant)
			var asset: RefCounted = category[item_id] as RefCounted
			item_dtos[item_id] = asset.call("to_dto")
		library_dtos[slot_type] = item_dtos

	var override_dtos: Dictionary = {}
	for profile_id_variant in mounted_overrides.keys():
		var profile_id: String = str(profile_id_variant)
		var profile_overrides: Dictionary = mounted_overrides[profile_id]
		var item_dtos: Dictionary = {}
		for instance_id_variant in profile_overrides.keys():
			var instance_id: String = str(instance_id_variant)
			var asset: RefCounted = profile_overrides[instance_id] as RefCounted
			item_dtos[instance_id] = asset.call("to_dto")
		override_dtos[profile_id] = item_dtos

	return {
		"format": DTO_FORMAT,
		"profiles": profile_dtos,
		"profile_order": profile_order.duplicate(),
		"active_profile_id": active_profile_id,
		"libraries": library_dtos,
		"library_order": library_order.duplicate(true),
		"custom_templates": custom_templates.duplicate(true),
		"project_settings": project_settings.duplicate(true),
		"mounted_overrides": override_dtos,
	}


## Validates all document IDs, collection ordering, and mounted references.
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
	if typeof(custom_templates) != TYPE_ARRAY or typeof(project_settings) != TYPE_DICTIONARY:
		errors.append("Project templates and settings must be valid collections.")

	for profile_id_variant in profiles.keys():
		var profile_id: String = str(profile_id_variant)
		var profile: RefCounted = profiles[profile_id] as RefCounted
		if profile_id.is_empty() or profile == null:
			errors.append("Profile entries must have IDs and AssetDocument objects.")
			continue
		errors.append_array(profile.call("validate"))
		var overrides: Dictionary = mounted_overrides.get(profile_id, {})
		var used_override_ids: Dictionary = {}
		for raw_slot in (profile.get("placed_slots") as Array):
			if typeof(raw_slot) != TYPE_DICTIONARY:
				errors.append("Placed instances must be dictionaries.")
				continue
			var slot: Dictionary = raw_slot
			var instance_id: String = str(slot.get("id", ""))
			if instance_id.is_empty():
				errors.append("Mounted instance IDs must be non-empty.")
				continue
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

	for profile_id_variant in mounted_overrides.keys():
		if not profiles.has(str(profile_id_variant)) or typeof(mounted_overrides[profile_id_variant]) != TYPE_DICTIONARY:
			errors.append("Mounted override groups must belong to an existing profile.")

	if library_order.size() != libraries.size():
		errors.append("Library order must contain every library category exactly once.")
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
			if item_id.is_empty() or item == null:
				errors.append("Library entries must have IDs and AssetDocument objects.")
			else:
				errors.append_array(item.call("validate"))
	for slot_type_variant in library_order.keys():
		if not libraries.has(str(slot_type_variant)):
			errors.append("Library order contains an unknown category.")
	return errors
