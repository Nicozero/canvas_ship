extends RefCounted
## Central data model, undo/redo stack, persistence, compositing, and migration.

const SAVE_PATH := "user://dankyanz_studio.json"
const LEGACY_SAVE_PATHS := [
	"user://dankyanz_studio_v1.json",
	"user://starforge_studio_v1.json",
]
const SCHEMA_VERSION := 3
const MAX_UNDO := 40

const Presets = preload("res://scripts/core/presets.gd")

signal state_changed
signal status_message(text: String)

var profiles: Dictionary = {}
var profile_order: Array = []
var active_profile_id: String = "ship"

var libraries: Dictionary = {
	"thruster": [],
	"gun": [],
	"accessory": [],
	"bullet": [],
}
var custom_templates: Array = []

var palette: Array = []
var active_color: String = "#00e5ff"
var last_active_color: String = ""
var active_tool: String = "brush"
var sym_x: bool = true
var sym_y: bool = false
var show_grid: bool = true
var onion_skin: bool = false
var onion_skin_prev_frames: int = 1
var onion_skin_next_frames: int = 1
var onion_skin_opacity: float = 0.22
var animation_playback_mode: String = "loop"
var layout_override: String = "auto" # "auto", "portrait", "landscape"

var active_layer_idx: int = 0
var active_frame_idx: int = 0
var selected_placed_id: String = ""
var clipboard_frame: Dictionary = {}
var clipboard_cel: Dictionary = {}

# Edit-slot return state (empty dict when editing a normal profile)
var editing_slot: Dictionary = {} # { "slot_type": String, "item_id": String, "return_profile": String }

var radial_config: Dictionary = {}

var undo_stack: Array = []
var redo_stack: Array = []
var _id_counter: int = 100

# Optional scene-tree-owned debounce callback; standalone state saves synchronously.
var _save_scheduler: Callable = Callable()
var _save_pending: bool = false

func _init() -> void:
	init_defaults()
	load_from_disk()

func next_id(prefix: String) -> String:
	_id_counter += 1
	return "%s_%d_%d" % [prefix, Time.get_ticks_msec() % 10000, _id_counter]

func init_defaults() -> void:
	palette = Presets.DEFAULT_PALETTE.duplicate(true)
	active_color = "#22d3ee"
	last_active_color = "#f59e0b"
	active_tool = "brush"
	onion_skin = false
	onion_skin_prev_frames = 1
	onion_skin_next_frames = 1
	onion_skin_opacity = 0.22
	animation_playback_mode = "loop"
	radial_config = Presets.get_default_radial_config()
	libraries = {
		"thruster": Presets.get_premade_thrusters(),
		"gun": Presets.get_premade_guns(),
		"accessory": Presets.get_premade_accessories(),
		"bullet": Presets.get_premade_bullets(),
	}
	custom_templates = []

	var starter_ships: Array = Presets.get_premade_ships()
	var ship_data: Dictionary = starter_ships[0].duplicate(true)
	ship_data["name"] = "Ship"
	ship_data["type"] = "ship"

	var bullet_src: Dictionary = libraries["bullet"][0].duplicate(true)
	bullet_src["name"] = "Bullet"
	bullet_src["type"] = "bullet"
	bullet_src["placed_slots"] = []

	var gun_src: Dictionary = libraries["gun"][0].duplicate(true)
	gun_src["name"] = "Gun"
	gun_src["type"] = "gun"
	gun_src["placed_slots"] = []

	var fx_src: Dictionary = Presets.make_starter_fx()
	fx_src["name"] = "FX / Trail"
	fx_src["type"] = "fx"
	fx_src["placed_slots"] = []

	profiles = {
		"ship": ship_data,
		"bullet": bullet_src,
		"gun": gun_src,
		"fx": fx_src,
	}
	profile_order = ["ship", "bullet", "gun", "fx"]
	active_profile_id = "ship"
	active_layer_idx = 0
	active_frame_idx = 0
	clipboard_frame = {}
	clipboard_cel = {}
	editing_slot = {}
	undo_stack.clear()
	redo_stack.clear()

# ---------- ACTIVE ASSET ACCESS ----------
func is_editing_slot() -> bool:
	return not editing_slot.is_empty()

func get_editing_slot_context() -> Dictionary:
	if not is_editing_slot() or not editing_slot.has("placed_id"):
		return {}
	var return_profile: String = str(editing_slot.get("return_profile", "ship"))
	var ship: Dictionary = profiles.get(return_profile, {})
	if ship.is_empty():
		return {}
	var placed_id: String = str(editing_slot.get("placed_id", ""))
	var placed_slot: Dictionary = get_placed_slot(ship, placed_id)
	if placed_slot.is_empty():
		return {}
	return {"ship": ship, "slot": placed_slot, "component": get_active_asset()}

func get_canvas_display_asset() -> Dictionary:
	var context: Dictionary = get_editing_slot_context()
	if not context.is_empty():
		return context["ship"]
	return get_active_asset()

func get_active_asset() -> Dictionary:
	if is_editing_slot():
		if str(editing_slot.get("edit_mode", "library")) == "instance":
			var return_profile: String = str(editing_slot.get("return_profile", active_profile_id))
			var placed_id: String = str(editing_slot.get("placed_id", ""))
			var ship: Dictionary = profiles.get(return_profile, {})
			var placed_slot: Dictionary = get_placed_slot(ship, placed_id)
			var override_asset: Variant = placed_slot.get("asset_override", {})
			if typeof(override_asset) == TYPE_DICTIONARY and not (override_asset as Dictionary).is_empty():
				ensure_frame_layers(override_asset)
				return override_asset
		else:
			var st: String = str(editing_slot.get("slot_type", ""))
			var iid: String = str(editing_slot.get("item_id", ""))
			var found: Dictionary = find_library_item(st, iid)
			if not found.is_empty():
				return found
		editing_slot = {}
	if not profiles.has(active_profile_id) or typeof(profiles.get(active_profile_id)) != TYPE_DICTIONARY:
		var fallback_id: String = ""
		for candidate in profile_order:
			var candidate_id: String = str(candidate)
			if profiles.has(candidate_id) and typeof(profiles[candidate_id]) == TYPE_DICTIONARY:
				fallback_id = candidate_id
				break
		if fallback_id.is_empty():
			for candidate in profiles.keys():
				var candidate_id: String = str(candidate)
				if typeof(profiles[candidate_id]) == TYPE_DICTIONARY:
					fallback_id = candidate_id
					break
		if fallback_id.is_empty():
			init_defaults()
		else:
			active_profile_id = fallback_id
	var p: Dictionary = profiles[active_profile_id]
	ensure_frame_layers(p)
	return p

func get_active_layer_dict(asset: Dictionary) -> Dictionary:
	ensure_frame_layers(asset)
	var layers: Array = asset["layers"]
	if layers.is_empty():
		return {}
	active_layer_idx = clampi(active_layer_idx, 0, layers.size() - 1)
	return layers[active_layer_idx]

func is_layer_locked(asset: Dictionary, layer_id: String) -> bool:
	for layer_variant in (asset.get("layers", []) as Array):
		var layer: Dictionary = layer_variant
		if str(layer.get("id", "")) == layer_id:
			return bool(layer.get("locked", false))
	return false

func is_active_layer_locked(asset: Dictionary) -> bool:
	var active_layer: Dictionary = get_active_layer_dict(asset)
	return not active_layer.is_empty() and bool(active_layer.get("locked", false))

func set_layer_blend_mode(layer_id: String, blend_mode: String) -> bool:
	var allowed_modes: Array[String] = ["normal", "multiply", "screen", "add"]
	if not allowed_modes.has(blend_mode):
		return false
	var asset: Dictionary = get_active_asset()
	ensure_frame_layers(asset)
	for layer_variant in (asset.get("layers", []) as Array):
		var layer: Dictionary = layer_variant
		if str(layer.get("id", "")) == layer_id:
			if str(layer.get("blend_mode", "normal")) == blend_mode:
				return false
			push_undo()
			layer["blend_mode"] = blend_mode
			save_to_disk()
			state_changed.emit()
			return true
	return false

func set_layer_opacity(layer_id: String, opacity: float) -> bool:
	var asset: Dictionary = get_active_asset()
	ensure_frame_layers(asset)
	var clamped_opacity: float = clampf(opacity, 0.0, 1.0)
	for layer_variant in (asset.get("layers", []) as Array):
		var layer: Dictionary = layer_variant
		if str(layer.get("id", "")) == layer_id:
			if is_equal_approx(float(layer.get("opacity", 1.0)), clamped_opacity):
				return false
			push_undo()
			layer["opacity"] = clamped_opacity
			save_to_disk()
			state_changed.emit()
			return true
	return false

func set_layer_locked(layer_id: String, locked: bool) -> bool:
	var asset: Dictionary = get_active_asset()
	ensure_frame_layers(asset)
	for layer_variant in (asset.get("layers", []) as Array):
		var layer: Dictionary = layer_variant
		if str(layer.get("id", "")) == layer_id:
			if bool(layer.get("locked", false)) == locked:
				return false
			push_undo()
			layer["locked"] = locked
			save_to_disk()
			state_changed.emit()
			return true
	return false

func get_active_frame_dict(asset: Dictionary) -> Dictionary:
	ensure_frame_layers(asset)
	var frames: Array = asset["frames"]
	active_frame_idx = clampi(active_frame_idx, 0, frames.size() - 1)
	asset["frame_idx"] = active_frame_idx
	return frames[active_frame_idx]

func set_active_color(hex_color: String) -> void:
	if hex_color != active_color:
		last_active_color = active_color
	active_color = hex_color

func set_active_frame(index: int, persist: bool = true) -> void:
	var asset: Dictionary = get_active_asset()
	ensure_frame_layers(asset)
	var frames: Array = asset["frames"]
	active_frame_idx = clampi(index, 0, frames.size() - 1)
	asset["frame_idx"] = active_frame_idx
	if persist:
		save_to_disk()

func get_frame_exposure_ticks(frame: Dictionary) -> int:
	return clampi(int(frame.get("duration_ticks", 1)), 1, 24)

func set_active_frame_exposure_ticks(value: int) -> bool:
	var asset: Dictionary = get_active_asset()
	ensure_frame_layers(asset)
	var frames: Array = asset.get("frames", [])
	if active_frame_idx < 0 or active_frame_idx >= frames.size():
		return false
	var frame: Dictionary = frames[active_frame_idx]
	var next_value: int = clampi(value, 1, 24)
	if get_frame_exposure_ticks(frame) == next_value:
		return false
	push_undo()
	frame["duration_ticks"] = next_value
	save_to_disk()
	state_changed.emit()
	return true

func activate_profile(profile_id: String) -> bool:
	if not profiles.has(profile_id):
		return false
	var current_asset: Dictionary = get_active_asset()
	if not current_asset.is_empty():
		ensure_frame_layers(current_asset)
		current_asset["frame_idx"] = clampi(active_frame_idx, 0, (current_asset["frames"] as Array).size() - 1)
	editing_slot = {}
	active_profile_id = profile_id
	active_layer_idx = 0
	selected_placed_id = ""
	var next_asset: Dictionary = profiles[profile_id]
	ensure_frame_layers(next_asset)
	active_frame_idx = int(next_asset.get("frame_idx", 0))
	save_to_disk()
	return true

func _restore_active_frame_index() -> void:
	var asset: Dictionary = get_active_asset()
	ensure_frame_layers(asset)
	var frames: Array = asset["frames"]
	active_frame_idx = clampi(int(asset.get("frame_idx", 0)), 0, frames.size() - 1)
	asset["frame_idx"] = active_frame_idx

func get_active_pixel_map(asset: Dictionary) -> Dictionary:
	var ld: Dictionary = get_active_layer_dict(asset)
	var lid: String = str(ld.get("id", "layer_1"))
	return _resolve_cel_map(asset, active_frame_idx, lid)

## Returns whether a frame/layer cel currently contains visible pixel entries.
## UI callers use this query instead of depending on the private cel resolver.
func has_cel_pixels(asset: Dictionary, frame_idx: int, layer_id: String) -> bool:
	return not _resolve_cel_map(asset, frame_idx, layer_id).is_empty()

## Returns an isolated copy of a cel's pixels for read-only UI operations.
## Mutating the returned dictionary never changes the asset's stored cel content.
func get_cel_pixels_copy(asset: Dictionary, frame_idx: int, layer_id: String) -> Dictionary:
	return _resolve_cel_map(asset, frame_idx, layer_id).duplicate(true)

func copy_active_cel() -> bool:
	var asset: Dictionary = get_active_asset()
	ensure_frame_layers(asset)
	var layer: Dictionary = get_active_layer_dict(asset)
	var layer_id: String = str(layer.get("id", ""))
	if layer_id.is_empty():
		return false
	clipboard_cel = {
		"pixels": _resolve_cel_map(asset, active_frame_idx, layer_id).duplicate(true),
		"width": int(asset.get("width", 32)),
		"height": int(asset.get("height", 32)),
	}
	return true

func paste_active_cel() -> bool:
	if clipboard_cel.is_empty() or typeof(clipboard_cel.get("pixels", null)) != TYPE_DICTIONARY:
		return false
	var asset: Dictionary = get_active_asset()
	ensure_frame_layers(asset)
	var layer: Dictionary = get_active_layer_dict(asset)
	var layer_id: String = str(layer.get("id", ""))
	if layer_id.is_empty():
		return false
	if bool(layer.get("locked", false)):
		status_message.emit("Unlock the active layer before pasting a cel.")
		return false
	var canvas_w: int = int(asset.get("width", 32))
	var canvas_h: int = int(asset.get("height", 32))
	var source_pixels: Dictionary = clipboard_cel.get("pixels", {})
	var clipped_pixels: Dictionary = {}
	for pixel_key in source_pixels.keys():
		var parts: PackedStringArray = str(pixel_key).split(",")
		if parts.size() != 2:
			continue
		var px: int = int(parts[0])
		var py: int = int(parts[1])
		if px >= 0 and px < canvas_w and py >= 0 and py < canvas_h:
			clipped_pixels["%d,%d" % [px, py]] = source_pixels[pixel_key]
	push_undo()
	_set_cel_pixels(asset, active_frame_idx, layer_id, clipped_pixels)
	_prune_cel_contents(asset)
	save_to_disk()
	state_changed.emit()
	return true

## Copies every layer cel and frame exposure into the editor's frame clipboard.
func copy_frame_to_clipboard(frame_idx: int) -> bool:
	var asset: Dictionary = get_active_asset()
	ensure_frame_layers(asset)
	var frames: Array = asset.get("frames", [])
	if frame_idx < 0 or frame_idx >= frames.size():
		return false
	var copied_layers: Dictionary = {}
	for layer_variant in asset.get("layers", []):
		var layer: Dictionary = layer_variant
		var layer_id: String = str(layer.get("id", ""))
		if not layer_id.is_empty():
			copied_layers[layer_id] = _resolve_cel_map(asset, frame_idx, layer_id).duplicate(true)
	clipboard_frame = {
		"layers": copied_layers,
		"duration_ticks": get_frame_exposure_ticks(frames[frame_idx])
	}
	return true

## Pastes frame clipboard artwork into unlocked layers as independent cel content.
func paste_frame_from_clipboard(frame_idx: int) -> bool:
	if clipboard_frame.is_empty() or typeof(clipboard_frame.get("layers", null)) != TYPE_DICTIONARY:
		return false
	var asset: Dictionary = get_active_asset()
	ensure_frame_layers(asset)
	var frames: Array = asset.get("frames", [])
	if frame_idx < 0 or frame_idx >= frames.size():
		return false
	var target_frame: Dictionary = frames[frame_idx]
	var copied_layers: Dictionary = clipboard_frame.get("layers", {})
	push_undo()
	for layer_variant in asset.get("layers", []):
		var layer: Dictionary = layer_variant
		var layer_id: String = str(layer.get("id", ""))
		if not layer_id.is_empty() and not bool(layer.get("locked", false)):
			var copied_pixels: Dictionary = copied_layers.get(layer_id, {})
			_set_cel_pixels(asset, frame_idx, layer_id, copied_pixels)
	target_frame["duration_ticks"] = clampi(int(clipboard_frame.get("duration_ticks", 1)), 1, 24)
	_prune_cel_contents(asset)
	ensure_frame_layers(asset)
	save_to_disk()
	state_changed.emit()
	return true


func _resolve_legacy_cel_map(asset: Dictionary, frame_idx: int, layer_id: String) -> Dictionary:
	var frames: Array = asset.get("frames", [])
	if frames.is_empty():
		return {}
	var current_idx: int = clampi(frame_idx, 0, frames.size() - 1)
	var visited: Dictionary = {}
	var previous_idx: int = -1
	for _step in range(frames.size() + 1):
		var frame: Dictionary = frames[current_idx]
		var frame_id: String = str(frame.get("id", ""))
		if visited.has(frame_id):
			# Imported projects can contain cycles even though the editor prevents
			# creating them. Break the edge that closed the cycle and keep its
			# local cel as a deterministic recovery point.
			var recovery_idx: int = previous_idx if previous_idx >= 0 else current_idx
			var recovery_frame: Dictionary = frames[recovery_idx]
			var recovery_links: Dictionary = recovery_frame.get("links", {})
			recovery_links.erase(layer_id)
			recovery_frame["links"] = recovery_links
			var recovery_layers: Dictionary = recovery_frame.get("layers", {})
			if not recovery_layers.has(layer_id) or typeof(recovery_layers[layer_id]) != TYPE_DICTIONARY:
				recovery_layers[layer_id] = {}
				recovery_frame["layers"] = recovery_layers
			return recovery_layers[layer_id]
		visited[frame_id] = true
		var links: Dictionary = frame.get("links", {})
		if links.has(layer_id):
			var target_id: String = str(links[layer_id])
			var next_idx: int = _find_frame_index(asset, target_id)
			if next_idx >= 0:
				previous_idx = current_idx
				current_idx = next_idx
				continue
			links.erase(layer_id)
			frame["links"] = links
		var frame_layers: Dictionary = frame.get("layers", {})
		if not frame_layers.has(layer_id) or typeof(frame_layers[layer_id]) != TYPE_DICTIONARY:
			frame_layers[layer_id] = {}
			frame["layers"] = frame_layers
		return frame_layers[layer_id]
	return {}

func _find_legacy_cel_root_index(asset: Dictionary, frame_idx: int, layer_id: String) -> int:
	var frames: Array = asset.get("frames", [])
	if frames.is_empty():
		return -1
	var cursor: int = clampi(frame_idx, 0, frames.size() - 1)
	var previous: int = -1
	var visited: Dictionary = {}
	for _step in range(frames.size() + 1):
		var frame: Dictionary = frames[cursor]
		var frame_id: String = str(frame.get("id", cursor))
		if visited.has(frame_id):
			return previous if previous >= 0 else cursor
		visited[frame_id] = true
		var links: Dictionary = frame.get("links", {})
		if not links.has(layer_id):
			return cursor
		var next_idx: int = _find_frame_index(asset, str(links[layer_id]))
		if next_idx < 0:
			links.erase(layer_id)
			frame["links"] = links
			return cursor
		previous = cursor
		cursor = next_idx
	return cursor

func _ensure_cel_content_store(asset: Dictionary) -> void:
	var frames: Array = asset.get("frames", [])
	var layers: Array = asset.get("layers", [])
	if frames.is_empty():
		return
	var raw_store: Variant = asset.get("cel_contents", null)
	var has_store: bool = typeof(raw_store) == TYPE_DICTIONARY
	var contents: Dictionary = raw_store if has_store else {}

	if not has_store:
		contents = {}
		var root_content_ids: Dictionary = {}
		for frame_idx in range(frames.size()):
			var frame: Dictionary = frames[frame_idx]
			var frame_cels: Dictionary = {}
			for layer_variant in layers:
				var layer_id: String = str((layer_variant as Dictionary).get("id", ""))
				if layer_id.is_empty():
					continue
				# Resolve legacy frame links before assigning a stable content ID.
				var pixels: Dictionary = _resolve_legacy_cel_map(asset, frame_idx, layer_id)
				var root_idx: int = _find_legacy_cel_root_index(asset, frame_idx, layer_id)
				if root_idx < 0:
					root_idx = frame_idx
				var root_frame: Dictionary = frames[root_idx]
				var root_key: String = "%s::%s" % [str(root_frame.get("id", root_idx)), layer_id]
				if not root_content_ids.has(root_key):
					var content_id: String = next_id("cel")
					root_content_ids[root_key] = content_id
					contents[content_id] = pixels.duplicate(true)
				frame_cels[layer_id] = str(root_content_ids[root_key])
			frame["cels"] = frame_cels
	else:
		for frame_idx in range(frames.size()):
			var frame: Dictionary = frames[frame_idx]
			var frame_cels: Dictionary = frame.get("cels", {})
			var frame_layers: Dictionary = frame.get("layers", {})
			for layer_variant in layers:
				var layer_id: String = str((layer_variant as Dictionary).get("id", ""))
				if layer_id.is_empty():
					continue
				var content_id: String = str(frame_cels.get(layer_id, ""))
				if not content_id.is_empty() and contents.has(content_id) and typeof(contents[content_id]) == TYPE_DICTIONARY:
					continue
				# A newly added frame can still carry a legacy exposure reference.
				var root_idx: int = _find_legacy_cel_root_index(asset, frame_idx, layer_id)
				if root_idx >= 0 and root_idx != frame_idx:
					var root_cels: Dictionary = (frames[root_idx] as Dictionary).get("cels", {})
					var root_content_id: String = str(root_cels.get(layer_id, ""))
					if not root_content_id.is_empty() and contents.has(root_content_id):
						frame_cels[layer_id] = root_content_id
						continue
				var pixels: Dictionary = frame_layers.get(layer_id, {})
				var new_content_id: String = next_id("cel")
				contents[new_content_id] = pixels.duplicate(true)
				frame_cels[layer_id] = new_content_id
			frame["cels"] = frame_cels

	asset["cel_contents"] = contents
	# Runtime layer maps are aliases to the shared payloads. They keep older
	# read paths compatible, while cels/content IDs are the serialized source
	# of truth and all editing writes go through _resolve_cel_map().
	for frame_variant in frames:
		var frame: Dictionary = frame_variant
		var frame_cels: Dictionary = frame.get("cels", {})
		var frame_layers: Dictionary = {}
		for layer_variant in layers:
			var layer_id: String = str((layer_variant as Dictionary).get("id", ""))
			var content_id: String = str(frame_cels.get(layer_id, ""))
			if not content_id.is_empty() and contents.has(content_id):
				frame_layers[layer_id] = contents[content_id]
		frame["layers"] = frame_layers
		frame.erase("links")

func _get_cel_content_id(asset: Dictionary, frame_idx: int, layer_id: String) -> String:
	var frames: Array = asset.get("frames", [])
	if frame_idx < 0 or frame_idx >= frames.size():
		return ""
	var cels: Dictionary = (frames[frame_idx] as Dictionary).get("cels", {})
	return str(cels.get(layer_id, ""))

func _set_cel_content_id(asset: Dictionary, frame_idx: int, layer_id: String, content_id: String) -> void:
	var frames: Array = asset.get("frames", [])
	if frame_idx < 0 or frame_idx >= frames.size():
		return
	var frame: Dictionary = frames[frame_idx]
	var cels: Dictionary = frame.get("cels", {})
	cels[layer_id] = content_id
	frame["cels"] = cels
	var contents: Dictionary = asset.get("cel_contents", {})
	var frame_layers: Dictionary = frame.get("layers", {})
	if contents.has(content_id):
		frame_layers[layer_id] = contents[content_id]
	else:
		frame_layers.erase(layer_id)
	frame["layers"] = frame_layers

func _create_cel_content(asset: Dictionary, pixels: Dictionary = {}) -> String:
	var contents: Dictionary = asset.get("cel_contents", {})
	var content_id: String = next_id("cel")
	contents[content_id] = pixels.duplicate(true)
	asset["cel_contents"] = contents
	return content_id

func _set_cel_pixels(asset: Dictionary, frame_idx: int, layer_id: String, pixels: Dictionary) -> void:
	var content_id: String = _create_cel_content(asset, pixels)
	_set_cel_content_id(asset, frame_idx, layer_id, content_id)

func _prune_cel_contents(asset: Dictionary) -> void:
	var referenced: Dictionary = {}
	for frame_variant in (asset.get("frames", []) as Array):
		var cels: Dictionary = (frame_variant as Dictionary).get("cels", {})
		for content_id_variant in cels.values():
			referenced[str(content_id_variant)] = true
	var contents: Dictionary = asset.get("cel_contents", {})
	for content_id_variant in contents.keys():
		var content_id: String = str(content_id_variant)
		if not referenced.has(content_id):
			contents.erase(content_id)

func _resolve_cel_map(asset: Dictionary, frame_idx: int, layer_id: String) -> Dictionary:
	var content_id: String = _get_cel_content_id(asset, frame_idx, layer_id)
	var contents: Dictionary = asset.get("cel_contents", {})
	if content_id.is_empty() or not contents.has(content_id) or typeof(contents[content_id]) != TYPE_DICTIONARY:
		return {}
	return contents[content_id]

func _find_frame_index(asset: Dictionary, frame_id: String) -> int:
	var frames: Array = asset.get("frames", [])
	for i in range(frames.size()):
		if str((frames[i] as Dictionary).get("id", "")) == frame_id:
			return i
	return -1

func is_cel_linked(asset: Dictionary, frame_idx: int, layer_id: String) -> bool:
	var content_id: String = _get_cel_content_id(asset, frame_idx, layer_id)
	if content_id.is_empty():
		return false
	var usage_count: int = 0
	for frame_variant in (asset.get("frames", []) as Array):
		var cels: Dictionary = (frame_variant as Dictionary).get("cels", {})
		for linked_id in cels.values():
			if str(linked_id) == content_id:
				usage_count += 1
				if usage_count > 1:
					return true
	return false

func get_shared_cel_frame_indices(asset: Dictionary, frame_idx: int, layer_id: String) -> Array[int]:
	var result: Array[int] = []
	var content_id: String = _get_cel_content_id(asset, frame_idx, layer_id)
	if content_id.is_empty():
		return result
	var frames: Array = asset.get("frames", [])
	for index in range(frames.size()):
		if index == frame_idx:
			continue
		var cels: Dictionary = (frames[index] as Dictionary).get("cels", {})
		if str(cels.get(layer_id, "")) == content_id:
			result.append(index)
	return result

func link_active_cel_to_frame(source_idx: int) -> bool:
	var asset: Dictionary = get_active_asset()
	ensure_frame_layers(asset)
	var frames: Array = asset["frames"]
	if source_idx < 0 or source_idx >= frames.size() or source_idx == active_frame_idx:
		return false
	var layer: Dictionary = get_active_layer_dict(asset)
	if layer.is_empty():
		return false
	var layer_id: String = str(layer.get("id", ""))
	if bool(layer.get("locked", false)):
		return false
	var source_content_id: String = _get_cel_content_id(asset, source_idx, layer_id)
	var target_content_id: String = _get_cel_content_id(asset, active_frame_idx, layer_id)
	if source_content_id.is_empty() or source_content_id == target_content_id:
		return false
	push_undo()
	_set_cel_content_id(asset, active_frame_idx, layer_id, source_content_id)
	_prune_cel_contents(asset)
	save_to_disk()
	state_changed.emit()
	return true

func share_active_cel_with_frames(target_indices: Array[int]) -> int:
	var asset: Dictionary = get_active_asset()
	ensure_frame_layers(asset)
	var frames: Array = asset.get("frames", [])
	if active_frame_idx < 0 or active_frame_idx >= frames.size():
		return 0
	var layer: Dictionary = get_active_layer_dict(asset)
	var layer_id: String = str(layer.get("id", ""))
	if bool(layer.get("locked", false)):
		return 0
	var source_content_id: String = _get_cel_content_id(asset, active_frame_idx, layer_id)
	if source_content_id.is_empty():
		return 0
	var targets: Array[int] = []
	for target_idx in target_indices:
		if target_idx < 0 or target_idx >= frames.size() or target_idx == active_frame_idx or targets.has(target_idx):
			continue
		if _get_cel_content_id(asset, target_idx, layer_id) != source_content_id:
			targets.append(target_idx)
	if targets.is_empty():
		return 0
	push_undo()
	for target_idx in targets:
		_set_cel_content_id(asset, target_idx, layer_id, source_content_id)
	_prune_cel_contents(asset)
	save_to_disk()
	state_changed.emit()
	return targets.size()

func clear_active_cel() -> bool:
	var asset: Dictionary = get_active_asset()
	ensure_frame_layers(asset)
	var layer: Dictionary = get_active_layer_dict(asset)
	var layer_id: String = str(layer.get("id", ""))
	if bool(layer.get("locked", false)):
		status_message.emit("Unlock the active layer before clearing its cel.")
		return false
	if _resolve_cel_map(asset, active_frame_idx, layer_id).is_empty():
		return false
	push_undo()
	_set_cel_pixels(asset, active_frame_idx, layer_id, {})
	_prune_cel_contents(asset)
	save_to_disk()
	state_changed.emit()
	return true

func make_active_cel_unique() -> bool:
	var asset: Dictionary = get_active_asset()
	ensure_frame_layers(asset)
	var layer: Dictionary = get_active_layer_dict(asset)
	var layer_id: String = str(layer.get("id", ""))
	if bool(layer.get("locked", false)) or not is_cel_linked(asset, active_frame_idx, layer_id):
		return false
	var independent_pixels: Dictionary = _resolve_cel_map(asset, active_frame_idx, layer_id).duplicate(true)
	push_undo()
	_set_cel_pixels(asset, active_frame_idx, layer_id, independent_pixels)
	_prune_cel_contents(asset)
	save_to_disk()
	state_changed.emit()
	return true

# Backward-compatible name for callers from the previous link workflow.
# Unlinking now means Make Unique: preserve the current image and detach it.
func unlink_active_cel() -> bool:
	return make_active_cel_unique()

func ensure_frame_layers(asset: Dictionary) -> void:
	if not asset.has("width"):
		asset["width"] = 32
	if not asset.has("height"):
		asset["height"] = 32
	if not asset.has("fps"):
		asset["fps"] = 8
	if not asset.has("frame_idx"):
		asset["frame_idx"] = 0

	# Imported JSON can contain valid top-level dictionaries with malformed
	# nested collections. Normalize containers before typed access below.
	var raw_layers: Variant = asset.get("layers", [])
	var layers: Array = []
	if typeof(raw_layers) == TYPE_ARRAY:
		layers = raw_layers
		for index in range(layers.size() - 1, -1, -1):
			if typeof(layers[index]) != TYPE_DICTIONARY:
				layers.remove_at(index)
	if layers.is_empty():
		layers = [{"id": "layer_1", "name": "Layer 1", "visible": true, "locked": false, "opacity": 1.0}]
	asset["layers"] = layers

	# Layer IDs key every frame's pixel maps and link dictionaries. Repair
	# missing/duplicate IDs while retaining the first occurrence unchanged.
	var seen_layer_ids: Dictionary = {}
	var layer_id_remaps: Array[Dictionary] = []
	for layer_variant in layers:
		var layer_data: Dictionary = layer_variant
		var layer_id: String = str(layer_data.get("id", ""))
		if layer_id.is_empty() or seen_layer_ids.has(layer_id):
			var original_id: String = layer_id
			layer_id = next_id("layer")
			while seen_layer_ids.has(layer_id):
				layer_id = next_id("layer")
			layer_data["id"] = layer_id
			if not original_id.is_empty():
				layer_id_remaps.append({"source_id": original_id, "target_id": layer_id})
		seen_layer_ids[layer_id] = true
		layer_data["visible"] = bool(layer_data.get("visible", true))
		layer_data["locked"] = bool(layer_data.get("locked", false))
		layer_data["opacity"] = clampf(float(layer_data.get("opacity", 1.0)), 0.0, 1.0)
		if str(layer_data.get("blend_mode", "normal")) not in ["normal", "multiply", "screen", "add"]:
			layer_data["blend_mode"] = "normal"

	var raw_frames: Variant = asset.get("frames", [])
	var frames: Array = []
	if typeof(raw_frames) == TYPE_ARRAY:
		frames = raw_frames
		for index in range(frames.size() - 1, -1, -1):
			if typeof(frames[index]) != TYPE_DICTIONARY:
				frames.remove_at(index)
	if frames.is_empty():
		frames = [{"layers": {}}]
	asset["frames"] = frames

	var raw_slots: Variant = asset.get("placed_slots", [])
	if typeof(raw_slots) != TYPE_ARRAY or not asset.has("placed_slots"):
		asset["placed_slots"] = []
	var placed_slots: Array = asset["placed_slots"]
	# Slot consumers use typed Dictionaries, so discard malformed entries here
	# while preserving the original Array instance for existing references.
	for slot_index in range(placed_slots.size() - 1, -1, -1):
		if typeof(placed_slots[slot_index]) != TYPE_DICTIONARY:
			placed_slots.remove_at(slot_index)
			continue
	var seen_slot_ids: Dictionary = {}
	for slot_variant in placed_slots:
		var slot_data: Dictionary = slot_variant
		var slot_id: String = str(slot_data.get("id", ""))
		if slot_id.is_empty() or seen_slot_ids.has(slot_id):
			slot_id = next_id("pl")
			while seen_slot_ids.has(slot_id):
				slot_id = next_id("pl")
			slot_data["id"] = slot_id
		seen_slot_ids[slot_id] = true
		if not slot_data.has("visible"):
			slot_data["visible"] = true
		slot_data["rotation"] = posmod(int(slot_data.get("rotation", 0)), 4)
		if str(slot_data.get("animation_mode", "sync")) not in ["sync", "hold", "reverse"]:
			slot_data["animation_mode"] = "sync"
		slot_data["frame_offset"] = int(slot_data.get("frame_offset", 0))
	layers = asset["layers"]
	frames = asset["frames"]
	asset["frame_idx"] = clampi(int(asset.get("frame_idx", 0)), 0, frames.size() - 1)
	# Frame IDs are link targets, so imported duplicate IDs must be repaired.
	# Keep the first occurrence stable; later duplicates receive fresh IDs.
	var seen_frame_ids: Dictionary = {}
	for frame_index in range(frames.size()):
		var fd: Dictionary = frames[frame_index]
		var frame_id: String = str(fd.get("id", ""))
		if frame_id.is_empty() or seen_frame_ids.has(frame_id):
			frame_id = next_id("frame")
			while seen_frame_ids.has(frame_id):
				frame_id = next_id("frame")
			fd["id"] = frame_id
		seen_frame_ids[frame_id] = true
		if not fd.has("links") or typeof(fd["links"]) != TYPE_DICTIONARY:
			fd["links"] = {}
		fd["duration_ticks"] = clampi(int(fd.get("duration_ticks", 1)), 1, 24)
		if not fd.has("layers") or typeof(fd["layers"]) != TYPE_DICTIONARY:
			fd["layers"] = {}
		var fl: Dictionary = fd["layers"]
		var frame_links: Dictionary = fd["links"]
		for remap in layer_id_remaps:
			var source_id: String = str(remap["source_id"])
			var target_id: String = str(remap["target_id"])
			if fl.has(source_id) and not fl.has(target_id) and typeof(fl[source_id]) == TYPE_DICTIONARY:
				fl[target_id] = (fl[source_id] as Dictionary).duplicate(true)
			if frame_links.has(source_id) and not frame_links.has(target_id):
				frame_links[target_id] = frame_links[source_id]
		fd["links"] = frame_links
		for l in layers:
			var lid: String = str((l as Dictionary).get("id", ""))
			if not lid.is_empty() and (not fl.has(lid) or typeof(fl[lid]) != TYPE_DICTIONARY):
				fl[lid] = {}

	_ensure_cel_content_store(asset)

# ---------- UNDO / REDO ----------
func push_undo() -> void:
	var asset: Dictionary = get_active_asset()
	asset["frame_idx"] = active_frame_idx
	var snap: Dictionary = {
		"is_slot": is_editing_slot(),
		"slot_ref": editing_slot.duplicate(true),
		"profile_id": active_profile_id,
		"layer_idx": active_layer_idx,
		"frame_idx": active_frame_idx,
		"selected_placed_id": selected_placed_id,
		"active_tool": active_tool,
		"data": asset.duplicate(true),
	}
	undo_stack.append(snap)
	if undo_stack.size() > MAX_UNDO:
		undo_stack.remove_at(0)
	redo_stack.clear()

func can_undo() -> bool:
	return undo_stack.size() > 0

func can_redo() -> bool:
	return redo_stack.size() > 0

func undo() -> bool:
	if undo_stack.is_empty():
		return false
	var current: Dictionary = _make_snapshot()
	redo_stack.append(current)
	var snap: Dictionary = undo_stack.pop_back()
	_apply_snapshot(snap)
	save_to_disk()
	state_changed.emit()
	return true

func redo() -> bool:
	if redo_stack.is_empty():
		return false
	var current: Dictionary = _make_snapshot()
	undo_stack.append(current)
	var snap: Dictionary = redo_stack.pop_back()
	_apply_snapshot(snap)
	save_to_disk()
	state_changed.emit()
	return true

func _make_snapshot() -> Dictionary:
	var asset: Dictionary = get_active_asset()
	asset["frame_idx"] = active_frame_idx
	return {
		"is_slot": is_editing_slot(),
		"slot_ref": editing_slot.duplicate(true),
		"profile_id": active_profile_id,
		"layer_idx": active_layer_idx,
		"frame_idx": active_frame_idx,
		"selected_placed_id": selected_placed_id,
		"active_tool": active_tool,
		"data": asset.duplicate(true),
	}

func _apply_snapshot(snap: Dictionary) -> void:
	var data: Dictionary = (snap["data"] as Dictionary).duplicate(true)
	if bool(snap.get("is_slot", false)):
		var ref: Dictionary = snap["slot_ref"]
		if str(ref.get("edit_mode", "library")) == "instance":
			var return_profile: String = str(ref.get("return_profile", active_profile_id))
			var ship: Dictionary = profiles.get(return_profile, {})
			var placed_slot: Dictionary = get_placed_slot(ship, str(ref.get("placed_id", "")))
			if not placed_slot.is_empty():
				placed_slot["asset_override"] = data
		else:
			var st: String = str(ref.get("slot_type", ""))
			var iid: String = str(ref.get("item_id", ""))
			_replace_library_item(st, iid, data)
		editing_slot = ref.duplicate(true)
	else:
		var pid: String = str(snap.get("profile_id", "ship"))
		profiles[pid] = data
		active_profile_id = pid
		editing_slot = {}
	var restored_asset: Dictionary = get_active_asset()
	ensure_frame_layers(restored_asset)
	var restored_layers: Array = restored_asset.get("layers", [])
	active_layer_idx = clampi(int(snap.get("layer_idx", 0)), 0, maxi(0, restored_layers.size() - 1))
	active_frame_idx = clampi(int(snap.get("frame_idx", restored_asset.get("frame_idx", 0))), 0, (restored_asset["frames"] as Array).size() - 1)
	selected_placed_id = str(snap.get("selected_placed_id", ""))
	active_tool = str(snap.get("active_tool", active_tool))
	restored_asset["frame_idx"] = active_frame_idx

# ---------- LIBRARY & BULLET LINKING ----------
func find_library_item(slot_type: String, item_id: String) -> Dictionary:
	if not libraries.has(slot_type):
		return {}
	var arr: Array = libraries[slot_type]
	for item in arr:
		var d: Dictionary = item
		if str(d.get("id", "")) == item_id:
			ensure_frame_layers(d)
			return d
	return {}

func _replace_library_item(slot_type: String, item_id: String, new_data: Dictionary) -> void:
	if not libraries.has(slot_type):
		return
	var arr: Array = libraries[slot_type]
	for i in range(arr.size()):
		if str((arr[i] as Dictionary).get("id", "")) == item_id:
			arr[i] = new_data
			return

func clone_item_to_custom(slot_type: String, item_id: String) -> Dictionary:
	var src: Dictionary = find_library_item(slot_type, item_id)
	if src.is_empty():
		return {}
	var copy: Dictionary = src.duplicate(true)
	copy["id"] = next_id(slot_type)
	copy["name"] = "%s Copy" % str(src.get("name", "Item"))
	copy["premade"] = false
	(libraries[slot_type] as Array).append(copy)
	save_to_disk()
	return copy

func create_new_library_item(slot_type: String, label_name: String = "") -> Dictionary:
	var meta: Dictionary = Presets.SLOT_META.get(slot_type, {"default_size": 16, "label": "Item"})
	var sz: int = int(meta.get("default_size", 16))
	var count: int = (libraries[slot_type] as Array).size() + 1
	var final_name: String = label_name if not label_name.is_empty() else "Custom %s %d" % [str(meta.get("label", "Item")), count]
	var data: Dictionary = Presets.make_asset_frames(sz, sz, ["Layer 1"], [{}, {}], 8)
	data["id"] = next_id(slot_type)
	data["name"] = final_name
	data["slot_type"] = slot_type
	data["premade"] = false
	if slot_type == "gun":
		data["bullet_id"] = "pulse_orb"
	elif slot_type == "bullet":
		data["speed"] = 400.0
		data["damage"] = 1
	(libraries[slot_type] as Array).append(data)
	save_to_disk()
	return data

func get_library_item_usage_count(slot_type: String, item_id: String) -> int:
	if item_id.is_empty():
		return 0
	var usage_count: int = 0
	for profile_variant in profiles.values():
		if typeof(profile_variant) != TYPE_DICTIONARY:
			continue
		var profile: Dictionary = profile_variant
		for placed_variant in (profile.get("placed_slots", []) as Array):
			if typeof(placed_variant) != TYPE_DICTIONARY:
				continue
			var placed_slot: Dictionary = placed_variant
			if str(placed_slot.get("slot_type", "")) == slot_type and str(placed_slot.get("item_id", "")) == item_id:
				usage_count += 1
			if slot_type == "bullet" and str(placed_slot.get("bullet_override_id", "")) == item_id:
				usage_count += 1
	if slot_type == "bullet":
		for gun_variant in libraries.get("gun", []):
			if typeof(gun_variant) == TYPE_DICTIONARY and str((gun_variant as Dictionary).get("bullet_id", "pulse_orb")) == item_id:
				usage_count += 1
	return usage_count

func delete_library_item(slot_type: String, item_id: String) -> bool:
	if not libraries.has(slot_type) or get_library_item_usage_count(slot_type, item_id) > 0:
		return false
	var arr: Array = libraries[slot_type]
	for i in range(arr.size()):
		var d: Dictionary = arr[i]
		if str(d.get("id", "")) == item_id and not bool(d.get("premade", false)):
			arr.remove_at(i)
			save_to_disk()
			state_changed.emit()
			return true
	return false

func begin_edit_library_item(slot_type: String, item_id: String) -> Dictionary:
	var item: Dictionary = find_library_item(slot_type, item_id)
	if item.is_empty():
		return {}
	# Editing a premade from the library creates a reusable custom copy.
	if bool(item.get("premade", false)):
		item = clone_item_to_custom(slot_type, item_id)
		status_message.emit("Duplicated premade → %s" % str(item.get("name", "")))
	var current_asset: Dictionary = get_active_asset()
	ensure_frame_layers(current_asset)
	current_asset["frame_idx"] = active_frame_idx
	var ret_prof: String = active_profile_id
	if is_editing_slot():
		ret_prof = str(editing_slot.get("return_profile", active_profile_id))
	editing_slot = {
		"slot_type": slot_type,
		"item_id": str(item.get("id", "")),
		"return_profile": ret_prof,
		"edit_mode": "library",
	}
	ensure_frame_layers(item)
	active_layer_idx = 0
	active_frame_idx = int(item.get("frame_idx", 0))
	state_changed.emit()
	return item

func begin_edit_placed_slot(placed_id: String, make_unique: bool = false) -> Dictionary:
	if is_editing_slot():
		finish_edit_slot()
	var ship: Dictionary = get_active_asset()
	var placed_slot: Dictionary = get_placed_slot(ship, placed_id)
	if placed_slot.is_empty():
		return {}
	var slot_type: String = str(placed_slot.get("slot_type", ""))
	var item_id: String = str(placed_slot.get("item_id", ""))
	var source_item: Dictionary = find_library_item(slot_type, item_id)
	if source_item.is_empty():
		return {}
	var return_profile: String = active_profile_id
	ship["frame_idx"] = active_frame_idx
	var edit_mode: String = "library"
	var edit_item: Dictionary = source_item
	if make_unique:
		if not placed_slot.has("asset_override") or typeof(placed_slot.get("asset_override")) != TYPE_DICTIONARY:
			push_undo()
			var instance_copy: Dictionary = source_item.duplicate(true)
			instance_copy["id"] = next_id("instance")
			instance_copy["name"] = "%s Variant" % str(source_item.get("name", "Component"))
			instance_copy["premade"] = false
			placed_slot["asset_override"] = instance_copy
		edit_item = placed_slot["asset_override"]
		edit_mode = "instance"
	elif bool(source_item.get("premade", false)):
		push_undo()
		edit_item = clone_item_to_custom(slot_type, item_id)
		if edit_item.is_empty():
			return {}
		placed_slot["item_id"] = str(edit_item.get("id", ""))
		placed_slot["name"] = str(edit_item.get("name", "Component"))
		item_id = str(edit_item.get("id", ""))
		status_message.emit("Created editable component copy.")
	editing_slot = {
		"slot_type": slot_type,
		"item_id": item_id,
		"return_profile": return_profile,
		"edit_mode": edit_mode,
		"placed_id": placed_id,
	}
	ensure_frame_layers(edit_item)
	active_layer_idx = 0
	active_frame_idx = int(edit_item.get("frame_idx", 0))
	selected_placed_id = placed_id
	save_to_disk()
	state_changed.emit()
	return edit_item

func finish_edit_slot() -> void:
	if not is_editing_slot():
		return
	var placed_id: String = str(editing_slot.get("placed_id", ""))
	var edited_asset: Dictionary = get_active_asset()
	ensure_frame_layers(edited_asset)
	edited_asset["frame_idx"] = active_frame_idx
	active_profile_id = str(editing_slot.get("return_profile", "ship"))
	editing_slot = {}
	active_layer_idx = 0
	_restore_active_frame_index()
	if not placed_id.is_empty():
		selected_placed_id = placed_id
	save_to_disk()
	state_changed.emit()

func advance_animation_frame(current_frame: int, frame_count: int, direction: int, mode: String) -> Dictionary:
	var count: int = maxi(1, frame_count)
	if count <= 1:
		return {"frame": 0, "direction": 1, "finished": mode == "once"}
	var step_direction: int = -1 if direction < 0 else 1
	var next_frame: int = current_frame + step_direction
	match mode:
		"once":
			if next_frame < 0 or next_frame >= count:
				return {"frame": clampi(next_frame, 0, count - 1), "direction": step_direction, "finished": true}
			return {"frame": next_frame, "direction": step_direction, "finished": false}
		"pingpong":
			if next_frame >= count:
				return {"frame": count - 2, "direction": -1, "finished": false}
			if next_frame < 0:
				return {"frame": 1, "direction": 1, "finished": false}
			return {"frame": next_frame, "direction": step_direction, "finished": false}
		_:
			return {"frame": posmod(next_frame, count), "direction": step_direction, "finished": false}

func get_placed_component_frame_index(placed_slot: Dictionary, ship_frame_idx: int, component_frame_count: int) -> int:
	var frame_count: int = maxi(1, component_frame_count)
	var offset: int = int(placed_slot.get("frame_offset", 0))
	match str(placed_slot.get("animation_mode", "sync")):
		"hold":
			return posmod(offset, frame_count)
		"reverse":
			return posmod(offset - ship_frame_idx, frame_count)
		_:
			return posmod(ship_frame_idx + offset, frame_count)

func get_rotated_component_size(source_w: int, source_h: int, rotation: int) -> Vector2i:
	return Vector2i(source_h, source_w) if posmod(rotation, 2) == 1 else Vector2i(source_w, source_h)

func transform_component_pixel(pixel: Vector2i, source_w: int, source_h: int, rotation: int, mirror_x: bool = false) -> Vector2i:
	var rotated: Vector2i = pixel
	match posmod(rotation, 4):
		1:
			rotated = Vector2i(source_h - 1 - pixel.y, pixel.x)
		2:
			rotated = Vector2i(source_w - 1 - pixel.x, source_h - 1 - pixel.y)
		3:
			rotated = Vector2i(pixel.y, source_w - 1 - pixel.x)
	if mirror_x:
		var output_size: Vector2i = get_rotated_component_size(source_w, source_h, rotation)
		rotated.x = output_size.x - 1 - rotated.x
	return rotated

func transform_component_image(source: Image, rotation: int, mirror_x: bool = false) -> Image:
	var source_w: int = source.get_width()
	var source_h: int = source.get_height()
	var output_size: Vector2i = get_rotated_component_size(source_w, source_h, rotation)
	var output: Image = Image.create_empty(output_size.x, output_size.y, false, Image.FORMAT_RGBA8)
	for y in range(source_h):
		for x in range(source_w):
			var destination: Vector2i = transform_component_pixel(Vector2i(x, y), source_w, source_h, rotation, mirror_x)
			output.set_pixel(destination.x, destination.y, source.get_pixel(x, y))
	return output

func place_slot_on_active_asset(slot_type: String, item_id: String) -> Dictionary:
	if is_editing_slot():
		finish_edit_slot()
	var asset: Dictionary = get_active_asset()
	push_undo()
	var meta: Dictionary = Presets.SLOT_META.get(slot_type, {"default_z": "front", "default_mirror": false})
	var source_item: Dictionary = find_library_item(slot_type, item_id)
	var w: int = int(asset.get("width", 32))
	var h: int = int(asset.get("height", 32))
	var p: Dictionary = {
		"id": next_id("pl"),
		"slot_type": slot_type,
		"item_id": item_id,
		"name": str(source_item.get("name", "Part")),
		"x": int(w / 2.0) - (4 if bool(meta.get("default_mirror", false)) else 0),
		"y": int(h / 2.0),
		"mirror_x": bool(meta.get("default_mirror", false)),
		"rotation": 0,
		"animation_mode": "sync",
		"frame_offset": 0,
		"z_order": str(meta.get("default_z", "front")),
		"visible": true,
		"bullet_override_id": "",
	}
	(asset["placed_slots"] as Array).append(p)
	selected_placed_id = str(p["id"])
	save_to_disk()
	state_changed.emit()
	return p

func bake_placed_slot(placed_id: String) -> bool:
	var asset: Dictionary = get_active_asset()
	ensure_frame_layers(asset)
	var placed: Array = asset.get("placed_slots", [])
	var slot_index: int = -1
	var slot: Dictionary = {}
	for i in range(placed.size()):
		var candidate: Dictionary = placed[i]
		if str(candidate.get("id", "")) == placed_id:
			slot_index = i
			slot = candidate
			break
	if slot_index < 0:
		return false
	if not bool(slot.get("visible", true)):
		status_message.emit("Show the placed part before baking.")
		return false

	var target_layer: Dictionary = get_active_layer_dict(asset)
	if target_layer.is_empty() or not bool(target_layer.get("visible", true)):
		status_message.emit("Show the active layer before baking.")
		return false
	if bool(target_layer.get("locked", false)):
		status_message.emit("Unlock the active layer before baking.")
		return false

	var slot_asset: Dictionary = get_placed_slot_asset(asset, slot)
	if slot_asset.is_empty():
		status_message.emit("The placed part's source asset is missing.")
		return false

	var source_frames: Array = slot_asset.get("frames", [])
	if source_frames.is_empty():
		status_message.emit("The placed part has no pixel frames to bake.")
		return false

	push_undo()
	var target_id: String = str(target_layer.get("id", "layer_1"))
	var canvas_w: int = int(asset.get("width", 32))
	var canvas_h: int = int(asset.get("height", 32))
	var source_w: int = int(slot_asset.get("width", 16))
	var source_h: int = int(slot_asset.get("height", 16))
	var rotation: int = posmod(int(slot.get("rotation", 0)), 4)
	var output_size: Vector2i = get_rotated_component_size(source_w, source_h, rotation)
	var half_w: int = int(output_size.x / 2.0)
	var half_h: int = int(output_size.y / 2.0)
	var anchor_x: int = int(slot.get("x", 0))
	var anchor_y: int = int(slot.get("y", 0))
	var mirror_pair: bool = bool(slot.get("mirror_x", false))

	for frame_idx in range((asset.get("frames", []) as Array).size()):
		var target_frame: Dictionary = asset["frames"][frame_idx]
		# Baking is a frame-specific destructive operation. Detach the target
		# cel first so a shared layer is not cumulatively flattened across frames.
		var target_pixels: Dictionary = _resolve_cel_map(asset, frame_idx, target_id).duplicate(true)
		_set_cel_pixels(asset, frame_idx, target_id, target_pixels)
		target_pixels = _resolve_cel_map(asset, frame_idx, target_id)
		var target_layers: Dictionary = target_frame.get("layers", {})
		var source_frame_index: int = get_placed_component_frame_index(slot, frame_idx, source_frames.size())
		var source_frame: Dictionary = source_frames[source_frame_index]
		var source_frame_layers: Dictionary = source_frame.get("layers", {})
		for source_layer_variant in slot_asset.get("layers", []):
			var source_layer: Dictionary = source_layer_variant
			if not bool(source_layer.get("visible", true)):
				continue
			var source_layer_id: String = str(source_layer.get("id", ""))
			var source_pixels: Dictionary = source_frame_layers.get(source_layer_id, {})
			for pixel_key in source_pixels.keys():
				var parts: PackedStringArray = str(pixel_key).split(",")
				if parts.size() != 2:
					continue
				var local_x: int = int(parts[0])
				var local_y: int = int(parts[1])
				var rotated_pixel: Vector2i = transform_component_pixel(Vector2i(local_x, local_y), source_w, source_h, rotation)
				var dest_x: int = anchor_x + rotated_pixel.x - half_w
				var dest_y: int = anchor_y + rotated_pixel.y - half_h
				var color_value: String = str(source_pixels[pixel_key])
				if dest_x >= 0 and dest_x < canvas_w and dest_y >= 0 and dest_y < canvas_h:
					target_pixels["%d,%d" % [dest_x, dest_y]] = color_value
				if mirror_pair:
					var mirrored_anchor_x: int = canvas_w - 1 - anchor_x
					var mirrored_left_x: int = mirrored_anchor_x - half_w
					var mirrored_pixel_x: int = mirrored_left_x + output_size.x - 1 - rotated_pixel.x
					if mirrored_pixel_x >= 0 and mirrored_pixel_x < canvas_w and dest_y >= 0 and dest_y < canvas_h:
						target_pixels["%d,%d" % [mirrored_pixel_x, dest_y]] = color_value
		target_layers[target_id] = target_pixels
		target_frame["layers"] = target_layers

	placed.remove_at(slot_index)
	asset["placed_slots"] = placed
	if selected_placed_id == placed_id:
		selected_placed_id = ""
	save_to_disk()
	state_changed.emit()
	status_message.emit("Baked part into %s." % str(target_layer.get("name", "active layer")))
	return true

func get_asset_symmetry(asset: Dictionary, axis: String) -> bool:
	if axis == "x":
		return bool(asset.get("sym_x", sym_x))
	if axis == "y":
		return bool(asset.get("sym_y", sym_y))
	return false

func toggle_active_symmetry(axis: String) -> void:
	var asset: Dictionary = get_active_asset()
	if axis == "x":
		asset["sym_x"] = not get_asset_symmetry(asset, "x")
	elif axis == "y":
		asset["sym_y"] = not get_asset_symmetry(asset, "y")
	else:
		return
	save_to_disk()
	state_changed.emit()

func get_effective_bullet_id(placed_gun: Dictionary) -> String:
	var ov: String = str(placed_gun.get("bullet_override_id", ""))
	if not ov.is_empty() and not find_library_item("bullet", ov).is_empty():
		return ov
	var override_asset: Variant = placed_gun.get("asset_override", {})
	var gun_item: Dictionary = override_asset if typeof(override_asset) == TYPE_DICTIONARY and not (override_asset as Dictionary).is_empty() else find_library_item("gun", str(placed_gun.get("item_id", "")))
	var bid: String = str(gun_item.get("bullet_id", "pulse_orb"))
	if not find_library_item("bullet", bid).is_empty():
		return bid
	return "pulse_orb"

func get_placed_slot(asset: Dictionary, pid: String) -> Dictionary:
	var slots: Array = asset.get("placed_slots", [])
	for s in slots:
		if str((s as Dictionary).get("id", "")) == pid:
			return s
	return {}

func get_placed_slot_asset(asset: Dictionary, placed_slot: Dictionary) -> Dictionary:
	var override_asset: Variant = placed_slot.get("asset_override", {})
	if typeof(override_asset) == TYPE_DICTIONARY and not (override_asset as Dictionary).is_empty():
		ensure_frame_layers(override_asset)
		return override_asset
	return find_library_item(str(placed_slot.get("slot_type", "")), str(placed_slot.get("item_id", "")))

# ---------- COMPOSITING TO GODOT IMAGE ----------
func make_layer_image(asset: Dictionary, frame_idx: int, layer_id: String) -> Image:
	var w: int = int(asset.get("width", 32))
	var h: int = int(asset.get("height", 32))
	var img: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var frames: Array = asset.get("frames", [])
	if frames.is_empty():
		return img
	var fi: int = posmod(frame_idx, frames.size())
	var fd: Dictionary = frames[fi]
	var px_map: Dictionary = _resolve_cel_map(asset, fi, layer_id)
	for key in px_map.keys():
		var parts: PackedStringArray = str(key).split(",")
		if parts.size() != 2:
			continue
		var px: int = int(parts[0])
		var py: int = int(parts[1])
		if px >= 0 and px < w and py >= 0 and py < h:
			var hex: String = str(px_map[key])
			if not hex.is_empty():
				img.set_pixel(px, py, Color(hex))
	return img

func _blend_layer_image(target: Image, source: Image, opacity: float, blend_mode: String) -> void:
	var alpha_multiplier: float = clampf(opacity, 0.0, 1.0)
	if alpha_multiplier <= 0.0:
		return
	if blend_mode == "normal":
		var normal_source: Image = source
		if alpha_multiplier < 0.999:
			normal_source = source.duplicate()
			for py in range(source.get_height()):
				for px in range(source.get_width()):
					var source_color: Color = normal_source.get_pixel(px, py)
					source_color.a *= alpha_multiplier
					normal_source.set_pixel(px, py, source_color)
		target.blend_rect(normal_source, Rect2i(Vector2i.ZERO, source.get_size()), Vector2i.ZERO)
		return
	for py in range(source.get_height()):
		for px in range(source.get_width()):
			var source_color: Color = source.get_pixel(px, py)
			var source_alpha: float = source_color.a * alpha_multiplier
			if source_alpha <= 0.0:
				continue
			var destination_color: Color = target.get_pixel(px, py)
			var destination_alpha: float = destination_color.a
			var blended_rgb: Color = source_color
			match blend_mode:
				"multiply":
					blended_rgb = Color(destination_color.r * source_color.r, destination_color.g * source_color.g, destination_color.b * source_color.b, 1.0)
				"screen":
					blended_rgb = Color(
						1.0 - (1.0 - destination_color.r) * (1.0 - source_color.r),
						1.0 - (1.0 - destination_color.g) * (1.0 - source_color.g),
						1.0 - (1.0 - destination_color.b) * (1.0 - source_color.b),
						1.0
					)
				"add":
					blended_rgb = Color(
						minf(1.0, destination_color.r + source_color.r),
						minf(1.0, destination_color.g + source_color.g),
						minf(1.0, destination_color.b + source_color.b),
						1.0
					)
				_:
					blended_rgb = source_color
			var output_alpha: float = source_alpha + destination_alpha * (1.0 - source_alpha)
			if output_alpha <= 0.0:
				continue
			var output_rgb: Color = (
				destination_color * (destination_alpha * (1.0 - source_alpha)) +
				source_color * (source_alpha * (1.0 - destination_alpha)) +
				blended_rgb * (destination_alpha * source_alpha)
			) / output_alpha
			target.set_pixel(px, py, Color(output_rgb.r, output_rgb.g, output_rgb.b, output_alpha))

func render_asset_frame_image(asset: Dictionary, frame_idx: int, include_slots: bool = true, slot_z_filter: String = "", exclude_placed_id: String = "") -> Image:
	ensure_frame_layers(asset)
	var w: int = int(asset.get("width", 32))
	var h: int = int(asset.get("height", 32))
	var out: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)

	if include_slots and (slot_z_filter.is_empty() or slot_z_filter == "back"):
		_blit_placed_slots(out, asset, frame_idx, "back", exclude_placed_id)

	if slot_z_filter.is_empty():
		var layers: Array = asset.get("layers", [])
		for i in range(layers.size() - 1, -1, -1):
			var l: Dictionary = layers[i]
			if not bool(l.get("visible", true)):
				continue
			var layer_opacity: float = clampf(float(l.get("opacity", 1.0)), 0.0, 1.0)
			if layer_opacity <= 0.0:
				continue
			var l_img: Image = make_layer_image(asset, frame_idx, str(l.get("id", "")))
			_blend_layer_image(out, l_img, layer_opacity, str(l.get("blend_mode", "normal")))

	if include_slots and (slot_z_filter.is_empty() or slot_z_filter == "front"):
		_blit_placed_slots(out, asset, frame_idx, "front", exclude_placed_id)
	return out

func _blit_placed_slots(target: Image, asset: Dictionary, frame_idx: int, z_order: String, exclude_placed_id: String = "") -> void:
	var w: int = target.get_width()
	var h: int = target.get_height()
	var slots: Array = asset.get("placed_slots", [])
	for s in slots:
		var sd: Dictionary = s
		if str(sd.get("id", "")) == exclude_placed_id:
			continue
		if not bool(sd.get("visible", true)) or str(sd.get("z_order", "front")) != z_order:
			continue
		var item: Dictionary = get_placed_slot_asset(asset, sd)
		if item.is_empty():
			continue
		var item_frames: Array = item.get("frames", [])
		var s_fi: int = get_placed_component_frame_index(sd, frame_idx, item_frames.size())
		var source_img: Image = render_asset_frame_image(item, s_fi, false)
		var rotation: int = posmod(int(sd.get("rotation", 0)), 4)
		var s_img: Image = transform_component_image(source_img, rotation)
		var sw: int = s_img.get_width()
		var sh: int = s_img.get_height()
		var ax: int = int(sd.get("x", 0))
		var ay: int = int(sd.get("y", 0))
		var ox: int = ax - int(sw / 2.0)
		var oy: int = ay - int(sh / 2.0)
		_blend_clipped(target, s_img, ox, oy, w, h)
		if bool(sd.get("mirror_x", false)):
			var mx: int = w - 1 - ax
			var m_img: Image = transform_component_image(source_img, rotation, true)
			var mox: int = mx - int(sw / 2.0)
			_blend_clipped(target, m_img, mox, oy, w, h)

func _blend_clipped(dst: Image, src: Image, ox: int, oy: int, dw: int, dh: int) -> void:
	var sw: int = src.get_width()
	var sh: int = src.get_height()
	for sy in range(sh):
		var dy: int = oy + sy
		if dy < 0 or dy >= dh:
			continue
		for sx in range(sw):
			var dx: int = ox + sx
			if dx < 0 or dx >= dw:
				continue
			var sc: Color = src.get_pixel(sx, sy)
			if sc.a <= 0.001:
				continue
			var dc: Color = dst.get_pixel(dx, dy)
			dst.set_pixel(dx, dy, dc.blend(sc))

func get_gun_muzzles(asset: Dictionary) -> Array:
	var out: Array = []
	var w: int = int(asset.get("width", 32))
	var slots: Array = asset.get("placed_slots", [])
	for s in slots:
		var sd: Dictionary = s
		if str(sd.get("slot_type", "")) != "gun" or not bool(sd.get("visible", true)):
			continue
		var gx: int = int(sd.get("x", 0))
		var gy: int = int(sd.get("y", 0))
		var bid: String = get_effective_bullet_id(sd)
		out.append({"pos": Vector2(gx, gy - 4), "bullet_id": bid})
		if bool(sd.get("mirror_x", false)):
			var mx: int = w - 1 - gx
			if mx != gx:
				out.append({"pos": Vector2(mx, gy - 4), "bullet_id": bid})
	return out

func render_spritesheet_image(asset: Dictionary, scale_mult: int = 1) -> Image:
	var frames: Array = asset.get("frames", [])
	var count: int = maxi(1, frames.size())
	var w: int = int(asset.get("width", 32))
	var h: int = int(asset.get("height", 32))
	var sheet: Image = Image.create_empty(w * count, h, false, Image.FORMAT_RGBA8)
	for i in range(count):
		var fi: Image = render_asset_frame_image(asset, i, true)
		sheet.blit_rect(fi, Rect2i(0, 0, w, h), Vector2i(i * w, 0))
	if scale_mult > 1:
		sheet.resize(sheet.get_width() * scale_mult, sheet.get_height() * scale_mult, Image.INTERPOLATE_NEAREST)
	return sheet

# ---------- LAYER & FRAME HELPERS ----------
func add_layer() -> void:
	var asset: Dictionary = get_active_asset()
	push_undo()
	var layers: Array = asset["layers"]
	var n: int = 1
	var used: Dictionary = {}
	for l in layers:
		used[str((l as Dictionary).get("name", ""))] = true
	while used.has("Layer %d" % n):
		n += 1
	var lid: String = next_id("layer")
	layers.insert(0, {"id": lid, "name": "Layer %d" % n, "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"})
	ensure_frame_layers(asset)
	active_layer_idx = 0
	save_to_disk()
	state_changed.emit()

func move_layer(idx: int, delta: int) -> void:
	var asset: Dictionary = get_active_asset()
	var layers: Array = asset.get("layers", [])
	var target: int = idx + delta
	if delta == 0 or idx < 0 or idx >= layers.size() or target < 0 or target >= layers.size():
		return
	push_undo()
	var moved_layer: Dictionary = layers[idx]
	layers.remove_at(idx)
	layers.insert(target, moved_layer)
	if active_layer_idx == idx:
		active_layer_idx = target
	elif idx < active_layer_idx and target >= active_layer_idx:
		active_layer_idx -= 1
	elif idx > active_layer_idx and target <= active_layer_idx:
		active_layer_idx += 1
	save_to_disk()
	state_changed.emit()

func duplicate_layer(idx: int) -> void:
	var asset: Dictionary = get_active_asset()
	var layers: Array = asset.get("layers", [])
	if idx < 0 or idx >= layers.size():
		return
	push_undo()
	var src: Dictionary = layers[idx]
	var src_id: String = str(src.get("id", ""))
	var new_id: String = next_id("layer")
	layers.insert(idx, {"id": new_id, "name": "%s Copy" % str(src.get("name", "Layer")), "visible": true, "locked": false, "opacity": clampf(float(src.get("opacity", 1.0)), 0.0, 1.0), "blend_mode": str(src.get("blend_mode", "normal"))})
	for frame_idx in range((asset.get("frames", []) as Array).size()):
		var resolved_pixels: Dictionary = _resolve_cel_map(asset, frame_idx, src_id).duplicate(true)
		_set_cel_pixels(asset, frame_idx, new_id, resolved_pixels)
	active_layer_idx = idx
	save_to_disk()
	state_changed.emit()

func merge_layer_down(idx: int) -> void:
	var asset: Dictionary = get_active_asset()
	var layers: Array = asset.get("layers", [])
	if idx < 0 or idx >= layers.size() - 1:
		return
	if bool((layers[idx] as Dictionary).get("locked", false)) or bool((layers[idx + 1] as Dictionary).get("locked", false)):
		status_message.emit("Unlock both layers before merging.")
		return
	if not is_equal_approx(float((layers[idx] as Dictionary).get("opacity", 1.0)), 1.0) or not is_equal_approx(float((layers[idx + 1] as Dictionary).get("opacity", 1.0)), 1.0):
		status_message.emit("Set both layers to 100% opacity before merging.")
		return
	if str((layers[idx] as Dictionary).get("blend_mode", "normal")) != "normal" or str((layers[idx + 1] as Dictionary).get("blend_mode", "normal")) != "normal":
		status_message.emit("Set both layers to Normal blend mode before merging.")
		return
	push_undo()
	var top_id: String = str((layers[idx] as Dictionary).get("id", ""))
	var bot_id: String = str((layers[idx + 1] as Dictionary).get("id", ""))
	var frames: Array = asset.get("frames", [])
	for frame_idx in range(frames.size()):
		var bottom_pixels: Dictionary = _resolve_cel_map(asset, frame_idx, bot_id).duplicate(true)
		var top_pixels: Dictionary = _resolve_cel_map(asset, frame_idx, top_id)
		for pixel_key in top_pixels.keys():
			bottom_pixels[pixel_key] = top_pixels[pixel_key]
		_set_cel_pixels(asset, frame_idx, bot_id, bottom_pixels)
		var frame: Dictionary = frames[frame_idx]
		var cels: Dictionary = frame.get("cels", {})
		cels.erase(top_id)
		frame["cels"] = cels
		(frame.get("layers", {}) as Dictionary).erase(top_id)
	layers.remove_at(idx)
	_prune_cel_contents(asset)
	active_layer_idx = clampi(idx, 0, layers.size() - 1)
	save_to_disk()
	state_changed.emit()

func delete_layer(idx: int) -> bool:
	var asset: Dictionary = get_active_asset()
	var layers: Array = asset["layers"]
	if layers.size() <= 1 or idx < 0 or idx >= layers.size():
		return false
	push_undo()
	var lid: String = str((layers[idx] as Dictionary)["id"])
	for f in (asset["frames"] as Array):
		var frame: Dictionary = f
		(frame["layers"] as Dictionary).erase(lid)
		(frame.get("cels", {}) as Dictionary).erase(lid)
	_prune_cel_contents(asset)
	var previous_active_idx: int = active_layer_idx
	layers.remove_at(idx)
	if idx < previous_active_idx:
		active_layer_idx = previous_active_idx - 1
	elif idx == previous_active_idx:
		active_layer_idx = mini(idx, layers.size() - 1)
	active_layer_idx = clampi(active_layer_idx, 0, layers.size() - 1)
	save_to_disk()
	state_changed.emit()
	return true

func shift_active_layer(dx: int, dy: int) -> void:
	var asset: Dictionary = get_active_asset()
	var w: int = int(asset.get("width", 32))
	var h: int = int(asset.get("height", 32))
	var ld: Dictionary = get_active_layer_dict(asset)
	if bool(ld.get("locked", false)):
		status_message.emit("Unlock the active layer before shifting it.")
		return
	var lid: String = str(ld["id"])
	var src: Dictionary = _resolve_cel_map(asset, active_frame_idx, lid)
	push_undo()
	var moved: Dictionary = {}
	for k in src.keys():
		var parts: PackedStringArray = str(k).split(",")
		if parts.size() != 2:
			continue
		var nx: int = int(parts[0]) + dx
		var ny: int = int(parts[1]) + dy
		if nx >= 0 and nx < w and ny >= 0 and ny < h:
			moved["%d,%d" % [nx, ny]] = src[k]
	src.clear()
	for key in moved.keys():
		src[key] = moved[key]
	save_to_disk()
	state_changed.emit()

func flip_active_layer(horizontal: bool) -> void:
	var asset: Dictionary = get_active_asset()
	var w: int = int(asset.get("width", 32))
	var h: int = int(asset.get("height", 32))
	var ld: Dictionary = get_active_layer_dict(asset)
	if bool(ld.get("locked", false)):
		status_message.emit("Unlock the active layer before flipping it.")
		return
	var lid: String = str(ld["id"])
	var src: Dictionary = _resolve_cel_map(asset, active_frame_idx, lid)
	push_undo()
	var flipped: Dictionary = {}
	for k in src.keys():
		var parts: PackedStringArray = str(k).split(",")
		if parts.size() != 2:
			continue
		var x: int = int(parts[0])
		var y: int = int(parts[1])
		var nx: int = (w - 1 - x) if horizontal else x
		var ny: int = y if horizontal else (h - 1 - y)
		flipped["%d,%d" % [nx, ny]] = src[k]
	src.clear()
	for key in flipped.keys():
		src[key] = flipped[key]
	save_to_disk()
	state_changed.emit()

func add_frame(duplicate_current: bool = false) -> void:
	var asset: Dictionary = get_active_asset()
	ensure_frame_layers(asset)
	push_undo()
	var frames: Array = asset["frames"]
	var source_frame_idx: int = active_frame_idx
	var new_frame: Dictionary = {"id": next_id("frame"), "layers": {}, "cels": {}}
	if duplicate_current and source_frame_idx >= 0 and source_frame_idx < frames.size():
		new_frame = (frames[source_frame_idx] as Dictionary).duplicate(true)
		new_frame["id"] = next_id("frame")
		new_frame["layers"] = {}
		new_frame["cels"] = {}
		new_frame.erase("links")
	frames.insert(active_frame_idx + 1, new_frame)
	if duplicate_current and source_frame_idx >= 0 and source_frame_idx < frames.size() - 1:
		for layer_variant in (asset.get("layers", []) as Array):
			var layer_id: String = str((layer_variant as Dictionary).get("id", ""))
			if not layer_id.is_empty():
				_set_cel_pixels(asset, source_frame_idx + 1, layer_id, _resolve_cel_map(asset, source_frame_idx, layer_id))
	else:
		ensure_frame_layers(asset)
	set_active_frame(active_frame_idx + 1, false)
	save_to_disk()
	state_changed.emit()

func reverse_frames() -> bool:
	var asset: Dictionary = get_active_asset()
	ensure_frame_layers(asset)
	var frames: Array = asset.get("frames", [])
	if frames.size() <= 1:
		return false
	var active_frame_id: String = str((frames[clampi(active_frame_idx, 0, frames.size() - 1)] as Dictionary).get("id", ""))
	push_undo()
	frames.reverse()
	active_frame_idx = _find_frame_index(asset, active_frame_id)
	if active_frame_idx < 0:
		active_frame_idx = 0
	asset["frame_idx"] = active_frame_idx
	save_to_disk()
	state_changed.emit()
	return true

func duplicate_frame_sequence() -> bool:
	var asset: Dictionary = get_active_asset()
	ensure_frame_layers(asset)
	var frames: Array = asset.get("frames", [])
	var original_count: int = frames.size()
	if original_count <= 0:
		return false
	push_undo()
	for source_idx in range(original_count):
		var source_frame: Dictionary = frames[source_idx]
		var new_frame: Dictionary = source_frame.duplicate(true)
		new_frame["id"] = next_id("frame")
		new_frame["layers"] = {}
		new_frame["cels"] = {}
		new_frame.erase("links")
		frames.append(new_frame)
		var target_idx: int = frames.size() - 1
		for layer_variant in (asset.get("layers", []) as Array):
			var layer_id: String = str((layer_variant as Dictionary).get("id", ""))
			if not layer_id.is_empty():
				_set_cel_pixels(asset, target_idx, layer_id, _resolve_cel_map(asset, source_idx, layer_id))
	active_frame_idx = original_count
	asset["frame_idx"] = active_frame_idx
	save_to_disk()
	state_changed.emit()
	return true

func delete_frame(idx: int) -> bool:
	var asset: Dictionary = get_active_asset()
	var frames: Array = asset["frames"]
	if frames.size() <= 1 or idx < 0 or idx >= frames.size():
		return false
	push_undo()
	var previous_active_idx: int = active_frame_idx
	frames.remove_at(idx)
	_prune_cel_contents(asset)
	if idx < previous_active_idx:
		active_frame_idx = previous_active_idx - 1
	elif idx == previous_active_idx:
		active_frame_idx = mini(idx, frames.size() - 1)
	set_active_frame(active_frame_idx, false)
	save_to_disk()
	state_changed.emit()
	return true

func move_frame(idx: int, delta: int) -> bool:
	var asset: Dictionary = get_active_asset()
	var frames: Array = asset.get("frames", [])
	var target: int = idx + delta
	if delta == 0 or idx < 0 or idx >= frames.size() or target < 0 or target >= frames.size():
		return false
	push_undo()
	var moved_frame: Dictionary = frames[idx]
	frames.remove_at(idx)
	frames.insert(target, moved_frame)
	# Keep the same frame selected, even when another frame is moved across it.
	if active_frame_idx == idx:
		active_frame_idx = target
	elif idx < active_frame_idx and target >= active_frame_idx:
		active_frame_idx -= 1
	elif idx > active_frame_idx and target <= active_frame_idx:
		active_frame_idx += 1
	asset["frame_idx"] = active_frame_idx
	save_to_disk()
	state_changed.emit()
	return true

func rename_layer(idx: int, new_name: String) -> void:
	var asset: Dictionary = get_active_asset()
	var layers: Array = asset["layers"]
	if idx < 0 or idx >= layers.size():
		return
	var trimmed: String = new_name.strip_edges()
	if trimmed.is_empty():
		return
	push_undo()
	(layers[idx] as Dictionary)["name"] = trimmed
	save_to_disk()
	state_changed.emit()

func rename_profile(pid: String, new_name: String) -> void:
	if not profiles.has(pid):
		return
	var trimmed: String = new_name.strip_edges()
	if trimmed.is_empty():
		return
	(profiles[pid] as Dictionary)["name"] = trimmed
	save_to_disk()
	state_changed.emit()

func swap_placed_slot(s_idx: int, new_item_id: String) -> void:
	var asset: Dictionary = get_active_asset()
	var placed: Array = asset.get("placed_slots", [])
	if s_idx < 0 or s_idx >= placed.size():
		return
	push_undo()
	var item: Dictionary = find_library_item(str((placed[s_idx] as Dictionary).get("slot_type", "")), new_item_id)
	(placed[s_idx] as Dictionary)["item_id"] = new_item_id
	(placed[s_idx] as Dictionary)["name"] = str(item.get("name", "Part"))
	(placed[s_idx] as Dictionary).erase("asset_override")
	save_to_disk()
	state_changed.emit()

func resize_active_asset(new_w: int, new_h: int, anchor: String = "center") -> void:
	var asset: Dictionary = get_active_asset()
	push_undo()
	var old_w: int = int(asset.get("width", 32))
	var old_h: int = int(asset.get("height", 32))
	var cw: int = clampi(new_w, 8, 64)
	var ch: int = clampi(new_h, 8, 64)
	var dx: int = int(floor(float(cw - old_w) * 0.5)) if anchor == "center" else 0
	var dy: int = int(floor(float(ch - old_h) * 0.5)) if anchor == "center" else 0
	asset["width"] = cw
	asset["height"] = ch
	var contents: Dictionary = asset.get("cel_contents", {})
	for content_id_variant in contents.keys():
		var content_id: String = str(content_id_variant)
		var old_pixels: Dictionary = contents[content_id]
		var resized_pixels: Dictionary = {}
		for pixel_key in old_pixels.keys():
			var parts: PackedStringArray = str(pixel_key).split(",")
			if parts.size() != 2:
				continue
			var nx: int = int(parts[0]) + dx
			var ny: int = int(parts[1]) + dy
			if nx >= 0 and nx < cw and ny >= 0 and ny < ch:
				resized_pixels["%d,%d" % [nx, ny]] = old_pixels[pixel_key]
		old_pixels.clear()
		for resized_key in resized_pixels.keys():
			old_pixels[resized_key] = resized_pixels[resized_key]
	for sd in (asset.get("placed_slots", []) as Array):
		var slot: Dictionary = sd
		slot["x"] = clampi(int(slot.get("x", 0)) + dx, 0, cw - 1)
		slot["y"] = clampi(int(slot.get("y", 0)) + dy, 0, ch - 1)
	save_to_disk()
	state_changed.emit()

func add_custom_profile(prof_name: String, w: int, h: int, fps: int = 8) -> String:
	var pid: String = next_id("prof")
	var data: Dictionary = Presets.make_asset_frames(clampi(w, 8, 64), clampi(h, 8, 64), ["Layer 1"], [{}, {}], clampi(fps, 1, 24))
	data["name"] = prof_name if not prof_name.is_empty() else "Custom %d" % (profile_order.size() + 1)
	data["type"] = "custom"
	data["placed_slots"] = []
	data["frame_idx"] = 0
	profiles[pid] = data
	profile_order.append(pid)
	active_profile_id = pid
	editing_slot = {}
	active_layer_idx = 0
	active_frame_idx = 0
	save_to_disk()
	state_changed.emit()
	return pid

# ---------- TEMPLATES ----------
func save_current_as_template(tpl_name: String) -> void:
	var src: Dictionary = get_active_asset().duplicate(true)
	src["id"] = next_id("tpl")
	src["name"] = tpl_name if not tpl_name.is_empty() else "Custom Ship %d" % (custom_templates.size() + 1)
	src["premade"] = false
	custom_templates.append(src)
	save_to_disk()
	state_changed.emit()

func delete_custom_template(tpl_id: String) -> bool:
	for i in range(custom_templates.size()):
		if str((custom_templates[i] as Dictionary).get("id", "")) == tpl_id:
			custom_templates.remove_at(i)
			save_to_disk()
			state_changed.emit()
			return true
	return false

func load_template_into_active(tpl: Dictionary) -> void:
	if is_editing_slot():
		finish_edit_slot()
	push_undo()
	var current_asset: Dictionary = profiles[active_profile_id]
	var old_name: String = str(current_asset.get("name", "Ship"))
	var old_id: String = str(current_asset.get("id", active_profile_id))
	var loaded: Dictionary = tpl.duplicate(true)
	loaded["id"] = old_id
	loaded["name"] = old_name
	loaded["type"] = current_asset.get("type", "ship")
	loaded["frame_idx"] = 0
	loaded.erase("premade")
	ensure_frame_layers(loaded)
	profiles[active_profile_id] = loaded
	active_layer_idx = 0
	active_frame_idx = 0
	selected_placed_id = ""
	save_to_disk()
	state_changed.emit()

# ---------- EXPORT / IMPORT JSON ----------
func export_asset_json(asset: Dictionary) -> String:
	var payload: Dictionary = {
		"format": "dankyanz.asset.v2",
		"name": str(asset.get("name", "Asset")),
		"width": int(asset.get("width", 32)),
		"height": int(asset.get("height", 32)),
		"fps": int(asset.get("fps", 8)),
		"frame_idx": int(asset.get("frame_idx", 0)),
		"sym_x": get_asset_symmetry(asset, "x"),
		"sym_y": get_asset_symmetry(asset, "y"),
		"layers": asset.get("layers", []),
		"frames": asset.get("frames", []),
		"cel_contents": asset.get("cel_contents", {}),
		"placed_slots": asset.get("placed_slots", []),
	}
	if asset.has("bullet_id"):
		payload["bullet_id"] = str(asset["bullet_id"])
	return JSON.stringify(payload, "  ")

func export_animation_metadata(asset: Dictionary) -> Dictionary:
	ensure_frame_layers(asset)
	var fps: float = maxf(1.0, float(asset.get("fps", 8)))
	var layers: Array = asset.get("layers", [])
	var frames: Array = asset.get("frames", [])
	var frame_metadata: Array[Dictionary] = []
	for frame_index in range(frames.size()):
		var cel_metadata: Array[Dictionary] = []
		for layer_variant in layers:
			var layer: Dictionary = layer_variant
			var layer_id: String = str(layer.get("id", ""))
			if layer_id.is_empty():
				continue
			var shared_indices: Array[int] = get_shared_cel_frame_indices(asset, frame_index, layer_id)
			var shared_frame_numbers: Array[int] = []
			for shared_index in shared_indices:
				shared_frame_numbers.append(shared_index + 1)
			cel_metadata.append({
				"layer": str(layer.get("name", layer_id)),
				"content_id": _get_cel_content_id(asset, frame_index, layer_id),
				"shared_with_frames": shared_frame_numbers,
			})
		var duration_ticks: int = get_frame_exposure_ticks(frames[frame_index])
		frame_metadata.append({
			"frame": frame_index + 1,
			"duration_ticks": duration_ticks,
			"duration_seconds": float(duration_ticks) / fps,
			"cels": cel_metadata,
		})
	var component_metadata: Array[Dictionary] = []
	for placed_variant in (asset.get("placed_slots", []) as Array):
		if typeof(placed_variant) != TYPE_DICTIONARY:
			continue
		var placed: Dictionary = placed_variant
		component_metadata.append({
			"id": str(placed.get("id", "")),
			"type": str(placed.get("slot_type", "")),
			"item_id": str(placed.get("item_id", "")),
			"name": str(placed.get("name", "")),
			"x": int(placed.get("x", 0)),
			"y": int(placed.get("y", 0)),
			"mirror_x": bool(placed.get("mirror_x", false)),
			"rotation": posmod(int(placed.get("rotation", 0)), 4),
			"animation_mode": str(placed.get("animation_mode", "sync")),
			"frame_offset": int(placed.get("frame_offset", 0)),
			"z_order": str(placed.get("z_order", "front")),
			"visible": bool(placed.get("visible", true)),
			"bullet_override_id": str(placed.get("bullet_override_id", "")),
		})
	return {
		"format": "starforge.animation.v2",
		"name": str(asset.get("name", "Asset")),
		"width": int(asset.get("width", 32)),
		"height": int(asset.get("height", 32)),
		"fps": fps,
		"frame_count": frames.size(),
		"frames": frame_metadata,
		"placed_components": component_metadata,
	}

func export_bundle_json() -> String:
	var payload: Dictionary = {
		"format": "dankyanz.bundle.v2",
		"active_profile_id": active_profile_id,
		"profiles": profiles,
		"profile_order": profile_order,
		"libraries": libraries,
		"custom_templates": custom_templates,
		"palette": palette,
		"active_color": active_color,
		"sym_x": sym_x,
		"sym_y": sym_y,
		"show_grid": show_grid,
		"onion_skin": onion_skin,
		"onion_skin_prev_frames": onion_skin_prev_frames,
		"onion_skin_next_frames": onion_skin_next_frames,
		"onion_skin_opacity": onion_skin_opacity,
		"animation_playback_mode": animation_playback_mode,
		"layout_override": layout_override,
		"radial_config": radial_config,
	}
	return JSON.stringify(payload, "  ")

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
			"id": str(att.get("id", next_id("pl"))),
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
	var migrated: Dictionary = radial_config.duplicate(true)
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
		"palette": palette.duplicate(true),
		"radial_config": _migrate_v3_radial_config(source.get("radialShortcuts", null)),
		"sym_x": bool(active_asset.get("sym_x", sym_x)),
		"sym_y": bool(active_asset.get("sym_y", sym_y)),
	}

func import_json_text(raw: String) -> String:
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return "ERROR: Invalid JSON object."
	var d: Dictionary = parsed
	var schema: String = str(d.get("schema", ""))
	if schema in ["starforge.bundle.v3", "starforge.bundle.v2"] and d.has("profiles") and typeof(d["profiles"]) == TYPE_DICTIONARY and not (d["profiles"] as Dictionary).is_empty():
		var migrated_bundle: Dictionary = _migrate_v3_bundle(d)
		if migrated_bundle.is_empty():
			return "ERROR: Project bundle contains no valid profiles."
		_apply_bundle(migrated_bundle)
		save_to_disk()
		state_changed.emit()
		return "Imported legacy HTML project bundle."
	if schema == "starforge.asset.v3":
		d = _migrate_v3_asset(d)
		push_undo()
		var migrated_dest: Dictionary = get_active_asset()
		migrated_dest["name"] = str(d.get("name", migrated_dest.get("name", "Asset")))
		migrated_dest["width"] = clampi(int(d.get("width", 32)), 8, 64)
		migrated_dest["height"] = clampi(int(d.get("height", 32)), 8, 64)
		migrated_dest["fps"] = clampi(int(d.get("fps", 8)), 1, 24)
		migrated_dest["layers"] = d.get("layers", [])
		migrated_dest["frames"] = d.get("frames", [])
		migrated_dest["placed_slots"] = d.get("placed_slots", [])
		migrated_dest["frame_idx"] = int(d.get("frame_idx", 0))
		if d.has("bullet_id") and d["bullet_id"] != null:
			migrated_dest["bullet_id"] = str(d["bullet_id"])
		else:
			migrated_dest.erase("bullet_id")
		migrated_dest["sym_x"] = bool(d.get("sym_x", false))
		migrated_dest["sym_y"] = bool(d.get("sym_y", false))
		ensure_frame_layers(migrated_dest)
		active_layer_idx = 0
		active_frame_idx = int(migrated_dest.get("frame_idx", 0))
		migrated_dest["frame_idx"] = active_frame_idx
		save_to_disk()
		state_changed.emit()
		return "Imported legacy HTML asset."
	var fmt: String = str(d.get("format", ""))
	if fmt in ["dankyanz.bundle.v2", "starforge.bundle.v2"]:
		if not d.has("profiles") or typeof(d["profiles"]) != TYPE_DICTIONARY or (d["profiles"] as Dictionary).is_empty():
			return "ERROR: Project bundle has no profiles."
		_apply_bundle(d)
		save_to_disk()
		state_changed.emit()
		return "Imported full project bundle."
	if fmt in ["dankyanz.asset.v2", "starforge.asset.v2"] or d.has("frames"):
		push_undo()
		var dest: Dictionary = get_active_asset()
		dest["name"] = str(d.get("name", dest.get("name", "Asset")))
		dest["width"] = clampi(int(d.get("width", 32)), 8, 64)
		dest["height"] = clampi(int(d.get("height", 32)), 8, 64)
		dest["fps"] = clampi(int(d.get("fps", 8)), 1, 24)
		if d.has("bullet_id") and d["bullet_id"] != null:
			dest["bullet_id"] = str(d["bullet_id"])
		else:
			dest.erase("bullet_id")
		if d.has("sym_x"):
			dest["sym_x"] = bool(d["sym_x"])
		else:
			dest.erase("sym_x")
		if d.has("sym_y"):
			dest["sym_y"] = bool(d["sym_y"])
		else:
			dest.erase("sym_y")
		dest["layers"] = d.get("layers", [{"id": "layer_1", "name": "Layer 1", "visible": true}])
		dest["frames"] = d.get("frames", [{"layers": {}}])
		if typeof(d.get("cel_contents", null)) == TYPE_DICTIONARY:
			dest["cel_contents"] = d["cel_contents"]
		else:
			dest.erase("cel_contents")
		dest["placed_slots"] = d.get("placed_slots", [])
		dest["frame_idx"] = int(d.get("frame_idx", 0))
		ensure_frame_layers(dest)
		active_layer_idx = 0
		active_frame_idx = int(dest.get("frame_idx", 0))
		dest["frame_idx"] = active_frame_idx
		save_to_disk()
		state_changed.emit()
		return "Imported asset (v2)."
	if d.has("layers") and typeof(d["layers"]) == TYPE_DICTIONARY:
		push_undo()
		var legacy_layers: Dictionary = d["layers"]
		var new_layers: Array = []
		var fl: Dictionary = {}
		var idx: int = 1
		for k in legacy_layers.keys():
			var lid: String = "layer_%d" % idx
			new_layers.append({"id": lid, "name": "Layer %d" % idx, "visible": true})
			fl[lid] = legacy_layers[k]
			idx += 1
		var dest_v1: Dictionary = get_active_asset()
		dest_v1["name"] = str(d.get("name", dest_v1.get("name", "Asset")))
		dest_v1["width"] = clampi(int(d.get("width", 32)), 8, 64)
		dest_v1["height"] = clampi(int(d.get("height", 32)), 8, 64)
		dest_v1["fps"] = clampi(int(d.get("fps", 8)), 1, 24)
		dest_v1["layers"] = new_layers
		dest_v1["frames"] = [{"layers": fl}]
		dest_v1["placed_slots"] = []
		dest_v1.erase("bullet_id")
		dest_v1.erase("sym_x")
		dest_v1.erase("sym_y")
		dest_v1["frame_idx"] = 0
		ensure_frame_layers(dest_v1)
		active_layer_idx = 0
		active_frame_idx = 0
		save_to_disk()
		state_changed.emit()
		return "Upgraded & imported legacy v1 asset."
	return "ERROR: Unrecognized DANKYANZ JSON schema."

# ---------- DISK PERSISTENCE ----------
## Installs an optional scheduler owned by the scene tree.
## Standalone state instances retain synchronous persistence for safety and tests.
func set_save_scheduler(scheduler: Callable) -> void:
	_save_scheduler = scheduler

## Marks the project dirty and asks the UI scheduler to restart its debounce timer.
## A missing scheduler deliberately falls back to an immediate write.
func save_to_disk() -> void:
	_save_pending = true
	if _save_scheduler.is_valid():
		_save_scheduler.call()
		return
	flush_save_to_disk()

## Writes the latest canonical state, including every edit since the last save request.
## Call on application pause and window close to flush a queued debounce.
func flush_save_to_disk() -> void:
	if not _save_pending:
		return
	var payload: Dictionary = {
		"version": SCHEMA_VERSION,
		"profiles": profiles,
		"profile_order": profile_order,
		"active_profile_id": active_profile_id,
		"libraries": libraries,
		"custom_templates": custom_templates,
		"palette": palette,
		"active_color": active_color,
		"sym_x": sym_x,
		"sym_y": sym_y,
		"show_grid": show_grid,
		"onion_skin": onion_skin,
		"layout_override": layout_override,
		"radial_config": radial_config,
	}
	var f: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("Unable to open project save file: %s" % SAVE_PATH)
		return
	f.store_string(JSON.stringify(payload))
	f.flush()
	var write_error: Error = f.get_error()
	f.close()
	if write_error == OK:
		_save_pending = false
	else:
		push_warning("Project save did not complete (error %d)." % write_error)

func load_from_disk() -> void:
	var source_path: String = SAVE_PATH
	if not FileAccess.file_exists(source_path):
		for legacy_path in LEGACY_SAVE_PATHS:
			if FileAccess.file_exists(legacy_path):
				source_path = legacy_path
				break
	if not FileAccess.file_exists(source_path):
		return
	var f: FileAccess = FileAccess.open(source_path, FileAccess.READ)
	if f == null:
		return
	var txt: String = f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	_apply_bundle(parsed)
	# Move older filenames forward after a successful load. The data schema
	# version remains independent from the filename and is written by save_to_disk().
	if source_path != SAVE_PATH:
		save_to_disk()

func _apply_bundle(d: Dictionary) -> void:
	var replaces_profiles: bool = d.has("profiles") and typeof(d["profiles"]) == TYPE_DICTIONARY and not (d["profiles"] as Dictionary).is_empty()
	# A project replacement must leave no references to the project being replaced.
	editing_slot = {}
	active_layer_idx = 0
	selected_placed_id = ""
	if replaces_profiles:
		profiles = d["profiles"]
		undo_stack.clear()
		redo_stack.clear()
		clipboard_frame.clear()
	var raw_profile_order: Variant = d.get("profile_order", [])
	if replaces_profiles or typeof(raw_profile_order) == TYPE_ARRAY:
		profile_order = []
		if typeof(raw_profile_order) == TYPE_ARRAY:
			for raw_id in raw_profile_order:
				var profile_id: String = str(raw_id)
				if profiles.has(profile_id) and not profile_order.has(profile_id):
					profile_order.append(profile_id)
	if replaces_profiles:
		for profile_id in profiles.keys():
			var normalized_id: String = str(profile_id)
			if not profile_order.has(normalized_id):
				profile_order.append(normalized_id)
	if d.has("active_profile_id") and profiles.has(str(d["active_profile_id"])):
		active_profile_id = str(d["active_profile_id"])
	elif replaces_profiles and not profile_order.is_empty():
		active_profile_id = str(profile_order[0])
	elif not profiles.has(active_profile_id) and not profile_order.is_empty():
		active_profile_id = str(profile_order[0])
	if d.has("libraries") and typeof(d["libraries"]) == TYPE_DICTIONARY:
		var libs: Dictionary = d["libraries"]
		for st in ["thruster", "gun", "accessory", "bullet"]:
			if libs.has(st) and typeof(libs[st]) == TYPE_ARRAY:
				libraries[st] = libs[st]
	if d.has("custom_templates") and typeof(d["custom_templates"]) == TYPE_ARRAY:
		custom_templates = d["custom_templates"]
	if d.has("palette") and typeof(d["palette"]) == TYPE_ARRAY and not (d["palette"] as Array).is_empty():
		palette = d["palette"]
	if d.has("active_color"):
		active_color = str(d["active_color"])
	if d.has("sym_x"):
		sym_x = bool(d["sym_x"])
	if d.has("sym_y"):
		sym_y = bool(d["sym_y"])
	if d.has("show_grid"):
		show_grid = bool(d["show_grid"])
	if d.has("onion_skin"):
		onion_skin = bool(d["onion_skin"])
	onion_skin_prev_frames = clampi(int(d.get("onion_skin_prev_frames", 1)), 0, 4)
	onion_skin_next_frames = clampi(int(d.get("onion_skin_next_frames", 1)), 0, 4)
	onion_skin_opacity = clampf(float(d.get("onion_skin_opacity", 0.22)), 0.05, 0.8)
	animation_playback_mode = str(d.get("animation_playback_mode", "loop"))
	if animation_playback_mode not in ["loop", "once", "pingpong"]:
		animation_playback_mode = "loop"
	if d.has("layout_override"):
		layout_override = str(d["layout_override"])
	if d.has("radial_config") and typeof(d["radial_config"]) == TYPE_DICTIONARY:
		radial_config = d["radial_config"]
	for pid in profiles.keys():
		ensure_frame_layers(profiles[pid])
	_restore_active_frame_index()
