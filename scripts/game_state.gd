extends Node

signal scene_change_requested(scene_name: String)
signal resource_gained(resource_id: String, amount: int)
signal resources_reset
signal resource_counts_changed
signal oxygen_changed(value: float)
signal stats_changed
signal rescue_requested
signal craft_completed(recipe_index: int, feedback: String)

const ShipScript = preload("res://scripts/ship.gd")
const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")
const ResourceNodeScript = preload("res://scripts/resource_node.gd")
const UniverseGeneratorScript = preload("res://scripts/universe_generator.gd")
const GalaxyGeneratorScript = preload("res://scripts/galaxy_generator.gd")
const StoryStateScript = preload("res://scripts/story_state.gd")
const ProceduralUniverseScript = preload("res://scripts/procedural_universe.gd")

const SPACE_SCENE_PATH := "res://scenes/space_scene.tscn"
const PLANET_SCENE_PATH := "res://scenes/planet_scene.tscn"

var fuel := ShipScript.MAX_FUEL
var hull := ShipScript.MAX_HULL
var oxygen := Tuning.OXYGEN_START
var player_in_ship := true
var current_planet := 0
var last_landing_result := -1
var returning_to_space := false
var return_planet_index := 0
var return_angle := 0.0        # 이륙한 행성 각도 (우주 복귀 위치)
var handoff_zoom := 1.0
var handoff_angle := 0.0
var handoff_ship_angle := 0.0
var handoff_contact_screen := Vector2(0.0, 129.6)
var handoff_starfield_focus := Vector2.ZERO
var planets: Array = []
var bodies: Array = []
var landable_bodies: Array = []
var universe_seed := 0
var galaxy_seed := 0
var galaxy_systems: Array[Dictionary] = []
var current_system_id := ""
var _saved_body_states: Dictionary = {}
var ship_start := Vector2(1200, 0)
var resource_counts: Dictionary = {}
var resource_node_states: Dictionary = {}
var story = StoryStateScript.new()
var procedural := ProceduralUniverseScript.new()
var procedural_mode := true
var prologue_seen := false
var earth_launch_pending := false
var drive_ready := false
var distance_from_earth := 0.0
var max_distance_from_earth := 0.0

var auto_change_scenes := true


func _ready() -> void:
	_setup_input_actions()
	generate_procedural_universe()
	reset_progress()
	scene_change_requested.connect(_on_scene_change_requested)


func generate_procedural_universe(seed_value: int = Tuning.UNIVERSE_SEED) -> void:
	procedural_mode = true
	procedural.initialize(seed_value)
	universe_seed = procedural.used_seed
	galaxy_seed = universe_seed
	galaxy_systems.clear()
	current_system_id = "procedural"
	story.configure(galaxy_systems)
	_saved_body_states.clear()
	_sync_procedural_bodies()
	current_planet = 0
	return_planet_index = 0
	returning_to_space = false
	player_in_ship = true


func _sync_procedural_bodies() -> void:
	bodies = procedural.bodies
	planets = procedural.planets
	landable_bodies = procedural.landable_bodies
	ship_start = procedural.ship_start


func update_exploration(player_position: Vector2, direction: Vector2, delta: float) -> Dictionary:
	if not procedural_mode:
		return {"changed": false, "emergency_resource": ""}
	var needs := {
		"oxygen": oxygen,
		"fuel": fuel,
		"hull": hull,
		"ice": get_resource_count(ResourceCatalogScript.ICE),
		"methane": get_resource_count(ResourceCatalogScript.METHANE),
		"iron_ore": get_resource_count(ResourceCatalogScript.IRON_ORE),
		"exium": get_resource_count(ResourceCatalogScript.EXIUM),
		"seek_exium": max_distance_from_earth > 1800.0 and not drive_ready and get_resource_count(ResourceCatalogScript.EXIUM) < 2,
	}
	var result: Dictionary = procedural.update_exploration(player_position, direction, delta, needs)
	_sync_procedural_bodies()
	distance_from_earth = player_position.length()
	max_distance_from_earth = maxf(max_distance_from_earth, distance_from_earth)
	story.on_procedural_distance(max_distance_from_earth)
	return result


func complete_prologue() -> void:
	prologue_seen = true
	if not procedural_mode:
		generate_procedural_universe()
	earth_launch_pending = true
	returning_to_space = false
	player_in_ship = true
	if auto_change_scenes:
		get_tree().change_scene_to_file(SPACE_SCENE_PATH)


func begin_edge_crossing() -> bool:
	if not procedural_mode or not drive_ready:
		return false
	return story.begin_procedural_crossing()


func generate_universe(seed_value: int = Tuning.UNIVERSE_SEED) -> void:
	procedural_mode = false
	var galaxy_generator := GalaxyGeneratorScript.new()
	var galaxy_result: Dictionary = galaxy_generator.generate(seed_value)
	if galaxy_result.is_empty():
		push_error("Failed to generate EDGEWARD galaxy")
		return
	galaxy_seed = int(galaxy_result["seed"])
	galaxy_systems = galaxy_result["systems"]
	story.configure(galaxy_systems)
	_saved_body_states.clear()
	for index in galaxy_systems.size():
		var system: Dictionary = galaxy_systems[index]
		system["config"] = _system_generation_config(system, index)
		system["visited"] = index == 0
	current_system_id = String(galaxy_systems[0]["id"])
	if not _load_system(galaxy_systems[0]):
		push_error("Failed to load starting star system")
		return
	universe_seed = galaxy_seed
	current_planet = 0
	return_planet_index = 0


func _system_generation_config(system: Dictionary, index: int) -> Dictionary:
	var kind := String(system["type"])
	var counts := {"iron_ore": 4, "methane": 5, "ice": 6}
	var config := {
		"id_prefix": "" if index == 0 else String(system["id"]),
		"star_name": String(system["name"]),
		"star_scale": float(system["star_scale"]),
		"star_color": system["star_color"],
		"guaranteed_planets": index == 0,
		"planet_counts": counts,
		"planet_scale_min": 0.85,
		"planet_scale_max": 1.2,
		"node_multiplier": 1.0,
		"asteroid_multiplier": 1.0,
		"moon_count": -1,
		"comet_count": 2,
		"derelict_count": 2,
		"nebula_count": 2,
		"story_site": String(system["id"]) == story.story_system_id,
	}
	if index > 0:
		match kind:
			"ice":
				counts = {"iron_ore": 2, "methane": 3, "ice": 9}
				config["comet_count"] = 4
				config["derelict_count"] = 1
				config["nebula_count"] = 1
			"methane":
				counts = {"iron_ore": 3, "methane": 9, "ice": 3}
				config["comet_count"] = 1
				config["derelict_count"] = 2
				config["nebula_count"] = 1
			"metal":
				counts = {"iron_ore": 9, "methane": 3, "ice": 2}
				config["comet_count"] = 0
				config["derelict_count"] = 2
				config["nebula_count"] = 0
				config["asteroid_multiplier"] = 1.8
			"mixed":
				counts = {"iron_ore": 4, "methane": 4, "ice": 4}
				config["moon_count"] = 6
				config["comet_count"] = 0
				config["derelict_count"] = 2
				config["nebula_count"] = 1
			"ruin":
				counts = {"iron_ore": 3, "methane": 3, "ice": 3}
				config["comet_count"] = 0
				config["derelict_count"] = 5
				config["nebula_count"] = 2
			"nebula":
				counts = {"iron_ore": 3, "methane": 4, "ice": 5}
				config["comet_count"] = 0
				config["derelict_count"] = 2
				config["nebula_count"] = 4
		config["guaranteed_planets"] = false
	var distance := Vector2(system["position"]).distance_to(Vector2(galaxy_systems[0]["position"]))
	if distance > Tuning.GALAXY_NODE_DISTANCE_FAR:
		config["node_multiplier"] = Tuning.GALAXY_NODE_MULTIPLIER_FAR
	elif distance >= Tuning.GALAXY_NODE_DISTANCE_MID:
		config["node_multiplier"] = Tuning.GALAXY_NODE_MULTIPLIER_MID
	config["planet_counts"] = counts
	if int(config["moon_count"]) < 0:
		config.erase("moon_count")
	return config


func _load_system(system: Dictionary) -> bool:
	var generator := UniverseGeneratorScript.new()
	var result: Dictionary = generator.generate(int(system["seed"]), system["config"])
	if result.is_empty():
		push_error("Failed to generate star system %s" % String(system["id"]))
		return false
	bodies = result["bodies"]
	planets = result["planets"]
	landable_bodies = result["landable_bodies"]
	ship_start = result["ship_start"]
	system["bodies"] = bodies
	system["planets"] = planets
	system["landable_bodies"] = landable_bodies
	system["ship_start"] = ship_start
	var saved: Dictionary = _saved_body_states.get(String(system["id"]), {})
	for body in bodies:
		if saved.has(body.id):
			var state: Dictionary = saved[body.id]
			body.reward_claimed = bool(state.get("reward_claimed", false))
			body.node_states = state.get("node_states", {}).duplicate(true)
	universe_seed = int(system["seed"])
	return true


func _save_current_system_state() -> void:
	var snapshot: Dictionary = {}
	for body in bodies:
		snapshot[body.id] = {
			"reward_claimed": body.reward_claimed,
			"node_states": body.node_states.duplicate(true),
		}
	_saved_body_states[current_system_id] = snapshot


func get_system_by_id(system_id: String) -> Dictionary:
	for system in galaxy_systems:
		if String(system["id"]) == system_id:
			return system
	return {}


func switch_system(system_id: String) -> bool:
	if system_id == current_system_id:
		return false
	var destination := get_system_by_id(system_id)
	if destination.is_empty():
		return false
	_save_current_system_state()
	if not _load_system(destination):
		return false
	current_system_id = system_id
	story.on_normal_warp_completed(system_id)
	destination["visited"] = true
	current_planet = 0
	return_planet_index = 0
	returning_to_space = false
	player_in_ship = true
	return true


func restart_universe(seed_value: int = Tuning.UNIVERSE_SEED) -> void:
	if procedural_mode:
		generate_procedural_universe(seed_value)
	else:
		generate_universe(seed_value)
	reset_progress()


func get_body_by_id(body_id: String):
	for body in bodies:
		if body.id == body_id:
			return body
	return null


func get_landable_index(body_id: String) -> int:
	for i in landable_bodies.size():
		if landable_bodies[i].id == body_id:
			return i
	return -1


func reset_progress() -> void:
	if procedural_mode and procedural.used_seed != 0:
		generate_procedural_universe(universe_seed)
	story.reset_progress()
	prologue_seen = false
	earth_launch_pending = false
	drive_ready = false
	distance_from_earth = 0.0
	max_distance_from_earth = 0.0
	fuel = ShipScript.MAX_FUEL
	hull = ShipScript.MAX_HULL
	oxygen = Tuning.OXYGEN_START
	player_in_ship = true
	current_planet = 0
	last_landing_result = -1
	returning_to_space = false
	return_planet_index = 0
	return_angle = 0.0
	handoff_zoom = 1.0
	handoff_angle = 0.0
	handoff_ship_angle = 0.0
	handoff_contact_screen = Vector2(0.0, 129.6)
	handoff_starfield_focus = Vector2.ZERO
	reset_resource_progress()
	for body in bodies:
		if body.body_type == "derelict":
			body.reward_claimed = false
	oxygen_changed.emit(oxygen)
	stats_changed.emit()


func resource_node_key(planet_id: String, node_index: int) -> String:
	return "%s:%d" % [planet_id, node_index]


func get_resource_count(resource_id: String) -> int:
	return int(resource_counts.get(resource_id, 0))


func gain_resource(resource_id: String, amount: int = 1) -> void:
	if not ResourceCatalogScript.IDS.has(resource_id) or amount <= 0:
		return
	resource_counts[resource_id] = get_resource_count(resource_id) + amount
	if resource_id == ResourceCatalogScript.EXIUM and story.stage == StoryStateScript.Stage.SEARCHING:
		story.on_material_discovered()
	resource_gained.emit(resource_id, amount)
	resource_counts_changed.emit()


func get_resource_node_state(planet_id: String, node_index: int) -> Dictionary:
	var key := resource_node_key(planet_id, node_index)
	if not resource_node_states.has(key):
		resource_node_states[key] = {"remaining": ResourceNodeScript.RESOURCES_PER_NODE}
	var state: Dictionary = resource_node_states[key]
	var body = get_body_by_id(planet_id)
	if body != null:
		body.node_states[node_index] = state
	return state


func set_resource_node_remaining(planet_id: String, node_index: int, remaining: int) -> void:
	var state := get_resource_node_state(planet_id, node_index)
	state["remaining"] = clampi(remaining, 0, ResourceNodeScript.RESOURCES_PER_NODE)


func reset_resource_progress() -> void:
	resource_counts.clear()
	resource_node_states.clear()
	for resource_id in ResourceCatalogScript.IDS:
		resource_counts[resource_id] = 0
	var state_bodies: Array = landable_bodies if not landable_bodies.is_empty() else planets
	for body in state_bodies:
		body.node_states.clear()
		var angles := ResourceNodeScript.generate_angles(body.terrain_seed, body.node_count)
		for i in angles.size():
			var state := {"remaining": ResourceNodeScript.RESOURCES_PER_NODE}
			resource_node_states[resource_node_key(body.id, i)] = state
			body.node_states[i] = state
	resources_reset.emit()
	resource_counts_changed.emit()


func get_stat_value(stat_id: String) -> float:
	match stat_id:
		"oxygen":
			return oxygen
		"fuel":
			return fuel
		"hull":
			return hull
		"drive":
			return 1.0 if drive_ready else 0.0
		_:
			return 0.0


func get_stat_max(stat_id: String) -> float:
	match stat_id:
		"oxygen":
			return Tuning.OXYGEN_MAX
		"fuel":
			return ShipScript.MAX_FUEL
		"hull":
			return ShipScript.MAX_HULL
		"drive":
			return 1.0
		_:
			return 0.0


func set_oxygen(value: float) -> void:
	oxygen = clampf(value, 0.0, Tuning.OXYGEN_MAX)
	oxygen_changed.emit(oxygen)


func restore_stat(stat_id: String, amount: float) -> float:
	var before := get_stat_value(stat_id)
	var maximum := get_stat_max(stat_id)
	if maximum <= 0.0:
		return 0.0
	match stat_id:
		"oxygen":
			oxygen = clampf(oxygen + amount, 0.0, maximum)
		"fuel":
			fuel = clampf(fuel + amount, 0.0, maximum)
		"hull":
			hull = clampf(hull + amount, 0.0, maximum)
		_:
			return 0.0
	stats_changed.emit()
	if stat_id == "oxygen":
		oxygen_changed.emit(oxygen)
	return get_stat_value(stat_id) - before


func drain_oxygen(delta: float, active: bool, rate_multiplier: float = 1.0) -> void:
	if not active or delta <= 0.0:
		return
	if oxygen <= 0.0:
		rescue_from_oxygen_depletion()
		return
	oxygen = maxf(oxygen - Tuning.OXYGEN_DRAIN_RATE * delta * maxf(rate_multiplier, 0.0), 0.0)
	oxygen_changed.emit(oxygen)
	if oxygen <= 0.0:
		rescue_from_oxygen_depletion()


func rescue_from_oxygen_depletion() -> void:
	if oxygen > 0.0:
		return
	oxygen = Tuning.OXYGEN_EMERGENCY
	for resource_id in ResourceCatalogScript.IDS:
		resource_counts[resource_id] = int(floor(float(get_resource_count(resource_id)) / 2.0))
	resource_counts_changed.emit()
	oxygen_changed.emit(oxygen)
	rescue_requested.emit()


func can_open_crafting(distance_to_ship: float) -> bool:
	return player_in_ship or distance_to_ship <= Tuning.SHIP_INTERACT_RANGE


func crafting_unavailable_reason(recipe_index: int) -> String:
	if recipe_index < 0 or recipe_index >= Tuning.CRAFTING_RECIPES.size():
		return "제작할 수 없음"
	var recipe: Dictionary = Tuning.CRAFTING_RECIPES[recipe_index]
	var stat_id := String(recipe["stat"])
	if stat_id == "drive" and drive_ready:
		return "이미 제작됨"
	var resource_id := String(recipe["resource_id"])
	if get_resource_count(resource_id) < int(recipe["resource_amount"]):
		return "재료 부족"
	if get_stat_value(stat_id) >= get_stat_max(stat_id) - 0.001:
		return "게이지 가득 참"
	return ""


func craft_recipe(recipe_index: int) -> Dictionary:
	var reason := crafting_unavailable_reason(recipe_index)
	if not reason.is_empty():
		return {"success": false, "reason": reason}
	var recipe: Dictionary = Tuning.CRAFTING_RECIPES[recipe_index]
	var resource_id := String(recipe["resource_id"])
	var resource_amount := int(recipe["resource_amount"])
	resource_counts[resource_id] = get_resource_count(resource_id) - resource_amount
	var stat_id := String(recipe["stat"])
	var restored := 0.0
	if stat_id == "drive":
		drive_ready = true
		if story.stage == StoryStateScript.Stage.SEARCHING:
			story.on_material_discovered()
		story.install_boundary_drive()
		restored = 1.0
		stats_changed.emit()
	else:
		restored = restore_stat(stat_id, float(recipe["restore"]))
	var feedback := String(recipe["feedback"])
	resource_counts_changed.emit()
	craft_completed.emit(recipe_index, feedback)
	return {"success": true, "feedback": feedback, "restored": restored}


func request_planet_scene() -> void:
	scene_change_requested.emit("planet")


func request_space_scene() -> void:
	scene_change_requested.emit("space")


func _on_scene_change_requested(scene_name: String) -> void:
	if not auto_change_scenes:
		return
	match scene_name:
		"planet":
			get_tree().change_scene_to_file(PLANET_SCENE_PATH)
		"space":
			get_tree().change_scene_to_file(SPACE_SCENE_PATH)


func _setup_input_actions() -> void:
	_add_key_action("move_left", [KEY_A, KEY_LEFT])
	_add_key_action("move_right", [KEY_D, KEY_RIGHT])
	_add_key_action("move_up", [KEY_W, KEY_UP])
	_add_key_action("move_down", [KEY_S, KEY_DOWN])
	_add_key_action("jump", [KEY_SPACE, KEY_W])
	_add_key_action("interact", [KEY_E])
	_add_key_action("mine", [KEY_F])
	_add_key_action("brake", [KEY_SPACE, KEY_SHIFT])
	_add_key_action("craft", [KEY_C])


func _add_key_action(action: StringName, keys: Array) -> void:
	if InputMap.has_action(action):
		InputMap.erase_action(action)
	InputMap.add_action(action, Tuning.INPUT_DEADZONE)
	for key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		InputMap.action_add_event(action, event)
