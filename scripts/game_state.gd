extends Node

signal scene_change_requested(scene_name: String)

const ShipScript = preload("res://scripts/ship.gd")
const PlanetDataScript = preload("res://scripts/planet_data.gd")

const SPACE_SCENE_PATH := "res://scenes/space_scene.tscn"
const PLANET_SCENE_PATH := "res://scenes/planet_scene.tscn"

var fuel := ShipScript.MAX_FUEL
var hull := ShipScript.MAX_HULL
var current_planet := 0
var last_landing_result := -1
var returning_to_space := false
var return_planet_index := 0
var planets: Array = []

var auto_change_scenes := true


func _ready() -> void:
	_setup_input_actions()
	planets.clear()
	for d in PlanetDataScript.DEFAULTS:
		planets.append(PlanetDataScript.new(d.name, d.kind, d.surface, d.surface2, d.atmo, d.sky_top, d.sky_bottom, d.radius, d.gravity, d.seed, d.pos))
	scene_change_requested.connect(_on_scene_change_requested)


func reset_progress() -> void:
	fuel = ShipScript.MAX_FUEL
	hull = ShipScript.MAX_HULL
	current_planet = 0
	last_landing_result = -1
	returning_to_space = false
	return_planet_index = 0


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


func _add_key_action(action: StringName, keys: Array) -> void:
	if InputMap.has_action(action):
		InputMap.erase_action(action)
	InputMap.add_action(action, 0.2)
	for key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		InputMap.action_add_event(action, event)
