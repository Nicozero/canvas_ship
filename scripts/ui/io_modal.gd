extends CanvasLayer
## In-game asset I/O: JSON import/export and PNG/spritesheet export only.

const ThemeFactory = preload("res://scripts/core/theme_factory.gd")

signal data_imported(msg: String)

const EXPORT_DIR := "user://exports"

var state: RefCounted = null
var _overlay: ColorRect
var _tab_btns: Dictionary = {}
var _body: VBoxContainer
var _status_lbl: Label
var _tab: String = "export"
var _png_scale: int = 4
var _png_scale_buttons: Dictionary = {}

func _ready() -> void:
	layer = 93
	_overlay = ColorRect.new()
	_overlay.color = Color(0.02, 0.04, 0.08, 0.80)
	_overlay.visible = false
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)

	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	_overlay.add_child(margin)

	var panel: PanelContainer = PanelContainer.new()
	ThemeFactory.style_panel(panel, ThemeFactory.BG_PANEL, ThemeFactory.BORDER_BRIGHT, 14, 12, 12)
	margin.add_child(panel)

	var vb: VBoxContainer = VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	var hdr: HBoxContainer = HBoxContainer.new()
	var title: Label = ThemeFactory.make_label("Export / Import", 17, ThemeFactory.ACCENT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var close_b: Button = Button.new()
	close_b.text = "✕"
	close_b.custom_minimum_size = Vector2(44, 40)
	ThemeFactory.style_button(close_b, false, ThemeFactory.DANGER, 16)
	close_b.pressed.connect(close_modal)
	hdr.add_child(title)
	hdr.add_child(close_b)
	vb.add_child(hdr)

	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	for spec in [["export", "JSON"], ["import", "Import"], ["png", "PNG/Sheet"]]:
		var tid: String = str(spec[0])
		var tb: Button = Button.new()
		tb.text = str(spec[1])
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 40)
		tb.pressed.connect(_set_tab.bind(tid))
		tabs.add_child(tb)
		_tab_btns[tid] = tb
	vb.add_child(tabs)

	_body = VBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	vb.add_child(_body)

	_status_lbl = ThemeFactory.make_label("", 13, ThemeFactory.SUCCESS)
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_status_lbl)

func _ensure_export_dir() -> bool:
	var export_path: String = ProjectSettings.globalize_path(EXPORT_DIR)
	var err: Error = DirAccess.make_dir_recursive_absolute(export_path)
	if err != OK:
		_status_lbl.text = "Cannot create export folder (%s)." % error_string(err)
		return false
	return true

func setup(studio_state: RefCounted) -> void:
	state = studio_state

func open_modal(initial_tab: String = "export") -> void:
	_tab = initial_tab
	_status_lbl.text = ""
	_overlay.visible = true
	if state == null:
		_status_lbl.text = "Asset editor is not ready."
		return
	_rebuild()

func close_modal() -> void:
	_overlay.visible = false

func _set_tab(t: String) -> void:
	_tab = t
	_status_lbl.text = ""
	_rebuild()

func _rebuild() -> void:
	_png_scale_buttons.clear()
	for k in _tab_btns.keys():
		ThemeFactory.style_button(_tab_btns[k], k == _tab, ThemeFactory.ACCENT, 13, 6, 4)
	for c in _body.get_children():
		c.queue_free()

	if state == null:
		_body.add_child(ThemeFactory.make_label("Asset editor is not ready.", 13, ThemeFactory.DANGER))
		return
	var asset: Dictionary = state.get_active_asset()
	if asset.is_empty():
		_body.add_child(ThemeFactory.make_label("No active asset is available.", 13, ThemeFactory.DANGER))
		return
	if _tab == "export":
		var te: TextEdit = TextEdit.new()
		te.size_flags_vertical = Control.SIZE_EXPAND_FILL
		te.editable = false
		te.text = state.export_asset_json(asset)
		te.add_theme_font_size_override("font_size", 12)
		_body.add_child(te)

		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var copy_a: Button = Button.new()
		copy_a.text = "Copy Asset"
		copy_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		copy_a.custom_minimum_size = Vector2(0, 42)
		ThemeFactory.style_button(copy_a, true, ThemeFactory.ACCENT, 13)
		copy_a.pressed.connect(func() -> void:
			if not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
				_status_lbl.text = "Clipboard is not available on this platform."
				return
			DisplayServer.clipboard_set(te.text)
			_status_lbl.text = "Copied active asset JSON to clipboard."
		)
		var copy_b: Button = Button.new()
		copy_b.text = "Copy Bundle"
		copy_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		copy_b.custom_minimum_size = Vector2(0, 42)
		ThemeFactory.style_button(copy_b, false, ThemeFactory.WARN, 13)
		copy_b.pressed.connect(func() -> void:
			if not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
				_status_lbl.text = "Clipboard is not available on this platform."
				return
			var bj: String = state.export_bundle_json()
			te.text = bj
			DisplayServer.clipboard_set(bj)
			_status_lbl.text = "Copied full project bundle JSON to clipboard."
		)
		var save_f: Button = Button.new()
		save_f.text = "Save File"
		save_f.custom_minimum_size = Vector2(88, 42)
		ThemeFactory.style_button(save_f, false, ThemeFactory.SUCCESS, 13)
		save_f.pressed.connect(func() -> void:
			if not _ensure_export_dir():
				return
			var fname: String = "%s/%s.json" % [EXPORT_DIR, str(asset.get("name", "asset")).to_snake_case()]
			var f: FileAccess = FileAccess.open(fname, FileAccess.WRITE)
			if f != null:
				f.store_string(te.text)
				var write_error: Error = f.get_error()
				f.close()
				if write_error == OK:
					_status_lbl.text = "Saved to %s" % fname
				else:
					_status_lbl.text = "JSON export failed (%s)." % error_string(write_error)
			else:
				_status_lbl.text = "Could not write JSON file (%s)." % error_string(FileAccess.get_open_error())
		)
		row.add_child(copy_a)
		row.add_child(copy_b)
		row.add_child(save_f)
		_body.add_child(row)

	elif _tab == "import":
		var te_in: TextEdit = TextEdit.new()
		te_in.size_flags_vertical = Control.SIZE_EXPAND_FILL
		te_in.placeholder_text = "Paste starforge.asset.v2, bundle.v2, or legacy v1 JSON here..."
		te_in.add_theme_font_size_override("font_size", 12)
		_body.add_child(te_in)

		var row2: HBoxContainer = HBoxContainer.new()
		row2.add_theme_constant_override("separation", 6)
		var paste_b: Button = Button.new()
		paste_b.text = "Paste Clipboard"
		paste_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		paste_b.custom_minimum_size = Vector2(0, 42)
		ThemeFactory.style_button(paste_b, false, ThemeFactory.ACCENT, 13)
		paste_b.pressed.connect(func() -> void:
			if not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
				_status_lbl.text = "Clipboard is not available on this platform."
				return
			te_in.text = DisplayServer.clipboard_get()
		)
		var apply_b: Button = Button.new()
		apply_b.text = "Import JSON"
		apply_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		apply_b.custom_minimum_size = Vector2(0, 42)
		ThemeFactory.style_button(apply_b, true, ThemeFactory.SUCCESS, 13)
		apply_b.pressed.connect(func() -> void:
			if te_in.text.strip_edges().is_empty():
				_status_lbl.text = "Paste or enter JSON before importing."
				return
			var res: String = state.import_json_text(te_in.text)
			_status_lbl.text = res
			if not res.begins_with("ERROR"):
				data_imported.emit(res)
				_rebuild()
		)
		row2.add_child(paste_b)
		row2.add_child(apply_b)
		_body.add_child(row2)

	elif _tab == "png":
		var sc_row: HBoxContainer = HBoxContainer.new()
		sc_row.add_theme_constant_override("separation", 6)
		sc_row.add_child(ThemeFactory.make_label("Export Scale:", 14, ThemeFactory.TEXT_DIM))
		for s in [1, 2, 4, 8]:
			var sb: Button = Button.new()
			sb.text = "%dx" % s
			sb.custom_minimum_size = Vector2(54, 40)
			ThemeFactory.style_button(sb, _png_scale == s, ThemeFactory.ACCENT, 14)
			_png_scale_buttons[s] = sb
			sb.pressed.connect(func() -> void:
				_png_scale = s
				for scale_value in _png_scale_buttons.keys():
					ThemeFactory.style_button(_png_scale_buttons[scale_value], int(scale_value) == _png_scale, ThemeFactory.ACCENT, 14)
				_status_lbl.text = "Export scale: %dx" % _png_scale
			)
			sc_row.add_child(sb)
		_body.add_child(sc_row)

		var preview: TextureRect = TextureRect.new()
		preview.custom_minimum_size = Vector2(0, 140)
		preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
		preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var sheet_prev: Image = state.render_spritesheet_image(asset, 1)
		if sheet_prev != null and not sheet_prev.is_empty():
			preview.texture = ImageTexture.create_from_image(sheet_prev)
		else:
			_status_lbl.text = "Could not render a spritesheet preview."
		_body.add_child(preview)

		var btn_row: HBoxContainer = HBoxContainer.new()
		btn_row.add_theme_constant_override("separation", 8)
		var f_png: Button = Button.new()
		f_png.text = "Save Frame PNG"
		f_png.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		f_png.custom_minimum_size = Vector2(0, 44)
		ThemeFactory.style_button(f_png, false, ThemeFactory.ACCENT, 13)
		f_png.pressed.connect(func() -> void:
			if not _ensure_export_dir():
				return
			var img: Image = state.render_asset_frame_image(asset, int(state.active_frame_idx), true)
			if img == null or img.is_empty():
				_status_lbl.text = "Could not render the active frame."
				return
			if _png_scale > 1:
				img.resize(img.get_width() * _png_scale, img.get_height() * _png_scale, Image.INTERPOLATE_NEAREST)
			var path: String = "%s/%s_f%d_%dx.png" % [EXPORT_DIR, str(asset.get("name", "asset")).to_snake_case(), int(state.active_frame_idx) + 1, _png_scale]
			var save_err: Error = img.save_png(path)
			if save_err == OK:
				_status_lbl.text = "Saved %s (%dx%d)" % [path, img.get_width(), img.get_height()]
			else:
				_status_lbl.text = "Frame PNG export failed (%s)." % error_string(save_err)
		)
		var s_png: Button = Button.new()
		s_png.text = "Save Spritesheet PNG"
		s_png.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s_png.custom_minimum_size = Vector2(0, 44)
		ThemeFactory.style_button(s_png, true, ThemeFactory.SUCCESS, 13)
		s_png.pressed.connect(func() -> void:
			if not _ensure_export_dir():
				return
			var sheet: Image = state.render_spritesheet_image(asset, _png_scale)
			if sheet == null or sheet.is_empty():
				_status_lbl.text = "Could not render the spritesheet."
				return
			var path2: String = "%s/%s_sheet_%dx.png" % [EXPORT_DIR, str(asset.get("name", "asset")).to_snake_case(), _png_scale]
			var save_err: Error = sheet.save_png(path2)
			if save_err == OK:
				_status_lbl.text = "Saved %s (%dx%d)" % [path2, sheet.get_width(), sheet.get_height()]
			else:
				_status_lbl.text = "Spritesheet export failed (%s)." % error_string(save_err)
		)

		var meta_btn: Button = Button.new()
		meta_btn.text = "Save Timing JSON"
		meta_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meta_btn.custom_minimum_size = Vector2(0, 44)
		ThemeFactory.style_button(meta_btn, false, ThemeFactory.WARN, 12)
		meta_btn.tooltip_text = "Export frame durations and linked-cel source references beside the spritesheet"
		meta_btn.pressed.connect(func() -> void:
			if not _ensure_export_dir():
				return
			var fps: float = maxf(1.0, float(asset.get("fps", 8)))
			var frame_metadata: Array[Dictionary] = []
			var frames: Array = asset.get("frames", [])
			var layers: Array = asset.get("layers", [])
			for frame_index in range(frames.size()):
				var frame_data: Dictionary = frames[frame_index]
				var ticks: int = state.get_frame_exposure_ticks(frame_data)
				var linked_cels: Array[Dictionary] = []
				var frame_links: Dictionary = frame_data.get("links", {})
				for layer_data_variant in layers:
					var layer_data: Dictionary = layer_data_variant
					var layer_id: String = str(layer_data.get("id", ""))
					if not frame_links.has(layer_id):
						continue
					var source_index: int = state._find_frame_index(asset, str(frame_links[layer_id]))
					if source_index >= 0:
						linked_cels.append({
							"layer": str(layer_data.get("name", layer_id)),
							"source_frame": source_index + 1
						})
				frame_metadata.append({
						"frame": frame_index + 1,
						"duration_ticks": ticks,
						"duration_seconds": float(ticks) / fps,
						"linked_cels": linked_cels
					})
			var metadata: Dictionary = {
				"format": "starforge.animation.v1",
				"name": str(asset.get("name", "asset")),
				"width": int(asset.get("width", 32)),
				"height": int(asset.get("height", 32)),
				"fps": fps,
				"frame_count": frames.size(),
				"frames": frame_metadata
			}
			var path3: String = "%s/%s_animation.json" % [EXPORT_DIR, str(asset.get("name", "asset")).to_snake_case()]
			var file: FileAccess = FileAccess.open(path3, FileAccess.WRITE)
			if file == null:
				_status_lbl.text = "Could not write animation metadata (%s)." % error_string(FileAccess.get_open_error())
				return
			file.store_string(JSON.stringify(metadata, "\t"))
			var metadata_error: Error = file.get_error()
			file.close()
			if metadata_error == OK:
				_status_lbl.text = "Saved animation timing and linked-cel metadata: %s" % path3
			else:
				_status_lbl.text = "Animation metadata export failed (%s)." % error_string(metadata_error)
		)
		btn_row.add_child(f_png)
		btn_row.add_child(s_png)
		_body.add_child(btn_row)
		var meta_row: HBoxContainer = HBoxContainer.new()
		meta_row.add_child(meta_btn)
		_body.add_child(meta_row)

