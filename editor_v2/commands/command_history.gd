extends RefCounted
## Bounded command history. Cursor points to the number of commands currently applied.

var max_entries: int = 100
var _commands: Array[RefCounted] = []
## Each command retains the document it mutates; history may span a profile asset and its project graph.
var _command_targets: Array[RefCounted] = []
var _cursor: int = 0

func execute(command: RefCounted, document: RefCounted) -> bool:
	if command == null or document == null:
		return false
	if not bool(command.call("apply", document)):
		return false
	# A new edit after undo invalidates only the redo branch.
	while _commands.size() > _cursor:
		_commands.pop_back()
		_command_targets.pop_back()
	_commands.append(command)
	_command_targets.append(document)
	_cursor += 1
	_trim_oldest()
	return true

func undo(document: RefCounted = null) -> bool:
	if _cursor <= 0:
		return false
	var command: RefCounted = _commands[_cursor - 1]
	var target: RefCounted = _command_targets[_cursor - 1]
	if target == null or not is_instance_valid(target):
		target = document
	if target == null:
		return false
	if not bool(command.call("undo", target)):
		return false
	_cursor -= 1
	return true

func redo(document: RefCounted = null) -> bool:
	if _cursor >= _commands.size():
		return false
	var command: RefCounted = _commands[_cursor]
	var target: RefCounted = _command_targets[_cursor]
	if target == null or not is_instance_valid(target):
		target = document
	if target == null:
		return false
	if not bool(command.call("apply", target)):
		return false
	_cursor += 1
	return true

func can_undo() -> bool:
	return _cursor > 0

func can_redo() -> bool:
	return _cursor < _commands.size()

func get_undo_count() -> int:
	return _cursor

func get_redo_count() -> int:
	return _commands.size() - _cursor

func get_history_size() -> int:
	return _commands.size()


func get_undo_command() -> RefCounted:
	if _cursor <= 0:
		return null
	return _commands[_cursor - 1]


func get_redo_command() -> RefCounted:
	if _cursor >= _commands.size():
		return null
	return _commands[_cursor]

func clear() -> void:
	_commands.clear()
	_command_targets.clear()
	_cursor = 0

func set_max_entries(value: int) -> void:
	max_entries = maxi(1, value)
	_trim_oldest()

func _trim_oldest() -> void:
	while _commands.size() > max_entries:
		_commands.pop_front()
		_command_targets.pop_front()
		_cursor = maxi(0, _cursor - 1)
