extends SceneTree

## R1 "개방화" 헤드리스 테스트.
##
## 검증:
##  1) 어떤 제작도 다른 제작을 선행 조건으로 요구하지 않는다
##  2) 엑시움 신호는 착륙·채굴·조사 같은 선행 없이 즉시 회수된다
##  3) 관문 통과 0회로 우주 끝 엔딩에 도달한다
##  4) 관문 이탈은 선체 손상·선체 파손을 만들지 않는다
##  5) 화면에 목표 지시 요소(다음 목표·미충족·목표 화살표·관문 진행)가 없다
##  6) 강제 온보딩 문구가 없다
##  7) 아르고는 특별 취급 없이 일반 폐우주선 보상만 준다

const ShipScript = preload("res://scripts/ship.gd")

var _failures: Array[String] = []
var _gs: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node("GameState")
	_gs.auto_change_scenes = false
	_test_no_prerequisites()
	_test_edge_without_gates()
	await _test_exium_without_chain()
	await _test_gate_miss_is_gentle()
	await _test_argo_is_plain_derelict()
	_test_no_objective_ui()
	_test_no_forced_onboarding()
	if _failures.is_empty():
		print("Open world (R1) tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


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


func _unlock_drive() -> void:
	for index in 3:
		_gs.knowledge.add_fragment_for(Knowledge.DRIVE_ID, "open_world:%d" % index)


func _find_body(scene: Node, body_id: String):
	for node in scene._body_nodes:
		if String(node.data.id) == body_id:
			return node
	return null


func _source(path: String) -> String:
	return FileAccess.get_file_as_string(path)


# ------------------------------------------------------------------ 1) 선행 조건 없음
func _test_no_prerequisites() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_check(Knowledge.RECIPES.size() == 19, "레시피는 정비 6 · 탐험 7 · 추진 6, 모두 19종이다")
	for recipe in Knowledge.RECIPES:
		_check(String(recipe["stat"]) != "decoder", "신호 해독기 레시피가 제거되었다")
	var drive_index := Knowledge.drive_index()
	var blocked: String = _gs.crafting_unavailable_reason(drive_index)
	# 어떤 제작도 다른 제작을 선행 조건으로 요구하지 않는다. 드라이브를 막는 것은
	# 오직 "아직 모른다"는 지식과 재료뿐이다.
	_check(blocked == "지식 부족", "드라이브는 지식으로만 막힌다 (사유: %s)" % blocked)
	_gs.gain_resource("exium", 2, "signal")
	_check(_gs.crafting_unavailable_reason(drive_index) == "지식 부족", "재료가 있어도 모르면 못 만든다")
	_unlock_drive()
	_check(_gs.crafting_unavailable_reason(drive_index) == "", "지식과 재료가 모두 있으면 만들 수 있다")
	var crafted: Dictionary = _gs.craft_recipe(drive_index)
	_check(bool(crafted["success"]), "드라이브 제작이 성공한다")
	_check(_gs.drive_ready, "드라이브가 준비 상태가 된다")
	# 정비 3종도 어떤 잠금도 없다.
	_gs.reset_progress()
	_gs.player_in_ship = true
	_gs.gain_resource("ice", 1)
	_gs.gain_resource("methane", 1)
	_gs.gain_resource("iron_ore", 1)
	_gs.set_oxygen(40.0)
	_gs.fuel = 40.0
	_gs.hull = 40.0
	for i in 3:
		_check(_gs.crafting_unavailable_reason(i) == "", "정비 레시피 %d는 잠기지 않는다" % i)


# ------------------------------------------------------------ 2) 관문 없이 엔딩
func _test_edge_without_gates() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_gs.gain_resource("exium", 2, "signal")
	_unlock_drive()
	_gs.craft_recipe(Knowledge.drive_index())
	_check(_gs.nav_gates_cleared == 0, "관문 통과 기록이 없다")
	_check(_gs.begin_edge_crossing(), "관문 통과 없이도 경계를 넘을 수 있다")


# --------------------------------------------------- 3) 선행 없는 엑시움 회수
func _test_exium_without_chain() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var scene = await _make_space_scene()
	var exotic = _find_body(scene, "tutorial_exium")
	_check(exotic != null, "시작 지역에 엑시움 신호가 있다")
	if exotic != null:
		scene.ship.position = exotic.position
		scene.ship.velocity = Vector2.ZERO
		scene._try_docking()
		_check(_gs.get_resource_count("exium") == 2, "착륙·채굴·조사 없이 신호를 회수한다")
		_check(not scene.has_method("_is_story_open"), "회수를 막는 안내 창 경로가 없다")
		_check(_gs.landing_count == 0 and _gs.mining_count == 0, "회수에 착륙·채굴 실적을 요구하지 않는다")
		# 개방형에서는 어떤 신호든 다시 회수 우회로가 필요 없다.
		scene._try_docking()
		_check(_gs.get_resource_count("exium") == 2, "이미 회수한 신호는 중복 지급되지 않는다")
	await _free_scene(scene)


# --------------------------------------------- 4) 관문 이탈은 가벼운 손실만
func _test_gate_miss_is_gentle() -> void:
	_check(_source("res://scripts/tuning.gd").find("NAV_GATE_MISS_HULL") == -1, "관문 이탈 선체 손상 상수가 삭제되었다")
	_check(is_equal_approx(Tuning.NAV_GATE_MISS_FUEL, 3.0), "관문 이탈 연료 손실이 3으로 완화되었다")
	_check(is_equal_approx(Tuning.NAV_GATE_MISS_SLOW, 0.7), "관문 이탈 감속이 0.7로 완화되었다")

	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var scene = await _make_space_scene()
	_gs.gain_resource("exium", 2, "signal")
	_unlock_drive()
	_gs.craft_recipe(Knowledge.drive_index())
	scene._toggle_drive()
	_check(_gs.drive_active, "드라이브가 켜졌다")
	scene.ship.velocity = Vector2.RIGHT * (Tuning.DRIVE_CRUISE_SPEED + 100.0)
	# 첫 호출로 관문 항로를 시작한다.
	scene._update_high_speed(scene.ship.position, 0.016)
	_check(scene._gate_lane.begun, "고속 항해에서 관문 항로가 시작된다")
	var direction: Vector2 = scene._gate_lane.lane_direction()
	var lateral: Vector2 = Vector2(-direction.y, direction.x)
	var plane: float = scene._gate_lane.gate_radius(0)
	var center: Vector2 = scene._gate_lane.gate_center(0)
	var off_lane: float = scene._gate_lane.lane_lateral_of(center) + Tuning.NAV_GATE_CAPTURE_RADIUS + 600.0
	var previous: Vector2 = direction * (plane - 400.0) + lateral * off_lane
	var current: Vector2 = direction * (plane + 400.0) + lateral * off_lane
	scene.ship.position = current
	var hull_before: float = scene.ship.hull
	var fuel_before: float = scene.ship.fuel
	scene._update_high_speed(previous, 0.016)
	_check(is_equal_approx(scene.ship.hull, hull_before), "관문 이탈로 선체가 손상되지 않는다 (선체 %.1f)" % scene.ship.hull)
	_check(is_equal_approx(scene.ship.fuel, fuel_before - Tuning.NAV_GATE_MISS_FUEL), "관문 이탈은 연료만 3 소모한다")
	_check(scene._phase != scene.Phase.WRECK, "관문 이탈로 선체가 파손되지 않는다")
	_check(_gs.nav_gates_missed == 1, "이탈 횟수는 통계로만 남는다")
	_check(_source("res://scripts/space_scene.gd").find('_show_game_over("관문') == -1, "관문 이탈 사망 처리가 삭제되었다")
	await _free_scene(scene)


# ------------------------------------------- 5) 아르고는 평범한 폐우주선
func _test_argo_is_plain_derelict() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var scene = await _make_space_scene()
	var argo = _find_body(scene, "starting_derelict")
	_check(argo != null, "시작 지역에 폐우주선 아르고가 있다")
	if argo != null:
		scene.ship.position = argo.position
		scene.ship.velocity = Vector2.ZERO
		scene.ship.hull = 50.0
		_gs.hull = 50.0
		scene._try_docking()
		_check(not scene.has_method("_is_story_open"), "아르고 조사는 대사 창을 강제로 열지 않는다")
		_check(_gs.get_resource_count("iron_ore") == 2, "아르고는 일반 잔해 보상을 준다")
		_check(is_equal_approx(scene.ship.hull, 60.0), "아르고 도킹은 일반 잔해처럼 선체를 회복한다")
	_check(_source("res://scripts/game_state.gd").find("investigate_argo") == -1, "아르고 전용 조사 로직이 삭제되었다")
	await _free_scene(scene)


# ------------------------------------------- 6) 목표 지시 UI 부재
func _test_no_objective_ui() -> void:
	var hud_source := _source("res://scripts/hud.gd")
	_check(hud_source.find("다음 목표") == -1, "HUD에 다음 목표 문구가 없다")
	_check(hud_source.find("미충족") == -1, "HUD에 미충족 문구가 없다")
	_check(hud_source.find("_draw_objective_indicators") == -1, "HUD에 목표 방향 화살표가 없다")
	_check(hud_source.find("objective_marker") == -1, "HUD에 목표 마커 상태가 없다")
	_check(hud_source.find("cruise_info") == -1, "HUD에 관문 항로 정보가 없다")
	_check(hud_source.find("관문 %d/%d") == -1, "HUD에 관문 진행도가 없다")

	var state_source := _source("res://scripts/game_state.gd")
	for forbidden in ["next_objective", "next_objective_kind", "current_blocker_text", "unmet_requirement", "can_recover_exium"]:
		_check(state_source.find(forbidden) == -1, "GameState에서 %s가 사라졌다" % forbidden)

	var scene_source := _source("res://scripts/space_scene.gd")
	for forbidden in ["_compute_objective_marker", "_update_objective_marker", "우주 끝 방향"]:
		_check(scene_source.find(forbidden) == -1, "우주 씬에서 %s가 사라졌다" % forbidden)

	_check(not _gs.has_method("next_objective"), "GameState에 다음 목표 API가 없다")
	_check(not _gs.has_method("can_recover_exium"), "GameState에 엑시움 해금 판정이 없다")
	_check(not _gs.has_method("investigate_argo"), "GameState에 아르고 조사 API가 없다")

	var hud = load("res://scripts/hud.gd").new()
	root.add_child(hud)
	_check(hud.get("objective_marker") == null, "HUD 인스턴스에 목표 마커 속성이 없다")
	_check(hud.get("cruise_info") == null, "HUD 인스턴스에 관문 항로 속성이 없다")
	hud.queue_free()

	# 런 요약에 관문 분모(1/3)가 남지 않는다.
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var summary: String = _gs.run_summary_text()
	_check(summary.find("관문") == -1, "런 요약에 관문 분모가 없다 (요약: %s)" % summary)


# ------------------------------------------- 7) 강제 온보딩 부재
func _test_no_forced_onboarding() -> void:
	_check(_source("res://scripts/planet_scene.gd").find("산소는 표면을 걸어 다니는 동안만 소모됩니다") == -1, "첫 착륙 산소 안내가 사라졌다")
	_check(_source("res://scripts/space_scene.gd").find("가까운 행성에 착륙해 보세요") == -1, "이륙 직후 착륙 지시 문구가 사라졌다")
	_check(_source("res://scripts/crafting_panel.gd").find("다음 목표") == -1, "제작 패널에 다음 목표 문구가 없다")
	_check(_source("res://scripts/crafting_panel.gd").find("미충족") == -1, "제작 패널에 미충족 문구가 없다")
	_check(_source("res://scripts/game_state.gd").find("REQUIRED_LANDINGS") == -1, "착륙 필수 횟수 상수가 사라졌다")
	_check(_source("res://scripts/game_state.gd").find("REQUIRED_MINING") == -1, "채굴 필수 횟수 상수가 사라졌다")
