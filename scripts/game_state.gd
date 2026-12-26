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
var ship_start := Vector2(1200, 0)
var resource_counts: Dictionary = {}
var resource_node_states: Dictionary = {}

var auto_change_scenes := true


func _ready() -> void:
	_setup_input_actions()
	generate_universe()
	reset_progress()
	scene_change_requested.connect(_on_scene_change_requested)


func generate_universe(seed_value: int = Tuning.UNIVERSE_SEED) -> void:
	var generator := UniverseGeneratorScript.new()
	var result: Dictionary = generator.generate(seed_value)
	bodies = result["bodies"]
	planets = result["planets"]
	landable_bodies = result["landable_bodies"]
	ship_start = result["ship_start"]
	universe_seed = int(result["seed"])
	current_planet = 0
	return_planet_index = 0


func restart_universe(seed_value: int = Tuning.UNIVERSE_SEED) -> void:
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
	var resource_id := String(recipe["resource_id"])
	if get_resource_count(resource_id) < int(recipe["resource_amount"]):
		return "재료 부족"
	var stat_id := String(recipe["stat"])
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
	var restored := restore_stat(stat_id, float(recipe["restore"]))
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
