extends SceneTree

const ResourceNodeScript = preload("res://scripts/resource_node.gd")
const ShipScript = preload("res://scripts/ship.gd")

var _failures: Array[String] = []
var _game_state: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_game_state = root.get_node("GameState")
	_game_state.auto_change_scenes = false
	_game_state.generate_universe(42)
	_game_state.reset_progress()
	await _test_space_systems()
	await _test_landing_transfer("moon")
	await _test_landing_transfer("comet")
	var moon_id := _first_body_id("moon")
	if not moon_id.is_empty():
		await _test_surface_mining(moon_id)
	var comet_id := _first_body_id("comet")
	if not comet_id.is_empty():
		await _test_comet_surface(comet_id)
	if _failures.is_empty():
		print("M5 universe systems tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _test_space_systems() -> void:
	var space = await _spawn_space()
	var star = _find_body_node(space, "star")
	_check(star != null, "star node exists")
	if star != null:
		space.ship.position = star.position
		space.ship.velocity = Vector2(-100, 0)
		space.ship.hull = 100.0
		space._constrain_star()
		_check(space.ship.position.distance_to(star.position) >= star.data.radius + ShipScript.SHIP_RADIUS, "star prevents entry")
		_check(is_equal_approx(space.ship.hull, 100.0), "star causes no hull damage")
		_check(space.hud.star_warning, "star warning")
	var asteroid = _first_node_of_type(space, "asteroid")
	_check(asteroid != null, "asteroid node exists")
	if asteroid != null:
		space.ship.position = asteroid.position + Vector2(asteroid.data.radius + ShipScript.SHIP_RADIUS - 2.0, 0)
		space.ship.velocity = Vector2(-120, 0)
		space.ship.hull = 100.0
		space._collision_invulnerability = 0.0
		space._check_obstacle_collisions()
		_check(space.ship.hull < 100.0, "asteroid collision damage")
		_check(space.ship.velocity.x > 0.0, "asteroid collision bounce")
		var damaged_hull: float = space.ship.hull
		space._check_obstacle_collisions()
		_check(is_equal_approx(space.ship.hull, damaged_hull), "collision invulnerability")
	var derelict = _first_node_of_type(space, "derelict")
	_check(derelict != null, "derelict node exists")
	if derelict != null:
		space.ship.position = derelict.position + Vector2(derelict.data.radius + 30.0, 0)
		space.ship.velocity = Vector2.ZERO
		space.ship.hull = 50.0
		_game_state.hull = 50.0
		_game_state.resource_counts["ice"] = 0
		_game_state.resource_counts["methane"] = 0
		_game_state.resource_counts["iron_ore"] = 0
		space._try_docking()
		_check(_game_state.get_resource_count("ice") == 2 and _game_state.get_resource_count("methane") == 2 and _game_state.get_resource_count("iron_ore") == 2, "docking rewards")
		_check(is_equal_approx(space.ship.hull, 60.0), "docking hull reward")
		_check(derelict.data.reward_claimed, "docking reward state")
		space._try_docking()
		_check(_game_state.get_resource_count("ice") == 2 and is_equal_approx(space.ship.hull, 60.0), "docking reward only once")
	var nebula = _first_node_of_type(space, "nebula")
	if nebula != null:
		space.ship.position = nebula.position
		space._update_environment()
		_check(space._nebula_active and space.hud.nebula_active, "nebula entry state")
		_check(space.hud.notice_text == "성운 진입", "nebula notice")
	space.ship.position = Vector2(700, 0)
	space._current_zone = ""
	space._update_environment()
	_check(space._current_zone == "inner", "zone detection")
	_check(space.hud.notice_text == "안쪽 궤도 구역", "zone notice")
	var comet = _first_node_of_type(space, "comet")
	if comet != null:
		comet.data.velocity = Vector2(10, 0)
		space.ship.position = comet.position + Vector2(100, 0)
		var ship_velocity := Vector2(30, 0)
		var expected: float = (ship_velocity - comet.data.velocity).dot((comet.position - space.ship.position).normalized())
		_check(absf(comet.approach_speed(ship_velocity, space.ship.position) - expected) < 0.001, "comet relative approach speed")
	space.queue_free()
	await process_frame


func _test_landing_transfer(body_type: String) -> void:
	_game_state.reset_progress()
	var space = await _spawn_space()
	var target = _first_node_of_type(space, body_type)
	_check(target != null, "landing target %s" % body_type)
	if target == null:
		space.queue_free()
		await process_frame
		return
	var target_index := -1
	for i in space._planets.size():
		if space._planets[i] == target:
			target_index = i
			break
	_check(target_index >= 0, "landable index %s" % body_type)
	space.ship.position = target.position + Vector2(target.surface_radius_at(0.0) + ShipScript.SHIP_RADIUS, 0)
	space.ship.velocity = Vector2.ZERO
	space.camera.position = space.ship.position
	space.camera.rotation = 0.0
	space.camera.zoom = Vector2.ONE
	space._on_landing(target_index, 0, 0.0)
	for i in 121:
		space._update_transition(1.0 / 60.0)
	_check(space._phase == space.Phase.CHANGING, "landing transition %s" % body_type)
	_check(_game_state.current_planet == target_index, "landing index %s" % body_type)
	var target_id: String = target.data.id
	var target_nodes: int = target.data.node_count
	space.queue_free()
	await process_frame
	var surface = await _spawn_surface(target_id)
	_check(surface.data.id == target_id, "surface body %s" % body_type)
	_check(surface._resource_nodes.size() == target_nodes, "surface node count %s" % body_type)
	surface.queue_free()
	await process_frame


func _test_surface_mining(body_id: String) -> void:
	_game_state.reset_progress()
	var body = _game_state.get_body_by_id(body_id)
	var scene = await _spawn_surface(body_id)
	var angles: Array = ResourceNodeScript.generate_angles(body.terrain_seed, body.node_count)
	scene.astronaut.set_polar_state(angles[0])
	scene._update_explore(0.0)
	for i in 9:
		scene._mining_controller.update_mining(0.1, 1.0, 0.0, false, true)
	_check(_game_state.get_resource_count(body.resource_id) == 1, "moon mining resource")
	_check(int(_game_state.get_resource_node_state(body_id, 0)["remaining"]) == 2, "moon node persistence")
	if body.body_type == "moon":
		var parent = _game_state.get_body_by_id(body.parent_id)
		_check(parent != null and body.resource_id != parent.resource_id, "moon resource cycle")
	scene.queue_free()
	await process_frame


func _test_comet_surface(body_id: String) -> void:
	_game_state.reset_progress()
	var body = _game_state.get_body_by_id(body_id)
	var scene = await _spawn_surface(body_id)
	_game_state.set_oxygen(100.0)
	scene.astronaut.set_polar_state(0.0)
	scene._update_explore(0.0)
	var old_ship_global: Vector2 = scene.ship.global_position
	var old_comet_position: Vector2 = body.space_position
	scene._process(1.0)
	_check(absf(_game_state.oxygen - 99.1) < 0.01, "comet oxygen multiplier")
	var motion: Vector2 = body.space_position - old_comet_position
	_check((scene.ship.global_position - old_ship_global).distance_to(motion) < 0.1, "comet carries ship and surface")
	var angles: Array = ResourceNodeScript.generate_angles(body.terrain_seed, body.node_count)
	scene.astronaut.set_polar_state(angles[0])
	scene._update_explore(0.0)
	for i in 9:
		scene._mining_controller.update_mining(0.1, 1.0, 0.0, false, true)
	_check(_game_state.get_resource_count("ice") == 1, "comet ice mining")
	scene.queue_free()
	await process_frame


func _spawn_space() -> Node:
	var scene = load("res://scenes/space_scene.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	scene.set_physics_process(false)
	return scene


func _spawn_surface(body_id: String) -> Node:
	_game_state.current_planet = _game_state.get_landable_index(body_id)
	_game_state.handoff_angle = 0.0
	_game_state.handoff_ship_angle = 0.0
	var scene = load("res://scenes/planet_scene.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	scene.set_physics_process(false)
	scene.astronaut.set_physics_process(false)
	scene._finish_landing()
	return scene


func _first_body_id(body_type: String) -> String:
	for body in _game_state.bodies:
		if body.body_type == body_type:
			return body.id
	return ""


func _find_body_node(space: Node, body_id: String):
	for node in space._body_nodes:
		if node.data.id == body_id:
			return node
	return null


func _first_node_of_type(space: Node, body_type: String):
	for node in space._body_nodes:
		if node.data.body_type == body_type:
			return node
	return null


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
