extends Control
## Animated pixel-art title backdrop for the DANKYANZ main menu.
## Kept independent from the menu controls so the title screen can be redesigned later.

const SHIP_ROWS: PackedStringArray = [
	"....C....",
	"...CBC...",
	"..CBBBC..",
	".CBBBBBC.",
	"BBBBBBBBB",
	".BBWWBBB.",
	"..BBBBB..",
	"...BBB...",
	"..O...O..",
	"..O...O..",
]

const TITLE_GLYPHS := {
	"D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
	"A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
	"N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
	"K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
	"Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
	"Z": ["11111", "00001", "00010", "00100", "01000", "10000", "11111"],
}

const STAR_COLOR := Color("#8ba8d8")
const SHIP_COLORS := {
	"C": Color("#67e8f9"),
	"B": Color("#2563eb"),
	"W": Color("#e0f2fe"),
	"O": Color("#fb923c"),
}

var _rng := RandomNumberGenerator.new()
var _stars: Array[Dictionary] = []
var _time: float = 0.0
var _ship_position := Vector2.ZERO
var _ship_target := Vector2.ZERO
var _follow_pointer: bool = true
var _starfield_enabled: bool = true
var _pointer_seen: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.randomize()
	for index in range(54):
		_stars.append({
			"position": Vector2(_rng.randf(), _rng.randf()),
			"speed": _rng.randf_range(0.025, 0.11),
			"size": 2.0 if _rng.randf() < 0.18 else 1.0,
			"alpha": _rng.randf_range(0.25, 0.85),
		})
	_ship_position = Vector2(size.x * 0.5, size.y * 0.43)
	_ship_target = _ship_position
	resized.connect(_on_resized)


func _on_resized() -> void:
	if not _pointer_seen:
		_ship_target = Vector2(size.x * 0.5, size.y * 0.43)


func set_starfield_enabled(enabled: bool) -> void:
	_starfield_enabled = enabled
	queue_redraw()


func set_ship_follow_enabled(enabled: bool) -> void:
	_follow_pointer = enabled
	if not enabled:
		_ship_target = Vector2(size.x * 0.5, size.y * 0.43)


func _input(event: InputEvent) -> void:
	if not _follow_pointer:
		return
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		_ship_target = motion.position
		_pointer_seen = true
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		_ship_target = (event as InputEventScreenTouch).position
		_pointer_seen = true
	elif event is InputEventScreenDrag:
		_ship_target = (event as InputEventScreenDrag).position
		_pointer_seen = true


func _process(delta: float) -> void:
	_time += delta
	if _follow_pointer and not _pointer_seen:
		_ship_target = Vector2(size.x * 0.5 + sin(_time * 0.55) * size.x * 0.08, size.y * 0.43)
	elif not _follow_pointer:
		_ship_target = Vector2(size.x * 0.5 + sin(_time * 0.55) * size.x * 0.08, size.y * 0.43)
	_ship_target.x = clampf(_ship_target.x, 44.0, maxf(44.0, size.x - 44.0))
	_ship_target.y = clampf(_ship_target.y, size.y * 0.16, size.y * 0.64)
	_ship_position = _ship_position.lerp(_ship_target, 1.0 - exp(-delta * 3.8))

	if _starfield_enabled:
		for star in _stars:
			var star_position: Vector2 = star["position"]
			star_position.y += float(star["speed"]) * delta
			if star_position.y > 1.0:
				star_position.y = -0.02
				star_position.x = _rng.randf()
			star["position"] = star_position
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#070b16"))
	_draw_nebula()
	_draw_pixel_title()
	if _starfield_enabled:
		for star in _stars:
			var star_position: Vector2 = star["position"]
			var star_size: float = float(star["size"])
			var star_color := STAR_COLOR
			star_color.a = float(star["alpha"])
			draw_rect(
				Rect2(star_position * size, Vector2.ONE * star_size),
				star_color
			)
	_draw_horizon()
	_draw_ship()


func _draw_pixel_title() -> void:
	var title_text: String = "DANKYANZ"
	var pixel_size: float = clampf(size.x / 118.0, 3.0, 6.0)
	pixel_size *= 1.0 + sin(_time * 1.4) * 0.018
	var glyph_width: float = pixel_size * 5.0
	var glyph_gap: float = pixel_size
	var title_char_count: int = title_text.length()
	var total_width: float = glyph_width * float(title_char_count) + glyph_gap * float(title_char_count - 1)
	var origin := Vector2((size.x - total_width) * 0.5, size.y * 0.135)
	for char_index in range(title_text.length()):
		var character: String = title_text.substr(char_index, 1)
		var glyph_rows: Array = TITLE_GLYPHS[character]
		var glyph_origin: Vector2 = origin + Vector2(float(char_index) * (glyph_width + glyph_gap), 0.0)
		for row_index in range(glyph_rows.size()):
			var row: String = str(glyph_rows[row_index])
			for column_index in range(row.length()):
				if row.substr(column_index, 1) != "1":
					continue
				var pixel_offset := Vector2(float(column_index), float(row_index)) * pixel_size
				var pixel_position: Vector2 = glyph_origin + pixel_offset
				var pixel_rect := Rect2(pixel_position, Vector2.ONE * pixel_size)
				draw_rect(
					Rect2(pixel_position + Vector2(2.0, 2.0), Vector2.ONE * pixel_size),
					Color("#06466c")
				)
				var pixel_color := Color("#e0faff") if char_index % 3 == 0 else Color("#67e8f9")
				draw_rect(pixel_rect, pixel_color)
	draw_line(
		Vector2(origin.x, origin.y + pixel_size * 8.5),
		Vector2(origin.x + total_width, origin.y + pixel_size * 8.5),
		Color(0.12, 0.78, 1.0, 0.45),
		1.0
	)


func _draw_nebula() -> void:
	var center := Vector2(size.x * 0.5, size.y * 0.39)
	draw_circle(center, minf(size.x, size.y) * 0.28, Color(0.02, 0.18, 0.34, 0.10))
	draw_circle(
		center + Vector2(size.x * 0.17, size.y * 0.08),
		minf(size.x, size.y) * 0.18,
		Color(0.22, 0.04, 0.34, 0.07)
	)


func _draw_horizon() -> void:
	var horizon_y: float = size.y * 0.68
	for line_index in range(5):
		var y: float = horizon_y + float(line_index * line_index * 5)
		draw_line(Vector2(0.0, y), Vector2(size.x, y), Color(0.08, 0.35, 0.52, 0.12), 1.0)
	for line_index in range(-5, 6):
		var x: float = size.x * 0.5 + float(line_index) * size.x * 0.11
		draw_line(
			Vector2(size.x * 0.5, horizon_y),
			Vector2(x, size.y),
			Color(0.08, 0.35, 0.52, 0.10),
			1.0
		)


func _draw_ship() -> void:
	var pixel_size: float = clampf(size.x / 112.0, 3.0, 7.0)
	var ship_size := Vector2(9.0 * pixel_size, 10.0 * pixel_size)
	var origin := (_ship_position - ship_size * 0.5).round()
	var flicker: float = 0.72 + absf(sin(_time * 17.0)) * 0.28
	draw_rect(
		Rect2(
			origin + Vector2(pixel_size * 2.0, ship_size.y - pixel_size),
			Vector2(pixel_size * 5.0, pixel_size * 2.0)
		),
		Color(1.0, 0.36, 0.12, flicker)
	)
	for row_index in range(SHIP_ROWS.size()):
		var row: String = SHIP_ROWS[row_index]
		for column_index in range(row.length()):
			var pixel: String = row.substr(column_index, 1)
			if pixel == ".":
				continue
			var pixel_color: Color = SHIP_COLORS[pixel]
			draw_rect(
				Rect2(
					origin + Vector2(float(column_index), float(row_index)) * pixel_size,
					Vector2.ONE * pixel_size
				),
				pixel_color
			)
	draw_rect(
		Rect2(
			origin + Vector2(pixel_size * 4.0, ship_size.y + pixel_size * 2.0),
			Vector2(pixel_size, pixel_size * 3.0)
		),
		Color(0.12, 0.82, 1.0, 0.28 + flicker * 0.32)
	)
