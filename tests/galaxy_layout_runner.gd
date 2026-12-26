extends SceneTree

const GalaxyGeneratorScript = preload("res://scripts/galaxy_generator.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var baseline: Dictionary = {}
	for seed_value in range(1, 101):
		var generator := GalaxyGeneratorScript.new()
		var result: Dictionary = generator.generate(seed_value)
		assert(not result.is_empty(), "generation failed for seed %d" % seed_value)
		var systems: Array = result.systems
		assert(systems.size() == 16)
		assert(GalaxyGeneratorScript.validate_layout(systems))
		if seed_value == 1:
			for system in systems:
				baseline[system.id] = {"position": system.position, "type": system.type, "seed": system.seed, "star_color": system.star_color}
	var same_generator := GalaxyGeneratorScript.new()
	var same_result: Dictionary = same_generator.generate(1)
	for system in same_result.systems:
		assert(baseline[system.id].position.distance_to(system.position) < 0.0001)
		assert(baseline[system.id].type == system.type)
		assert(baseline[system.id].seed == system.seed)
		assert(baseline[system.id].star_color == system.star_color)
	var other_generator := GalaxyGeneratorScript.new()
	var other_result: Dictionary = other_generator.generate(2)
	var changed := false
	var type_changed := false
	for system in other_result.systems:
		if baseline[system.id].position.distance_to(system.position) > 0.001:
			changed = true
		if baseline[system.id].type != system.type:
			type_changed = true
	assert(changed, "different seeds should change layout")
	assert(type_changed, "different seeds should change system types")
	print("M5.5 galaxy layout tests passed (100 seeds)")
	quit(0)
