extends RefCounted
## Bridges the production version-3 project bundle and the Editor v2 project graph.
## The caller injects StudioState.ensure_frame_layers as the legacy runtime normalizer;
## this adapter itself does not depend on StudioState or scene-tree nodes.

const ProjectDocumentScript = preload("res://editor_v2/domain/project_document.gd")
const AssetDtoAdapterScript = preload("res://editor_v2/services/asset_dto_adapter.gd")

const CURRENT_PROJECT_VERSION: int = 3
const CURRENT_PROJECT_FORMAT: String = "dankyanz.bundle.v2"
const CURRENT_ASSET_FORMAT: String = "dankyanz.asset.v2"

var _asset_adapter: RefCounted = AssetDtoAdapterScript.new()

## normalize_asset is normally Callable(studio_state, "ensure_frame_layers").
func from_current_bundle(bundle: Dictionary, normalize_asset: Callable) -> RefCounted:
	var has_supported_version: bool = not bundle.has("version") or int(bundle.get("version", 0)) == CURRENT_PROJECT_VERSION
	var bundle_format: String = str(bundle.get("format", ""))
	var has_supported_format: bool = bundle_format.is_empty() or bundle_format in [CURRENT_PROJECT_FORMAT, "starforge.bundle.v2"]
	if not has_supported_version or not has_supported_format or (not bundle.has("version") and bundle_format.is_empty()) or not normalize_asset.is_valid():
		return null
	var raw_profiles: Variant = bundle.get("profiles", null)
	var raw_libraries: Variant = bundle.get("libraries", null)
	if typeof(raw_profiles) != TYPE_DICTIONARY or typeof(raw_libraries) != TYPE_DICTIONARY:
		return null
	if (raw_profiles as Dictionary).is_empty():
		return null

	var project: RefCounted = ProjectDocumentScript.new()
	var profiles: Dictionary = {}
	var profile_order: Array[String] = []
	for raw_profile_id in (raw_profiles as Dictionary).keys():
		var profile_id: String = str(raw_profile_id)
		var raw_asset: Variant = (raw_profiles as Dictionary)[raw_profile_id]
		if typeof(raw_asset) != TYPE_DICTIONARY:
			return null
		var asset_document: RefCounted = _convert_runtime_asset(raw_asset as Dictionary, profile_id, normalize_asset)
		if asset_document == null:
			return null
		profiles[profile_id] = asset_document
		profile_order.append(profile_id)
	project.set("profiles", profiles)

	var requested_profile_order: Variant = bundle.get("profile_order", profile_order)
	var normalized_profile_order: Array[String] = []
	if typeof(requested_profile_order) == TYPE_ARRAY:
		for raw_profile_id in requested_profile_order:
			var profile_id: String = str(raw_profile_id)
			if profiles.has(profile_id) and not normalized_profile_order.has(profile_id):
				normalized_profile_order.append(profile_id)
	for profile_id in profile_order:
		if not normalized_profile_order.has(profile_id):
			normalized_profile_order.append(profile_id)
	project.set("profile_order", normalized_profile_order)
	var active_profile_id: String = str(bundle.get("active_profile_id", normalized_profile_order[0]))
	if not profiles.has(active_profile_id):
		active_profile_id = normalized_profile_order[0]
	project.set("active_profile_id", active_profile_id)

	var libraries: Dictionary = {}
	var library_order: Dictionary = {}
	for raw_slot_type in (raw_libraries as Dictionary).keys():
		var slot_type: String = str(raw_slot_type)
		var raw_items: Variant = (raw_libraries as Dictionary)[raw_slot_type]
		if typeof(raw_items) != TYPE_ARRAY:
			return null
		var category: Dictionary = {}
		var ordered_ids: Array[String] = []
		for raw_item in raw_items:
			if typeof(raw_item) != TYPE_DICTIONARY:
				continue
			var item: Dictionary = raw_item
			var item_id: String = str(item.get("id", ""))
			if item_id.is_empty() or category.has(item_id):
				return null
			var item_document: RefCounted = _convert_runtime_asset(item, item_id, normalize_asset)
			if item_document == null:
				return null
			category[item_id] = item_document
			ordered_ids.append(item_id)
		libraries[slot_type] = category
		library_order[slot_type] = ordered_ids
	project.set("libraries", libraries)
	project.set("library_order", library_order)

	var mounted_overrides: Dictionary = {}
	for profile_id in profiles.keys():
		var profile: RefCounted = profiles[profile_id] as RefCounted
		var profile_overrides: Dictionary = {}
		for raw_slot in (profile.get("placed_slots") as Array):
			if typeof(raw_slot) != TYPE_DICTIONARY:
				continue
			var slot: Dictionary = raw_slot
			var override_value: Variant = slot.get("asset_override", {})
			if typeof(override_value) != TYPE_DICTIONARY or (override_value as Dictionary).is_empty():
				continue
			var instance_id: String = str(slot.get("id", ""))
			var override_asset: Dictionary = override_value
			var override_id: String = str(override_asset.get("id", instance_id + "_override"))
			var override_document: RefCounted = _convert_runtime_asset(override_asset, override_id, normalize_asset)
			if instance_id.is_empty() or override_document == null:
				return null
			profile_overrides[instance_id] = override_document
		if not profile_overrides.is_empty():
			mounted_overrides[profile_id] = profile_overrides
	project.set("mounted_overrides", mounted_overrides)

	var raw_templates: Variant = bundle.get("custom_templates", [])
	project.set("custom_templates", (raw_templates as Array).duplicate(true) if typeof(raw_templates) == TYPE_ARRAY else [])
	var settings: Dictionary = bundle.duplicate(true)
	for structural_key in ["version", "format", "profiles", "profile_order", "active_profile_id", "libraries", "custom_templates"]:
		settings.erase(structural_key)
	project.set("project_settings", settings)

	var errors: Array = project.call("validate")
	if not errors.is_empty():
		return null
	return project


func to_current_bundle(project: RefCounted) -> Dictionary:
	if project == null:
		return {}
	var errors: Array = project.call("validate")
	if not errors.is_empty():
		return {}
	var profile_payloads: Dictionary = {}
	var profiles: Dictionary = project.get("profiles")
	var mounted_overrides: Dictionary = project.get("mounted_overrides")
	var profile_order: Array = project.get("profile_order")
	for profile_id_variant in profile_order:
		var profile_id: String = str(profile_id_variant)
		var profile: RefCounted = profiles[profile_id] as RefCounted
		var payload: Dictionary = _to_runtime_asset(profile)
		var profile_overrides: Dictionary = mounted_overrides.get(profile_id, {})
		for raw_slot in (payload.get("placed_slots", []) as Array):
			if typeof(raw_slot) != TYPE_DICTIONARY:
				continue
			var slot: Dictionary = raw_slot
			var instance_id: String = str(slot.get("id", ""))
			if profile_overrides.has(instance_id):
				slot["asset_override"] = _to_runtime_asset(profile_overrides[instance_id] as RefCounted)
		profile_payloads[profile_id] = payload

	var library_payloads: Dictionary = {}
	var libraries: Dictionary = project.get("libraries")
	var library_order: Dictionary = project.get("library_order")
	for slot_type_variant in libraries.keys():
		var slot_type: String = str(slot_type_variant)
		var category: Dictionary = libraries[slot_type]
		var ordered_ids: Array = library_order.get(slot_type, [])
		var items: Array[Dictionary] = []
		for item_id_variant in ordered_ids:
			var item_id: String = str(item_id_variant)
			if category.has(item_id):
				items.append(_to_runtime_asset(category[item_id] as RefCounted))
		library_payloads[slot_type] = items

	var bundle: Dictionary = {
		"format": CURRENT_PROJECT_FORMAT,
		"version": CURRENT_PROJECT_VERSION,
		"profiles": profile_payloads,
		"profile_order": profile_order.duplicate(),
		"active_profile_id": str(project.get("active_profile_id")),
		"libraries": library_payloads,
		"custom_templates": (project.get("custom_templates") as Array).duplicate(true),
	}
	bundle.merge((project.get("project_settings") as Dictionary).duplicate(true), true)
	# Structural identifiers must never be overridden by project settings.
	bundle["format"] = CURRENT_PROJECT_FORMAT
	bundle["version"] = CURRENT_PROJECT_VERSION
	return bundle


func _convert_runtime_asset(source: Dictionary, asset_id: String, normalize_asset: Callable) -> RefCounted:
	var normalized: Dictionary = source.duplicate(true)
	normalize_asset.call(normalized)
	normalized["format"] = CURRENT_ASSET_FORMAT
	return _asset_adapter.call("from_current_dto", normalized, asset_id) as RefCounted


func _to_runtime_asset(document: RefCounted) -> Dictionary:
	var payload: Dictionary = _asset_adapter.call("to_current_dto", document)
	payload.erase("format")
	payload["id"] = str(document.get("id"))
	return payload
