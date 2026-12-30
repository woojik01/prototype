extends SceneTree

const PlanetDataScript = preload("res://scripts/planet_data.gd")
const PlanetScript = preload("res://scripts/planet.gd")
const ShipScript = preload("res://scripts/ship.gd")
const AstronautScript = preload("res://scripts/astronaut.gd")

var _failures: Array[String] = []


func _initialize() -> void:
	_run_tests()


func _run_tests() -> void:
	for definition in PlanetDataScript.DEFAULTS:
		_test_planet_data(PlanetDataScript.new(definition))
	_test_landing_rules()
	_test_ship_control()
	_test_polar_walking()
	_test_polar_jump()
	_test_tuning_and_removals()
	if _failures.is_empty():
		print("M2.7 logic tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _test_planet_data(data: PlanetData) -> void:
	# R10: 표면 데이터는 근접 관측·착륙 시점에 만들어진다.
	data.ensure_surface()
	_check(data.height_samples.size() == Tuning.SAMPLE_COUNT, "%s height sample count" % data.display_name)
	_check(data.landmarks.size() >= PlanetData.LANDMARK_COUNT_MIN and data.landmarks.size() <= PlanetData.LANDMARK_COUNT_MAX, "%s landmark count" % data.display_name)
	_check(data.textures.size() >= 12, "%s ground texture count" % data.display_name)
	_check(absf(data.sample_height_at(0.0) - data.sample_height_at(TAU)) < 0.0001, "%s height wrap" % data.display_name)
	_check(absf(data.height_at(0.0) - data.height_at(TAU)) < 0.0001, "%s pixel height wrap" % data.display_name)
	_check(absf(data.angle_delta(0.1, TAU - 0.1) - 0.2) < 0.0001, "%s shortest angle" % data.display_name)
	var planet := PlanetScript.new()
	planet.setup(data)
	for angle in [0.0, 0.7, 2.4, 4.8, TAU - 0.01]:
		var scaled_radius: float = planet.surface_radius_at(angle) * data.surface_radius / data.radius
		var polar_radius: float = data.surface_radius + data.height_at(angle)
		_check(absf(scaled_radius - polar_radius) < 0.01, "%s shared radius mapping" % data.display_name)
	var maximum_step := 0.0
	for i in Tuning.SAMPLE_COUNT:
		var next: int = (i + 1) % Tuning.SAMPLE_COUNT
		maximum_step = maxf(maximum_step, absf(data.height_samples[next] - data.height_samples[i]))
	var arc_step: float = data.surface_radius * TAU / float(Tuning.SAMPLE_COUNT)
	var slope: float = maximum_step * 2.0 * Tuning.HEIGHT_AMPLITUDE / arc_step
	_check(slope < 0.5, "%s walkable slope %.3f" % [data.display_name, slope])
	planet.free()


func _test_landing_rules() -> void:
	var data := PlanetDataScript.new(PlanetDataScript.DEFAULTS[0])
	var planet := PlanetScript.new()
	planet.setup(data)
	_check(planet.judge(150.0) == Planet.LandingResult.SAFE, "safe landing boundary")
	_check(planet.judge(150.1) == Planet.LandingResult.ROUGH, "rough landing boundary")
	_check(planet.judge(260.0) == Planet.LandingResult.ROUGH, "rough maximum boundary")
	_check(planet.judge(260.1) == Planet.LandingResult.COLLISION, "collision boundary")
	_check(planet.judge(400.0) == Planet.LandingResult.COLLISION, "collision maximum boundary")
	_check(planet.judge(400.1) == Planet.LandingResult.GAME_OVER, "game over boundary")
	_check(planet.landing_damage(150.0) == 0.0, "safe landing damage")
	_check(planet.landing_damage(260.0) == 10.0, "rough landing damage")
	_check(planet.landing_damage(400.0) == 28.0, "collision damage")
	var ship := ShipScript.new()
	ship.position = planet.position + Vector2(data.radius * 1.2, 0)
	ship.velocity = Vector2(100, 0)
	planet.apply_atmosphere_drag(ship, 0.1)
	_check(ship.velocity.length() < 100.0, "atmosphere drag")
	planet.free()
	ship.free()


func _test_ship_control() -> void:
	var ship := ShipScript.new()
	ship.reset(Vector2.ZERO)
	ship.set_stick(Vector2.LEFT)
	ship.integrate(0.1)
	_check(absf(ship.heading) <= Tuning.MAX_TURN_SPEED * 0.1 + 0.001, "heading turn rate")
	ship.reset(Vector2.ZERO)
	ship.velocity = Vector2(100, 0)
	ship.heading = PI
	ship.rotation = PI
	ship.braking = true
	ship.set_stick(Vector2.ZERO)
	for i in 30:
		ship.integrate(1.0 / 60.0)
	_check(ship.velocity.length() < 100.0, "brake deceleration")
	ship.free()


func _make_astronaut(data: PlanetData) -> Astronaut:
	var astronaut := AstronautScript.new()
	astronaut.center = Vector2.ZERO
	astronaut.surface_radius = Tuning.PLANET_SURFACE_RADIUS
	astronaut.height_query = Callable(data, "height_at")
	astronaut.gravity = Tuning.BASE_GRAVITY * data.gravity_scale
	astronaut.walk_speed = Tuning.WALK_SPEED
	astronaut.jump_speed = Tuning.JUMP_SPEED
	astronaut.set_polar_state(0.0)
	return astronaut


func _test_polar_walking() -> void:
	var data := PlanetDataScript.new(PlanetDataScript.DEFAULTS[0])
	var astronaut := _make_astronaut(data)
	astronaut.move_axis = 1.0
	astronaut._physics_process(0.1)
	var arc_distance: float = absf(data.angle_delta(astronaut.theta, 0.0)) * Tuning.PLANET_SURFACE_RADIUS
	_check(absf(arc_distance - Tuning.WALK_SPEED * 0.1) < 0.01, "arc length walking speed")
	for direction in [1.0, -1.0]:
		astronaut.set_polar_state(0.0)
		var start_position: Vector2 = astronaut.position
		astronaut.move_axis = direction
		var steps := int(round(TAU * Tuning.PLANET_SURFACE_RADIUS / (Tuning.WALK_SPEED * 0.1)))
		for i in steps:
			astronaut._physics_process(0.1)
		_check(absf(data.angle_delta(astronaut.theta, 0.0)) < 0.03, "full circumference wrap %s" % direction)
		_check(astronaut.position.distance_to(start_position) < 5.0, "return to ship after one lap %s" % direction)
		_check(astronaut.position.length() > Tuning.PLANET_SURFACE_RADIUS * 0.9, "no invisible wall %s" % direction)
		_check(astronaut._walk_phase > 0.0, "walk phase advances %s" % direction)
	astronaut.set_polar_state(TAU - 0.01)
	astronaut.move_axis = 1.0
	for i in 20:
		astronaut._physics_process(0.01)
	_check(astronaut.theta < 0.1, "angle zero boundary crossing")
	astronaut.free()


func _test_polar_jump() -> void:
	var data := PlanetDataScript.new(PlanetDataScript.DEFAULTS[0])
	var astronaut := _make_astronaut(data)
	astronaut.request_jump()
	astronaut._physics_process(1.0 / 60.0)
	_check(not astronaut.on_floor and astronaut.height > 0.0, "jump moves outward")
	_check(astronaut.radial_velocity > 0.0, "jump radial velocity")
	var landed := false
	for i in 600:
		astronaut._physics_process(1.0 / 60.0)
		if astronaut.on_floor:
			landed = true
			break
	_check(landed and is_zero_approx(astronaut.height), "jump lands on height field")
	astronaut.free()


func _test_tuning_and_removals() -> void:
	_check(is_equal_approx(Tuning.PLANET_SURFACE_RADIUS, 2000.0), "surface radius tuning")
	_check(Tuning.HEIGHT_AMPLITUDE >= 50.0 and Tuning.HEIGHT_AMPLITUDE <= 60.0, "terrain amplitude tuning")
	_check(Tuning.TRANSITION_DURATION >= 1.6 and Tuning.TRANSITION_DURATION <= 2.0, "landing transition duration")
	_check(Tuning.TAKEOFF_DURATION >= 1.6 and Tuning.TAKEOFF_DURATION <= 2.0, "takeoff transition duration")
	_check(Tuning.WALK_SPEED > 0.0 and Tuning.JUMP_SPEED > 0.0, "walk and jump tuning")
	var ship_source := FileAccess.get_file_as_string("res://scripts/ship.gd")
	var tuning_source := FileAccess.get_file_as_string("res://scripts/tuning.gd")
	var data_source := FileAccess.get_file_as_string("res://scripts/planet_data.gd")
	var planet_source := FileAccess.get_file_as_string("res://scripts/planet.gd")
	var scene_source := FileAccess.get_file_as_string("res://scripts/planet_scene.gd")
	_check(not ship_source.contains("SPEED_ARROW"), "ship velocity arrow removed")
	_check(not tuning_source.contains("SPEED_ARROW"), "velocity arrow tuning removed")
	_check(not data_source.contains("blots") and not planet_source.contains("blots") and not scene_source.contains("blots"), "ellipse blot data and drawing removed")
	_check(not scene_source.contains("curve_amount") and not scene_source.contains("_morph"), "flat map morph removed")


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
