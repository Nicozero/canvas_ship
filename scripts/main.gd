func _scroll_timeline_to_selection() -> void:
	if _timeline_scroll == null:
		return
	# When editing a mounted component, keep its exposure row visible rather
	# than returning early on the ship's active layer cel.
	if not state.selected_placed_id.is_empty():
		for component_data in _timeline_component_buttons:
			if str(component_data.get("placed_id", "")) == state.selected_placed_id and int(component_data.get("frame", -1)) == state.active_frame_idx:
				_timeline_scroll.call_deferred("ensure_control_visible", component_data["button"])
				return
	for cell_data in _timeline_cell_buttons:
		if int(cell_data.get("frame", -1)) == state.active_frame_idx and int(cell_data.get("layer", -1)) == state.active_layer_idx:
			_timeline_scroll.call_deferred("ensure_control_visible", cell_data["button"])
			return
