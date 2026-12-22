extends SceneTree
## Verifies four-connected fill, shared-cel propagation, atomic undo/redo, and Make Unique isolation.
## Run: godot --headless --path . --script res://tests/editor_v2_fill_command_smoke.gd

const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const PixelFillCommandScript = preload("res://editor_v2/commands/pixel_fill_command.gd")
const CommandHistoryScript = preload("res://editor_v2/commands/command_history.gd")

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	_verify_shared_and_independent_fill()
	print("Editor v2 fill command smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _verify_shared_and_independent_fill() -> void:
	var document: RefCounted = _make_document()
	var history: RefCounted = CommandHistoryScript.new()
	var fill: RefCounted = PixelFillCommandScript.new()
	_expect(bool(fill.call("configure", 0, "layer_hull", 0, 0, "#00ff00")), "fill command accepts a valid start and color")
	_expect(bool(history.call("execute", fill, document)), "fill command executes")
	_expect(fill.call("get_change_count") == 4, "four-connected region contains exactly four pixels")
	for frame_index in [0, 1]:
		for pixel in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			_expect(document.call("get_pixel", frame_index, "layer_hull", pixel.x, pixel.y) == "#00ff00", "fill updates shared exposure pixel")
		_expect(document.call("get_pixel", frame_index, "layer_hull", 2, 2) == "#ff0000", "diagonal-only neighbor is not part of four-connected fill")
	_expect(document.call("get_cel_content_id", 0, "layer_hull") == "cel_shared", "fill does not detach first exposure")
	_expect(document.call("get_cel_content_id", 1, "layer_hull") == "cel_shared", "fill does not detach linked exposure")

	_expect(bool(history.call("undo", document)), "fill undo succeeds")
	_expect(document.call("get_pixel", 0, "layer_hull", 0, 0) == "#ff0000", "undo restores source color")
	_expect(document.call("get_pixel", 1, "layer_hull", 1, 1) == "#ff0000", "undo restores shared exposure content")
	_expect(bool(history.call("redo", document)), "fill redo succeeds")
	_expect(document.call("get_pixel", 0, "layer_hull", 1, 1) == "#00ff00", "redo restores filled region")

	_expect(bool(history.call("undo", document)), "fill can be undone before Make Unique")
	_expect(bool(document.call("make_cel_unique", 0, "layer_hull", "cel_unique")), "selected exposure can be made unique")
	var isolated_fill: RefCounted = PixelFillCommandScript.new()
	_expect(bool(isolated_fill.call("configure", 0, "layer_hull", 0, 0, "#0000ff")), "isolated fill command configures")
	_expect(bool(isolated_fill.call("apply", document)), "isolated fill executes")
	_expect(document.call("get_pixel", 0, "layer_hull", 0, 0) == "#0000ff", "selected exposure receives fill")
	_expect(document.call("get_pixel", 1, "layer_hull", 0, 0) == "#ff0000", "other exposure remains unchanged after Make Unique")
	_expect(bool(isolated_fill.call("undo", document)), "isolated fill undo succeeds")
	_expect(document.call("get_pixel", 0, "layer_hull", 0, 0) == "#ff0000", "isolated undo restores selected exposure")

	var no_op_fill: RefCounted = PixelFillCommandScript.new()
	_expect(bool(no_op_fill.call("configure", 0, "layer_hull", 0, 0, "#ff0000")), "no-op fill command configures")
	_expect(not bool(no_op_fill.call("apply", document)), "fill matching the source color is a no-op")
	var invalid_fill: RefCounted = PixelFillCommandScript.new()
	_expect(bool(invalid_fill.call("configure", 0, "layer_hull", 99, 99, "#ffffff")), "out-of-range fill command can be rejected at execution")
	_expect(not bool(invalid_fill.call("apply", document)), "out-of-range fill does not mutate the document")
	_expect(document.call("validate").is_empty(), "fill operations preserve document invariants")


func _make_document() -> RefCounted:
	var pixels: Dictionary = {}
	for y in range(8):
		for x in range(8):
			pixels["%d,%d" % [x, y]] = "#111111"
	for point in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 2)]:
		pixels["%d,%d" % [point.x, point.y]] = "#ff0000"
	var dto: Dictionary = {
		"format": "dankyanz.editor_v2.asset.v1",
		"id": "fill_command_smoke",
		"name": "Fill Command Smoke",
		"width": 8,
		"height": 8,
		"fps": 8,
		"layers": [{"id": "layer_hull", "name": "Hull", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}],
		"frames": [
			{"id": "frame_a", "duration_ticks": 1, "cels": {"layer_hull": "cel_shared"}},
			{"id": "frame_b", "duration_ticks": 1, "cels": {"layer_hull": "cel_shared"}}
		],
		"cel_contents": {"cel_shared": pixels},
		"placed_slots": []
	}
	var document: RefCounted = AssetDocumentScript.new()
	if not bool(document.call("load_dto", dto)):
		return null
	return document


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
