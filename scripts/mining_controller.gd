class_name MiningController
extends Node

signal resource_collected(node: ResourceNode, resource_id: String)

const HOLD_DURATION := 0.9
const MINING_RANGE := 170.0

var astronaut: Astronaut
var nodes: Array = []
var current_node: ResourceNode
var progress := 0.0
var mining_active := false
var enabled := false


func setup(astronaut_ref: Astronaut, node_list: Array) -> void:
	astronaut = astronaut_ref
	nodes = node_list
	current_node = null
	progress = 0.0
	mining_active = false


func set_enabled(value: bool) -> void:
	enabled = value
	if not enabled:
		cancel()


func cancel() -> void:
	_clear_target(true)


func update_mining(delta: float, input_value: float, move_value: float, jump_pressed: bool, grounded: bool) -> void:
	if not enabled or not grounded:
		_clear_target(true)
		return
	var nearest := _find_nearest_node()
	if nearest != current_node:
		_clear_target(true)
		current_node = nearest
		if current_node != null:
			current_node.set_highlighted(true)
	if current_node == null:
		_set_mining(false)
		return
	if input_value <= 0.001:
		_set_mining(false)
		return
	if absf(move_value) > Tuning.INPUT_DEADZONE or jump_pressed:
		progress = 0.0
		_set_mining(false)
		return
	_set_mining(true)
	progress += delta
	if progress + 0.00001 >= HOLD_DURATION:
		_complete_current_node()


func get_progress_ratio() -> float:
	return clampf(progress / HOLD_DURATION, 0.0, 1.0)


func _find_nearest_node() -> ResourceNode:
	if astronaut == null:
		return null
	var best: ResourceNode = null
	var best_distance := MINING_RANGE
	for node in nodes:
		if not is_instance_valid(node) or node.is_depleted():
			continue
		var distance := astronaut.position.distance_to(node.position)
		if distance <= best_distance:
			best_distance = distance
			best = node
	return best


func _set_mining(value: bool) -> void:
	mining_active = value
	if current_node != null:
		current_node.set_mining(value)
	if astronaut != null:
		if current_node != null:
			astronaut.set_mining_pose(value, current_node.angle, current_node.position)
		else:
			astronaut.set_mining_pose(false, astronaut.theta, astronaut.position)


func _clear_target(reset_progress: bool) -> void:
	if is_instance_valid(current_node):
		current_node.set_highlighted(false)
		current_node.set_mining(false)
	current_node = null
	_set_mining(false)
	if reset_progress:
		progress = 0.0


func _get_game_state():
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.root.get_node_or_null("GameState")


func _complete_current_node() -> void:
	if current_node == null:
		return
	var finished_node := current_node
	var collected_id := finished_node.resource_id
	var left := finished_node.remaining - 1
	finished_node.set_remaining(left)
	var game_state = _get_game_state()
	if game_state != null:
		game_state.set_resource_node_remaining(finished_node.planet_id, finished_node.node_index, left)
		game_state.gain_resource(collected_id, 1, "mining")
	progress = 0.0
	resource_collected.emit(finished_node, collected_id)
	if finished_node.is_depleted():
		_clear_target(true)
	else:
		_set_mining(false)
