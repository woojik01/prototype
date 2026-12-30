extends SceneTree

const PlanetDataScript = preload("res://scripts/planet_data.gd")
const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")
const ResourceNodeScript = preload("res://scripts/resource_node.gd")
const MiningControllerScript = preload("res://scripts/mining_controller.gd")
const AstronautScript = preload("res://scripts/astronaut.gd")

var _failures: Array[String] = []
var _game_state: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_game_state = root.get_node("GameState")
	_game_state.auto_change_scenes = false
	_test_catalog_and_nodes()
	_test_mining_progress()
	_test_nearest_and_state()
	_test_reset()
	if _failures.is_empty():
		print("M3 mining tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _test_catalog_and_nodes() -> void:
	_check(InputMap.has_action("mine"), "mine input action")
	for planet_data in _game_state.planets:
		_check(planet_data.resource_id == ResourceCatalogScript.for_planet_kind(planet_data.kind), "%s resource id" % planet_data.id)
		_check(not planet_data.resource_display_name.is_empty(), "%s resource name" % planet_data.id)
		var angles: Array = planet_data.node_angles
		var repeated: Array = planet_data.node_angles
		_check(angles.size() == planet_data.node_count, "%s node count" % planet_data.id)
		_check(angles == repeated, "%s stable node angles" % planet_data.id)
		var sorted := angles.duplicate()
		sorted.sort()
		for i in sorted.size():
			var gap := fposmod(float(sorted[(i + 1) % sorted.size()]) - float(sorted[i]), TAU)
			_check(gap + 0.0001 >= planet_data.node_min_gap(angles.size()), "%s minimum node gap" % planet_data.id)
		var node := ResourceNodeScript.new()
		node.setup(planet_data, 0, angles[0], {"remaining": 3})
		_check(node.node_id == "%s:0" % planet_data.id, "%s stable node id" % planet_data.id)
		_check(absf(wrapf(node.rotation - (node.angle + PI * 0.5), -PI, PI)) < 0.001, "%s node surface orientation" % planet_data.id)
		_check(node.get_top_position().distance_to(node.position + Vector2.from_angle(node.angle) * 58.0) < 0.01, "%s node outward tip" % planet_data.id)
		node.free()


func _make_astronaut(planet_data: PlanetData, angle: float) -> Astronaut:
	var astronaut := AstronautScript.new()
	astronaut.center = Vector2.ZERO
	astronaut.surface_radius = planet_data.surface_radius
	astronaut.height_query = Callable(planet_data, "height_at")
	astronaut.gravity = Tuning.BASE_GRAVITY * planet_data.gravity_scale
	astronaut.set_polar_state(angle)
	return astronaut


func _test_mining_progress() -> void:
	_game_state.reset_resource_progress()
	var planet_data: PlanetData = _game_state.planets[0]
	var angle: float = ResourceNodeScript.generate_angles(planet_data.terrain_seed)[0]
	var state: Dictionary = _game_state.get_resource_node_state(planet_data.id, 0)
	var node := ResourceNodeScript.new()
	node.setup(planet_data, 0, angle, state)
	var astronaut := _make_astronaut(planet_data, angle)
	var controller := MiningControllerScript.new()
	controller.setup(astronaut, [node])
	controller.set_enabled(true)
	var old_fuel: float = _game_state.fuel
	for i in 4:
		controller.update_mining(0.1, 1.0, 0.0, false, true)
	_check(absf(controller.progress - 0.4) < 0.001, "partial hold progress")
	controller.update_mining(0.2, 0.0, 0.0, false, true)
	_check(absf(controller.progress - 0.4) < 0.001 and not controller.mining_active, "release preserves progress")
	controller.update_mining(0.1, 0.0, 1.0, false, true)
	_check(absf(controller.progress - 0.4) < 0.001, "released progress survives movement in range")
	controller.update_mining(0.5, 1.0, 0.0, false, true)
	_check(_game_state.get_resource_count(node.resource_id) == 1, "one resource per hold")
	_check(node.remaining == 2, "node remaining after first resource")
	_check(absf(controller.progress) < 0.001, "progress resets after resource")
	var restored := ResourceNodeScript.new()
	restored.setup(planet_data, 0, angle, state)
	_check(restored.remaining == 2, "partial node state survives reload")
	restored.free()
	controller.update_mining(0.3, 1.0, 0.0, false, true)
	controller.update_mining(0.1, 1.0, 1.0, false, true)
	_check(absf(controller.progress) < 0.001 and not controller.mining_active, "movement cancels mining")
	controller.update_mining(0.3, 1.0, 0.0, false, true)
	controller.update_mining(0.1, 1.0, 0.0, true, true)
	_check(absf(controller.progress) < 0.001 and not controller.mining_active, "jump cancels mining")
	controller.update_mining(0.3, 1.0, 0.0, false, true)
	controller.update_mining(0.1, 1.0, 0.0, false, false)
	_check(absf(controller.progress) < 0.001 and not controller.mining_active, "airborne cancels mining")
	controller.update_mining(0.3, 1.0, 0.0, false, true)
	var saved_position := astronaut.position
	astronaut.position += Vector2(1000, 0)
	controller.update_mining(0.1, 1.0, 0.0, false, true)
	_check(absf(controller.progress) < 0.001 and controller.current_node == null, "leaving range resets progress")
	astronaut.position = saved_position
	for resource_index in 2:
		for step in 9:
			controller.update_mining(0.1, 1.0, 0.0, false, true)
	_check(_game_state.get_resource_count(planet_data.resource_id) == 3, "three resources per node")
	_check(node.remaining == 0 and node.is_depleted(), "node depleted after three resources")
	_check(controller.current_node == null, "depleted node has no target")
	var depleted := ResourceNodeScript.new()
	depleted.setup(planet_data, 0, angle, state)
	_check(depleted.is_depleted(), "depleted node survives reload")
	depleted.free()
	var count_after_depletion: int = _game_state.get_resource_count(planet_data.resource_id)
	for step in 12:
		controller.update_mining(0.1, 1.0, 0.0, false, true)
	_check(_game_state.get_resource_count(planet_data.resource_id) == count_after_depletion, "depleted node cannot be mined")
	_check(_game_state.fuel == old_fuel, "mining does not consume fuel")
	controller.cancel()
	controller.free()
	astronaut.free()
	node.free()


func _test_nearest_and_state() -> void:
	_game_state.reset_resource_progress()
	var planet_data: PlanetData = _game_state.planets[1]
	var angles: Array = ResourceNodeScript.generate_angles(planet_data.terrain_seed)
	var first := ResourceNodeScript.new()
	var second := ResourceNodeScript.new()
	first.setup(planet_data, 0, angles[0], _game_state.get_resource_node_state(planet_data.id, 0))
	second.setup(planet_data, 1, angles[1], _game_state.get_resource_node_state(planet_data.id, 1))
	var astronaut := _make_astronaut(planet_data, angles[0])
	astronaut.position = first.position + Vector2(10, 0)
	second.position = first.position + Vector2(100, 0)
	# R11: 희귀 자원은 드릴 II부터. 이 테스트는 "가장 가까운 노드 선택"만 보므로
	# 등급 제한에 걸리지 않도록 드릴을 II로 올려 둔다(등급 제한 자체는 equipment_runner가 검증).
	_game_state.equipment.set_level(Equipment.TRACK_DRILL, 2)
	var controller := MiningControllerScript.new()
	controller.setup(astronaut, [second, first])
	controller.set_enabled(true)
	controller.update_mining(0.01, 0.0, 0.0, false, true)
	_check(controller.current_node == first, "nearest node selected")
	_check(first.highlighted and not second.highlighted, "only nearest node highlighted")
	controller.cancel()
	controller.free()
	astronaut.free()
	first.free()
	second.free()
	_game_state.gain_resource(ResourceCatalogScript.ICE, 2)
	_game_state.gain_resource(ResourceCatalogScript.METHANE, 1)
	_check(_game_state.get_resource_count(ResourceCatalogScript.ICE) == 2, "ice count separate")
	_check(_game_state.get_resource_count(ResourceCatalogScript.METHANE) == 1, "methane count separate")
	_check(_game_state.get_resource_count(ResourceCatalogScript.IRON_ORE) == 0, "iron count separate")


func _test_reset() -> void:
	_game_state.set_resource_node_remaining("kerban", 0, 1)
	_game_state.reset_progress()
	for resource_id in ResourceCatalogScript.IDS:
		_check(_game_state.get_resource_count(resource_id) == 0, "reset resource count %s" % resource_id)
	for planet_data in _game_state.planets:
		for i in ResourceNodeScript.NODE_COUNT:
			_check(_game_state.get_resource_node_state(planet_data.id, i)["remaining"] == 3, "reset node %s:%d" % [planet_data.id, i])


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
