extends SceneTree

const StoryStateScript = preload("res://scripts/story_state.gd")
const GalaxyGeneratorScript = preload("res://scripts/galaxy_generator.gd")

var _failures: Array[String] = []
var _gs: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node("GameState")
	_gs.auto_change_scenes = false
	_test_generation(100)
	_test_state_machine()
	await _test_scene_flow()
	if _failures.is_empty():
		print("M6 story tests passed (100 seeds)")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _test_generation(seed_count: int) -> void:
	for seed_value in range(1, seed_count + 1):
		_gs.generate_universe(seed_value)
		_gs.reset_progress()
		var systems: Array = _gs.galaxy_systems
		var start_id := String(systems[0].id)
		var story_id := String(_gs.story.story_system_id)
		var story_sites := 0
		for system in systems:
			if bool(system.config.get("story_site", false)):
				story_sites += 1
		_check(systems.size() == Tuning.GALAXY_SYSTEM_COUNT, "seed %d: galaxy size" % seed_value)
		_check(story_sites == 1, "seed %d: exactly one story site" % seed_value)
		_check(not story_id.is_empty() and story_id != start_id, "seed %d: story system is not start" % seed_value)
		var hops: Dictionary = StoryStateScript.warp_hops(systems, start_id)
		_check(hops.has(story_id), "seed %d: story system reachable" % seed_value)
		if hops.has(story_id):
			_check(int(hops[story_id]) >= 1 and int(hops[story_id]) <= Tuning.STORY_MAX_WARP_HOPS, "seed %d: story hop limit" % seed_value)
		for body in _gs.bodies:
			_check(body.story_role != StoryStateScript.MATERIAL_ROLE, "seed %d: start has no material source" % seed_value)
		var story_system: Dictionary = _gs.get_system_by_id(story_id)
		_check(not story_system.is_empty(), "seed %d: story system exists" % seed_value)
		if story_system.is_empty():
			continue
		_check(_gs.switch_system(story_id), "seed %d: story system loads" % seed_value)
		var material_count := 0
		var derelict_count := 0
		for body in _gs.bodies:
			if body.body_type == "derelict":
				derelict_count += 1
			if body.story_role == StoryStateScript.MATERIAL_ROLE:
				material_count += 1
				_check(body.display_name == "폐우주선 이카루스", "seed %d: Icarus name" % seed_value)
				_check(body.dockable, "seed %d: Icarus dockable" % seed_value)
			_check(_gs.ship_start.distance_to(body.space_position) >= float(body.radius) + Tuning.GALAXY_ARRIVAL_CLEARANCE - 0.01, "seed %d: arrival clearance %s" % [seed_value, body.id])
		_check(material_count == 1, "seed %d: exactly one material source" % seed_value)
		_check(derelict_count == int(story_system.config.derelict_count), "seed %d: derelict count preserved" % seed_value)
		var planet_counts := {"iron_ore": 0, "methane": 0, "ice": 0}
		var nebula_count := 0
		var comet_count := 0
		var moon_count := 0
		for body in _gs.bodies:
			match body.body_type:
				"planet":
					planet_counts[body.resource_id] += 1
				"nebula":
					nebula_count += 1
				"comet":
					comet_count += 1
				"moon":
					moon_count += 1
		for resource_id in planet_counts:
			_check(planet_counts[resource_id] == int(story_system.config.planet_counts[resource_id]), "seed %d: %s planet count" % [seed_value, resource_id])
		_check(nebula_count == int(story_system.config.nebula_count), "seed %d: nebula count preserved" % seed_value)
		_check(comet_count == int(story_system.config.comet_count), "seed %d: comet count preserved" % seed_value)
		if story_system.type == "mixed":
			_check(moon_count == 6, "seed %d: mixed moon count preserved" % seed_value)


func _test_state_machine() -> void:
	_gs.generate_universe(42)
	_gs.reset_progress()
	var story = _gs.story
	var start_id := String(_gs.current_system_id)
	var story_id := String(story.story_system_id)
	_check(story.stage == StoryStateScript.Stage.SEARCHING, "initial story stage")
	_check(story.earth_link == StoryStateScript.EarthLink.CONNECTED, "initial Earth link")
	_check(story.boundary_drive_charges == 0, "initial drive charges")
	_check(not story.boundary_signal_visible(), "initial boundary hidden")
	var first_id := ""
	for system in _gs.galaxy_systems:
		var system_id := String(system.id)
		if system_id == start_id or system_id == story_id:
			continue
		var distance: float = _gs.get_system_by_id(start_id).position.distance_to(system.position)
		if distance <= GalaxyGeneratorScript.WARP_RANGE:
			first_id = system_id
			break
	_check(not first_id.is_empty(), "normal warp setup target")
	if not first_id.is_empty():
		_check(_gs.switch_system(first_id), "normal warp switch")
		_check(story.earth_link == StoryStateScript.EarthLink.DELAYED, "first warp delays Earth link")
	_check(_gs.switch_system(story_id), "story system switch")
	_check(story.earth_link == StoryStateScript.EarthLink.ONE_WAY, "story system makes Earth link one way")
	_check(story.on_material_discovered(), "material discovery accepted")
	_check(story.stage == StoryStateScript.Stage.MATERIAL_FOUND, "material found stage")
	_check(story.earth_link == StoryStateScript.EarthLink.LOST, "discovery loses Earth link")
	_check(not story.on_material_discovered(), "material discovery is one time")
	_check(story.install_boundary_drive(), "drive installation accepted")
	_check(story.stage == StoryStateScript.Stage.DRIVE_READY, "drive ready stage")
	_check(story.boundary_drive_charges == 1, "one drive charge")
	_check(story.boundary_signal_visible(), "boundary revealed")
	_check(not story.can_cross_boundary(start_id), "wrong system cannot cross")
	_check(not story.begin_boundary_crossing(start_id), "wrong system crossing rejected")
	_check(story.boundary_drive_charges == 1, "rejected crossing preserves charge")
	_check(story.begin_boundary_crossing(story_id), "story system crossing accepted")
	_check(story.stage == StoryStateScript.Stage.CROSSING, "crossing stage")
	_check(story.boundary_drive_charges == 0, "crossing consumes charge")
	_check(not story.begin_boundary_crossing(story_id), "crossing cannot repeat")
	story.finish_ending()
	_check(story.stage == StoryStateScript.Stage.ENDED, "ending stage")
	story.reset_progress()
	_check(story.stage == StoryStateScript.Stage.SEARCHING and story.earth_link == StoryStateScript.EarthLink.CONNECTED and story.boundary_drive_charges == 0, "story reset")


func _spawn_space(make_current: bool = false) -> Node:
	var scene = load("res://scenes/space_scene.tscn").instantiate()
	root.add_child(scene)
	if make_current:
		current_scene = scene
		scene._show_intro_if_needed()
	await process_frame
	scene.set_process(false)
	scene.set_physics_process(false)
	scene._ending_screen.set_process(false)
	return scene


func _key(keycode: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.pressed = true
	return event


func _click(control: Control) -> void:
	await _click_at(control.get_global_rect().get_center())


func _click_at(center: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = center
	motion.global_position = center
	root.push_input(motion, true)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = center
	press.global_position = center
	press.pressed = true
	root.push_input(press, true)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = center
	release.global_position = center
	release.pressed = false
	root.push_input(release, true)
	await process_frame


func _tap(control: Control) -> void:
	var center := control.get_global_rect().get_center()
	var press := InputEventScreenTouch.new()
	press.index = 0
	press.position = center
	press.pressed = true
	root.push_input(press, true)
	var release := InputEventScreenTouch.new()
	release.index = 0
	release.position = center
	release.pressed = false
	root.push_input(release, true)
	await process_frame


func _find_body_node(scene: Node, story_body: bool):
	for node in scene._body_nodes:
		if story_body and node.data.story_role == StoryStateScript.MATERIAL_ROLE:
			return node
		if not story_body and node.data.body_type == "derelict" and node.data.story_role != StoryStateScript.MATERIAL_ROLE:
			return node
	return null


func _dock(scene: Node, target: Node) -> void:
	scene.ship.position = target.position
	scene.ship.velocity = Vector2.ZERO
	scene._try_docking()


func _test_scene_flow() -> void:
	_gs.generate_universe(42)
	_gs.reset_progress()
	_gs.auto_change_scenes = true
	var start_scene = await _spawn_space(true)
	_check(start_scene._is_story_open(), "opening record appears")
	_check(_gs.story.intro_seen, "opening record marked seen")
	start_scene._input(_key(KEY_ENTER))
	_check(not start_scene._is_story_open(), "opening record closes")
	start_scene._show_intro_if_needed()
	_check(not start_scene._is_story_open(), "opening record does not repeat")
	var ordinary = _find_body_node(start_scene, false)
	_check(ordinary != null, "ordinary derelict exists")
	if ordinary != null:
		var before_ice: int = _gs.get_resource_count("ice")
		_dock(start_scene, ordinary)
		_check(_gs.story.stage == StoryStateScript.Stage.SEARCHING, "ordinary derelict does not advance story")
		_check(_gs.get_resource_count("ice") == before_ice + 2, "ordinary derelict keeps normal reward")
	start_scene.queue_free()
	await process_frame
	current_scene = null
	_gs.auto_change_scenes = false
	var story_id := String(_gs.story.story_system_id)
	_check(_gs.switch_system(story_id), "scene story system setup")
	var scene = await _spawn_space()
	var target = _find_body_node(scene, true)
	_check(target != null, "scene Icarus exists")
	if target == null:
		scene.queue_free()
		await process_frame
		return
	_dock(scene, target)
	_check(_gs.story.stage == StoryStateScript.Stage.MATERIAL_FOUND, "scene discovery stage")
	_check(_gs.story.earth_link == StoryStateScript.EarthLink.LOST, "scene discovery Earth loss")
	_check(scene._is_story_open(), "material choice opens")
	_check(_gs.story.boundary_drive_charges == 0 and not _gs.story.boundary_signal_visible(), "choice has no drive yet")
	await process_frame
	await _tap(scene._story_panel._cancel)
	_check(not scene._is_story_open(), "material choice cancels with touch")
	_check(_gs.story.stage == StoryStateScript.Stage.MATERIAL_FOUND, "cancel preserves material stage")
	_check(_gs.story.boundary_drive_charges == 0 and not _gs.story.boundary_signal_visible(), "cancel consumes nothing")
	_dock(scene, target)
	_check(scene._is_story_open(), "re-docking reopens choice")
	await process_frame
	await _click(scene._story_panel._confirm)
	_check(not scene._is_story_open(), "drive confirmation closes with mouse")
	_check(_gs.story.stage == StoryStateScript.Stage.DRIVE_READY, "scene drive ready")
	_check(_gs.story.boundary_drive_charges == 1 and _gs.story.boundary_signal_visible(), "scene drive charge and marker")
	scene.queue_free()
	await process_frame
	var start_id := String(_gs.galaxy_systems[0].id)
	_check(_gs.switch_system(start_id), "wrong system setup")
	var wrong_scene = await _spawn_space()
	wrong_scene._open_galaxy_map()
	wrong_scene._request_warp(StoryStateScript.BOUNDARY_ID)
	_check(wrong_scene._phase == wrong_scene.Phase.PLAYING and not wrong_scene._is_story_open(), "wrong system boundary request rejected")
	_check(wrong_scene.hud.notice_text.find("접근계") >= 0, "wrong system boundary notice")
	_check(_gs.story.boundary_drive_charges == 1, "wrong system request preserves charge")
	wrong_scene.queue_free()
	await process_frame
	_check(_gs.switch_system(story_id), "return to story system")
	scene = await _spawn_space()
	_check(_gs.story.stage == StoryStateScript.Stage.DRIVE_READY and _gs.story.boundary_drive_charges == 1, "drive persists across systems")
	scene._open_galaxy_map()
	_check(scene._galaxy_map.visible, "galaxy map opens for boundary")
	await process_frame
	var map: Control = scene._galaxy_map
	_check(map._map_rect.size.x > 0.0 and map._map_rect.size.y > 0.0, "galaxy map layout is ready")
	await _click_at(map._map_point(_gs.story.boundary_position))
	_check(map.selected_system_id == StoryStateScript.BOUNDARY_ID, "boundary marker selects with mouse")
	scene._request_warp(StoryStateScript.BOUNDARY_ID)
	_check(scene._is_story_open() and scene._phase == scene.Phase.PLAYING, "boundary confirmation opens")
	scene._input(_key(KEY_ESCAPE))
	_check(not scene._is_story_open() and _gs.story.boundary_drive_charges == 1, "boundary cancellation preserves charge")
	scene._request_warp(StoryStateScript.BOUNDARY_ID)
	var fuel_before: float = scene.ship.fuel
	scene._input(_key(KEY_ENTER))
	_check(scene._phase == scene.Phase.WARP, "boundary crossing starts warp")
	_check(_gs.story.stage == StoryStateScript.Stage.CROSSING, "scene crossing stage")
	_check(_gs.story.boundary_drive_charges == 0, "scene crossing consumes charge")
	_check(is_equal_approx(scene.ship.fuel, fuel_before), "boundary crossing uses no normal fuel")
	scene._update_warp(Tuning.GALAXY_WARP_DURATION + 0.1)
	_check(scene._phase == scene.Phase.ENDING, "boundary reaches ending")
	_check(scene._ending_screen.visible, "ending screen visible")
	_check(not scene._ending_screen.can_restart(), "restart locked at ending start")
	_check(not scene.ship.control_enabled, "ending disables ship control")
	var ending_position: Vector2 = scene.ship.position
	scene._physics_process(0.1)
	_check(scene.ship.position == ending_position, "ending freezes physics")
	scene._ending_screen._process(Tuning.STORY_ENDING_WHITEOUT_TIME)
	_check(_gs.story.stage == StoryStateScript.Stage.ENDED, "whiteout finishes story")
	_check(not scene.starfield.visible and not scene.planet_root.visible and not scene.ship.visible, "whiteout hides world")
	_check(not scene.hud.visible and not scene.resource_hud.visible, "whiteout hides HUD")
	_check(is_equal_approx(scene.ship.thrust_power, 0.0) and not scene.ship.thrusting, "whiteout turns engine off")
	_check(not scene._ending_screen.can_restart(), "restart remains locked during ending text")
	scene._ending_screen._process(Tuning.STORY_ENDING_RESTART_TIME)
	_check(scene._ending_screen.can_restart(), "ending enables restart")
	scene._input(_key(KEY_R))
	_check(scene._phase == scene.Phase.PLAYING, "restart returns to play")
	_check(String(_gs.current_system_id) == String(_gs.galaxy_systems[0].id), "restart returns to start")
	_check(_gs.story.stage == StoryStateScript.Stage.SEARCHING and _gs.story.earth_link == StoryStateScript.EarthLink.CONNECTED, "restart resets story")
	_check(_gs.story.boundary_drive_charges == 0 and not _gs.story.boundary_signal_visible(), "restart clears drive")
	_check(scene.starfield.visible and scene.planet_root.visible and scene.ship.visible and scene.hud.visible and scene.resource_hud.visible, "restart restores world")
	_check(scene.ship.control_enabled and is_equal_approx(scene.ship.thrust_power, 0.0), "restart restores engine")
	_check(not scene._ending_screen.visible and not scene._is_story_open(), "restart hides ending UI")
	scene.queue_free()
	await process_frame
