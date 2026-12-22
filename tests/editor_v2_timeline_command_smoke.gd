extends SceneTree
## Verifies reversible frame timeline operations and shared-cel identity.
## Run: godot --headless --path . --script res://tests/editor_v2_timeline_command_smoke.gd

const AssetDocumentScript = preload("res://editor_v2/domain/asset_document.gd")
const CommandHistoryScript = preload("res://editor_v2/commands/command_history.gd")
const InsertFrameCommandScript = preload("res://editor_v2/commands/insert_blank_frame_command.gd")
const DeleteFrameCommandScript = preload("res://editor_v2/commands/delete_frame_command.gd")
const ReorderFrameCommandScript = preload("res://editor_v2/commands/reorder_frame_command.gd")
const SetFrameDurationCommandScript = preload("res://editor_v2/commands/set_frame_duration_command.gd")
const MakeCelUniqueCommandScript = preload("res://editor_v2/commands/make_cel_unique_command.gd")
const ProjectRepositoryScript = preload("res://editor_v2/services/project_repository.gd")

const SAVE_PATH: String = "user://editor_v2_timeline_command_smoke.json"

var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	_cleanup_save()
	_test_insert_and_delete_frame()
	_test_reorder_and_duration()
	_test_make_unique_is_reversible()
	_test_timeline_roundtrip()
	_cleanup_save()
	print("Editor v2 timeline command smoke: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _make_document() -> RefCounted:
	var dto: Dictionary = {
		"format": "dankyanz.editor_v2.asset.v1",
		"id": "asset_timeline_test",
		"name": "Timeline Test",
		"width": 16,
		"height": 16,
		"fps": 8,
		"frame_idx": 1,
		"layers": [
			{"id": "layer_hull", "name": "Hull", "visible": true, "locked": false, "opacity": 1.0, "blend_mode": "normal"}
		],
		"frames": [
			{"id": "frame_a", "duration_ticks": 2, "cels": {"layer_hull": "cel_shared"}},
			{"id": "frame_b", "duration_ticks": 3, "cels": {"layer_hull": "cel_shared"}}
		],
		"cel_contents": {"cel_shared": {"1,1": "#22d3ee"}},
		"placed_slots": []
	}
	var document: RefCounted = AssetDocumentScript.new()
	if not bool(document.call("load_dto", dto)):
		return null
	return document


func _test_insert_and_delete_frame() -> void:
	var document: RefCounted = _make_document()
	var history: RefCounted = CommandHistoryScript.new()
	var insert_command: RefCounted = InsertFrameCommandScript.new()
	var configured: bool = bool(insert_command.call(
		"configure",
		1,
		"frame_c",
		4,
		{"layer_hull": "cel_c"}
	))
	_expect(configured, "blank-frame command accepts stable frame and cel IDs")
	_expect(bool(history.call("execute", insert_command, document)), "blank frame inserts")
	_expect(int(document.get("frames").size()) == 3, "insert creates one timeline column")
	_expect(str(document.call("find_frame_index", "frame_c")) == "1", "insert uses the requested position")
	_expect(str(document.call("get_cel_content_id", 1, "layer_hull")) == "cel_c", "insert assigns the supplied cel ID")
	_expect(str(document.call("get_pixel", 1, "layer_hull", 1, 1)).is_empty(), "new exposure starts with an empty cel")
	_expect((document.call("validate") as Array).is_empty(), "inserted frame preserves document invariants")

	_expect(bool(history.call("undo", document)), "blank-frame insertion undoes")
	_expect(int(document.get("frames").size()) == 2, "undo removes the inserted frame")
	_expect(not (document.get("cel_contents") as Dictionary).has("cel_c"), "undo prunes the new orphan cel payload")
	_expect(bool(history.call("redo", document)), "blank-frame insertion redoes")
	_expect(int(document.call("find_frame_index", "frame_c")) == 1, "redo restores the same stable frame ID")
	_expect(str(document.call("get_cel_content_id", 1, "layer_hull")) == "cel_c", "redo restores the same cel ID")

	var delete_command: RefCounted = DeleteFrameCommandScript.new()
	_expect(bool(delete_command.call("configure", "frame_c")), "delete command configures by stable frame ID")
	_expect(bool(history.call("execute", delete_command, document)), "inserted frame deletes")
	_expect(int(document.get("frames").size()) == 2, "delete removes one frame")
	_expect(not (document.get("cel_contents") as Dictionary).has("cel_c"), "delete prunes content no longer referenced")
	_expect(bool(history.call("undo", document)), "frame deletion undoes")
	_expect(int(document.call("find_frame_index", "frame_c")) == 1, "delete undo restores the original position")
	_expect((document.get("cel_contents") as Dictionary).has("cel_c"), "delete undo restores the removed cel payload")
	_expect((document.call("validate") as Array).is_empty(), "delete undo preserves graph invariants")
	_expect(bool(history.call("redo", document)), "frame deletion redoes")


func _test_reorder_and_duration() -> void:
	var document: RefCounted = _make_document()
	var history: RefCounted = CommandHistoryScript.new()
	var reorder_command: RefCounted = ReorderFrameCommandScript.new()
	_expect(bool(reorder_command.call("configure", "frame_b", 0)), "reorder command configures by stable ID")
	_expect(bool(history.call("execute", reorder_command, document)), "frame reorder executes")
	_expect(str(document.call("find_frame_index", "frame_b")) == "0", "reorder changes frame position")
	_expect(int(document.get("frame_idx")) == 0, "reorder keeps the selected frame identity")
	_expect(str(document.call("get_cel_content_id", 0, "layer_hull")) == "cel_shared", "reorder preserves cel references")
	_expect(bool(history.call("undo", document)), "frame reorder undoes")
	_expect(int(document.call("find_frame_index", "frame_b")) == 1, "reorder undo restores original order")
	_expect(int(document.get("frame_idx")) == 1, "reorder undo restores selected frame identity")
	_expect(bool(history.call("redo", document)), "frame reorder redoes")

	var duration_command: RefCounted = SetFrameDurationCommandScript.new()
	_expect(bool(duration_command.call("configure", "frame_a", 7)), "duration command accepts an in-range duration")
	_expect(bool(history.call("execute", duration_command, document)), "duration change executes")
	var frame_a_index: int = int(document.call("find_frame_index", "frame_a"))
	var frames: Array = document.get("frames")
	_expect(int((frames[frame_a_index] as RefCounted).get("duration_ticks")) == 7, "duration updates the addressed stable frame")
	_expect(bool(history.call("undo", document)), "duration change undoes")
	frames = document.get("frames")
	_expect(int((frames[int(document.call("find_frame_index", "frame_a"))] as RefCounted).get("duration_ticks")) == 2, "duration undo restores the exact prior value")
	_expect(bool(history.call("redo", document)), "duration change redoes")
	var invalid_duration: RefCounted = SetFrameDurationCommandScript.new()
	_expect(not bool(invalid_duration.call("configure", "frame_a", 25)), "duration above the domain limit is rejected")
	_expect((document.call("validate") as Array).is_empty(), "reorder and duration preserve document invariants")


func _test_make_unique_is_reversible() -> void:
	var document: RefCounted = _make_document()
	var history: RefCounted = CommandHistoryScript.new()
	var command: RefCounted = MakeCelUniqueCommandScript.new()
	_expect(bool(command.call("configure", "frame_b", "layer_hull", "cel_unique")), "Make Unique command configures")
	_expect(bool(history.call("execute", command, document)), "Make Unique executes")
	_expect(str(document.call("get_cel_content_id", 0, "layer_hull")) == "cel_shared", "source exposure keeps its shared ID")
	_expect(str(document.call("get_cel_content_id", 1, "layer_hull")) == "cel_unique", "selected exposure gets a unique ID")
	_expect(str(document.call("get_pixel", 1, "layer_hull", 1, 1)) == "#22d3ee", "Make Unique preserves the pixel payload")
	_expect(bool(document.call("set_pixel", 1, "layer_hull", 1, 1, "#ff00ff")), "unique exposure accepts an independent edit")
	_expect(str(document.call("get_pixel", 0, "layer_hull", 1, 1)) == "#22d3ee", "editing unique content leaves the source unchanged")
	_expect(bool(history.call("undo", document)), "Make Unique undoes")
	_expect(str(document.call("get_cel_content_id", 1, "layer_hull")) == "cel_shared", "undo reconnects the original shared reference")
	_expect(not (document.get("cel_contents") as Dictionary).has("cel_unique"), "undo prunes the detached payload")
	_expect(bool(history.call("redo", document)), "Make Unique redoes")
	_expect(str(document.call("get_cel_content_id", 1, "layer_hull")) == "cel_unique", "redo restores the same unique content ID")
	_expect(str(document.call("get_pixel", 1, "layer_hull", 1, 1)) == "#22d3ee", "redo copies the original shared payload again")
	_expect((document.call("validate") as Array).is_empty(), "Make Unique undo/redo preserves graph invariants")


func _test_timeline_roundtrip() -> void:
	var document: RefCounted = _make_document()
	var history: RefCounted = CommandHistoryScript.new()
	var command: RefCounted = ReorderFrameCommandScript.new()
	_expect(bool(command.call("configure", "frame_b", 0)), "round-trip reorder configures")
	_expect(bool(history.call("execute", command, document)), "round-trip reorder executes")
	var repository: RefCounted = ProjectRepositoryScript.new()
	var save_result: Dictionary = repository.call("save_document", SAVE_PATH, document)
	_expect(bool(save_result.get("ok", false)), "timeline document saves")
	var load_result: Dictionary = repository.call("load_document", SAVE_PATH)
	_expect(bool(load_result.get("ok", false)), "timeline document reloads")
	if bool(load_result.get("ok", false)):
		var restored: RefCounted = load_result.get("document") as RefCounted
		_expect(int(restored.get("frames").size()) == 2, "round-trip preserves frame count")
		_expect(int(restored.call("find_frame_index", "frame_b")) == 0, "round-trip preserves reordered stable IDs")
		_expect(
			str(restored.call("get_cel_content_id", 0, "layer_hull")) == str(restored.call("get_cel_content_id", 1, "layer_hull")),
			"round-trip preserves shared-cel references"
		)
		_expect((restored.call("validate") as Array).is_empty(), "reloaded timeline satisfies graph invariants")


func _cleanup_save() -> void:
	for path in [SAVE_PATH, SAVE_PATH + ".tmp", SAVE_PATH + ".bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _expect(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)
