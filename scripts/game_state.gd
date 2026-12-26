extends Node

signal scene_change_requested(scene_name: String)
signal resource_gained(resource_id: String, amount: int)
signal resources_reset

const ShipScript = preload("res://scripts/ship.gd")
const PlanetDataScript = preload("res://scripts/planet_data.gd")
const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")
const ResourceNodeScript = preload("res://scripts/resource_node.gd")

const SPACE_SCENE_PATH := "res://scenes/space_scene.tscn"
const PLANET_SCENE_PATH := "res://scenes/planet_scene.tscn"

var fuel := ShipScript.MAX_FUEL
var hull := ShipScript.MAX_HULL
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
var resource_counts: Dictionary = {}
var resource_node_states: Dictionary = {}

var auto_change_scenes := true


func _ready() -> void:
	_setup_input_actions()
	planets.clear()
	for d in PlanetDataScript.DEFAULTS:
		planets.append(PlanetDataScript.new(d))
	reset_resource_progress()
	scene_change_requested.connect(_on_scene_change_requested)


func reset_progress() -> void:
	fuel = ShipScript.MAX_FUEL
	hull = ShipScript.MAX_HULL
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


func resource_node_key(planet_id: String, node_index: int) -> String:
	return "%s:%d" % [planet_id, node_index]


func get_resource_count(resource_id: String) -> int:
	return int(resource_counts.get(resource_id, 0))


func gain_resource(resource_id: String, amount: int = 1) -> void:
	if not ResourceCatalogScript.IDS.has(resource_id) or amount <= 0:
		return
	resource_counts[resource_id] = get_resource_count(resource_id) + amount
	resource_gained.emit(resource_id, amount)


func get_resource_node_state(planet_id: String, node_index: int) -> Dictionary:
	var key := resource_node_key(planet_id, node_index)
	if not resource_node_states.has(key):
		resource_node_states[key] = {"remaining": ResourceNodeScript.RESOURCES_PER_NODE}
	return resource_node_states[key]


func set_resource_node_remaining(planet_id: String, node_index: int, remaining: int) -> void:
	var state := get_resource_node_state(planet_id, node_index)
	state["remaining"] = clampi(remaining, 0, ResourceNodeScript.RESOURCES_PER_NODE)


func reset_resource_progress() -> void:
	resource_counts.clear()
	resource_node_states.clear()
	for resource_id in ResourceCatalogScript.IDS:
		resource_counts[resource_id] = 0
	for planet in planets:
		var angles := ResourceNodeScript.generate_angles(planet.terrain_seed)
		for i in angles.size():
			resource_node_states[resource_node_key(planet.id, i)] = {"remaining": ResourceNodeScript.RESOURCES_PER_NODE}
	resources_reset.emit()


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


func _add_key_action(action: StringName, keys: Array) -> void:
	if InputMap.has_action(action):
		InputMap.erase_action(action)
	InputMap.add_action(action, Tuning.INPUT_DEADZONE)
	for key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		InputMap.action_add_event(action, event)
