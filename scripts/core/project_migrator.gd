extends RefCounted
## Converts supported legacy asset and project formats into the current bundle model.
## It does not own persistence or mutate StudioState; it reads defaults and allocates IDs through it.

const Presets = preload("res://scripts/core/presets.gd")

var state: RefCounted

func setup(studio_state: RefCounted) -> void:
	state = studio_state

func _legacy_item_id(old_id: String) -> String:
	var aliases: Dictionary = {
		"pre_ion_twin": "ion_twin",
		"pre_afterburner": "afterburner",
		"pre_void_pulse": "void_pulse",
		"pre_pulse_rep": "pulse_repeater",
		"pre_rail_lance": "rail_lance",
		"pre_plasma_pod": "plasma_pod",
		"pre_holo_shield": "holo_shield",
		"pre_orbital_drone": "orbital_drone",
		"pre_radar_crest": "radar_crest",
		"pre_wing_fin": "wing_fin",
		"pre_b_orb": "pulse_orb",
		"pre_b_slug": "rail_slug",
		"pre_b_plasma": "plasma_bolt",
		"pre_b_shard": "void_shard",
	}
	return str(aliases.get(old_id, old_id))

func _migrate_v3_asset(source: Dictionary, slot_type: String = "") -> Dictionary:
	var migrated: Dictionary = source.duplicate(true)
	if migrated.has("id"):
		migrated["id"] = _legacy_item_id(str(migrated["id"]))
	if not slot_type.is_empty():
		migrated["slot_type"] = slot_type
	if migrated.has("bulletId"):
		var legacy_bullet_id: Variant = migrated["bulletId"]
		if legacy_bullet_id != null and not str(legacy_bullet_id).is_empty():
			migrated["bullet_id"] = _legacy_item_id(str(legacy_bullet_id))
	migrated.erase("bulletId")
	migrated["sym_x"] = bool(source.get("symX", false))
	migrated["sym_y"] = bool(source.get("symY", false))
	migrated["frame_idx"] = int(source.get("frameIdx", source.get("frame_idx", 0)))
	migrated.erase("symX")
	migrated.erase("symY")
	var placed: Array = []
	var attachments: Array = source.get("attachments", [])
	for raw_attachment in attachments:
		if typeof(raw_attachment) != TYPE_DICTIONARY:
			continue
		var att: Dictionary = raw_attachment
		var st: String = str(att.get("slotType", ""))
		var item_id: String = _legacy_item_id(str(att.get("assetId", "")))
		if st.is_empty() or item_id.is_empty():
			continue
		var raw_override: Variant = att.get("bulletOverrideId", att.get("bullet_override_id", ""))
		var bullet_override_id: String = ""
		if raw_override != null and not str(raw_override).is_empty():
			bullet_override_id = _legacy_item_id(str(raw_override))
		placed.append({
			"id": str(att.get("id", state.next_id("pl"))),
			"slot_type": st,
			"item_id": item_id,
			"name": str(att.get("name", "Part")),
			"x": int(att.get("x", 0)),
			"y": int(att.get("y", 0)),
			"mirror_x": bool(att.get("mirrorX", false)),
			"z_order": "back" if str(att.get("zOrder", "front")) in ["behind", "back"] else "front",
			"visible": bool(att.get("visible", true)),
			"bullet_override_id": bullet_override_id,
		})
	migrated["placed_slots"] = placed
	migrated.erase("attachments")
	migrated.erase("frameIdx")
	return migrated

func _migrate_v3_radial_action_id(action: String) -> String:
	var aliases: Dictionary = {
		"rectFill": "rect_fill",
		"symX": "sym_x",
		"symY": "sym_y",
		"prevF": "prev_frame",
		"nextF": "next_frame",
		"playA": "play_pause",
		"prevC": "prev_color",
		"nextC": "next_color",
		"swapC": "swap_color",
	}
	return str(aliases.get(action, action))

func _migrate_v3_radial_config(source: Variant) -> Dictionary:
	var migrated: Dictionary = state.radial_config.duplicate(true)
	if typeof(source) != TYPE_DICTIONARY:
		return migrated
	var legacy: Dictionary = source
	migrated["swipe_distance"] = clampf(float(legacy.get("sensitivity", migrated.get("swipe_distance", 38.0))), 24.0, 72.0)
	migrated["show_labels"] = bool(legacy.get("showLabels", migrated.get("show_labels", true)))
	# The prototype's tool fan runs clockwise from Up to Right, while its
	# palette fan runs counter-clockwise from Up to Left.
	for side in ["tools", "palette"]:
		var direction_order: Array = ["up", "right", "down", "left"] if side == "tools" else ["up", "left", "down", "right"]
		var raw_entries: Variant = legacy.get(side, [])
		if typeof(raw_entries) != TYPE_ARRAY:
			continue
		var entries: Array = raw_entries
		var target: Dictionary = migrated.get(side, {})
		for i in range(mini(entries.size(), direction_order.size())):
			if typeof(entries[i]) != TYPE_DICTIONARY:
				continue
			var entry: Dictionary = entries[i]
			var value: String = ""
			if side == "tools":
				value = _migrate_v3_radial_action_id(str(entry.get("action", "")))
			elif str(entry.get("kind", "color")) == "action":
				value = "action:" + _migrate_v3_radial_action_id(str(entry.get("value", "")))
			else:
				value = str(entry.get("value", "")).to_lower()
			if not value.is_empty():
				target[str(direction_order[i])] = value
		migrated[side] = target
	return migrated

func _migrate_v3_bundle(source: Dictionary) -> Dictionary:
	var migrated_profiles: Dictionary = {}
	var source_profiles: Dictionary = source.get("profiles", {})
	for profile_id in source_profiles.keys():
		if typeof(source_profiles[profile_id]) == TYPE_DICTIONARY:
			migrated_profiles[str(profile_id)] = _migrate_v3_asset(source_profiles[profile_id])
	if migrated_profiles.is_empty():
		return {}
	var migrated_libraries: Dictionary = {
		"thruster": Presets.get_premade_thrusters(),
		"gun": Presets.get_premade_guns(),
		"accessory": Presets.get_premade_accessories(),
		"bullet": Presets.get_premade_bullets(),
	}
	var custom_slots: Dictionary = {}
	var raw_custom_slots: Variant = source.get("customSlots", {})
	if typeof(raw_custom_slots) == TYPE_DICTIONARY:
		custom_slots = raw_custom_slots
	for slot_type in ["thruster", "gun", "accessory", "bullet"]:
		var entries: Array = migrated_libraries.get(slot_type, []).duplicate(true)
		var raw_entries: Variant = custom_slots.get(slot_type, [])
		if typeof(raw_entries) == TYPE_ARRAY:
			for raw_item in raw_entries:
				if typeof(raw_item) != TYPE_DICTIONARY:
					continue
				var item: Dictionary = _migrate_v3_asset(raw_item, slot_type)
				var exists: bool = false
				for existing in entries:
					if str((existing as Dictionary).get("id", "")) == str(item.get("id", "")):
						exists = true
						break
				if not exists:
					entries.append(item)
		migrated_libraries[slot_type] = entries
	var migrated_templates: Array = []
	var raw_templates: Variant = source.get("customTemplates", [])
	if typeof(raw_templates) == TYPE_ARRAY:
		for raw_template in raw_templates:
			if typeof(raw_template) == TYPE_DICTIONARY:
				migrated_templates.append(_migrate_v3_asset(raw_template))
	var active_id: String = str(source.get("activeProfile", "ship"))
	if not migrated_profiles.has(active_id):
		active_id = "ship" if migrated_profiles.has("ship") else str(migrated_profiles.keys()[0])
	var active_asset: Dictionary = migrated_profiles.get(active_id, {})
	return {
		"format": "dankyanz.bundle.v2",
		"profiles": migrated_profiles,
		"profile_order": migrated_profiles.keys(),
		"active_profile_id": active_id,
		"libraries": migrated_libraries,
		"custom_templates": migrated_templates,
		"palette": state.palette.duplicate(true),
		"radial_config": _migrate_v3_radial_config(source.get("radialShortcuts", null)),
		"sym_x": bool(active_asset.get("sym_x", state.sym_x)),
		"sym_y": bool(active_asset.get("sym_y", state.sym_y)),
	}
