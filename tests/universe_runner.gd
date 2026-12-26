extends SceneTree

const UniverseGeneratorScript = preload("res://scripts/universe_generator.gd")
const PlanetScript = preload("res://scripts/planet.gd")
const ShipScript = preload("res://scripts/ship.gd")
const ResourceNodeScript = preload("res://scripts/resource_node.gd")

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var seeds: Array = range(1, 21)
	seeds.append(42)
	seeds.append(12345)
	seeds.append(987654)
	var generated: Array = []
	for seed_value in seeds:
		var generator := UniverseGeneratorScript.new()
		var result: Dictionary = generator.generate(seed_value)
		generated.append(result)
		_test_universe(result, seed_value)
	_test_determinism(generated[20])
	_test_comet_motion(generated[3])
	if _failures.is_empty():
		print("M5 universe generation tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _test_universe(result: Dictionary, seed_value: int) -> void:
	var bodies: Array = result["bodies"]
	var planets: Array = result["planets"]
	var landable: Array = result["landable_bodies"]
	_check(planets.size() == 15, "planet count seed %d" % seed_value)
	_check(_count_type(bodies, "star") == 1, "star count seed %d" % seed_value)
	_check(_count_type(bodies, "derelict") == 2, "derelict count seed %d" % seed_value)
	_check(_count_type(bodies, "nebula") == 2, "nebula count seed %d" % seed_value)
	_check(_count_type(bodies, "comet") == 2, "comet count seed %d" % seed_value)
	var asteroid_count := _count_type(bodies, "asteroid")
	_check(asteroid_count >= Tuning.ASTEROID_MIN_COUNT and asteroid_count <= Tuning.ASTEROID_MAX_COUNT, "asteroid count seed %d" % seed_value)
	var moon_count := 0
	for body in landable:
		var angles: Array = ResourceNodeScript.generate_angles(body.terrain_seed, body.node_count)
		_check(angles.size() == body.node_count, "landable node count seed %d" % seed_value)
		var sorted: Array = angles.duplicate()
		sorted.sort()
		for i in sorted.size():
			var gap: float = fposmod(float(sorted[(i + 1) % sorted.size()]) - float(sorted[i]), TAU)
			_check(gap + 0.0001 >= ResourceNodeScript.MIN_ANGLE_GAP, "node angular gap seed %d" % seed_value)
		if body.body_type == "moon":
			moon_count += 1
	_check(moon_count >= Tuning.MOON_MIN_COUNT and moon_count <= Tuning.MOON_MAX_COUNT, "moon count seed %d" % seed_value)
	for zone_id in ["inner", "middle", "outer"]:
		var zone: Dictionary = Tuning.ORBIT_ZONES[zone_id]
		var count := 0
		for planet in planets:
			if planet.zone != zone_id:
				continue
			count += 1
			_check(planet.resource_id == zone["resource"], "zone resource %s seed %d" % [zone_id, seed_value])
			_check(planet.node_count == int(zone["node_count"]), "zone nodes %s seed %d" % [zone_id, seed_value])
			var radial: float = planet.space_position.length()
			_check(radial >= float(zone["min_radius"]) - 0.01 and radial <= float(zone["max_radius"]) + 0.01, "zone radius %s seed %d" % [zone_id, seed_value])
		_check(count == int(zone["planet_count"]), "zone planet count %s seed %d" % [zone_id, seed_value])
	for i in planets.size():
		for j in range(i + 1, planets.size()):
			_check(planets[i].space_position.distance_to(planets[j].space_position) + 0.01 >= Tuning.MIN_PLANET_DISTANCE, "planet separation seed %d" % seed_value)
	for body in bodies:
		if body.body_type == "moon":
			var parent = _body_by_id(bodies, body.parent_id)
			_check(parent != null, "moon parent seed %d" % seed_value)
			if parent != null:
				var orbit: float = parent.space_position.distance_to(body.space_position)
				_check(orbit >= Tuning.MOON_ORBIT_MIN - 0.01 and orbit <= Tuning.MOON_ORBIT_MAX + 0.01, "moon orbit seed %d" % seed_value)
				_check(body.node_count == Tuning.MOON_NODE_COUNT, "moon nodes seed %d" % seed_value)
		if body.body_type == "asteroid":
			var radial: float = body.space_position.length()
			_check(radial >= float(Tuning.ASTEROID_BELT["min_radius"]) - 0.01 and radial <= float(Tuning.ASTEROID_BELT["max_radius"]) + 0.01, "asteroid belt seed %d" % seed_value)
		if body.body_type == "comet":
			var radial: float = body.space_position.length()
			_check(radial >= 1800.0 and radial <= 2350.0, "comet outer zone seed %d" % seed_value)
			_check(body.node_count == Tuning.COMET_NODE_COUNT, "comet nodes seed %d" % seed_value)
		if body.body_type == "nebula":
			for planet in planets:
				if planet.guaranteed:
					_check(absf(wrapf(body.orbit_angle - planet.orbit_angle, -PI, PI)) >= deg_to_rad(28.0) - 0.01, "nebula guaranteed direction seed %d" % seed_value)
	var guaranteed_angles := {"로카": -20.0, "메티아": 0.0, "케르반": 20.0}
	for display_name in guaranteed_angles:
		var guaranteed_body = _body_by_name(bodies, display_name)
		_check(guaranteed_body != null, "guaranteed body %s seed %d" % [display_name, seed_value])
		if guaranteed_body != null:
			var expected_angle := deg_to_rad(float(guaranteed_angles[display_name]))
			_check(absf(wrapf(guaranteed_body.orbit_angle - expected_angle, -PI, PI)) <= deg_to_rad(12.0), "guaranteed start angle %s seed %d" % [display_name, seed_value])
	var metia = _body_by_name(bodies, "메티아")
	_check(metia != null, "guaranteed Metia seed %d" % seed_value)
	if metia != null:
		var start_distance: float = result["ship_start"].distance_to(metia.space_position)
		_check(start_distance >= 249.0 and start_distance <= 351.0, "ship start distance seed %d" % seed_value)
		var radial: float = result["ship_start"].length()
		_check(radial >= 1150.0 and radial <= 1550.0, "ship start zone seed %d" % seed_value)
		for body in bodies:
			if body.body_type == "nebula":
				continue
			_check(result["ship_start"].distance_to(body.space_position) >= 20.0 + body.radius, "ship start clearance seed %d" % seed_value)


func _test_determinism(first: Dictionary) -> void:
	var second_generator := UniverseGeneratorScript.new()
	var second: Dictionary = second_generator.generate(42)
	var first_positions: Dictionary = {}
	for body in first["bodies"]:
		first_positions[body.id] = body.space_position
	for body in second["bodies"]:
		_check(first_positions.has(body.id), "deterministic body id %s" % body.id)
		if first_positions.has(body.id):
			_check(first_positions[body.id].distance_to(body.space_position) < 0.001, "deterministic position %s" % body.id)
	var other_generator := UniverseGeneratorScript.new()
	var other: Dictionary = other_generator.generate(43)
	var different := false
	for body in other["bodies"]:
		if first_positions.has(body.id) and first_positions[body.id].distance_to(body.space_position) > 0.001:
			different = true
			break
	_check(different, "different seeds change positions")


func _test_comet_motion(result: Dictionary) -> void:
	for body in result["bodies"]:
		if body.body_type != "comet":
			continue
		var initial_radius: float = body.space_position.length()
		for i in 600:
			body.advance_comet(1.0 / 60.0)
			var radial: float = body.space_position.length()
			_check(radial >= 1800.0 - 0.01 and radial <= 2350.0 + 0.01, "comet stays in outer zone")
		_check(absf(body.space_position.length() - initial_radius) < 0.01, "comet keeps orbit radius")
		_check(body.velocity.length() > 0.0, "comet has relative velocity")


func _count_type(bodies: Array, body_type: String) -> int:
	var count := 0
	for body in bodies:
		if body.body_type == body_type:
			count += 1
	return count


func _body_by_id(bodies: Array, body_id: String):
	for body in bodies:
		if body.id == body_id:
			return body
	return null


func _body_by_name(bodies: Array, display_name: String):
	for body in bodies:
		if body.display_name == display_name:
			return body
	return null


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
