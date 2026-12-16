extends Node3D
# Boss pattern framework. Subclasses register patterns and implement their
# telegraph/execute steps; the state machine, stagger window and weak-point
# flow live here so future bosses only add patterns.

signal telegraph_started(id: String)
signal pattern_executed(id: String)
signal staggered
signal weakpoint_closed
signal hp_changed(hp: int, max_hp: int)
signal died

enum BState { IDLE_WAIT, TELEGRAPH, EXECUTE, RECOVER, STAGGERED, DEAD }

var game_state = null
var arena = null
var player = null
var rule = null

var state: int = BState.IDLE_WAIT
var state_t := 0.0
var current_pattern := ""
var last_pattern := ""
var hp := 3
var max_hp := 3
var weakpoint_open := false
var fast := false
var hold_idle := false

const WAIT_TIME := 1.1
const RECOVER_TIME := 0.55
const STAGGER_TIME := 3.0
const TELEGRAPH_TIME := 0.95

var time_factor := 1.0


func setup(p_game_state, p_arena, p_player, p_rule) -> void:
	game_state = p_game_state
	arena = p_arena
	player = p_player
	rule = p_rule
	max_hp = rule.weakpoint_hits_to_win()
	hp = max_hp


func set_fast() -> void:
	fast = true
	time_factor = 0.2


func dur(base: float) -> float:
	return base * time_factor


func _physics_process(delta: float) -> void:
	if game_state and not game_state.is_battle():
		return
	if state != BState.DEAD:
		_weakpoint_scan(delta)
	match state:
		BState.IDLE_WAIT:
			if hold_idle:
				state_t = 999.0
			state_t -= delta
			if state_t <= 0.0:
				_begin_next_pattern()
		BState.TELEGRAPH:
			state_t -= delta
			_telegraph_tick(delta)
			if state_t <= 0.0:
				state = BState.EXECUTE
				state_t = 0.0
				_execute_pattern()
		BState.EXECUTE:
			state_t -= delta
			_execute_tick(delta)
			if state_t <= 0.0:
				state = BState.RECOVER
				state_t = dur(RECOVER_TIME)
		BState.RECOVER:
			state_t -= delta
			if state_t <= 0.0:
				state = BState.IDLE_WAIT
				state_t = dur(WAIT_TIME)
		BState.STAGGERED:
			state_t -= delta
			_staggered_tick(delta)
			if state_t <= 0.0:
				weakpoint_open = false
				weakpoint_closed.emit()
				_on_weakpoint_closed()
				state = BState.IDLE_WAIT
				state_t = dur(WAIT_TIME)
		BState.DEAD:
			pass


func _begin_next_pattern() -> void:
	current_pattern = _pick_pattern()
	last_pattern = current_pattern
	state = BState.TELEGRAPH
	state_t = dur(TELEGRAPH_TIME)
	telegraph_started.emit(current_pattern)
	_start_telegraph(current_pattern)


func _pick_pattern() -> String:
	return ""


func _start_telegraph(_id: String) -> void:
	pass


func _telegraph_tick(_delta: float) -> void:
	pass


func _execute_pattern() -> void:
	pass


func _execute_tick(_delta: float) -> void:
	pass


func _weakpoint_scan(_delta: float) -> void:
	pass


func _staggered_tick(_delta: float) -> void:
	pass


func _on_weakpoint_closed() -> void:
	pass


# --- weak point flow -------------------------------------------------------

func debris_hit_weakpoint(debris) -> void:
	if state == BState.DEAD or state == BState.STAGGERED:
		return
	debris.absorb()
	weakpoint_open = true
	state = BState.STAGGERED
	state_t = dur(STAGGER_TIME)
	_on_staggered()
	staggered.emit()


func take_player_hit(player_pos: Vector3) -> bool:
	if state != BState.STAGGERED or not weakpoint_open:
		return false
	if _weakpoint_world_pos().distance_to(Vector3(player_pos.x, _weakpoint_world_pos().y, player_pos.z)) > 2.5:
		return false
	hp -= 1
	hp_changed.emit(hp, max_hp)
	_on_took_hit()
	if hp <= 0:
		state = BState.DEAD
		weakpoint_open = false
		_die()
		died.emit()
	return true


func _weakpoint_world_pos() -> Vector3:
	return global_position + Vector3(0, 1.7, 0)


func _on_staggered() -> void:
	pass


func _on_took_hit() -> void:
	pass


func _die() -> void:
	pass
