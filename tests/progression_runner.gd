extends SceneTree

const ResourceNodeScript = preload("res://scripts/resource_node.gd")
const PlanetScript = preload("res://scripts/planet.gd")
const ShipScript = preload("res://scripts/ship.gd")

var _failures: Array[String] = []
var _game_state: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_game_state = root.get_node("GameState")
	_game_state.auto_change_scenes = false
	_game_state.reset_progress()
	var first_index: int = _node_index_for(_game_state.planets[0], "ice")
	var first_angle: float = float(_game_state.planets[0].node_angles[first_index])
	_game_state.handoff_angle = first_angle
	_game_state.handoff_ship_angle = first_angle
	var planet = await _spawn_planet()
	planet.astronaut.set_physics_process(false)
	planet._finish_landing()
	planet.astronaut.set_polar_state(first_angle)
	planet._update_explore(0.0)
	for i in 9:
		planet._mining_controller.update_mining(0.1, 1.0, 0.0, false, true)
	_check(_game_state.get_resource_count("ice") == 1, "Kerban ice mining")
	_check(int(_game_state.get_resource_node_state("kerban", first_index)["remaining"]) == 2, "Kerban node remains mined")
	_game_state.set_oxygen(50.0)
	planet._toggle_crafting()
	planet._craft_recipe(0)
	planet._toggle_crafting()
	_check(absf(_game_state.oxygen - 90.0) < 0.001, "mined ice becomes oxygen")
	planet = await _travel_to_planet(planet, 1)
	_check(_game_state.current_planet == 1, "travel to Metia")
	_check(absf(_game_state.oxygen - 90.0) < 0.001, "oxygen survives first planet transfer")
	var second_index: int = _node_index_for(_game_state.planets[1], "methane")
	var second_angle: float = float(_game_state.planets[1].node_angles[second_index])
	planet.astronaut.set_polar_state(second_angle)
	planet._update_explore(0.0)
	for i in 9:
		planet._mining_controller.update_mining(0.1, 1.0, 0.0, false, true)
	_check(_game_state.get_resource_count("methane") == 1, "Metia methane mining")
	planet.astronaut.set_polar_state(planet._landing_angle)
	planet._update_explore(0.0)
	_game_state.fuel = 50.0
	planet._toggle_crafting()
	planet._craft_recipe(1)
	planet._toggle_crafting()
	_check(absf(_game_state.fuel - 65.0) < 0.001, "mined methane becomes fuel")
	planet = await _travel_to_planet(planet, 2)
	_check(_game_state.current_planet == 2, "travel to Roca with crafted fuel")
	_check(absf(_game_state.oxygen - 90.0) < 0.001 and absf(_game_state.fuel - 65.0) < 0.001, "stats survive second planet transfer")
	_check(_game_state.get_resource_count("methane") == 0, "crafted methane stays consumed")
	_check(int(_game_state.get_resource_node_state("kerban", first_index)["remaining"]) == 2, "Kerban mined node survives transfers")
	_check(int(_game_state.get_resource_node_state("metia", second_index)["remaining"]) == 2, "Metia mined node survives transfers")
	planet = await _travel_to_planet(planet, 0)
	_check(_game_state.current_planet == 0, "return to Kerban")
	_check(int(_game_state.get_resource_node_state("kerban", first_index)["remaining"]) == 2, "returned mined node does not respawn")
	_check(int(_game_state.get_resource_node_state("metia", second_index)["remaining"]) == 2, "other mined node does not respawn")
	_check(absf(_game_state.oxygen - 90.0) < 0.001 and absf(_game_state.fuel - 65.0) < 0.001, "stats survive return visit")
	planet.queue_free()
	await process_frame
	if _failures.is_empty():
		print("M4 progression tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _node_index_for(planet_data: PlanetData, resource_id: String) -> int:
	for i in planet_data.node_resource_ids.size():
		if String(planet_data.node_resource_ids[i]) == resource_id:
			return i
	return 0


func _spawn_planet() -> Node:
	var scene = load("res://scenes/planet_scene.tscn").instantiate()
	scene.set_process(false)
	scene.set_physics_process(false)
	root.add_child(scene)
	await process_frame
	return scene


func _travel_to_planet(planet: Node, target_index: int) -> Node:
	planet.astronaut.set_polar_state(planet._landing_angle)
	planet._update_explore(0.0)
	planet.try_takeoff()
	for i in 121:
		planet._update_takeoff(1.0 / 60.0)
	_check(planet._phase == planet.Phase.CHANGING, "takeoff completes before transfer")
	planet.queue_free()
	await process_frame
	var space = load("res://scenes/space_scene.tscn").instantiate()
	space.set_process(false)
	space.set_physics_process(false)
	root.add_child(space)
	await process_frame
	for i in 121:
		space._update_return_transition(1.0 / 60.0)
	_check(space._phase == space.Phase.PLAYING, "return to space completes")
	var target: Planet = space._planets[target_index]
	var landing_angle: float = ResourceNodeScript.generate_angles(target.data.terrain_seed)[0]
	space.ship.position = target.position + Vector2.from_angle(landing_angle) * (target.surface_radius_at(landing_angle) + ShipScript.SHIP_RADIUS)
	space.ship.velocity = Vector2.ZERO
	space.camera.position = space.ship.position
	space.camera.rotation = 0.0
	space.camera.zoom = Vector2.ONE
	space._on_landing(target_index, PlanetScript.LandingResult.SAFE, 0.0)
	for i in 121:
		space._update_transition(1.0 / 60.0)
	_check(space._phase == space.Phase.CHANGING, "landing transition completes")
	space.queue_free()
	await process_frame
	var next_planet = await _spawn_planet()
	next_planet.astronaut.set_physics_process(false)
	next_planet._finish_landing()
	return next_planet


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
