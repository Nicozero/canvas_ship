extends RefCounted
## Owns stable cel-content IDs, legacy exposure migration, sharing queries, and orphan cleanup.
## StudioState remains responsible for editor actions, undo, persistence, and notifications.

var state: RefCounted

func setup(studio_state: RefCounted) -> void:
	state = studio_state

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
			var next_idx: int = find_frame_index(asset, target_id)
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
		var next_idx: int = find_frame_index(asset, str(links[layer_id]))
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
					var content_id: String = state.next_id("cel")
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
				var new_content_id: String = state.next_id("cel")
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
	var content_id: String = state.next_id("cel")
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

func find_frame_index(asset: Dictionary, frame_id: String) -> int:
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
