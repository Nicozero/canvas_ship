extends RefCounted
## Bounds-checked ASCII sprite decoders, starter assets, palette, and defaults.

const DEFAULT_PALETTE: Array = [
	"#e6f4ff", "#a9c8ea", "#5b86ba", "#2e4b73",
	"#1a263b", "#00e5ff", "#0097b2", "#34d399",
	"#ffe066", "#ff922b", "#ff4d4d", "#a61e4d",
	"#b197fc", "#7950f2", "#ffffff", "#0b1020",
]

const COLOR_MAP: Dictionary = {
	".": "",
	" ": "",
	"W": "#ffffff",
	"S": "#d9ecff",
	"A": "#8fb4dc",
	"B": "#4f7fb3",
	"D": "#2e4b73",
	"K": "#162033",
	"C": "#00e5ff",
	"T": "#0097b2",
	"G": "#34d399",
	"Y": "#ffe066",
	"O": "#ff922b",
	"R": "#ff4d4d",
	"M": "#c2255c",
	"P": "#b197fc",
	"V": "#7950f2",
}

const SLOT_META: Dictionary = {
	"thruster": {
		"label": "Thruster",
		"short": "THR",
		"default_z": "back",
		"default_mirror": true,
		"default_size": 16,
	},
	"gun": {
		"label": "Gun",
		"short": "GUN",
		"default_z": "front",
		"default_mirror": true,
		"default_size": 16,
	},
	"accessory": {
		"label": "Accessory",
		"short": "ACC",
		"default_z": "front",
		"default_mirror": false,
		"default_size": 16,
	},
	"bullet": {
		"label": "Bullet",
		"short": "BLT",
		"default_z": "front",
		"default_mirror": false,
		"default_size": 16,
	},
}

static func decode_ascii(rows: Array, width: int, height: int, mirror_x: bool = false, offset_y: int = 0) -> Dictionary:
	var out: Dictionary = {}
	var r_count: int = rows.size()
	for r_idx in range(r_count):
		var y: int = r_idx + offset_y
		if y < 0 or y >= height:
			continue
		var line: String = str(rows[r_idx])
		var l_len: int = line.length()
		for x_idx in range(l_len):
			if x_idx >= width:
				break
			var ch: String = line.substr(x_idx, 1)
			var hex: String = str(COLOR_MAP.get(ch, ""))
			if hex.is_empty():
				continue
			out["%d,%d" % [x_idx, y]] = hex
			if mirror_x:
				var mx: int = width - 1 - x_idx
				if mx >= 0 and mx < width:
					out["%d,%d" % [mx, y]] = hex
	return out

static func make_asset_frames(w: int, h: int, layer_names: Array, frame_pixel_maps: Array, fps: int = 8) -> Dictionary:
	var layers: Array = []
	for i in range(layer_names.size()):
		layers.append({
			"id": "layer_%d" % (i + 1),
			"name": str(layer_names[i]),
			"visible": true,
		})
	var frames: Array = []
	for f_idx in range(frame_pixel_maps.size()):
		var f_map: Dictionary = frame_pixel_maps[f_idx]
		var fl: Dictionary = {}
		for i in range(layers.size()):
			var lid: String = str(layers[i]["id"])
			fl[lid] = f_map.get(lid, {}).duplicate(true)
		frames.append({"layers": fl})
	return {
		"width": w,
		"height": h,
		"fps": fps,
		"layers": layers,
		"frames": frames,
	}

# ---------------- PREMADE THRUSTERS (16x16, 2 frames) ----------------
static func get_premade_thrusters() -> Array:
	var ion_f1: Dictionary = decode_ascii([
		"......DD",
		"......BD",
		"......AC",
		"......CC",
		"......CT",
		"......YC",
		".......Y",
		".......W",
	], 16, 16, true, 4)
	var ion_f2: Dictionary = decode_ascii([
		"......DD",
		"......BD",
		"......AC",
		"......YC",
		"......CY",
		".......C",
		".......T",
		"........",
		".......Y",
	], 16, 16, true, 4)

	var aft_f1: Dictionary = decode_ascii([
		".....DDD",
		".....BBD",
		".....OOR",
		".....YYO",
		"......YO",
		"......WY",
		"......OY",
		".......O",
		".......R",
	], 16, 16, true, 3)
	var aft_f2: Dictionary = decode_ascii([
		".....DDD",
		".....BBD",
		".....YOR",
		".....WYO",
		"......YO",
		"......YY",
		".......O",
		".......R",
	], 16, 16, true, 3)

	var void_f1: Dictionary = decode_ascii([
		"......KK",
		"......PV",
		".....PVP",
		".....WPV",
		"......VP",
		".......P",
		"......V.",
		".......V",
	], 16, 16, true, 4)
	var void_f2: Dictionary = decode_ascii([
		"......KK",
		"......VP",
		".....WVP",
		"......PV",
		".....PVP",
		"......V.",
		".......P",
	], 16, 16, true, 4)

	return [
		_wrap_item("ion_twin", "Ion Twin", "thruster", 16, 16, 10, [ion_f1, ion_f2]),
		_wrap_item("afterburner", "Afterburner", "thruster", 16, 16, 12, [aft_f1, aft_f2]),
		_wrap_item("void_pulse", "Void Pulse", "thruster", 16, 16, 9, [void_f1, void_f2]),
	]

# ---------------- PREMADE BULLETS (16x16, 2 frames) ----------------
static func get_premade_bullets() -> Array:
	var pulse_f1: Dictionary = decode_ascii([
		".......C",
		"......CW",
		"......CW",
		"......TC",
		".......T",
	], 16, 16, true, 5)
	var pulse_f2: Dictionary = decode_ascii([
		".......W",
		"......WC",
		"......CC",
		"......TC",
		"......T.",
		".......T",
	], 16, 16, true, 5)

	var rail_f1: Dictionary = decode_ascii([
		".......W",
		".......W",
		".......C",
		".......C",
		".......T",
		".......T",
		".......T",
		".......D",
	], 16, 16, true, 4)
	var rail_f2: Dictionary = decode_ascii([
		".......Y",
		".......W",
		".......W",
		".......C",
		".......C",
		".......T",
		".......T",
		"........",
	], 16, 16, true, 4)

	var plasma_f1: Dictionary = decode_ascii([
		"......GY",
		".....GWG",
		".....GWG",
		"......GG",
		".......T",
	], 16, 16, true, 5)
	var plasma_f2: Dictionary = decode_ascii([
		"......YG",
		".....YWG",
		".....GWG",
		"......TG",
		"......G.",
	], 16, 16, true, 5)

	var void_f1: Dictionary = decode_ascii([
		".......P",
		"......PW",
		".....VWP",
		"......VP",
		".......V",
	], 16, 16, true, 5)
	var void_f2: Dictionary = decode_ascii([
		".......W",
		"......VP",
		".....PWP",
		"......PV",
		".......V",
		".......P",
	], 16, 16, true, 5)

	return [
		_wrap_item("pulse_orb", "Pulse Orb", "bullet", 16, 16, 10, [pulse_f1, pulse_f2], {"speed": 390.0, "damage": 1}),
		_wrap_item("rail_slug", "Rail Slug", "bullet", 16, 16, 12, [rail_f1, rail_f2], {"speed": 560.0, "damage": 2}),
		_wrap_item("plasma_bolt", "Plasma Bolt", "bullet", 16, 16, 10, [plasma_f1, plasma_f2], {"speed": 320.0, "damage": 2}),
		_wrap_item("void_shard", "Void Shard", "bullet", 16, 16, 11, [void_f1, void_f2], {"speed": 440.0, "damage": 1}),
	]

# ---------------- PREMADE GUNS (16x16, 2 frames, linked to bullets) ----------------
static func get_premade_guns() -> Array:
	var pr_f1: Dictionary = decode_ascii([
		".......C",
		".......A",
		"......BA",
		"......BB",
		"......DD",
		"......DK",
	], 16, 16, true, 4)
	var pr_f2: Dictionary = decode_ascii([
		".......W",
		".......C",
		"......BA",
		"......BB",
		"......DD",
		"......DK",
	], 16, 16, true, 4)

	var rl_f1: Dictionary = decode_ascii([
		".......S",
		".......A",
		".......A",
		"......CD",
		"......BD",
		"......BD",
		"......DD",
		"......DK",
	], 16, 16, true, 2)
	var rl_f2: Dictionary = decode_ascii([
		".......Y",
		".......C",
		".......A",
		"......WD",
		"......BD",
		"......CD",
		"......DD",
		"......DK",
	], 16, 16, true, 2)

	var pp_f1: Dictionary = decode_ascii([
		"......G.",
		"......AB",
		".....GBB",
		".....DBD",
		"......DD",
		"......KK",
	], 16, 16, true, 4)
	var pp_f2: Dictionary = decode_ascii([
		"......Y.",
		"......AB",
		".....YBB",
		".....DBD",
		"......DD",
		"......KK",
	], 16, 16, true, 4)

	var g1: Dictionary = _wrap_item("pulse_repeater", "Pulse Repeater", "gun", 16, 16, 8, [pr_f1, pr_f2])
	g1["bullet_id"] = "pulse_orb"
	var g2: Dictionary = _wrap_item("rail_lance", "Rail Lance", "gun", 16, 16, 6, [rl_f1, rl_f2])
	g2["bullet_id"] = "rail_slug"
	var g3: Dictionary = _wrap_item("plasma_pod", "Plasma Pod", "gun", 16, 16, 8, [pp_f1, pp_f2])
	g3["bullet_id"] = "plasma_bolt"
	return [g1, g2, g3]

# ---------------- PREMADE ACCESSORIES (16x16, 2 frames) ----------------
static func get_premade_accessories() -> Array:
	var wf_f1: Dictionary = decode_ascii([
		".......A",
		"......BA",
		".....BBD",
		"....DCBD",
		"....DD..",
	], 16, 16, true, 6)
	var wf_f2: Dictionary = decode_ascii([
		".......S",
		"......BA",
		".....BCD",
		"....DBBD",
		"....DD..",
	], 16, 16, true, 6)

	var sh_f1: Dictionary = decode_ascii([
		".....CCC",
		"...CC..T",
		"..C.....",
		"..T.....",
	], 16, 16, true, 2)
	var sh_f2: Dictionary = decode_ascii([
		".....WCW",
		"...TC..C",
		"..C.....",
		"...T....",
	], 16, 16, true, 2)

	var dr_f1: Dictionary = decode_ascii([
		"......CC",
		".....BDW",
		".....BDD",
		"......T.",
	], 16, 16, true, 5)
	var dr_f2: Dictionary = decode_ascii([
		"......CY",
		".....BDW",
		".....BDD",
		"......Y.",
	], 16, 16, true, 6)

	var rc_f1: Dictionary = decode_ascii([
		".......R",
		"......AR",
		".....BBA",
		"....DD..",
	], 16, 16, true, 5)
	var rc_f2: Dictionary = decode_ascii([
		".......Y",
		"......AY",
		".....BBA",
		"....DD..",
	], 16, 16, true, 5)

	return [
		_wrap_item("wing_fin", "Wing Fin", "accessory", 16, 16, 6, [wf_f1, wf_f2]),
		_wrap_item("holo_shield", "Holo Shield", "accessory", 16, 16, 8, [sh_f1, sh_f2]),
		_wrap_item("orbital_drone", "Orbital Drone", "accessory", 16, 16, 7, [dr_f1, dr_f2]),
		_wrap_item("radar_crest", "Radar Crest", "accessory", 16, 16, 6, [rc_f1, rc_f2]),
	]

# ---------------- 5 PREMADE SHIP TEMPLATES (32x32, 2 frames + placed slots) ----------------
static func get_premade_ships() -> Array:
	var vanguard_rows_1: Array = [
		"...............S",
		"...............S",
		"..............SA",
		"..............AA",
		".............ABA",
		".............ABA",
		"............ABCA",
		"............ABCA",
		"............ABCA",
		"...........ABBBA",
		"...........ABDBA",
		"..........AABDBA",
		".........ABBBDBA",
		"........ABBBCDBA",
		".......ABBBDDDBA",
		"......ABBBBDDBBA",
		".....AABBBDDDDBA",
		"....ABBBBDDDDDBA",
		"....ABBBBDDDBBKK",
		"....ABBB.DDDB...",
		".....AB..DDD....",
		"..........K.....",
	]
	var vanguard_rows_2: Array = vanguard_rows_1.duplicate()
	vanguard_rows_2[7] = "............ABWA"

	var valkyrie_rows_1: Array = [
		"...............Y",
		"..............YR",
		"..............RR",
		".............RMR",
		".............RMR",
		"............RMCR",
		"............RMCR",
		"...........ARMMR",
		"..........AARMMR",
		".........ABBRMMR",
		"........ABBDRMMR",
		".......ABBBDMMMR",
		"......ABBBDDMMMK",
		".....ABBBDDDM...",
		"....AABDDDDD....",
		"...ABBDD..DK....",
		"...ABBD.........",
		"...RBD..........",
		"...R............",
	]
	var valkyrie_rows_2: Array = valkyrie_rows_1.duplicate()
	valkyrie_rows_2[5] = "............RMYR"

	var aegis_rows_1: Array = [
		".............GGG",
		"............GSSS",
		"...........GSSAA",
		"..........GBBAAA",
		".........GBBBBAA",
		"........GBBBBCAA",
		".......GBBBBBCCA",
		"......ABBBBBBDDA",
		".....ABBBBBBBDDD",
		"....ABBBBBBBBDDD",
		"...ABBBDDDBBBDDD",
		"...ABBDCCDBBBDDD",
		"...ABBDCCDBBBDDD",
		"...ABBDDDBBBBDDD",
		"...ABBBBBBBBBDDD",
		"....ABBDDDDBBKKK",
		".....ABBBBBDD...",
		"......KDDDKDD...",
	]
	var aegis_rows_2: Array = aegis_rows_1.duplicate()
	aegis_rows_2[11] = "...ABBDYYDBBBDDD"

	var specter_rows_1: Array = [
		"........C.......",
		"........S.......",
		".......AA.......",
		".......AB......P",
		".......AB.....PV",
		".......BB....PVV",
		".......BB...PVVV",
		".......DB..PVVVP",
		"......ADB.PVVVPP",
		"......ADBBVVVPPP",
		"......ADDDVVVVPP",
		"......ADDDVVVVPP",
		"......ADDK..VVKK",
		"......ADDK...K..",
		".......DK.......",
		".......K........",
	]
	var specter_rows_2: Array = specter_rows_1.duplicate()
	specter_rows_2[0] = "........W......."

	var wasp_rows_1: Array = [
		"...............Y",
		"..............YO",
		"..............YO",
		".............YYO",
		".............OOK",
		"............YOCC",
		"...........YYOCC",
		"..........AYOOOK",
		".........AAYOKK.",
		".......AAABYOK..",
		"......ABBBYYOK..",
		".....ABBBDDDOK..",
		"......KDDD.YOK..",
		"...........YOK..",
		"............K...",
	]
	var wasp_rows_2: Array = wasp_rows_1.duplicate()
	wasp_rows_2[5] = "............YOWC"

	return [
		_make_ship("vanguard", "Vanguard Interceptor", vanguard_rows_1, vanguard_rows_2, 4, [
			_make_placed("p1", "thruster", "ion_twin", 12, 20, true, "back"),
			_make_placed("p2", "gun", "pulse_repeater", 7, 13, true, "front"),
			_make_placed("p3", "accessory", "holo_shield", 16, 2, false, "front"),
		]),
		_make_ship("valkyrie", "Crimson Valkyrie", valkyrie_rows_1, valkyrie_rows_2, 5, [
			_make_placed("p1", "thruster", "afterburner", 13, 19, true, "back"),
			_make_placed("p2", "gun", "rail_lance", 6, 10, true, "front"),
			_make_placed("p3", "accessory", "radar_crest", 16, 5, false, "front"),
		]),
		_make_ship("aegis", "Aegis Dreadnought", aegis_rows_1, aegis_rows_2, 5, [
			_make_placed("p1", "thruster", "ion_twin", 11, 20, true, "back"),
			_make_placed("p2", "thruster", "afterburner", 14, 21, true, "back"),
			_make_placed("p3", "gun", "plasma_pod", 4, 12, true, "front"),
			_make_placed("p4", "accessory", "orbital_drone", 2, 17, true, "front"),
		]),
		_make_ship("specter", "Specter Twin-Boom", specter_rows_1, specter_rows_2, 6, [
			_make_placed("p1", "thruster", "void_pulse", 7, 20, true, "back"),
			_make_placed("p2", "gun", "pulse_repeater", 7, 7, true, "front"),
			_make_placed("p3", "accessory", "wing_fin", 3, 15, true, "back"),
		]),
		_make_ship("wasp", "Wasp Striker", wasp_rows_1, wasp_rows_2, 6, [
			_make_placed("p1", "thruster", "afterburner", 13, 19, true, "back"),
			_make_placed("p2", "gun", "rail_lance", 6, 11, true, "front"),
		]),
	]

static func make_starter_fx() -> Dictionary:
	var f1: Dictionary = decode_ascii([
		".......Y",
		"......OW",
		".....ROW",
		"......OR",
		".......O",
	], 16, 16, true, 5)
	var f2: Dictionary = decode_ascii([
		"......O.",
		".....YOW",
		"....R.WY",
		".....RO.",
		"......R.",
	], 16, 16, true, 5)
	return make_asset_frames(16, 16, ["Layer 1", "Layer 2"], [{"layer_1": f1}, {"layer_1": f2}], 10)

static func get_default_radial_config() -> Dictionary:
	return {
		"swipe_distance": 38.0,
		"show_labels": true,
		"tools": {
			"up": "brush",
			"right": "fill",
			"down": "erase",
			"left": "pick",
		},
		"palette": {
			"up": "#00e5ff",
			"right": "#e6f4ff",
			"down": "#ff4d4d",
			"left": "#ffe066",
		},
	}

static func _wrap_item(id: String, name: String, slot_type: String, w: int, h: int, fps: int, frames_px: Array, extra: Dictionary = {}) -> Dictionary:
	var frame_maps: Array = []
	for px in frames_px:
		frame_maps.append({"layer_1": px})
	var data: Dictionary = make_asset_frames(w, h, ["Layer 1"], frame_maps, fps)
	data["id"] = id
	data["name"] = name
	data["slot_type"] = slot_type
	data["premade"] = true
	for key in extra.keys():
		data[key] = extra[key]
	return data

static func _make_ship(id: String, name: String, rows1: Array, rows2: Array, offset_y: int, slots: Array) -> Dictionary:
	var f1: Dictionary = decode_ascii(rows1, 32, 32, true, offset_y)
	var f2: Dictionary = decode_ascii(rows2, 32, 32, true, offset_y)
	var data: Dictionary = make_asset_frames(32, 32, ["Layer 1", "Layer 2"], [{"layer_1": f1}, {"layer_1": f2}], 8)
	data["id"] = id
	data["name"] = name
	data["placed_slots"] = slots
	data["premade"] = true
	return data

static func _make_placed(pid: String, slot_type: String, item_id: String, x: int, y: int, mirror_x: bool, z_order: String) -> Dictionary:
	return {
		"id": pid,
		"slot_type": slot_type,
		"item_id": item_id,
		"x": x,
		"y": y,
		"mirror_x": mirror_x,
		"z_order": z_order,
		"bullet_override_id": "",
	}
