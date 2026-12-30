extends SceneTree

var _failures: Array[String] = []
var _game_state: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_game_state = root.get_node("GameState")
	_game_state.auto_change_scenes = false
	_test_oxygen_rules()
	_test_crafting_rules()
	_test_rescue_and_persistence()
	await _test_planet_systems()
	await _test_space_panel()
	if _failures.is_empty():
		print("M4 oxygen and crafting tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _test_oxygen_rules() -> void:
	_game_state.reset_progress()
	_game_state.player_in_ship = false
	_game_state.set_oxygen(100.0)
	_game_state.drain_oxygen(2.0, false)
	_check(is_equal_approx(_game_state.oxygen, 100.0), "oxygen does not drain while inactive")
	_game_state.drain_oxygen(1.0, true)
	_check(absf(_game_state.oxygen - 99.65) < 0.001, "oxygen drains at 0.35 per second")
	_game_state.drain_oxygen(1.0, false)
	_check(absf(_game_state.oxygen - 99.65) < 0.001, "oxygen pause preserves value")
	_game_state.set_oxygen(80.0)
	_game_state.player_in_ship = true
	_game_state.drain_oxygen(1.0, false)
	_check(is_equal_approx(_game_state.oxygen, 80.0), "ship flight does not drain oxygen")
	var hud = load("res://scripts/hud.gd").new()
	_game_state.set_oxygen(30.0)
	_check(hud.oxygen_warning_active(), "low oxygen warning at 30")
	_game_state.set_oxygen(31.0)
	_check(not hud.oxygen_warning_active(), "low oxygen warning clears above 30")
	hud.free()


func _test_crafting_rules() -> void:
	_game_state.reset_progress()
	_game_state.player_in_ship = false
	_check(not _game_state.can_open_crafting(111.0), "crafting rejected outside ship range")
	_check(_game_state.can_open_crafting(110.0), "crafting uses existing ship range")
	_game_state.player_in_ship = true
	_check(_game_state.can_open_crafting(9999.0), "crafting allowed while aboard")
	_game_state.reset_progress()
	_game_state.gain_resource("ice", 1)
	_game_state.gain_resource("methane", 1)
	_game_state.gain_resource("iron_ore", 1)
	_game_state.set_oxygen(50.0)
	_game_state.fuel = 50.0
	_game_state.hull = 50.0
	var oxygen_result: Dictionary = _game_state.craft_recipe(0)
	_check(bool(oxygen_result["success"]), "ice recipe succeeds")
	_check(_game_state.get_resource_count("ice") == 0, "ice recipe consumes one ice")
	_check(absf(_game_state.oxygen - 90.0) < 0.001, "ice restores 40 oxygen")
	var fuel_result: Dictionary = _game_state.craft_recipe(1)
	_check(bool(fuel_result["success"]), "methane recipe succeeds")
	_check(_game_state.get_resource_count("methane") == 0, "methane recipe consumes one methane")
	_check(absf(_game_state.fuel - 65.0) < 0.001, "methane restores 15 fuel")
	var hull_result: Dictionary = _game_state.craft_recipe(2)
	_check(bool(hull_result["success"]), "iron recipe succeeds")
	_check(_game_state.get_resource_count("iron_ore") == 0, "iron recipe consumes one ore")
	_check(absf(_game_state.hull - 62.0) < 0.001, "iron restores 12 hull")
	_game_state.reset_progress()
	_game_state.set_oxygen(100.0)
	_game_state.gain_resource("ice", 1)
	var full_result: Dictionary = _game_state.craft_recipe(0)
	_check(not bool(full_result["success"]), "full gauge rejects crafting")
	_check(_game_state.get_resource_count("ice") == 1, "full gauge does not consume material")
	_check(String(full_result["reason"]) == "게이지 가득 참", "full gauge reason")
	_game_state.reset_progress()
	_game_state.set_oxygen(50.0)
	var empty_result: Dictionary = _game_state.craft_recipe(0)
	_check(not bool(empty_result["success"]), "missing material rejects crafting")
	_check(String(empty_result["reason"]) == "재료 부족", "missing material reason")
	_check(is_equal_approx(_game_state.oxygen, 50.0), "failed crafting preserves gauge")


func _test_rescue_and_persistence() -> void:
	_game_state.reset_progress()
	_game_state.gain_resource("ice", 3)
	_game_state.gain_resource("methane", 1)
	_game_state.gain_resource("iron_ore", 4)
	_game_state.set_oxygen(0.1)
	_game_state.drain_oxygen(1.0, true)
	_check(is_equal_approx(_game_state.oxygen, 25.0), "depletion sets emergency oxygen")
	_check(_game_state.get_resource_count("ice") == 2, "rescue keeps three quarters of ice")
	_check(_game_state.get_resource_count("methane") == 0, "rescue rounds a single resource down")
	_check(_game_state.get_resource_count("iron_ore") == 3, "rescue keeps three quarters of ore")
	_game_state.set_oxygen(77.0)
	_game_state.fuel = 63.0
	_game_state.hull = 44.0
	_game_state.gain_resource("ice", 2)
	_game_state.set_resource_node_remaining("kerban", 0, 0)
	_game_state.current_planet = 1
	_check(is_equal_approx(_game_state.oxygen, 77.0), "oxygen persists across planet index")
	_check(is_equal_approx(_game_state.fuel, 63.0) and is_equal_approx(_game_state.hull, 44.0), "ship stats persist across planet index")
	_check(_game_state.get_resource_count("ice") == 4, "resources persist across planet index")
	_check(int(_game_state.get_resource_node_state("kerban", 0)["remaining"]) == 0, "mined node persists across planet index")
	_game_state.reset_progress()
	_check(is_equal_approx(_game_state.oxygen, 100.0), "restart resets oxygen")
	_check(_game_state.get_resource_count("ice") == 0, "restart resets resources")
	_check(int(_game_state.get_resource_node_state("kerban", 0)["remaining"]) == 3, "restart resets nodes")


func _spawn_planet() -> Node:
	var scene = load("res://scenes/planet_scene.tscn").instantiate()
	scene.set_process(false)
	scene.set_physics_process(false)
	root.add_child(scene)
	return scene


func _test_planet_systems() -> void:
	_game_state.reset_progress()
	_game_state.current_planet = 0
	_game_state.handoff_angle = 0.0
	_game_state.handoff_ship_angle = 0.0
	var scene = _spawn_planet()
	await process_frame
	scene.astronaut.set_physics_process(false)
	scene._finish_landing()
	scene.astronaut.set_polar_state(scene._landing_angle)
	scene._update_explore(0.0)
	_game_state.set_oxygen(100.0)
	_check(scene._oxygen_drain_active(), "surface exploration enables oxygen drain")
	scene._process(1.0)
	_check(absf(_game_state.oxygen - 99.65) < 0.001, "scene drains oxygen on surface")
	_check(InputMap.has_action("craft"), "craft input action exists")
	var craft_event := InputEventKey.new()
	craft_event.physical_keycode = KEY_C
	craft_event.pressed = true
	scene._input(craft_event)
	_check(scene._is_crafting_open(), "C key opens near-ship crafting panel")
	_game_state.gain_resource("ice", 1)
	_game_state.set_oxygen(50.0)
	var before_oxygen: float = _game_state.oxygen
	scene._process(1.0)
	_check(is_equal_approx(_game_state.oxygen, before_oxygen), "open panel pauses oxygen drain")
	var before_theta: float = scene.astronaut.theta
	scene.astronaut.move_axis = 1.0
	scene._physics_process(0.1)
	_check(is_equal_approx(scene.astronaut.theta, before_theta), "open panel blocks movement")
	scene.try_takeoff()
	_check(scene._phase == scene.Phase.EXPLORE, "open panel blocks takeoff")
	var number_event := InputEventKey.new()
	number_event.keycode = KEY_1
	number_event.pressed = true
	scene._input(number_event)
	_check(_game_state.get_resource_count("ice") == 0, "number key crafting consumes material")
	_check(absf(_game_state.oxygen - 90.0) < 0.001, "panel crafting restores oxygen")
	_check(scene._crafting_panel._feedback_label.text == "산소 +40", "panel success feedback")
	scene._input(craft_event)
	_check(not scene._is_crafting_open(), "C key toggles panel closed")
	scene.astronaut.set_polar_state(scene._landing_angle + 0.5)
	scene._update_explore(0.0)
	scene._toggle_crafting()
	_check(not scene._is_crafting_open(), "far crafting key does not open panel")
	_check(scene._notice_label.text == "제작은 우주선 근처에서만 가능", "far crafting notice")
	scene.astronaut.set_polar_state(scene._landing_angle)
	scene._update_explore(0.0)
	scene._toggle_crafting()
	var escape_event := InputEventKey.new()
	escape_event.keycode = KEY_ESCAPE
	escape_event.pressed = true
	scene._input(escape_event)
	_check(not scene._is_crafting_open(), "Escape closes crafting panel")
	scene.astronaut.set_polar_state(1.0)
	scene._update_explore(0.0)
	_game_state.gain_resource("methane", 3)
	_game_state.set_oxygen(0.1)
	_game_state.drain_oxygen(1.0, true)
	_check(is_equal_approx(_game_state.oxygen, 25.0), "scene rescue sets emergency oxygen")
	_check(scene.astronaut.position.distance_to(scene.ship.position) <= scene.INTERACT_RANGE, "rescue moves astronaut beside ship")
	scene._update_explore(0.0)
	_check(absf(wrapf(scene.camera.rotation - (scene.astronaut.theta + PI * 0.5), -PI, PI)) < 0.001, "rescue preserves polar camera orientation")
	_check(scene._notice_label.text == "산소 고갈: 우주선으로 구조됨", "rescue notice")
	_game_state.set_oxygen(80.0)
	scene.try_takeoff()
	_check(_game_state.player_in_ship and not scene._oxygen_drain_active(), "boarding stops oxygen drain")
	scene._process(1.0)
	_check(is_equal_approx(_game_state.oxygen, 80.0), "takeoff transition does not drain oxygen")
	scene.queue_free()
	await process_frame


func _test_space_panel() -> void:
	_game_state.reset_progress()
	_game_state.player_in_ship = true
	var scene = load("res://scenes/space_scene.tscn").instantiate()
	scene.set_process(false)
	scene.set_physics_process(false)
	root.add_child(scene)
	await process_frame
	var craft_event := InputEventKey.new()
	craft_event.physical_keycode = KEY_C
	craft_event.pressed = true
	scene._input(craft_event)
	_check(scene._is_crafting_open(), "aboard C key opens crafting panel")
	_game_state.gain_resource("methane", 1)
	scene.ship.fuel = 50.0
	_game_state.fuel = 50.0
	scene._crafting_panel._rows[1].pressed.emit()
	_check(absf(scene.ship.fuel - 65.0) < 0.001, "space crafting updates ship fuel immediately")
	_check(_game_state.get_resource_count("methane") == 0, "space crafting consumes methane")
	scene._input(craft_event)
	_check(not scene._is_crafting_open(), "aboard C key closes panel")
	_game_state.set_oxygen(33.0)
	scene.restart()
	_check(is_equal_approx(_game_state.oxygen, 100.0), "space restart resets oxygen")
	_check(_game_state.get_resource_count("methane") == 0, "space restart resets resources")
	scene.queue_free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
