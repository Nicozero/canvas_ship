extends SceneTree

func _initialize() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	var editor: Control = packed.instantiate() as Control
	root.add_child(editor)

	var failed: int = 0
	var startup_completed: bool = false
	var startup_duration_ms: float = -1.0
	var startup_callback: Callable = func(duration_ms: float) -> void:
		startup_completed = true
		startup_duration_ms = duration_ms
	editor.connect("startup_completed", startup_callback)

	for _frame in range(16):
		if startup_completed:
			break
		await process_frame

	if not startup_completed:
		failed += 1
		push_error("Editor startup smoke: staged initialization did not complete.")
	if startup_duration_ms < 0.0:
		failed += 1
		push_error("Editor startup smoke: startup duration was not reported.")
	if editor.get("_pixel_canvas") == null:
		failed += 1
		push_error("Editor startup smoke: canvas was not constructed.")
	if editor.get("_frame_strip_view") == null:
		failed += 1
		push_error("Editor startup smoke: frame strip was not constructed.")
	if editor.get("_timeline_view") == null:
		failed += 1
		push_error("Editor startup smoke: timeline was not constructed.")
	if editor.get("_inspector_view") == null:
		failed += 1
		push_error("Editor startup smoke: inspector was not constructed.")

	editor.queue_free()
	await process_frame
	print("Editor startup smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)
