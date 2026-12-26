extends SceneTree

const UniverseGeneratorScript = preload("res://scripts/universe_generator.gd")
const GalaxyGeneratorScript = preload("res://scripts/galaxy_generator.gd")

var _gs: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node("GameState")
	_gs.auto_change_scenes = false
	for seed_value in [20261226, 7, 4242]:
		_test_galaxy_systems(seed_value)
	_test_state_persistence()
	print("M5.5 galaxy system tests passed (3 seeds)")
	quit(0)


func _test_galaxy_systems(seed_value: int) -> void:
	_gs.generate_universe(seed_value)
	_gs.reset_progress()
	assert(_gs.galaxy_systems.size() == 16)
	assert(GalaxyGeneratorScript.validate_layout(_gs.galaxy_systems))
	var type_counts := {"ice": 0, "methane": 0, "metal": 0}
	for index in _gs.galaxy_systems.size():
		var system: Dictionary = _gs.galaxy_systems[index]
		if type_counts.has(system.type):
			type_counts[system.type] += 1
		var generator := UniverseGeneratorScript.new()
		var result: Dictionary = generator.generate(int(system.seed), system.config)
		var counts := {"iron_ore": 0, "methane": 0, "ice": 0}
		for planet in result.planets:
			counts[planet.resource_id] += 1
		var multiplier := float(system.config.get("node_multiplier", 1.0))
		for body in result.landable_bodies:
			var base_nodes := 0.0
			match body.body_type:
				"planet":
					base_nodes = float(Tuning.ORBIT_ZONES[body.zone].node_count)
				"moon":
					base_nodes = float(Tuning.MOON_NODE_COUNT)
				"comet":
					base_nodes = float(Tuning.COMET_NODE_COUNT)
			assert(body.node_count == int(round(base_nodes * multiplier)))
		for resource_id in counts:
			assert(counts[resource_id] == int(system.config.planet_counts[resource_id]))
		if index == 0:
			assert(_find_named(result.bodies, "로카") != null)
			assert(_find_named(result.bodies, "메티아") != null)
			assert(_find_named(result.bodies, "케르반") != null)
		else:
			assert(_count_type(result.bodies, "planet") == counts.iron_ore + counts.methane + counts.ice)
			assert(_count_type(result.bodies, "derelict") == int(system.config.derelict_count))
			assert(_count_type(result.bodies, "nebula") == int(system.config.nebula_count))
			assert(_count_type(result.bodies, "comet") == int(system.config.comet_count))
			assert(_find_named(result.bodies, "로카") == null)
			assert(_find_named(result.bodies, "메티아") == null)
			assert(_find_named(result.bodies, "케르반") == null)
			if system.type == "mixed":
				assert(_count_type(result.bodies, "moon") == 6)
			for body in result.bodies:
				assert(result.ship_start.distance_to(body.space_position) >= body.radius + 250.0 - 0.01)
	assert(type_counts.ice >= 2)
	assert(type_counts.methane >= 2)
	assert(type_counts.metal >= 2)


func _test_state_persistence() -> void:
	_gs.generate_universe(20261226)
	_gs.reset_progress()
	var start_id: String = _gs.current_system_id
	var target_body = _gs.landable_bodies[0]
	var target_id: String = target_body.id
	_gs.set_resource_node_remaining(target_id, 0, 0)
	var derelict = null
	for body in _gs.bodies:
		if body.body_type == "derelict":
			derelict = body
			break
	assert(derelict != null)
	derelict.reward_claimed = true
	_gs.fuel = 43.0
	_gs.hull = 71.0
	_gs.oxygen = 62.0
	_gs.resource_counts["ice"] = 4
	var destination_id := String(_gs.galaxy_systems[1].id)
	assert(_gs.switch_system(destination_id))
	assert(_gs.galaxy_systems[1].visited)
	assert(_gs.switch_system(start_id))
	assert(_gs.get_resource_node_state(target_id, 0).remaining == 0)
	assert(_gs.get_body_by_id(derelict.id).reward_claimed)
	assert(is_equal_approx(_gs.fuel, 43.0))
	assert(is_equal_approx(_gs.hull, 71.0))
	assert(is_equal_approx(_gs.oxygen, 62.0))
	assert(_gs.get_resource_count("ice") == 4)


func _find_named(bodies: Array, body_name: String):
	for body in bodies:
		if body.display_name == body_name:
			return body
	return null


func _count_type(bodies: Array, body_type: String) -> int:
	var count := 0
	for body in bodies:
		if body.body_type == body_type:
			count += 1
	return count
