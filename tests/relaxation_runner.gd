extends SceneTree

## R8 잔잔함 검증. 생존 수치 완화·구조 비용 고정·선체 파손 시 기록 지점 복귀·
## 게임 오버 화면 부재를 확인한다.

var _failures: Array[String] = []
var _gs: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node("GameState")
	_gs.auto_change_scenes = false
	_gs.save_enabled = false
	_test_oxygen_pace()
	_test_rescue_cost()
	_test_save_guard()
	_test_wreck_recovery()
	_test_emergency_repair()
	await _test_space_wreck_phase()
	await _test_planet_wreck_phase()
	if _failures.is_empty():
		print("R8 relaxation tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _test_oxygen_pace() -> void:
	_gs.reset_progress()
	_gs.set_oxygen(100.0)
	_check(100.0 / Tuning.OXYGEN_DRAIN_RATE > 280.0, "산소 100은 표면에서 280초 이상 간다")
	_check(int(ceil(100.0 / Tuning.OXYGEN_DRAIN_RATE)) == 286, "산소 100의 남은 시간 표기는 286초")
	var hud = load("res://scripts/hud.gd").new()
	_check(hud.oxygen_seconds_text().contains("286"), "계기는 남은 초를 보여준다")
	hud.free()
	_gs.drain_oxygen(10.0, true)
	_check(absf(_gs.oxygen - 96.5) < 0.001, "10초 동안 산소는 3.5만 줄어든다")


func _test_rescue_cost() -> void:
	_gs.reset_progress()
	_gs.hull = 50.0
	_gs.fuel = 40.0
	_gs.gain_resource("ice", 4)
	_gs.gain_resource("exium", 2)
	_gs.set_oxygen(0.0)
	_gs.rescue_from_oxygen_depletion()
	_check(is_equal_approx(_gs.hull, 45.0), "구조 1회 선체 비용은 5 고정")
	_check(is_equal_approx(_gs.fuel, 35.0), "구조 1회 연료 비용은 5")
	_check(_gs.get_resource_count("ice") == 3, "구조는 자원의 25%만 잃는다")
	_check(_gs.get_resource_count("exium") == 2, "구조는 엑시움을 잃지 않는다")
	_gs.set_oxygen(0.0)
	_gs.rescue_from_oxygen_depletion()
	_check(is_equal_approx(_gs.hull, 40.0), "구조 2회에도 선체 비용은 늘지 않는다")
	_gs.set_oxygen(0.0)
	_gs.rescue_from_oxygen_depletion()
	_check(is_equal_approx(_gs.hull, 35.0), "구조 3회에도 선체 비용은 늘지 않는다")
	_check(is_equal_approx(_gs.oxygen, Tuning.OXYGEN_EMERGENCY), "구조 뒤 산소는 비상 산소로 회복된다")


func _test_save_guard() -> void:
	_gs.reset_progress()
	_gs.save_enabled = true
	_gs.game_started = true
	_gs.current_slot = 3
	_gs.hull = 0.0
	_check(not _gs.save_now("wreck_guard"), "선체 0 상태는 저장하지 않는다")
	_gs.hull = 60.0
	_check(_gs.save_now("wreck_guard"), "선체가 남아 있으면 저장한다")
	_gs.delete_slot(3)
	_gs.save_enabled = false


func _test_wreck_recovery() -> void:
	_gs.reset_progress()
	_gs.save_enabled = true
	_gs.game_started = true
	_gs.current_slot = 3
	_gs.hull = 88.0
	_gs.fuel = 61.0
	_gs.player_position = Vector2(4321.0, -1234.0)
	_gs.player_heading = 0.5
	_check(_gs.save_now("wreck_setup"), "복귀 검증용 저장이 된다")
	_gs.hull = 0.0
	_gs.player_position = Vector2(10.0, 20.0)
	var restored: bool = _gs.recover_from_wreck()
	_check(restored, "저장이 있으면 마지막 기록 지점으로 복귀한다")
	_check(is_equal_approx(_gs.hull, 88.0), "복귀 뒤 선체는 기록 시점 값이다")
	_check(_gs.player_position.distance_to(Vector2(4321.0, -1234.0)) < 1.0, "복귀 뒤 위치는 기록 시점 값이다")
	_gs.delete_slot(3)
	_gs.save_enabled = false


func _test_emergency_repair() -> void:
	_gs.reset_progress()
	_gs.save_enabled = false
	_gs.current_slot = 3
	_gs.delete_slot(3)
	_gs.hull = 0.0
	_gs.fuel = 4.0
	_gs.oxygen = 3.0
	var restored: bool = _gs.recover_from_wreck()
	_check(not restored, "저장이 없으면 복귀에 실패한다")
	_check(is_equal_approx(_gs.hull, Tuning.WRECK_REPAIR_HULL), "저장이 없으면 현장 수리로 선체를 되살린다")
	_check(_gs.fuel >= Tuning.WRECK_REPAIR_FUEL, "현장 수리는 연료도 채운다")
	_check(_gs.oxygen >= Tuning.OXYGEN_EMERGENCY, "현장 수리는 산소도 채운다")


func _test_space_wreck_phase() -> void:
	_gs.reset_progress()
	_gs.save_enabled = false
	_gs.current_slot = 2
	_gs.delete_slot(2)
	var scene = await _make_space_scene()
	_gs.hull = 0.0
	scene.ship.hull = 0.0
	scene._handle_wreck("소행성 충돌")
	_check(scene._phase == scene.Phase.WRECK, "선체 파손은 WRECK 단계로 들어간다")
	_check(not scene.ship.control_enabled, "파손 중에는 조작이 잠긴다")
	_check(not _gs.drive_active, "파손 중에는 드라이브가 꺼진다")
	scene._wreck_timer = 0.0
	scene._process(0.016)
	_check(scene._phase == scene.Phase.PLAYING, "지연 뒤에는 플레이로 돌아온다")
	_check(scene.ship.hull > 0.0, "복귀 뒤 선체는 0이 아니다")
	_check(scene.ship.control_enabled, "복귀 뒤 조작이 풀린다")
	var source := FileAccess.get_file_as_string("res://scripts/space_scene.gd")
	_check(source.find("_show_game_over") == -1, "게임 오버 화면 경로가 남아 있지 않다")
	_check(source.find("_build_result_screen") == -1, "결과 화면 생성 경로가 남아 있지 않다")
	_check(FileAccess.get_file_as_string("res://scripts/planet_scene.gd").find("WRECK") != -1, "표면에도 파손 단계가 있다")
	await _free_scene(scene)


func _test_planet_wreck_phase() -> void:
	_gs.reset_progress()
	_gs.save_enabled = false
	_gs.current_slot = 2
	_gs.delete_slot(2)
	_gs.current_planet = 0
	_gs.handoff_angle = 0.0
	_gs.handoff_ship_angle = 0.0
	var scene = load("res://scenes/planet_scene.tscn").instantiate()
	scene.set_process(false)
	scene.set_physics_process(false)
	root.add_child(scene)
	await process_frame
	scene.astronaut.set_physics_process(false)
	scene._finish_landing()
	_gs.hull = 3.0
	_gs.set_oxygen(0.0)
	_gs.rescue_from_oxygen_depletion()
	_check(scene._phase == scene.Phase.WRECK, "표면에서 선체가 0이면 WRECK 단계로 들어간다")
	scene._wreck_timer = 0.0
	scene._process(0.016)
	_check(scene._phase == scene.Phase.EXPLORE, "표면 파손 뒤에는 탐험으로 돌아온다")
	_check(_gs.hull > 0.0, "표면 파손 뒤 선체는 0이 아니다")
	scene.queue_free()
	await process_frame


func _make_space_scene() -> Node:
	var scene = load("res://scenes/space_scene.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	scene.set_physics_process(false)
	if scene._ending_screen != null:
		scene._ending_screen.set_process(false)
	return scene


func _free_scene(scene: Node) -> void:
	if scene == null:
		return
	scene.queue_free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
