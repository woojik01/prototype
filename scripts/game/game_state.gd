extends Node

signal state_changed(new_state: int, old_state: int)

enum State { MENU, BATTLE, WIN, LOSE }

static var auto_start := false

var state: int = State.MENU


func _ready() -> void:
	if auto_start:
		auto_start = false
		call_deferred("start_battle")


func start_battle() -> void:
	_set_state(State.BATTLE)


func win() -> void:
	_set_state(State.WIN)


func lose() -> void:
	_set_state(State.LOSE)


func retry() -> void:
	auto_start = true
	get_tree().reload_current_scene()


func is_battle() -> bool:
	return state == State.BATTLE


func _set_state(s: int) -> void:
	if s == state:
		return
	var old := state
	state = s
	state_changed.emit(s, old)
