extends SceneTree

var failed: int = 0

func _initialize() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	if packed == null:
		push_error("Playtest smoke: main scene failed to load.")
		quit(1)
		return

	var main: Node = packed.instantiate()
	root.add_child(main)
	await process_frame

	var overlay: Node = main.get("playtest") as Node
	if overlay == null:
		failed += 1
		push_error("Playtest smoke: main scene did not create its playtest overlay.")
	else:
		overlay.call("open_playtest")
		for _i in range(60):
			await process_frame
		if not bool(overlay.get("_running")):
			failed += 1
			push_error("Playtest smoke: overlay did not enter the running state.")
		else:
			# Exercise the mode cycle and HUD update path before closing.
			overlay.call("_cycle_mode")
			overlay.call("_on_toggle_auto")
			overlay.call("_on_toggle_hitboxes")
			overlay.call("close_playtest")

	main.queue_free()
	await process_frame
	print("Playtest smoke: %d failed" % failed)
	quit(1 if failed > 0 else 0)
