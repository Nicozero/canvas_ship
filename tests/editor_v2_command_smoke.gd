extends SceneTree
## Verifies stroke transaction atomicity, grouping, undo/redo, and bounded history.
## Run: godot --headless --path . --script res://tests/editor_v2_command_smoke.gd

const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const PixelStrokeCommandScript = preload("res://editor_v2/commands/pixel_stroke_command.gd")
const CommandHistoryScript = preload("res://editor_v2/commands/command_history.gd")

var passed: int = 0
var failed: int = 0

func _initialize() -> void:
	_test_stroke_is_one_reversible_transaction()
	_test_failed_command_is_atomic()
	_test_redo_branch_is_discarded()
	_test_history_limit()
	print("Editor v2 command smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _make_document() -> Variant:
	var dto: Dictionary = {
		"format": "dankyanz.editor_v2.asset.v1",
		"id": "asset_command_test",
		"name": "Command Test",
		"width": 16,
		"height": 16,
		"fps": 8,
		"layers": [{"id": "layer_hull", "name": "Hull", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}],
		"frames": [
			{"id": "frame_a", "duration_ticks": 1, "cels": {"layer_hull": "cel_shared"}},
			{"id": "frame_b", "duration_ticks": 1, "cels": {"layer_hull": "cel_shared"}}
		],
		"cel_contents": {"cel_shared": {"1,1": "#222222"}},
		"placed_slots": []
	}
	var document: Variant = AssetDocumentScript.new()
	if not document.load_dto(dto):
		return null
	return document


func _make_stroke(changes: Array) -> Variant:
	var command: Variant = PixelStrokeCommandScript.new()
	if not command.configure(changes):
		return null
	return command


func _test_stroke_is_one_reversible_transaction() -> void:
	var document: Variant = _make_document()
	var history: Variant = CommandHistoryScript.new()
	var command: Variant = _make_stroke([
		{"frame_index": 0, "layer_id": "layer_hull", "x": 1, "y": 1, "color": "#ff0000"},
		{"frame_index": 0, "layer_id": "layer_hull", "x": 2, "y": 2, "color": "#00ff00"},
		{"frame_index": 0, "layer_id": "layer_hull", "x": 1, "y": 1, "color": "#0000ff"}
	])
	_expect(command != null, "multi-pixel stroke command configures")
	if command == null:
		return
	_expect(command.get_change_count() == 2, "repeated pixel writes coalesce within one stroke")
	_expect(history.execute(command, document), "stroke executes as one command")
	_expect(history.get_history_size() == 1 and history.get_undo_count() == 1, "whole stroke creates exactly one undo entry")
	_expect(document.get_pixel(0, "layer_hull", 1, 1) == "#0000ff", "last write to a repeated coordinate wins")
	_expect(document.get_pixel(1, "layer_hull", 1, 1) == "#0000ff", "shared exposure observes the same cel edit")
	_expect(history.undo(document), "whole stroke undoes in one operation")
	_expect(document.get_pixel(0, "layer_hull", 1, 1) == "#222222", "undo restores original pixel")
	_expect(document.get_pixel(0, "layer_hull", 2, 2) == "", "undo removes newly drawn pixel")
	_expect(history.redo(document), "whole stroke redoes in one operation")
	_expect(document.get_pixel(0, "layer_hull", 1, 1) == "#0000ff", "redo reapplies final stroke color")
	_expect(document.get_pixel(0, "layer_hull", 2, 2) == "#00ff00", "redo reapplies every stroke pixel")


func _test_failed_command_is_atomic() -> void:
	var document: Variant = _make_document()
	var history: Variant = CommandHistoryScript.new()
	var command: Variant = _make_stroke([
		{"frame_index": 0, "layer_id": "layer_hull", "x": 1, "y": 1, "color": "#ff0000"},
		{"frame_index": 99, "layer_id": "layer_hull", "x": 2, "y": 2, "color": "#00ff00"}
	])
	_expect(command != null, "invalid-target stroke still parses as a command")
	_expect(not history.execute(command, document), "stroke with an invalid target is rejected")
	_expect(document.get_pixel(0, "layer_hull", 1, 1) == "#222222", "failed stroke leaves earlier pixels untouched")
	_expect(history.get_history_size() == 0 and not history.can_undo(), "failed stroke creates no history entry")


func _test_redo_branch_is_discarded() -> void:
	var document: Variant = _make_document()
	var history: Variant = CommandHistoryScript.new()
	var first: Variant = _make_stroke([
		{"frame_index": 0, "layer_id": "layer_hull", "x": 3, "y": 3, "color": "#aa0000"}
	])
	var second: Variant = _make_stroke([
		{"frame_index": 0, "layer_id": "layer_hull", "x": 4, "y": 4, "color": "#00aa00"}
	])
	_expect(history.execute(first, document), "first command executes")
	_expect(history.undo(document), "first command undoes")
	_expect(history.execute(second, document), "new command executes after undo")
	_expect(not history.can_redo(), "new edit discards the stale redo branch")
	_expect(history.get_history_size() == 1 and history.get_undo_count() == 1, "history cursor matches the new branch")


func _test_history_limit() -> void:
	var document: Variant = _make_document()
	var history: Variant = CommandHistoryScript.new()
	history.set_max_entries(2)
	for index in range(3):
		var command: Variant = _make_stroke([
			{"frame_index": 0, "layer_id": "layer_hull", "x": 5 + index, "y": 5, "color": "#%02x0000" % (index + 1)}
		])
		_expect(history.execute(command, document), "bounded history accepts command %d" % (index + 1))
	_expect(history.get_history_size() == 2 and history.get_undo_count() == 2, "oldest command is trimmed at the configured limit")
	_expect(history.undo(document), "newest retained command undoes")
	_expect(history.undo(document), "second retained command undoes")
	_expect(not history.can_undo(), "trimmed command is no longer undoable")
	_expect(document.get_pixel(0, "layer_hull", 5, 5) == "#010000", "trimming history does not roll back the already-applied oldest edit")


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
