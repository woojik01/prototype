extends SceneTree

const ProceduralUniverseScript = preload("res://scripts/procedural_universe.gd")
const StoryStateScript = preload("res://scripts/story_state.gd")

var _failures: Array[String] = []
var _gs: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node("GameState")
	_gs.auto_change_scenes = false
	_test_generation_determinism_and_types()
	_test_streaming_state_persistence()
	_test_emergency_resources()
	_test_high_speed_streaming()
	_test_crafting_and_edge_state()
	await _test_prologue_launch_and_voyage_scene()
	if _failures.is_empty():
		print("Procedural voyage tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _test_generation_determinism_and_types() -> void:
	var first := ProceduralUniverseScript.new()
	var second := ProceduralUniverseScript.new()
	first.initialize(42)
	second.initialize(42)
	_compare_active_bodies(first.bodies, second.bodies, "initial deterministic bodies")
	var required := ["planet", "asteroid", "meteor", "nebula", "cluster", "exotic_matter", "star", "derelict"]
	var found: Dictionary = {}
	for x in range(-3, 4):
		for y in range(-3, 4):
			var position := Vector2(float(x), float(y)) * ProceduralUniverseScript.CHUNK_SIZE
			first.update_exploration(position, Vector2.RIGHT, 0.0, {})
			second.update_exploration(position, Vector2.RIGHT, 0.0, {})
			for body in first.bodies:
				found[body.body_type] = true
			_compare_active_bodies(first.bodies, second.bodies, "streamed deterministic bodies %d,%d" % [x, y])
			_check(first.active_chunk_count() <= 9, "active chunk bound %d,%d" % [x, y])
	for body_type in required:
		_check(found.has(body_type), "generated body type %s" % body_type)


func _compare_active_bodies(first: Array, second: Array, context: String) -> void:
	_check(first.size() == second.size(), "%s count" % context)
	var second_by_id: Dictionary = {}
	for body in second:
		second_by_id[body.id] = body
	for body in first:
		_check(second_by_id.has(body.id), "%s id %s" % [context, body.id])
		if second_by_id.has(body.id):
			var other = second_by_id[body.id]
			_check(body.space_position.distance_to(other.space_position) < 0.001, "%s position %s" % [context, body.id])
			_check(body.body_type == other.body_type, "%s type %s" % [context, body.id])


func _test_streaming_state_persistence() -> void:
	var generator := ProceduralUniverseScript.new()
	generator.initialize(7)
	var target = null
	for position in [Vector2.ZERO, Vector2(4400.0, -2200.0), Vector2(-6600.0, 4400.0), Vector2(8800.0, 6600.0)]:
		generator.update_exploration(position, Vector2.RIGHT, 0.0, {})
		for body in generator.bodies:
			var coord: Vector2i = generator.chunk_coord(body.space_position)
			if body.landable and not generator._persistent_chunks.has(coord):
				target = body
				break
		if target != null:
			break
	_check(target != null, "generated landable target exists")
	if target == null:
		return
	var target_id: String = target.id
	var target_position: Vector2 = target.space_position
	target.node_states[0] = {"remaining": 1}
	generator.update_exploration(Vector2(50000.0, 50000.0), Vector2.RIGHT, 0.0, {})
	_check(generator.get_body_by_id(target_id) == null, "distant body unloaded")
	generator.update_exploration(target_position, Vector2.RIGHT, 0.0, {})
	var restored = generator.get_body_by_id(target_id)
	_check(restored != null, "distant body regenerated")
	if restored != null:
		_check(restored.space_position.distance_to(target_position) < 0.001, "regenerated position stable")
		_check(int(restored.node_states.get(0, {}).get("remaining", 3)) == 1, "mined state survives chunk reload")


func _test_emergency_resources() -> void:
	var generator := ProceduralUniverseScript.new()
	# M8: 기본 모드에서는 자동 생성하지 않는다. assisted_mode에서만 M7 정책을 검증한다.
	generator.assisted_mode = true
	generator.initialize(11)
	var result: Dictionary = generator.update_exploration(Vector2.ZERO, Vector2.RIGHT, 0.0, {"oxygen": 10.0, "ice": 0})
	_check(String(result["emergency_resource"]) == "ice", "critical oxygen spawns ice")
	var cache = generator.get_body_by_id("emergency_%d_1" % generator.used_seed)
	_check(cache != null and cache.emergency and cache.dockable, "emergency cache is dockable")
	if cache != null:
		_check(cache.space_position.x > 0.0, "emergency cache spawns ahead")
		_check(cache.space_position.length() >= ProceduralUniverseScript.EMERGENCY_MIN_DISTANCE - 0.01, "emergency cache minimum distance")
		_check(cache.space_position.length() <= ProceduralUniverseScript.EMERGENCY_MAX_DISTANCE + 0.01, "emergency cache maximum distance")
	result = generator.update_exploration(Vector2.ZERO, Vector2.RIGHT, 0.0, {"fuel": 5.0, "methane": 0})
	_check(String(result["emergency_resource"]).is_empty(), "emergency cooldown prevents spam")
	result = generator.update_exploration(Vector2.ZERO, Vector2.RIGHT, 11.0, {"fuel": 5.0, "methane": 0})
	_check(String(result["emergency_resource"]) == "methane", "critical fuel spawns methane")
	result = generator.update_exploration(Vector2.ZERO, Vector2.RIGHT, 11.0, {"seek_exium": true, "exium": 1})
	_check(String(result["emergency_resource"]) == "exium", "missing drive material spawns exium")


func _test_high_speed_streaming() -> void:
	var generator := ProceduralUniverseScript.new()
	generator.initialize(2026)
	var position := Vector2.ZERO
	var frames := int(ceil(Tuning.UNIVERSE_EDGE_DISTANCE / (Tuning.DRIVE_SPEED_CAP / 60.0))) + 240
	for index in frames:
		position += Vector2.RIGHT * (Tuning.DRIVE_SPEED_CAP / 60.0)
		generator.update_exploration(position, Vector2.RIGHT, 1.0 / 60.0, {})
		_check(generator.active_chunk_count() <= 9, "high speed active chunk bound frame %d" % index)
	_check(position.x >= Tuning.UNIVERSE_EDGE_DISTANCE, "high speed simulation crosses universe edge")
	_check(generator._chunks.size() <= 24, "retired chunks are unloaded during high speed travel")
	_check(not generator.bodies.is_empty(), "high speed destination has generated bodies")


func _test_crafting_and_edge_state() -> void:
	_gs.generate_procedural_universe(42)
	_gs.reset_progress()
	_gs.gain_resource("exium", 1)
	var failed: Dictionary = _gs.craft_recipe(Tuning.DRIVE_RECIPE_INDEX)
	_check(not bool(failed["success"]), "drive requires the M8 prerequisite chain")
	_check(String(failed["reason"]) == "아르고 조사 필요", "drive is blocked by the Argo investigation")
	_check(not _gs.drive_ready, "failed drive craft preserves state")
	_gs.investigate_argo()
	_gs.on_landed(0)
	_gs.gain_resource("iron_ore", 2, "mining")
	_check(not _gs.can_recover_exium(), "exium stays locked until the decoder exists")
	_check(bool(_gs.craft_recipe(Tuning.DECODER_RECIPE_INDEX)["success"]), "signal decoder crafts from mined iron")
	_check(_gs.can_recover_exium(), "landing, mining, Argo and decoder unlock exium")
	_gs.gain_resource("exium", 1)
	_check(_gs.story.stage == StoryStateScript.Stage.MATERIAL_FOUND, "exium discovery advances story")
	var crafted: Dictionary = _gs.craft_recipe(Tuning.DRIVE_RECIPE_INDEX)
	_check(bool(crafted["success"]), "drive crafting succeeds")
	_check(_gs.drive_ready and _gs.get_resource_count("exium") == 0, "drive consumes exium")
	_check(_gs.story.stage == StoryStateScript.Stage.DRIVE_READY, "drive readies boundary crossing")
	_check(String(_gs.crafting_unavailable_reason(Tuning.DRIVE_RECIPE_INDEX)) == "이미 제작됨", "duplicate drive rejected")
	_check(not _gs.begin_edge_crossing(), "edge crossing requires stabilized boundary gates")
	_gs.nav_gates_cleared = Tuning.NAV_GATE_MIN_CLEARED
	_check(_gs.begin_edge_crossing(), "edge crossing accepts prepared drive")
	_check(not _gs.begin_edge_crossing(), "edge crossing cannot repeat")
	_gs.story.finish_ending()
	_check(_gs.story.stage == StoryStateScript.Stage.ENDED, "edge ending completes")


func _test_prologue_launch_and_voyage_scene() -> void:
	_gs.generate_procedural_universe(42)
	_gs.reset_progress()
	var prologue = load("res://scenes/prologue.tscn").instantiate()
	root.add_child(prologue)
	await process_frame
	prologue.set_process(false)
	_check(prologue.get_child(0) is ColorRect and prologue.get_child(0).color == Color.BLACK, "prologue has black background")
	_check(prologue.line_index == 0 and not prologue._speaker.text.is_empty(), "prologue starts with dialogue speaker")
	prologue._input(_key(KEY_ENTER))
	_check(prologue._dialogue.visible_characters == prologue._dialogue.text.length(), "first input reveals dialogue")
	prologue._input(_key(KEY_ENTER))
	_check(prologue.line_index == 1, "second input advances dialogue")
	prologue.line_index = prologue.LINES.size() - 1
	prologue._show_line()
	prologue._dialogue.visible_characters = prologue._dialogue.text.length()
	prologue._input(_key(KEY_ENTER))
	_check(_gs.prologue_seen and _gs.earth_launch_pending, "prologue completion prepares Earth launch")
	prologue.queue_free()
	await process_frame
	var scene = load("res://scenes/space_scene.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	scene.set_physics_process(false)
	scene._ending_screen.set_process(false)
	_check(scene._phase == scene.Phase.EARTH_LAUNCH, "space scene starts with Earth launch")
	_check(not scene.ship.control_enabled, "Earth launch disables player control")
	scene._update_earth_launch(Tuning.EARTH_LAUNCH_DURATION + 0.1)
	_check(scene._phase == scene.Phase.PLAYING and scene.ship.control_enabled, "Earth launch enters playable space")
	_check(not _gs.earth_launch_pending and scene.ship.velocity.y < 0.0, "launch completes with outward velocity")
	scene._open_galaxy_map()
	_check(scene._galaxy_map == null, "galaxy map object is not created")
	var exotic = null
	for node in scene._body_nodes:
		if node.data.id == "tutorial_exium":
			exotic = node
			break
	_check(exotic != null, "tutorial exium is available")
	if exotic != null:
		scene.ship.position = exotic.position
		scene.ship.velocity = Vector2.ZERO
		scene._try_docking()
		_check(_gs.get_resource_count("exium") == 0, "tutorial exium cannot be collected before the M8 prerequisites")
		_check(scene._is_story_open(), "blocked exium signal explains the prerequisites")
		scene._close_story_panel()
		var argo = null
		for node in scene._body_nodes:
			if node.data.id == "starting_derelict":
				argo = node
				break
		_check(argo != null, "starting derelict is the Argo")
		if argo != null:
			scene.ship.position = argo.position
			scene.ship.velocity = Vector2.ZERO
			scene._try_docking()
			scene._close_story_panel()
		_gs.on_landed(0)
		_gs.gain_resource("iron_ore", 2, "mining")
		_check(bool(_gs.craft_recipe(Tuning.DECODER_RECIPE_INDEX)["success"]), "scene path crafts the signal decoder")
		scene.ship.position = exotic.position
		scene.ship.velocity = Vector2.ZERO
		scene._try_docking()
		_check(_gs.get_resource_count("exium") == 2, "decoded signal yields exium")
	scene._open_crafting()
	scene._craft_recipe(Tuning.DRIVE_RECIPE_INDEX)
	_check(_gs.drive_ready, "scene crafts boundary drive")
	# M8.1: 제작만으로 자동 활성화되지 않고 플레이어 토글로 켠다.
	_check(not _gs.drive_active, "drive craft does not auto-activate")
	_check(is_equal_approx(scene.ship.speed_cap, Tuning.SOFT_SPEED_CAP), "speed cap stays normal before activation")
	scene._close_crafting()
	scene._toggle_drive()
	_check(_gs.drive_active, "player toggle activates the drive")
	_check(is_equal_approx(scene.ship.speed_cap, Tuning.DRIVE_SPEED_CAP), "drive raises speed cap")
	_check(is_equal_approx(scene.ship.thrust_acceleration, Tuning.DRIVE_THRUST_ACCEL), "drive raises acceleration")
	scene.ship.velocity = Vector2.RIGHT * (Tuning.DRIVE_CRUISE_SPEED + 1.0)
	_check(scene._is_drive_cruising(), "high speed enables boundary cruising")
	_gs.max_distance_from_earth = Tuning.UNIVERSE_EDGE_DISTANCE
	scene._process(0.016)
	_check(scene._phase != scene.Phase.ENDING, "unstable boundary refuses the ending without gates")
	_gs.nav_gates_cleared = Tuning.NAV_GATE_MIN_CLEARED
	scene._process(0.016)
	_check(scene._phase == scene.Phase.ENDING, "reaching universe edge starts ending")
	_check(_gs.story.stage == StoryStateScript.Stage.CROSSING, "scene consumes drive at edge")
	scene.queue_free()
	await process_frame


func _key(keycode: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	return event
