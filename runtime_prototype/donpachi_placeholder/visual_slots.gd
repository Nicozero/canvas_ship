extends RefCounted
class_name DonPachiPlaceholderVisualSlots
## Generates original, disposable pixel-art stand-ins. No reference-game assets.

static func make_player() -> Texture2D:
	return _texture([
		".......W........",
		"......WWW.......",
		"......BWB.......",
		".....BBGBB......",
		"....BBGGGBB.....",
		"...BBGGGGGBB....",
		"..BBGGGGGGGBB...",
		"..BBGGGGGGGBB...",
		"...BBGGGGGBB....",
		"....BBGGGBB.....",
		".....BBGBB......",
		"......BWB.......",
		"......BWB.......",
		".....BWWWB......",
		"....BB...BB.....",
		"...BB.....BB....",
	], {
		"W": Color(0.92, 0.98, 1.0, 1.0),
		"B": Color(0.16, 0.72, 0.94, 1.0),
		"G": Color(0.16, 0.30, 0.72, 1.0)
	})

static func make_enemy() -> Texture2D:
	return _texture([
		"....RRRR....",
		"..RRRWWRRR..",
		".RRRWWWWRRR.",
		"RRRROOOWRRRR",
		"RRROOOOOORRR",
		".RROOOOOORR.",
		"..RROOOORR..",
		"...RRRRRR...",
		"..RR....RR..",
		".RR......RR.",
	], {
		"R": Color(0.92, 0.22, 0.20, 1.0),
		"W": Color(1.0, 0.88, 0.68, 1.0),
		"O": Color(0.98, 0.58, 0.18, 1.0)
	})

static func make_player_bullet() -> Texture2D:
	return _texture([
		"..W..",
		".WWW.",
		".BCB.",
		".BCB.",
		".BCB.",
		".BCB.",
		".WWW.",
	], {
		"W": Color(1.0, 1.0, 0.92, 1.0),
		"B": Color(0.22, 0.86, 1.0, 1.0),
		"C": Color(0.68, 0.98, 1.0, 1.0)
	})

static func make_enemy_bullet() -> Texture2D:
	return _texture([
		".OO.",
		"ORRO",
		"ORRO",
		".OO.",
	], {
		"O": Color(1.0, 0.52, 0.12, 1.0),
		"R": Color(1.0, 0.88, 0.34, 1.0)
	})

static func _texture(rows: Array[String], palette: Dictionary) -> Texture2D:
	var height: int = rows.size()
	var width: int = rows[0].length()
	var image: Image = Image.create(width, height, false, Image.FORMAT_RGBA8)
	for y: int in range(height):
		var row: String = rows[y]
		for x: int in range(width):
			var symbol: String = row.substr(x, 1)
			if symbol == ".":
				continue
			var pixel_color: Color = palette.get(symbol, Color.TRANSPARENT)
			image.set_pixel(x, y, pixel_color)
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	return texture
