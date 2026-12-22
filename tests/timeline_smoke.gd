extends SceneTree

const MainScene = preload("res://scenes/main.tscn")

var failed: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(condition: bool, label: String) -> void:
	if not condition:
		failed += 1
		push_error("FAIL: " + label)

func _run() -> void:
	var main: Control = MainScene.instantiate()
	var startup_state: Dictionary = {"completed": false}
	var startup_callback: Callable = func(_duration_ms: float) -> void:
		startup_state["completed"] = true
	main.connect("startup_completed", startup_callback)
	root.add_child(main)
	for _frame in range(300):
		if bool(startup_state["completed"]):
			break
		await process_frame
	_expect(
		bool(startup_state["completed"]),
		"editor startup completes its staged view initialization"
	)

	var timeline_view: ScrollContainer = main.get("_timeline_view")
	_expect(timeline_view != null, "editor uses the extracted TimelineView module")
	if timeline_view != null and timeline_view.get_child_count() > 0:
		var timeline_rows: VBoxContainer = timeline_view.get_child(0)
		_expect(timeline_rows.get_child_count() >= 2, "TimelineView builds its frame header and layer rows")

	var frame_view: Control = main.get("_frame_strip_view")
	_expect(frame_view != null, "editor uses the extracted FrameStripView module")
	var studio_state: RefCounted = main.get("state")
	var asset: Dictionary = studio_state.get_active_asset()
	var frames: Array = asset.get("frames", [])
	_expect(frames.size() >= 2, "default project exposes multiple animation frames")
	if frames.size() < 2:
		studio_state.add_frame(false)
		await process_frame
		await process_frame
		asset = studio_state.get_active_asset()
		frames = asset.get("frames", [])

	studio_state.active_layer_idx = 0
	studio_state.set_active_frame(0, false)
	var layer: Dictionary = studio_state.get_active_layer_dict(asset)
	var layer_id: String = str(layer.get("id", ""))
	var pixels: Dictionary = studio_state.get_active_pixel_map(asset)
	pixels["2,2"] = "#abcdef"

	studio_state.add_frame(false)
	var shared_frame_index: int = studio_state.active_frame_idx
	_expect(studio_state.link_active_cel_to_frame(0), "timeline fixture links the new frame to the source cel")
	await process_frame
	await process_frame

	var frame_buttons: Array = frame_view.get("frame_buttons")
	var active_marks: Array = frame_view.get("active_marks")
	var panel_styles: Array = frame_view.get("panel_styles")
	var thumbnails: Array = frame_view.get("thumbnails")
	_expect(frame_buttons.size() == frames.size(), "frame strip control count matches the current frame count")
	_expect(active_marks.size() == frame_buttons.size(), "each frame has one active marker")
	_expect(panel_styles.size() == frame_buttons.size(), "each frame has one shared-cel border style")
	_expect(thumbnails.size() == frame_buttons.size(), "each frame has one thumbnail control")

	if panel_styles.size() > shared_frame_index and active_marks.size() > shared_frame_index:
		var source_style: StyleBoxFlat = panel_styles[0] as StyleBoxFlat
		_expect(source_style.border_width_left == 2, "shared cel border marks the other frame")
		_expect((active_marks[shared_frame_index] as Label).visible, "active marker follows the selected frame")

	# Layer/tab selection changes only frame-strip styling; they must not
	# destroy and recreate the frame controls or thumbnail textures.
	var initial_frame_button_id: int = (frame_buttons[0] as Button).get_instance_id()
	var layer_count: int = (asset.get("layers", []) as Array).size()
	if layer_count > 1:
		main.call("_on_timeline_layer_selected", 1)
		await process_frame
		var after_layer_buttons: Array = frame_view.get("frame_buttons")
		var after_layer_styles: Array = frame_view.get("panel_styles")
		_expect((after_layer_buttons[0] as Button).get_instance_id() == initial_frame_button_id, "changing active layer reuses frame-strip controls")
		_expect((after_layer_styles[0] as StyleBoxFlat).border_width_left == 0, "shared-cel border follows the newly selected layer")
		main.call("_on_timeline_layer_selected", 0)
		await process_frame
		var restored_styles: Array = frame_view.get("panel_styles")
		_expect((restored_styles[0] as StyleBoxFlat).border_width_left == 2, "shared-cel border returns when selecting its layer")
	var slots_tab: Button = main.get("_tab_slots_btn")
	slots_tab.emit_signal("pressed")
	await process_frame
	var after_tab_buttons: Array = frame_view.get("frame_buttons")
	var after_tab_styles: Array = frame_view.get("panel_styles")
	_expect((after_tab_buttons[0] as Button).get_instance_id() == initial_frame_button_id, "switching inspector tabs reuses frame-strip controls")
	_expect((after_tab_styles[0] as StyleBoxFlat).border_width_left == 0, "shared-cel border is hidden outside the layers tab")
	var layers_tab: Button = main.get("_tab_layers_btn")
	layers_tab.emit_signal("pressed")
	await process_frame
	var after_return_styles: Array = frame_view.get("panel_styles")
	_expect((after_return_styles[0] as StyleBoxFlat).border_width_left == 2, "shared-cel border returns on the layers tab")

	var inspector_list: VBoxContainer = main.get("_inspector_view")
	var inspector_before_frame_change: int = inspector_list.get_child(0).get_instance_id()
	main.call("_select_frame_for_edit", 0)
	await process_frame
	if inspector_list.get_child_count() > 0:
		_expect(inspector_list.get_child(0).get_instance_id() != inspector_before_frame_change, "inspector refreshes cel status when the active frame changes")
	if active_marks.size() > shared_frame_index and panel_styles.size() > shared_frame_index:
		_expect((active_marks[0] as Label).visible, "active marker moves when selecting another frame")
		_expect(not (active_marks[shared_frame_index] as Label).visible, "previous active marker is hidden")
		var shared_style: StyleBoxFlat = panel_styles[shared_frame_index] as StyleBoxFlat
		_expect(shared_style.border_width_left == 2, "shared-cel border remains correct after frame selection")

	var edited_pixels: Dictionary = studio_state.get_active_pixel_map(asset)
	edited_pixels["3,4"] = "#12ab34"
	var inspector_before_pixels: int = inspector_list.get_child(0).get_instance_id()
	main.call("_on_pixels_modified")
	_expect(inspector_list.get_child(0).get_instance_id() == inspector_before_pixels, "pixel edits do not rebuild the Slots inspector")
	# Pixel artwork thumbnails are intentionally debounced after rapid taps.
	await create_timer(0.16).timeout
	if thumbnails.size() > shared_frame_index:
		var source_texture: Texture2D = (thumbnails[0] as TextureRect).texture
		var shared_texture: Texture2D = (thumbnails[shared_frame_index] as TextureRect).texture
		_expect(source_texture != null and shared_texture != null, "edited and shared frames retain thumbnail textures")
		if source_texture != null and shared_texture != null:
			var source_image: Image = source_texture.get_image()
			var shared_image: Image = shared_texture.get_image()
			_expect(source_image.get_pixel(3, 4).is_equal_approx(Color("#12ab34")), "source thumbnail refreshes after drawing")
			_expect(shared_image.get_pixel(3, 4).is_equal_approx(Color("#12ab34")), "all frames sharing the edited cel refresh after drawing")

	var inspector_after_pixels: int = inspector_list.get_child(0).get_instance_id()
	var radial_tools_signature_before: String = str(main.get("_radial_tools_signature"))
	var radial_palette_signature_before: String = str(main.get("_radial_palette_signature"))
	var frame_buttons_before_symmetry: Array = frame_view.get("frame_buttons")
	var frame_button_id_before_symmetry: int = (frame_buttons_before_symmetry[0] as Button).get_instance_id()
	studio_state.toggle_active_symmetry("x")
	await process_frame
	await process_frame
	_expect(inspector_list.get_child(0).get_instance_id() == inspector_after_pixels, "unrelated symmetry changes do not rebuild the inspector")
	_expect(str(main.get("_radial_tools_signature")) == radial_tools_signature_before, "unrelated changes do not reconfigure the tool radial")
	_expect(str(main.get("_radial_palette_signature")) == radial_palette_signature_before, "unrelated changes do not reconfigure the palette radial")
	var frame_buttons_after_symmetry: Array = frame_view.get("frame_buttons")
	_expect((frame_buttons_after_symmetry[0] as Button).get_instance_id() == frame_button_id_before_symmetry, "unrelated symmetry changes reuse frame-strip controls")

	var inspector_after_symmetry: int = inspector_list.get_child(0).get_instance_id()
	studio_state.set_layer_opacity(layer_id, 0.9)
	await process_frame
	await process_frame
	var frame_buttons_after_opacity: Array = frame_view.get("frame_buttons")
	_expect((frame_buttons_after_opacity[0] as Button).get_instance_id() != frame_button_id_before_symmetry, "render-affecting layer changes rebuild frame thumbnails")
	_expect(inspector_list.get_child(0).get_instance_id() != inspector_after_symmetry, "layer opacity changes rebuild the inspector")

	# Pixel transforms keep the strip controls but refresh cached artwork in every frame.
	var thumbnails_before_shift: Array = frame_view.get("thumbnails")
	studio_state.shift_active_layer(1, 0)
	await process_frame
	await process_frame
	var shifted_image: Image = (thumbnails_before_shift[0] as TextureRect).texture.get_image()
	var shifted_color: Color = shifted_image.get_pixel(4, 4)
	var expected_shifted_color: Color = Color("#12ab34")
	_expect(absf(shifted_color.r - expected_shifted_color.r) < 0.01 and absf(shifted_color.g - expected_shifted_color.g) < 0.01 and absf(shifted_color.b - expected_shifted_color.b) < 0.01 and absf(shifted_color.a - 0.9) < 0.02, "frame strip refreshes pixels after an in-place layer shift")
	var shifted_buttons: Array = frame_view.get("frame_buttons")
	_expect((shifted_buttons[0] as Button).get_instance_id() == (frame_buttons_after_opacity[0] as Button).get_instance_id(), "pixel-only refresh reuses frame-strip controls")

	var inspector_after_opacity: int = inspector_list.get_child(0).get_instance_id()
	studio_state.set_layer_locked(layer_id, true)
	await process_frame
	await process_frame
	_expect(inspector_list.get_child(0).get_instance_id() != inspector_after_opacity, "layer lock changes rebuild the inspector")

	# Mounted component tracks expose resolved component-frame timing and selection.
	var gun_items: Array = studio_state.libraries.get("gun", [])
	if not gun_items.is_empty():
		var gun_item: Dictionary = gun_items[0]
		var placed_slot: Dictionary = studio_state.place_slot_on_active_asset("gun", str(gun_item.get("id", "")))
		placed_slot["animation_mode"] = "reverse"
		placed_slot["frame_offset"] = 1
		studio_state.save_to_disk()
		main.call("_rebuild_timeline")
		await process_frame
		await process_frame
		var component_asset: Dictionary = studio_state.get_placed_slot_asset(asset, placed_slot)
		var component_frames: Array = component_asset.get("frames", [])
		var component_cells: Array = timeline_view.get("_component_buttons")
		_expect(not component_cells.is_empty(), "timeline builds mounted-component frame cells")
		var first_component_cell: Button
		var second_component_cell: Button
		var placed_id: String = str(placed_slot.get("id", ""))
		for component_cell_data in component_cells:
			if str(component_cell_data.get("placed_id", "")) != placed_id:
				continue
			if int(component_cell_data.get("frame", -1)) == 0:
				first_component_cell = component_cell_data["button"]
			elif int(component_cell_data.get("frame", -1)) == 1:
				second_component_cell = component_cell_data["button"]
		if first_component_cell != null and not component_frames.is_empty():
			var expected_component_frame: int = studio_state.get_placed_component_frame_index(placed_slot, 0, component_frames.size())
			_expect(first_component_cell.text == str(expected_component_frame + 1), "component cell displays its resolved component frame")
			_expect(first_component_cell.tooltip_text.is_empty(), "component timeline cell has no tooltip dependency")
		if frames.size() > 1 and second_component_cell != null:
			second_component_cell.emit_signal("pressed")
			await process_frame
			_expect(studio_state.selected_placed_id == placed_id, "component timeline selection selects its mounted instance")
			_expect(studio_state.active_frame_idx == 1, "component timeline cell selects the matching ship frame")
		var slots_tab_for_override: Button = main.get("_tab_slots_btn")
		slots_tab_for_override.emit_signal("pressed")
		await process_frame
		var inspector_before_override: int = (main.get("_inspector_view") as VBoxContainer).get_child(0).get_instance_id()
		var bullet_items: Array = studio_state.libraries.get("bullet", [])
		if not bullet_items.is_empty():
			placed_slot["bullet_override_id"] = str(bullet_items[0].get("id", ""))
			main.call("_rebuild_inspector")
			await process_frame
			var inspector_after_override: int = (main.get("_inspector_view") as VBoxContainer).get_child(0).get_instance_id()
			_expect(inspector_after_override != inspector_before_override, "bullet override changes invalidate the mounted-slot inspector card")

	main.queue_free()
	await process_frame
	print("Timeline workflow smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)
