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
	for angle in [-PI * 0.5, 0.0, PI * 0.5, PI]:
		await _test_landing_angle(angle)
		await _test_handoff_and_return(angle)
	if _failures.is_empty():
		print("M2.7 transition tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _spawn_space() -> Node:
	var space = load("res://scenes/space_scene.tscn").instantiate()
	root.add_child(space)
	return space


func _spawn_planet() -> Node:
	var planet_scene = load("res://scenes/planet_scene.tscn").instantiate()
	root.add_child(planet_scene)
	# 핸드오프 직후 상태를 측정하므로 착륙 바운스 프레임이 진행되기 전에 정지한다.
	planet_scene.set_process(false)
	planet_scene.set_physics_process(false)
	planet_scene.astronaut.set_physics_process(false)
	return planet_scene


func _disable_scene(scene: Node) -> void:
	scene.set_process(false)
	scene.set_physics_process(false)


func _screen_offset(camera: Camera2D, point: Vector2) -> Vector2:
	camera.force_update_scroll()
	return root.get_canvas_transform() * point - root.get_visible_rect().size * 0.5


func _screen_position(camera: Camera2D, point: Vector2) -> Vector2:
	camera.force_update_scroll()
	return root.get_canvas_transform() * point


func _screen_direction(camera: Camera2D, direction: Vector2) -> Vector2:
	camera.force_update_scroll()
	return root.get_canvas_transform().basis_xform(direction).normalized()


func _test_landing_angle(angle: float) -> void:
	var space = _spawn_space()
	await process_frame
	_disable_scene(space)
	_check(not space.camera.ignore_rotation, "space camera applies rotation")
	var planet = space._planets[0]
	space.ship.position = planet.position + Vector2.from_angle(angle) * (planet.surface_radius_at(angle) + ShipScript.SHIP_RADIUS)
	space.ship.velocity = Vector2.ZERO
	space.camera.position = space.ship.position
	space.camera.rotation = 0.0
	space.camera.zoom = Vector2.ONE
	space._on_landing(0, PlanetScript.LandingResult.SAFE, 0.0)
	var original_scale: Vector2 = planet.scale
	var original_rotation: float = planet.rotation
	var initial_contact := _screen_offset(space.camera, space._focus_point)
	var previous_zoom: float = space.camera.zoom.x
	for i in 121:
		space._update_transition(1.0 / 60.0)
		_check(planet.scale.is_equal_approx(original_scale), "planet scale fixed at angle %.2f" % angle)
		_check(is_equal_approx(planet.rotation, original_rotation), "planet rotation fixed at angle %.2f" % angle)
		_check(space.camera.zoom.x >= previous_zoom - 0.0001, "landing zoom monotonic")
		previous_zoom = space.camera.zoom.x
		_check(absf(space.ship.scale.x * space.camera.zoom.x - 1.0) < 0.001, "ship screen scale stable")
		_check(_screen_offset(space.camera, space._focus_point).distance_to(initial_contact) < 0.5, "contact screen fixed")
	_check(space._phase == space.Phase.CHANGING, "landing transition completes")
	_check(absf(wrapf(space.camera.rotation - space._target_cam_rot, -PI, PI)) < 0.001, "landing camera surface angle")
	space.queue_free()
	await process_frame


func _test_handoff_and_return(angle: float) -> void:
	var space = _spawn_space()
	await process_frame
	_disable_scene(space)
	var planet = space._planets[0]
	space.ship.position = planet.position + Vector2.from_angle(angle) * (planet.surface_radius_at(angle) + ShipScript.SHIP_RADIUS)
	space.ship.velocity = Vector2.ZERO
	space.camera.position = space.ship.position
	space.camera.rotation = 0.0
	space.camera.zoom = Vector2.ONE
	space._on_landing(0, PlanetScript.LandingResult.SAFE, 0.0)
	for i in 121:
		space._update_transition(1.0 / 60.0)
	var space_contact := _screen_offset(space.camera, space._focus_point)
	var space_ship_position := _screen_position(space.camera, space.ship.position)
	var space_ship_rotation: float = space.ship.rotation - space.camera.rotation
	var space_ship_scale: float = space.ship.scale.x * space.camera.zoom.x
	space.queue_free()
	await process_frame
	var planet_scene = _spawn_planet()
	await process_frame
	_disable_scene(planet_scene)
	_check(not planet_scene.camera.ignore_rotation, "planet camera applies rotation")
	planet_scene.astronaut.set_physics_process(false)
	var polar_focus: Vector2 = planet_scene._surface_point(_game_state.handoff_angle)
	_check(_screen_offset(planet_scene.camera, polar_focus).distance_to(space_contact) < 1.0, "handoff contact framing")
	_check(_screen_position(planet_scene.camera, planet_scene.ship.position).distance_to(space_ship_position) < 1.0, "handoff ship position")
	_check(absf(wrapf((planet_scene.ship.rotation - planet_scene.camera.rotation) - space_ship_rotation, -PI, PI)) < 0.01, "handoff ship angle")
	_check(absf(planet_scene.ship.scale.x * planet_scene.camera.zoom.x - space_ship_scale) < 0.001, "handoff ship screen scale")
	_check(is_equal_approx(planet_scene.camera.zoom.x, 1.0), "planet gameplay zoom")
	_check(is_equal_approx(absf(planet_scene.astronaut.scale.x), 1.0) and is_equal_approx(planet_scene.astronaut.scale.y, 1.0), "astronaut actual size on landing")
	planet_scene._finish_landing()
	planet_scene.astronaut.physics_enabled = false
	for test_angle in [-PI * 0.5, 0.0, PI * 0.5, PI, 0.8, 3.1, TAU - 0.01]:
		planet_scene.astronaut.set_polar_state(test_angle)
		planet_scene._update_explore(0.016)
		_check(absf(wrapf(planet_scene.camera.rotation - (test_angle + PI * 0.5), -PI, PI)) < 0.001, "astronaut upright camera")
		var astronaut_up: Vector2 = planet_scene.astronaut.global_transform.basis_xform(Vector2.UP).normalized()
		_check(_screen_direction(planet_scene.camera, astronaut_up).distance_to(Vector2.UP) < 0.01, "astronaut screen upright")
		_check(_screen_direction(planet_scene.camera, Vector2.from_angle(test_angle + PI * 0.5)).distance_to(Vector2.RIGHT) < 0.01, "surface right input screen right")
		_check(_screen_direction(planet_scene.camera, Vector2.from_angle(test_angle)).distance_to(Vector2.UP) < 0.01, "surface jump screen up")
	planet_scene.astronaut.set_polar_state(_game_state.handoff_ship_angle)
	planet_scene._phase = planet_scene.Phase.EXPLORE
	planet_scene.try_takeoff()
	var takeoff_zoom: float = planet_scene.camera.zoom.x
	var fixed_surface: PackedVector2Array = planet_scene._surface_points.duplicate()
	for i in 121:
		planet_scene._update_takeoff(1.0 / 60.0)
		_check(planet_scene.camera.zoom.x <= takeoff_zoom + 0.0001, "takeoff zoom out monotonic")
		takeoff_zoom = planet_scene.camera.zoom.x
		_check(absf(planet_scene.ship.scale.x * planet_scene.camera.zoom.x - 1.0) < 0.001, "takeoff ship screen scale stable")
		_check(planet_scene._surface_points == fixed_surface, "takeoff terrain remains fixed")
	_check(planet_scene._phase == planet_scene.Phase.CHANGING, "takeoff completes")
	var polar_contact := _screen_offset(planet_scene.camera, planet_scene._surface_point(planet_scene._landing_angle))
	var polar_ship_position := _screen_position(planet_scene.camera, planet_scene.ship.position)
	var polar_ship_rotation: float = planet_scene.ship.rotation - planet_scene.camera.rotation
	var polar_ship_scale: float = planet_scene.ship.scale.x * planet_scene.camera.zoom.x
	planet_scene.queue_free()
	await process_frame
	var return_space = _spawn_space()
	await process_frame
	_disable_scene(return_space)
	_check(return_space._phase == return_space.Phase.RETURN_TRANSITION, "return transition starts")
	var return_planet = return_space._planets[0]
	var return_scale: Vector2 = return_planet.scale
	var return_rotation: float = return_planet.rotation
	var return_contact: Vector2 = return_planet.position + Vector2.from_angle(return_space._return_angle) * return_planet.surface_radius_at(return_space._return_angle)
	_check(_screen_offset(return_space.camera, return_contact).distance_to(polar_contact) < 1.0, "return contact framing")
	_check(_screen_position(return_space.camera, return_space.ship.position).distance_to(polar_ship_position) < 1.0, "return ship position")
	_check(absf(wrapf((return_space.ship.rotation - return_space.camera.rotation) - polar_ship_rotation, -PI, PI)) < 0.01, "return ship angle")
	_check(absf(return_space.ship.scale.x * return_space.camera.zoom.x - polar_ship_scale) < 0.001, "return ship screen scale")
	for i in 121:
		return_space._update_return_transition(1.0 / 60.0)
		_check(return_planet.scale.is_equal_approx(return_scale), "return planet scale fixed")
		_check(is_equal_approx(return_planet.rotation, return_rotation), "return planet rotation fixed")
	_check(return_space._phase == return_space.Phase.PLAYING, "return completes")
	_check(absf(wrapf(return_space.camera.rotation, -PI, PI)) < 0.001, "return camera rotation reset")
	_check(return_space.hud.show_navigation, "distance HUD restored after return")
	_check(return_space.ship.velocity.dot(Vector2.from_angle(return_space._return_angle)) > 0.0, "outward return velocity")
	return_space.queue_free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
