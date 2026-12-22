extends RefCounted
## Central data model, undo/redo stack, persistence, compositing, and migration.

const SAVE_PATH := "user://dankyanz_studio.json"
const LEGACY_SAVE_PATHS := [
	"user://dankyanz_studio_v1.json",
	"user://starforge_studio_v1.json",
]
const SCHEMA_VERSION := 3
const MAX_UNDO := 40

# UI invalidation domains. Unknown/rare operations keep the full state_changed fallback.
const UI_HEADER := 1 << 0
const UI_RADIALS := 1 << 1
const UI_OBJECT_BAR := 1 << 2
const UI_FRAME_STRIP := 1 << 3
const UI_TIMELINE := 1 << 4
const UI_INSPECTOR := 1 << 5
const UI_CANVAS := 1 << 6
const UI_PREVIEW := 1 << 7
const UI_LAYOUT := 1 << 8
const UI_FRAME_STRIP_PIXELS := 1 << 9

const Presets = preload("res://scripts/core/presets.gd")
const AssetRenderer = preload("res://scripts/core/asset_renderer.gd")
const CelStore = preload("res://scripts/core/cel_store.gd")
const ProjectMigrator = preload("res://scripts/core/project_migrator.gd")
const ProjectPersistence = preload("res://scripts/core/project_persistence.gd")

signal state_changed
signal ui_invalidated(domains: int)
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
var _pixel_undo_active: bool = false
var _id_counter: int = 100

# Optional scene-tree-owned debounce callback; standalone state saves synchronously.
var _save_scheduler: Callable = Callable()
var _save_pending: bool = false
var _asset_renderer: RefCounted
var _cel_store: RefCounted
var _project_migrator: RefCounted
var _project_persistence: RefCounted

func _init() -> void:
	_asset_renderer = AssetRenderer.new()
	_asset_renderer.setup(self)
	_cel_store = CelStore.new()
	_cel_store.setup(self)
	_project_migrator = ProjectMigrator.new()
	_project_migrator.setup(self)
	_project_persistence = ProjectPersistence.new()
	_project_persistence.setup(self, SAVE_PATH, LEGACY_SAVE_PATHS, SCHEMA_VERSION)
	init_defaults()
	load_from_disk()

func _emit_ui_invalidated(domains: int) -> void:
	ui_invalidated.emit(domains)

func next_id(prefix: String) -> String:
	_id_counter += 1
	return "%s_%d_%d" % [prefix, Time.get_ticks_msec() % 10000, _id_counter]

## Recovers the highest trailing numeric ID suffix from legacy project data.
## This runs only while loading/normalizing data, never during UI queries.
func _advance_id_counter_from_value(value: Variant) -> void:
	if typeof(value) == TYPE_DICTIONARY:
		var data: Dictionary = value
		for key in data.keys():
			if str(key) == "id":
				var id_parts: PackedStringArray = str(data[key]).split("_")
				if id_parts.size() >= 2 and id_parts[id_parts.size() - 1].is_valid_int():
					_id_counter = maxi(_id_counter, id_parts[id_parts.size() - 1].to_int())
			else:
				_advance_id_counter_from_value(data[key])
	elif typeof(value) == TYPE_ARRAY:
		var items: Array = value
		for item in items:
			_advance_id_counter_from_value(item)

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
	_pixel_undo_active = false
	for profile_variant in profiles.values():
		if typeof(profile_variant) == TYPE_DICTIONARY:
			_normalize_asset_tree(profile_variant)
	for slot_type in libraries.keys():
		var items_variant: Variant = libraries[slot_type]
		if typeof(items_variant) != TYPE_ARRAY:
			continue
		for item_variant in items_variant:
			if typeof(item_variant) == TYPE_DICTIONARY:
				_normalize_asset_tree(item_variant)
	_advance_id_counter_from_value(profiles)
	_advance_id_counter_from_value(libraries)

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

## Read-only lookup for the current editing target.
## Project and asset normalization is owned by initialization/import boundaries.
func get_active_asset() -> Dictionary:
	if is_editing_slot():
		if str(editing_slot.get("edit_mode", "library")) == "instance":
			var return_profile: String = str(editing_slot.get("return_profile", active_profile_id))
			var placed_id: String = str(editing_slot.get("placed_id", ""))
			var ship_variant: Variant = profiles.get(return_profile, {})
			if typeof(ship_variant) == TYPE_DICTIONARY:
				var ship: Dictionary = ship_variant
				var placed_slot: Dictionary = get_placed_slot(ship, placed_id)
				var override_asset: Variant = placed_slot.get("asset_override", {})
				if typeof(override_asset) == TYPE_DICTIONARY and not (override_asset as Dictionary).is_empty():
					return override_asset
		else:
			var slot_type: String = str(editing_slot.get("slot_type", ""))
			var item_id: String = str(editing_slot.get("item_id", ""))
			var library_item: Dictionary = find_library_item(slot_type, item_id)
			if not library_item.is_empty():
				return library_item

	if profiles.has(active_profile_id) and typeof(profiles[active_profile_id]) == TYPE_DICTIONARY:
		return profiles[active_profile_id]
	for candidate in profile_order:
		var candidate_id: String = str(candidate)
		if profiles.has(candidate_id) and typeof(profiles[candidate_id]) == TYPE_DICTIONARY:
			return profiles[candidate_id]
	for candidate in profiles.keys():
		var candidate_id: String = str(candidate)
		if typeof(profiles[candidate_id]) == TYPE_DICTIONARY:
			return profiles[candidate_id]
	return {}


## Returns the selected layer without changing the stored selection index.
func get_active_layer_dict(asset: Dictionary) -> Dictionary:
	var layers_variant: Variant = asset.get("layers", [])
	if typeof(layers_variant) != TYPE_ARRAY:
		return {}
	var layers: Array = layers_variant
	if layers.is_empty():
		return {}
	var safe_index: int = clampi(active_layer_idx, 0, layers.size() - 1)
	if typeof(layers[safe_index]) != TYPE_DICTIONARY:
		return {}
	return layers[safe_index]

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
			_emit_ui_invalidated(UI_HEADER | UI_FRAME_STRIP | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)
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
			_emit_ui_invalidated(UI_HEADER | UI_FRAME_STRIP | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)
			return true
	return false

func set_layer_visible(layer_id: String, visible: bool) -> bool:
	var asset: Dictionary = get_active_asset()
	var layers: Array = asset.get("layers", [])
	for layer_variant in layers:
		var layer: Dictionary = layer_variant
		if str(layer.get("id", "")) != layer_id:
			continue
		if bool(layer.get("visible", true)) == visible:
			return false
		push_undo()
		layer["visible"] = visible
		save_to_disk()
		_emit_ui_invalidated(UI_HEADER | UI_FRAME_STRIP | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)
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
			_emit_ui_invalidated(UI_HEADER | UI_INSPECTOR)
			return true
	return false

## Returns the selected frame without mutating the asset or editor playhead.
func get_active_frame_dict(asset: Dictionary) -> Dictionary:
	var frames_variant: Variant = asset.get("frames", [])
	if typeof(frames_variant) != TYPE_ARRAY:
		return {}
	var frames: Array = frames_variant
	if frames.is_empty():
		return {}
	var safe_index: int = clampi(active_frame_idx, 0, frames.size() - 1)
	if typeof(frames[safe_index]) != TYPE_DICTIONARY:
		return {}
	return frames[safe_index]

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
	_emit_ui_invalidated(UI_HEADER | UI_FRAME_STRIP | UI_PREVIEW)
	return true

func activate_profile(profile_id: String) -> bool:
	if not profiles.has(profile_id):
		return false
	# Selecting the already-active profile outside component editing changes
	# nothing; do not create history or clear an available redo operation.
	if not is_editing_slot() and active_profile_id == profile_id:
		return false
	var current_asset: Dictionary = get_active_asset()
	if not current_asset.is_empty():
		ensure_frame_layers(current_asset)
		current_asset["frame_idx"] = clampi(active_frame_idx, 0, (current_asset["frames"] as Array).size() - 1)
	# Record the outgoing editor context before switching profiles or leaving
	# component editing so Undo restores the complete previous editor context.
	push_undo()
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
	_emit_ui_invalidated(UI_HEADER | UI_FRAME_STRIP | UI_TIMELINE | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)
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
	_emit_ui_invalidated(UI_HEADER | UI_FRAME_STRIP | UI_TIMELINE | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)
	return true


## Compatibility wrappers keep cel storage details out of editor actions and UI.
func _resolve_legacy_cel_map(asset: Dictionary, frame_idx: int, layer_id: String) -> Dictionary:
	return _cel_store._resolve_legacy_cel_map(asset, frame_idx, layer_id)

func _find_legacy_cel_root_index(asset: Dictionary, frame_idx: int, layer_id: String) -> int:
	return _cel_store._find_legacy_cel_root_index(asset, frame_idx, layer_id)

func _ensure_cel_content_store(asset: Dictionary) -> void:
	_cel_store._ensure_cel_content_store(asset)

func _get_cel_content_id(asset: Dictionary, frame_idx: int, layer_id: String) -> String:
	return _cel_store._get_cel_content_id(asset, frame_idx, layer_id)

func _set_cel_content_id(asset: Dictionary, frame_idx: int, layer_id: String, content_id: String) -> void:
	_cel_store._set_cel_content_id(asset, frame_idx, layer_id, content_id)

func _create_cel_content(asset: Dictionary, pixels: Dictionary = {}) -> String:
	return _cel_store._create_cel_content(asset, pixels)

func _set_cel_pixels(asset: Dictionary, frame_idx: int, layer_id: String, pixels: Dictionary) -> void:
	_cel_store._set_cel_pixels(asset, frame_idx, layer_id, pixels)

func _prune_cel_contents(asset: Dictionary) -> void:
	_cel_store._prune_cel_contents(asset)

func _resolve_cel_map(asset: Dictionary, frame_idx: int, layer_id: String) -> Dictionary:
	return _cel_store._resolve_cel_map(asset, frame_idx, layer_id)

func _find_frame_index(asset: Dictionary, frame_id: String) -> int:
	return _cel_store.find_frame_index(asset, frame_id)

func is_cel_linked(asset: Dictionary, frame_idx: int, layer_id: String) -> bool:
	return _cel_store.is_cel_linked(asset, frame_idx, layer_id)

func get_shared_cel_frame_indices(asset: Dictionary, frame_idx: int, layer_id: String) -> Array[int]:
	return _cel_store.get_shared_cel_frame_indices(asset, frame_idx, layer_id)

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
	_emit_ui_invalidated(UI_HEADER | UI_FRAME_STRIP | UI_TIMELINE | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)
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
	_emit_ui_invalidated(UI_HEADER | UI_FRAME_STRIP | UI_TIMELINE | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)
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
	_emit_ui_invalidated(UI_HEADER | UI_FRAME_STRIP | UI_TIMELINE | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)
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
	_emit_ui_invalidated(UI_HEADER | UI_FRAME_STRIP | UI_TIMELINE | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)
	return true

# Backward-compatible name for callers from the previous link workflow.
# Unlinking now means Make Unique: preserve the current image and detach it.
func unlink_active_cel() -> bool:
	return make_active_cel_unique()

## Normalizes an asset and all mounted instance overrides at load/import boundaries.
## Do not call this from hot UI query paths.
func _normalize_asset_tree(asset: Dictionary) -> void:
	ensure_frame_layers(asset)
	var slots_variant: Variant = asset.get("placed_slots", [])
	if typeof(slots_variant) != TYPE_ARRAY:
		return
	for slot_variant in slots_variant:
		if typeof(slot_variant) != TYPE_DICTIONARY:
			continue
		var override_variant: Variant = (slot_variant as Dictionary).get("asset_override", {})
		if typeof(override_variant) == TYPE_DICTIONARY and not (override_variant as Dictionary).is_empty():
			_normalize_asset_tree(override_variant)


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
		var blend_mode: String = str(layer_data.get("blend_mode", "normal"))
		if blend_mode not in ["normal", "multiply", "screen", "add"]:
			blend_mode = "normal"
		layer_data["blend_mode"] = blend_mode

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
		var override_variant: Variant = slot_data.get("asset_override", {})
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
	_pixel_undo_active = false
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

## Starts a sparse undo record for a pixel-edit gesture.
## Unlike push_undo(), this stores only pixels that the gesture actually changes.
func push_undo_cel() -> void:
	_pixel_undo_active = false
	var asset: Dictionary = get_active_asset()
	ensure_frame_layers(asset)
	var layer: Dictionary = get_active_layer_dict(asset)
	var layer_id: String = str(layer.get("id", ""))
	var content_id: String = _get_cel_content_id(asset, active_frame_idx, layer_id)
	if content_id.is_empty():
		push_undo()
		return
	asset["frame_idx"] = active_frame_idx
	undo_stack.append({
		"kind": "cel_patch",
		"is_slot": is_editing_slot(),
		"slot_ref": editing_slot.duplicate(true),
		"profile_id": active_profile_id,
		"layer_idx": active_layer_idx,
		"frame_idx": active_frame_idx,
		"selected_placed_id": selected_placed_id,
		"active_tool": active_tool,
		"cel_content_id": content_id,
		"layer_id": layer_id,
		"changes": {},
	})
	if undo_stack.size() > MAX_UNDO:
		undo_stack.remove_at(0)
	redo_stack.clear()
	_pixel_undo_active = true

## Records a pixel's pre-edit value once, even if a stroke crosses it repeatedly.
func record_undo_pixel(pixel_key: String, pixel_map: Dictionary) -> void:
	if not _pixel_undo_active or undo_stack.is_empty():
		return
	var snapshot: Dictionary = undo_stack.back()
	if str(snapshot.get("kind", "")) != "cel_patch":
		return
	var changes: Dictionary = snapshot.get("changes", {})
	if changes.has(pixel_key):
		return
	changes[pixel_key] = pixel_map[pixel_key] if pixel_map.has(pixel_key) else null
	snapshot["changes"] = changes

## Removes an empty pixel record so tapping an unchanged pixel creates no history entry.
func commit_pixel_undo() -> void:
	_pixel_undo_active = false
	if undo_stack.is_empty():
		return
	var snapshot: Dictionary = undo_stack.back()
	if str(snapshot.get("kind", "")) == "cel_patch" and (snapshot.get("changes", {}) as Dictionary).is_empty():
		undo_stack.pop_back()

func has_pending_pixel_undo() -> bool:
	if not _pixel_undo_active or undo_stack.is_empty():
		return false
	var snapshot: Dictionary = undo_stack.back()
	return str(snapshot.get("kind", "")) == "cel_patch" and not (snapshot.get("changes", {}) as Dictionary).is_empty()

func undo() -> bool:
	if undo_stack.is_empty():
		return false
	var snap: Dictionary = undo_stack.pop_back()
	_pixel_undo_active = false
	redo_stack.append(_make_inverse_snapshot(snap))
	_apply_snapshot(snap)
	save_to_disk()
	state_changed.emit()
	return true

func redo() -> bool:
	if redo_stack.is_empty():
		return false
	var snap: Dictionary = redo_stack.pop_back()
	_pixel_undo_active = false
	undo_stack.append(_make_inverse_snapshot(snap))
	_apply_snapshot(snap)
	save_to_disk()
	state_changed.emit()
	return true

func _make_inverse_snapshot(snapshot: Dictionary) -> Dictionary:
	if str(snapshot.get("kind", "")) != "cel_patch":
		return _make_snapshot()
	var inverse: Dictionary = snapshot.duplicate(false)
	inverse["changes"] = {}
	var asset: Dictionary = _get_history_asset(snapshot)
	var contents: Dictionary = asset.get("cel_contents", {})
	var content_id: String = str(snapshot.get("cel_content_id", ""))
	var pixel_map: Dictionary = contents.get(content_id, {})
	if pixel_map.is_empty() and not contents.has(content_id):
		return inverse
	var changes: Dictionary = snapshot.get("changes", {})
	var inverse_changes: Dictionary = {}
	for pixel_key in changes.keys():
		inverse_changes[pixel_key] = pixel_map[pixel_key] if pixel_map.has(pixel_key) else null
	inverse["changes"] = inverse_changes
	return inverse

func _get_history_asset(snapshot: Dictionary) -> Dictionary:
	if bool(snapshot.get("is_slot", false)):
		var ref: Dictionary = snapshot.get("slot_ref", {})
		if str(ref.get("edit_mode", "library")) == "instance":
			var return_profile: String = str(ref.get("return_profile", ""))
			var ship: Dictionary = profiles.get(return_profile, {})
			var placed_slot: Dictionary = get_placed_slot(ship, str(ref.get("placed_id", "")))
			var override_asset: Variant = placed_slot.get("asset_override", {})
			return override_asset if typeof(override_asset) == TYPE_DICTIONARY else {}
		return find_library_item(str(ref.get("slot_type", "")), str(ref.get("item_id", "")))
	return profiles.get(str(snapshot.get("profile_id", "")), {})

func _apply_pixel_patch_snapshot(snapshot: Dictionary) -> void:
	var asset: Dictionary = _get_history_asset(snapshot)
	if asset.is_empty():
		return
	var content_id: String = str(snapshot.get("cel_content_id", ""))
	var contents: Dictionary = asset.get("cel_contents", {})
	if not contents.has(content_id) or typeof(contents[content_id]) != TYPE_DICTIONARY:
		return
	var pixel_map: Dictionary = contents[content_id]
	var changes: Dictionary = snapshot.get("changes", {})
	for pixel_key in changes.keys():
		var previous_value: Variant = changes[pixel_key]
		if previous_value == null:
			pixel_map.erase(pixel_key)
		else:
			pixel_map[pixel_key] = previous_value

	# Preserve the same editor-context restoration behavior as full snapshots.
	if bool(snapshot.get("is_slot", false)):
		editing_slot = (snapshot.get("slot_ref", {}) as Dictionary).duplicate(true)
	else:
		active_profile_id = str(snapshot.get("profile_id", active_profile_id))
		editing_slot = {}
	var restored_asset: Dictionary = get_active_asset()
	if restored_asset.is_empty():
		return
	ensure_frame_layers(restored_asset)
	var restored_layers: Array = restored_asset.get("layers", [])
	active_layer_idx = clampi(int(snapshot.get("layer_idx", 0)), 0, maxi(0, restored_layers.size() - 1))
	var restored_frames: Array = restored_asset.get("frames", [])
	if restored_frames.is_empty():
		return
	active_frame_idx = clampi(int(snapshot.get("frame_idx", restored_asset.get("frame_idx", 0))), 0, restored_frames.size() - 1)
	selected_placed_id = str(snapshot.get("selected_placed_id", ""))
	active_tool = str(snapshot.get("active_tool", active_tool))
	restored_asset["frame_idx"] = active_frame_idx

func _make_snapshot() -> Dictionary:
	var asset: Dictionary = get_active_asset()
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


## Applies a validated history snapshot. Invalid/stale entries are ignored safely.
func _apply_snapshot(snap: Dictionary) -> void:
	if str(snap.get("kind", "")) == "cel_patch":
		_apply_pixel_patch_snapshot(snap)
		return
	var data_variant: Variant = snap.get("data", null)
	if typeof(data_variant) != TYPE_DICTIONARY:
		return
	var data: Dictionary = (data_variant as Dictionary).duplicate(true)
	if data.is_empty() or typeof(data.get("layers", null)) != TYPE_ARRAY or typeof(data.get("frames", null)) != TYPE_ARRAY:
		return
	if bool(snap.get("is_slot", false)):
		var ref_variant: Variant = snap.get("slot_ref", null)
		if typeof(ref_variant) != TYPE_DICTIONARY:
			return
		var ref: Dictionary = ref_variant
		if str(ref.get("edit_mode", "library")) == "instance":
			var return_profile: String = str(ref.get("return_profile", active_profile_id))
			var ship_variant: Variant = profiles.get(return_profile, {})
			if typeof(ship_variant) != TYPE_DICTIONARY:
				return
			var ship: Dictionary = ship_variant
			var placed_slot: Dictionary = get_placed_slot(ship, str(ref.get("placed_id", "")))
			if placed_slot.is_empty():
				return
			# Normalize the detached copy only after its target has been validated.
			_normalize_asset_tree(data)
			placed_slot["asset_override"] = data
		else:
			var slot_type: String = str(ref.get("slot_type", ""))
			var item_id: String = str(ref.get("item_id", ""))
			if find_library_item(slot_type, item_id).is_empty():
				return
			_normalize_asset_tree(data)
			_replace_library_item(slot_type, item_id, data)
		editing_slot = ref.duplicate(true)
	else:
		var profile_id: String = str(snap.get("profile_id", ""))
		if profile_id.is_empty() or not profiles.has(profile_id) or typeof(profiles[profile_id]) != TYPE_DICTIONARY:
			return
		_normalize_asset_tree(data)
		profiles[profile_id] = data
		active_profile_id = profile_id
		editing_slot = {}

	var restored_asset: Dictionary = get_active_asset()
	if restored_asset.is_empty():
		return
	ensure_frame_layers(restored_asset)
	var restored_layers: Array = restored_asset.get("layers", [])
	active_layer_idx = clampi(int(snap.get("layer_idx", 0)), 0, maxi(0, restored_layers.size() - 1))
	var restored_frames: Array = restored_asset.get("frames", [])
	if restored_frames.is_empty():
		return
	active_frame_idx = clampi(int(snap.get("frame_idx", restored_asset.get("frame_idx", 0))), 0, restored_frames.size() - 1)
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
	_emit_ui_invalidated(UI_HEADER | UI_OBJECT_BAR | UI_FRAME_STRIP | UI_TIMELINE | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)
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
	_emit_ui_invalidated(UI_HEADER | UI_CANVAS | UI_PREVIEW)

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
		return override_asset
	return find_library_item(str(placed_slot.get("slot_type", "")), str(placed_slot.get("item_id", "")))

# ---------- COMPOSITING TO GODOT IMAGE ----------
## Public rendering API delegates pixel composition to AssetRenderer.
func make_layer_image(asset: Dictionary, frame_idx: int, layer_id: String) -> Image:
	var frames: Array = asset.get("frames", [])
	if frames.is_empty():
		return _asset_renderer.make_layer_image(asset, {})
	var safe_frame_idx: int = posmod(frame_idx, frames.size())
	return _asset_renderer.make_layer_image(asset, _resolve_cel_map(asset, safe_frame_idx, layer_id))

func _blend_layer_image(target: Image, source: Image, opacity: float, blend_mode: String) -> void:
	_asset_renderer.blend_layer_image(target, source, opacity, blend_mode)

func render_asset_frame_image(asset: Dictionary, frame_idx: int, include_slots: bool = true, slot_z_filter: String = "", exclude_placed_id: String = "") -> Image:
	return _asset_renderer.render_asset_frame_image(asset, frame_idx, include_slots, slot_z_filter, exclude_placed_id)

## Updates changed frame pixels in an existing composite without rebuilding untouched pixels.
func update_asset_frame_pixels(asset: Dictionary, frame_idx: int, target: Image, points: Array) -> void:
	_asset_renderer.update_frame_pixels(asset, frame_idx, target, points)

func _blit_placed_slots(target: Image, asset: Dictionary, frame_idx: int, z_order: String, exclude_placed_id: String = "") -> void:
	_asset_renderer.blit_placed_slots(target, asset, frame_idx, z_order, exclude_placed_id)

func _blend_clipped(dst: Image, src: Image, ox: int, oy: int, dw: int, dh: int) -> void:
	_asset_renderer.blend_clipped(dst, src, ox, oy, dw, dh)

func get_gun_muzzles(asset: Dictionary) -> Array:
	return _asset_renderer.get_gun_muzzles(asset)

func render_spritesheet_image(asset: Dictionary, scale_mult: int = 1) -> Image:
	return _asset_renderer.render_spritesheet_image(asset, scale_mult)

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
	_emit_ui_invalidated(UI_HEADER | UI_FRAME_STRIP | UI_TIMELINE | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)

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
	_emit_ui_invalidated(UI_HEADER | UI_FRAME_STRIP | UI_TIMELINE | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)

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
	_emit_ui_invalidated(UI_HEADER | UI_FRAME_STRIP | UI_TIMELINE | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)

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
	_emit_ui_invalidated(UI_HEADER | UI_FRAME_STRIP | UI_TIMELINE | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)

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
	_emit_ui_invalidated(UI_HEADER | UI_FRAME_STRIP | UI_TIMELINE | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)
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
	_emit_ui_invalidated(UI_HEADER | UI_FRAME_STRIP_PIXELS | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)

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
	_emit_ui_invalidated(UI_HEADER | UI_FRAME_STRIP_PIXELS | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)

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
	_emit_ui_invalidated(UI_HEADER | UI_FRAME_STRIP | UI_TIMELINE | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)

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
	_emit_ui_invalidated(UI_HEADER | UI_FRAME_STRIP | UI_TIMELINE | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)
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
	_emit_ui_invalidated(UI_HEADER | UI_FRAME_STRIP | UI_TIMELINE | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)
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
	_emit_ui_invalidated(UI_HEADER | UI_FRAME_STRIP | UI_TIMELINE | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)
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
	_emit_ui_invalidated(UI_HEADER | UI_FRAME_STRIP | UI_TIMELINE | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)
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
	_emit_ui_invalidated(UI_HEADER | UI_TIMELINE | UI_INSPECTOR)

func rename_profile(pid: String, new_name: String) -> void:
	if not profiles.has(pid):
		return
	var trimmed: String = new_name.strip_edges()
	if trimmed.is_empty():
		return
	(profiles[pid] as Dictionary)["name"] = trimmed
	save_to_disk()
	_emit_ui_invalidated(UI_HEADER)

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
	_emit_ui_invalidated(UI_HEADER | UI_OBJECT_BAR | UI_FRAME_STRIP | UI_TIMELINE | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)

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
	_emit_ui_invalidated(UI_HEADER | UI_OBJECT_BAR | UI_FRAME_STRIP | UI_TIMELINE | UI_INSPECTOR | UI_CANVAS | UI_PREVIEW)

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

## Compatibility wrappers preserve the existing import API while isolating format conversion.
func _legacy_item_id(old_id: String) -> String:
	return _project_migrator._legacy_item_id(old_id)

func _migrate_v3_asset(source: Dictionary, slot_type: String = "") -> Dictionary:
	return _project_migrator._migrate_v3_asset(source, slot_type)

func _migrate_v3_radial_action_id(action: String) -> String:
	return _project_migrator._migrate_v3_radial_action_id(action)

func _migrate_v3_radial_config(source: Variant) -> Dictionary:
	return _project_migrator._migrate_v3_radial_config(source)

func _migrate_v3_bundle(source: Dictionary) -> Dictionary:
	return _project_migrator._migrate_v3_bundle(source)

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
		# A v3 asset has legacy frame-local pixel maps and link edges, not the
		# current cel-content store. Do not reuse the destination asset's store:
		# ensure_frame_layers() must rebuild shared content from the imported graph.
		migrated_dest.erase("cel_contents")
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
## Persistence compatibility methods delegate disk operations to ProjectPersistence.
func set_save_scheduler(scheduler: Callable) -> void:
	_project_persistence.set_save_scheduler(scheduler)

func save_to_disk() -> void:
	_project_persistence.save_to_disk()

func flush_save_to_disk() -> void:
	_project_persistence.flush_save_to_disk()

func load_from_disk() -> void:
	_project_persistence.load_from_disk()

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
		_pixel_undo_active = false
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

	var persisted_id_counter: Variant = d.get("id_counter", _id_counter)
	if typeof(persisted_id_counter) == TYPE_INT or typeof(persisted_id_counter) == TYPE_FLOAT:
		_id_counter = maxi(_id_counter, int(persisted_id_counter))
	for profile_variant in profiles.values():
		if typeof(profile_variant) == TYPE_DICTIONARY:
			_normalize_asset_tree(profile_variant)
	for slot_type in libraries.keys():
		var items_variant: Variant = libraries[slot_type]
		if typeof(items_variant) != TYPE_ARRAY:
			continue
		for item_variant in items_variant:
			if typeof(item_variant) == TYPE_DICTIONARY:
				_normalize_asset_tree(item_variant)
	for template_variant in custom_templates:
		if typeof(template_variant) == TYPE_DICTIONARY:
			_normalize_asset_tree(template_variant)
	_advance_id_counter_from_value(profiles)
	_advance_id_counter_from_value(libraries)
	_advance_id_counter_from_value(custom_templates)
	_restore_active_frame_index()
