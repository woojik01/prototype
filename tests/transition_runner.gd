extends SceneTree

const ShipScript = preload("res://scripts/ship.gd")
const PlanetScript = preload("res://scripts/planet.gd")

var _failures: Array[String] = []
var _game_state: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_game_state = root.get_node("GameState")
	_game_state.auto_change_scenes = false
	var space = load("res://scenes/space_scene.tscn").instantiate()
	root.add_child(space)
	await process_frame
	space.set_process(false)
	space.set_physics_process(false)
	var planet = space._planets[0]
	var angle := 0.0
	space.ship.position = planet.position + Vector2.from_angle(angle) * (planet.surface_radius_at(angle) + ShipScript.SHIP_RADIUS)
	space.ship.velocity = Vector2.ZERO
	space._on_landing(0, PlanetScript.LandingResult.SAFE, 0.0)
	var initial_contact_offset: Vector2 = planet.to_global(space._contact_local) - space.camera.position
	for i in 121:
		if space._phase == space.Phase.TRANSITION:
			space._update_transition(1.0 / 60.0)
		var current_offset: Vector2 = planet.to_global(space._contact_local) - space.camera.position
		_check(current_offset.distance_to(initial_contact_offset) < 0.01, "landing contact screen continuity")
		_check(is_equal_approx(space.camera.zoom.x, 1.0), "landing camera zoom continuity")
		_check(space.ship.scale.is_equal_approx(Vector2.ONE), "landing ship scale continuity")
	_check(space._phase == space.Phase.CHANGING, "landing transition completion")
	_check(is_equal_approx(planet.scale.x, 6.0), "landing planet handoff scale")
	space.queue_free()
	await process_frame
	var planet_scene = load("res://scenes/planet_scene.tscn").instantiate()
	root.add_child(planet_scene)
	await process_frame
	planet_scene.set_process(false)
	planet_scene.set_physics_process(false)
	_check(is_equal_approx(planet_scene.camera.zoom.x, 1.0), "planet handoff zoom")
	_check(planet_scene.ship.scale.is_equal_approx(Vector2.ONE), "planet ship scale")
	_check(is_equal_approx(absf(planet_scene.astronaut.scale.x), 1.0) and is_equal_approx(planet_scene.astronaut.scale.y, 1.0), "planet astronaut scale")
	for i in 121:
		if planet_scene._phase == planet_scene.Phase.SETTLE:
			planet_scene._update_settle(1.0 / 60.0)
	_check(planet_scene._phase == planet_scene.Phase.EXPLORE, "settle completion")
	_check(is_equal_approx(planet_scene.curve_amount, 0.0), "settle flat terrain")
	_check(is_equal_approx(planet_scene.sky.atmosphere_strength, 0.85), "settled atmosphere")
	_check(is_equal_approx(planet_scene.sky.silhouette_strength, 0.6), "settled silhouette")
	planet_scene.astronaut.set_physics_process(false)
	planet_scene.astronaut.move_axis = 1.0
	for i in 60:
		planet_scene.astronaut._physics_process(1.0 / 60.0)
	_check(planet_scene.astronaut.on_floor, "downhill floor snap")
	_check(planet_scene.astronaut._walk_phase > 0.0, "walk animation distance")
	planet_scene.astronaut.move_axis = 0.0
	planet_scene.astronaut.position = planet_scene.ship.position + Vector2(30, 0)
	planet_scene.try_takeoff()
	for i in 121:
		if planet_scene._phase == planet_scene.Phase.TAKEOFF:
			planet_scene._update_takeoff(1.0 / 60.0)
	_check(planet_scene._phase == planet_scene.Phase.CHANGING, "takeoff completion")
	_check(_game_state.returning_to_space, "return handoff flag")
	planet_scene.queue_free()
	await process_frame
	var return_space = load("res://scenes/space_scene.tscn").instantiate()
	root.add_child(return_space)
	await process_frame
	return_space.set_process(false)
	return_space.set_physics_process(false)
	_check(return_space._phase == return_space.Phase.RETURN_TRANSITION, "return transition start")
	for i in 121:
		if return_space._phase == return_space.Phase.RETURN_TRANSITION:
			return_space._update_return_transition(1.0 / 60.0)
	_check(return_space._phase == return_space.Phase.PLAYING, "return transition completion")
	_check(return_space._planets[0].scale.is_equal_approx(Vector2.ONE), "return planet scale")
	_check(return_space.ship.scale.is_equal_approx(Vector2.ONE), "return ship scale")
	_check(is_equal_approx(return_space.camera.zoom.x, 1.0), "return camera zoom")
	return_space.queue_free()
	await process_frame
	_game_state.returning_to_space = false
	for index in _game_state.planets.size():
		_game_state.current_planet = index
		_game_state.handoff_angle = 0.35 + index * 1.7
		_game_state.last_landing_result = PlanetScript.LandingResult.SAFE
		_game_state.handoff_camera_offset = Vector2.ZERO
		_game_state.handoff_starfield_focus = Vector2.ZERO
		_game_state.handoff_zoom = 1.0
		var smoke = load("res://scenes/planet_scene.tscn").instantiate()
		root.add_child(smoke)
		await process_frame
		smoke.set_process(false)
		smoke.set_physics_process(false)
		_check(smoke.data == _game_state.planets[index], "planet data smoke %d" % index)
		_check(smoke._morph_polys.size() == Tuning.MORPH_STEPS + 1, "morph cache %d" % index)
		_check(is_equal_approx(smoke.camera.zoom.x, 1.0), "planet smoke zoom %d" % index)
		smoke.queue_free()
		await process_frame
	if _failures.is_empty():
		print("M2.6 transition tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
