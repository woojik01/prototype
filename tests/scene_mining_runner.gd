extends SceneTree

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var game_state = root.get_node("GameState")
	game_state.auto_change_scenes = false
	game_state.reset_progress()
	game_state.current_planet = 0
	var data = game_state.planets[0]
	var angle: float = load("res://scripts/resource_node.gd").generate_angles(data.terrain_seed)[0]
	game_state.handoff_angle = angle
	game_state.handoff_ship_angle = angle
	var scene = load("res://scenes/planet_scene.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	scene.set_physics_process(false)
	scene.astronaut.set_physics_process(false)
	scene._finish_landing()
	scene._touch_input_active = true
	scene._apply_input_mode()
	scene.astronaut.set_polar_state(angle)
	scene._update_explore(0.016)
	scene._mining_controller.update_mining(0.016, 0.0, 0.0, false, true)
	scene._update_prompt()
	_check(scene._mining_controller.current_node != null, "scene target")
	_check(scene._mining_button.visible, "scene mining button")
	_check(scene._mining_button.focus_mode == Control.FOCUS_NONE, "mining button focus")
	for i in 9:
		scene._mining_controller.update_mining(0.1, 1.0, 0.0, false, true)
	_check(game_state.get_resource_count(data.resource_id) == 1, "scene resource gain")
	_check(scene._pickup_label.visible, "scene pickup label")
	_check(scene._mining_effect._particles.size() > 0, "scene mining particles")
	scene._update_prompt()
	_check(scene._prompt.text.contains("[채굴] 길게 누르기"), "scene mining prompt")
	_check(scene._prompt.text.contains("[이륙]"), "combined takeoff prompt")
	_check(scene._prompt.text.contains("\n"), "combined prompts use separate lines")
	var pickup_bottom: float = scene._pickup_label.position.y + scene._pickup_label.size.y
	_check(pickup_bottom <= scene._prompt_panel.position.y - 10.0, "pickup and prompt spacing")
	scene._touch_input_active = false
	scene._apply_input_mode()
	scene._update_prompt()
	_check(not scene._mining_button.visible, "keyboard hides touch mining button")
	_check(scene._prompt.text.contains("[F] 길게 눌러 채굴"), "keyboard mining prompt")
	scene._touch_input_active = true
	scene._apply_input_mode()
	scene._update_prompt()
	scene.try_takeoff()
	_check(scene._phase == scene.Phase.TAKEOFF, "scene takeoff")
	_check(not scene._mining_controller.mining_active, "takeoff cancels mining")
	scene.queue_free()
	await process_frame
	if _failures.is_empty():
		print("M3 scene mining tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
