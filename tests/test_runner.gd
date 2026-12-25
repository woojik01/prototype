extends SceneTree

const PlanetDataScript = preload("res://scripts/planet_data.gd")
const PlanetScript = preload("res://scripts/planet.gd")
const ShipScript = preload("res://scripts/ship.gd")

var _failures: Array[String] = []


func _initialize() -> void:
	_run_tests()


func _run_tests() -> void:
	for definition in PlanetDataScript.DEFAULTS:
		var data := PlanetDataScript.new(definition)
		_test_planet_data(data)
	_test_landing_rules()
	_test_ship_control()
	_test_transition_tuning()
	_test_arrow_removal()
	if _failures.is_empty():
		print("M2.6 logic tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _test_planet_data(data: PlanetData) -> void:
	_check(data.height_samples.size() == Tuning.SAMPLE_COUNT, "%s height sample count" % data.display_name)
	_check(data.landmarks.size() >= 3 and data.landmarks.size() <= 5, "%s landmark count" % data.display_name)
	_check(data.blots.size() >= 2, "%s surface blot count" % data.display_name)
	_check(absf(data.sample_height_at(0.0) - data.sample_height_at(TAU)) < 0.0001, "%s height wrap" % data.display_name)
	_check(absf(data.feature_x(1.2) - data.feature_x(1.2 + TAU)) < 0.001, "%s feature wrap" % data.display_name)
	_check(data.ground_color().is_equal_approx(data.surface_color.darkened(0.06)), "%s ground color family" % data.display_name)
	var maximum_step := 0.0
	for i in Tuning.SAMPLE_COUNT:
		var next: int = (i + 1) % Tuning.SAMPLE_COUNT
		maximum_step = maxf(maximum_step, absf(data.height_samples[next] - data.height_samples[i]))
	var horizontal_step: float = data.map_width() / float(Tuning.SAMPLE_COUNT)
	var slope: float = maximum_step * 2.0 * Tuning.HEIGHT_AMPLITUDE / horizontal_step
	_check(slope < 1.5, "%s walkable terrain slope %.3f" % [data.display_name, slope])
	var before: float = data.sample_height_at(1.0)
	data.add_crater(1.0)
	_check(data.craters.size() == 1, "%s impact crater data" % data.display_name)
	_check(absf(data.sample_height_at(1.0) - before) > 0.0001, "%s impact crater terrain" % data.display_name)
	data.reset_craters()
	_check(data.craters.is_empty(), "%s crater reset" % data.display_name)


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


func _test_transition_tuning() -> void:
	_check(is_equal_approx(Tuning.HANDOFF_ZOOM, 1.0), "handoff zoom")
	_check(Tuning.TRANSITION_DURATION >= 1.6 and Tuning.TRANSITION_DURATION <= 2.2, "landing transition duration")
	_check(Tuning.SETTLE_DURATION >= 1.6 and Tuning.SETTLE_DURATION <= 2.2, "settle duration")
	_check(Tuning.TAKEOFF_DURATION >= 1.6 and Tuning.TAKEOFF_DURATION <= 2.2, "takeoff duration")
	_check(Tuning.HEIGHT_AMPLITUDE >= 70.0 and Tuning.HEIGHT_AMPLITUDE <= 90.0, "terrain amplitude")


func _test_arrow_removal() -> void:
	var ship_source := FileAccess.get_file_as_string("res://scripts/ship.gd")
	var tuning_source := FileAccess.get_file_as_string("res://scripts/tuning.gd")
	_check(not ship_source.contains("SPEED_ARROW"), "ship velocity arrow removed")
	_check(not tuning_source.contains("SPEED_ARROW"), "velocity arrow tuning removed")


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
