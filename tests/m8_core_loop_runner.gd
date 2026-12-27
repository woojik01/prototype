extends SceneTree

## M8 핵심 루프 헤드리스 테스트.
##
## 검증:
## 1) 행성 착륙·표면 채굴·선행 제작·아르고 상호작용 없이는 드라이브 제작과 엔딩 불가
## 2) 정상 경로(아르고 → 착륙 → 채굴 → 해독기 → 엑시움 → 드라이브 → 관문 → 엔딩) 진행
## 3) tutorial_exium 즉시 회수 우회 차단
## 4) 청크 재방문·장면 전환 후에도 진행 상태 유지
## 5) 필수 자원을 소모해도 복구 불가능한 상태가 되지 않음
## 6) 기본 모드의 긴급 자원 생성 정책(assisted_mode 분리)
## 7) 고속 항해 관문·공정성·swept 충돌·실측 소요 시간

const ShipScript = preload("res://scripts/ship.gd")
const NavGateLaneScript = preload("res://scripts/nav_gate_lane.gd")
const ProceduralUniverseScript = preload("res://scripts/procedural_universe.gd")
const TelemetryScript = preload("res://scripts/telemetry.gd")
const StoryStateScript = preload("res://scripts/story_state.gd")

var _failures: Array[String] = []
var _gs: Node
var _measured: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node("GameState")
	_gs.auto_change_scenes = false
	await _test_shortcut_blocked()
	await _test_normal_path_to_ending()
	await _test_progress_persistence()
	await _test_restart_resets_loop()
	_test_recovery_after_spending()
	await _test_boundary_signal_rearm()
	_test_assisted_mode_policy()
	await _test_nav_gates_and_swept_collision()
	_test_high_speed_measurement()
	_test_critical_path_estimate()
	_test_telemetry_opt_in()
	print("M8 measured: %s" % JSON.stringify(_measured))
	if _failures.is_empty():
		print("M8 core loop tests passed")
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


func _find_body(scene: Node, body_id: String):
	for node in scene._body_nodes:
		if String(node.data.id) == body_id:
			return node
	return null


# ---------------------------------------------------------------- 1, 3) 우회 차단
func _test_shortcut_blocked() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var scene = await _make_space_scene()
	var beacon = _find_body(scene, "tutorial_exium")
	_check(beacon != null, "경계 신호가 고정 시작 지역에 존재한다")
	if beacon == null:
		await _free_scene(scene)
		return
	_check(String(beacon.data.story_role) == "boundary_signal", "경계 신호에 스토리 역할이 부여된다")
	scene.ship.position = beacon.position
	scene.ship.velocity = Vector2.ZERO
	scene._try_docking()
	_check(_gs.get_resource_count("exium") == 0, "엑시움 2개 즉시 회수 우회가 막혀 있다")
	_check(not beacon.data.reward_claimed, "막힌 신호는 소비되지 않는다")
	_check(scene._is_story_open(), "막힌 이유를 대사로 설명한다")
	if scene._is_story_open():
		_check(scene._story_panel._body.text.contains("미충족"), "미충족 조건이 대사에 표시된다")
		scene._close_story_panel()
	_check(not _gs.can_recover_exium(), "해독 전에는 엑시움 회수 불가")
	_check(String(_gs.crafting_unavailable_reason(Tuning.DRIVE_RECIPE_INDEX)) == "아르고 조사 필요", "드라이브 제작 사유가 아르고 조사로 표시된다")
	_check(String(_gs.crafting_unavailable_reason(Tuning.DECODER_RECIPE_INDEX)) == "아르고 조사 필요", "해독기 제작도 아르고 조사가 먼저다")
	# 드라이브를 만들 수 없으므로 엔딩도 불가능하다.
	_check(not _gs.begin_edge_crossing(), "드라이브 없이는 엔딩 진입 불가")
	_gs.max_distance_from_earth = Tuning.UNIVERSE_EDGE_DISTANCE
	scene._process(0.016)
	_check(scene._phase != scene.Phase.ENDING, "우회 경로로는 엔딩에 도달하지 않는다")
	await _free_scene(scene)


# ---------------------------------------------------------------- 2) 정상 경로
func _test_normal_path_to_ending() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var scene = await _make_space_scene()

	# 아르고 조사
	var argo = _find_body(scene, "starting_derelict")
	_check(argo != null, "시작 폐우주선 아르고가 존재한다")
	if argo == null:
		await _free_scene(scene)
		return
	scene.ship.position = argo.position
	scene.ship.velocity = Vector2.ZERO
	scene._try_docking()
	_check(_gs.argo_investigated, "아르고 상호작용이 기록된다")
	_check(scene._is_story_open(), "아르고 조사가 대사를 연다")
	if scene._is_story_open():
		_check(scene._story_panel._body.text.contains("해독기"), "아르고가 해독기 설계도를 설명한다")
		scene._close_story_panel()
	_check(_gs.unmet_requirements().has("행성 착륙"), "착륙이 아직 미충족으로 남는다")
	await _free_scene(scene)

	# 행성 착륙 + 표면 채굴 (실제 planet_scene)
	var roca_index: int = _gs.get_landable_index("roca")
	_check(roca_index >= 0, "철광석 행성 로카가 시작 지역에 있다")
	_gs.current_planet = roca_index
	var data = _gs.landable_bodies[roca_index]
	var angle: float = load("res://scripts/resource_node.gd").generate_angles(data.terrain_seed)[0]
	_gs.handoff_angle = angle
	_gs.handoff_ship_angle = angle
	var planet_scene = load("res://scenes/planet_scene.tscn").instantiate()
	root.add_child(planet_scene)
	await process_frame
	planet_scene.set_process(false)
	planet_scene.set_physics_process(false)
	planet_scene.astronaut.set_physics_process(false)
	# 착륙 기록은 우주 장면의 _on_landing이 담당한다(여기서는 표면 진입 후 채굴을 검증).
	_gs.on_landed(0)
	planet_scene._finish_landing()
	planet_scene.astronaut.set_polar_state(angle)
	planet_scene._update_explore(0.016)
	planet_scene._mining_controller.update_mining(0.016, 0.0, 0.0, false, true)
	_check(planet_scene._mining_controller.current_node != null, "표면 채굴 대상이 잡힌다")
	for i in 10:
		planet_scene._mining_controller.update_mining(0.1, 1.0, 0.0, false, true)
	_check(_gs.get_resource_count("iron_ore") == 1, "표면 채굴로 철광석을 얻는다")
	_check(_gs.mining_count >= 1, "표면 채굴이 진행 조건에 기록된다")
	# 두 번째 광석 확보(해독기 재료 2개)
	planet_scene._mining_controller.cancel()
	var angles: Array = load("res://scripts/resource_node.gd").generate_angles(data.terrain_seed)
	for node_angle in angles:
		if _gs.get_resource_count("iron_ore") >= 2:
			break
		planet_scene.astronaut.set_polar_state(float(node_angle))
		planet_scene._update_explore(0.016)
		planet_scene._mining_controller.update_mining(0.016, 0.0, 0.0, false, true)
		for i in 10:
			planet_scene._mining_controller.update_mining(0.1, 1.0, 0.0, false, true)
	_check(_gs.get_resource_count("iron_ore") >= 2, "해독기 재료 2개를 채굴한다")
	_check(_gs.landing_count >= 1, "착륙이 진행 조건에 기록된다")
	await _free_scene(planet_scene)

	# 선행 제작: 신호 해독기
	_gs.player_in_ship = true
	_check(String(_gs.crafting_unavailable_reason(Tuning.DRIVE_RECIPE_INDEX)) == "신호 해독기 필요", "해독기 전에는 드라이브가 잠긴다")
	var decoder: Dictionary = _gs.craft_recipe(Tuning.DECODER_RECIPE_INDEX)
	_check(bool(decoder["success"]), "신호 해독기를 제작한다")
	_check(_gs.decoder_ready, "해독기 상태가 기록된다")
	_check(_gs.can_recover_exium(), "네 조건이 모두 차면 엑시움 신호를 해독할 수 있다")
	_check(_gs.unmet_requirements().is_empty(), "미충족 조건이 비워진다")

	# 엑시움 회수 → 경계 드라이브
	scene = await _make_space_scene()
	var beacon = _find_body(scene, "tutorial_exium")
	_check(beacon != null, "경계 신호 재확인")
	if beacon == null:
		await _free_scene(scene)
		return
	scene.ship.position = beacon.position
	scene.ship.velocity = Vector2.ZERO
	scene._try_docking()
	_check(_gs.get_resource_count("exium") == 2, "해독 후 엑시움 2개를 회수한다")
	scene._open_crafting()
	scene._craft_recipe(Tuning.DRIVE_RECIPE_INDEX)
	_check(_gs.drive_ready, "정상 경로에서 경계 드라이브를 제작한다")
	# M8.1: 제작만으로 자동 활성화되지 않고 플레이어가 토글해서 켠다.
	_check(not _gs.drive_active, "드라이브 제작만으로 자동 활성화되지 않는다")
	_check(is_equal_approx(scene.ship.speed_cap, Tuning.SOFT_SPEED_CAP), "제작 직후에는 일반 속도 상한이 유지된다")
	scene._close_crafting()
	scene._toggle_drive()
	_check(_gs.drive_active, "플레이어 토글(Q)로 드라이브가 켜진다")
	_check(is_equal_approx(scene.ship.speed_cap, Tuning.DRIVE_SPEED_CAP), "드라이브 ON이 속도 상한을 올린다")
	scene.ship.position = Vector2(0.0, -1500.0)
	scene.ship.velocity = Vector2.UP * Tuning.DRIVE_SPEED_CAP
	scene._update_high_speed(scene.ship.position, 0.016)
	_check(scene._gate_lane.active, "고속 항해에서 관문 항로가 열린다")
	var lane_direction: Vector2 = scene._gate_lane.lane_direction()
	var cleared_before: int = _gs.nav_gates_cleared
	var gate_index: int = scene._gate_lane.next_gate_index(scene.ship.position)
	for step in Tuning.NAV_GATE_MIN_CLEARED:
		var center: Vector2 = scene._gate_lane.gate_center(gate_index + step)
		_check(scene._gate_lane.gate_is_reachable(gate_index + step, Tuning.DRIVE_SPEED_CAP), "관문 %d는 통과 가능한 배치다" % (gate_index + step))
		scene.ship.velocity = Vector2.UP * Tuning.DRIVE_SPEED_CAP
		scene.ship.position = center + lane_direction * 1500.0
		scene._update_high_speed(center - lane_direction * 1500.0, 0.016)
	_check(_gs.nav_gates_cleared >= cleared_before + Tuning.NAV_GATE_MIN_CLEARED, "관문 통과가 기록된다")
	_check(_gs.nav_gates_missed == 0, "정렬된 통과는 페널티가 없다")

	# 우주 끝 엔딩
	_gs.max_distance_from_earth = Tuning.UNIVERSE_EDGE_DISTANCE
	_gs.distance_from_earth = Tuning.UNIVERSE_EDGE_DISTANCE
	scene._process(0.016)
	_check(scene._phase == scene.Phase.ENDING, "관문을 통과하면 우주 끝 엔딩에 도달한다")
	_check(_gs.story.stage == StoryStateScript.Stage.CROSSING, "엔딩이 드라이브를 소비한다")
	var summary: Dictionary = _gs.run_summary()
	_check(int(summary["landings"]) >= 1 and int(summary["mined"]) >= 1, "런 요약에 착륙·채굴이 집계된다")
	_check(int(summary["crafts"]) >= 2, "런 요약에 제작 횟수가 집계된다")
	_check(float(summary["high_speed_seconds"]) > 0.0, "런 요약에 고속 항해 시간이 집계된다")
	_check(_gs.run_summary_text().contains("플레이"), "런 요약 문구를 만들 수 있다")
	await _free_scene(scene)


# ---------------------------------------------------------------- 4) 상태 유지
func _test_restart_resets_loop() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_gs.investigate_argo()
	_gs.on_landed(0)
	_gs.gain_resource("iron_ore", 2, "mining")
	_gs.craft_recipe(Tuning.DECODER_RECIPE_INDEX)
	var beacon = _gs.procedural.get_body_by_id("tutorial_exium")
	if beacon != null:
		beacon.reward_claimed = true
	_gs.nav_gates_cleared = 2
	_gs.drive_ready = true
	_gs.drive_active = true
	_gs.restart_universe()
	_check(not _gs.argo_investigated and not _gs.decoder_ready, "재시작은 선행 진행을 초기화한다")
	_check(_gs.landing_count == 0 and _gs.mining_count == 0 and _gs.craft_count == 0, "재시작은 진행 카운터를 초기화한다")
	_check(_gs.nav_gates_cleared == 0 and _gs.nav_gates_missed == 0, "재시작은 관문 기록을 초기화한다")
	_check(_gs.get_resource_count("exium") == 0 and not _gs.drive_ready, "재시작은 엑시움과 드라이브를 초기화한다")
	_check(not _gs.drive_active, "재시작은 드라이브 가동 상태도 초기화한다")
	var restored = _gs.procedural.get_body_by_id("tutorial_exium")
	_check(restored != null and not restored.reward_claimed, "재시작 후 경계 신호는 다시 회수 가능하다")
	_check(String(_gs.crafting_unavailable_reason(Tuning.DRIVE_RECIPE_INDEX)) == "아르고 조사 필요", "재시작 후에도 드라이브는 선행 조건으로 잠긴다")
	# 재시작 직후 정상 경로를 다시 밟을 수 있어야 한다.
	_check(bool(_gs.investigate_argo()["first"]), "재시작 후 아르고 조사가 다시 가능하다")


func _test_progress_persistence() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_gs.investigate_argo()
	_gs.on_landed(0)
	_gs.gain_resource("iron_ore", 2, "mining")
	_gs.craft_recipe(Tuning.DECODER_RECIPE_INDEX)
	var before := {
		"argo": _gs.argo_investigated,
		"landing": _gs.landing_count,
		"mining": _gs.mining_count,
		"decoder": _gs.decoder_ready,
		"crafts": _gs.craft_count,
	}
	var beacon = _gs.procedural.get_body_by_id("tutorial_exium")
	_check(beacon != null, "경계 신호 본체 확인")
	if beacon != null:
		beacon.reward_claimed = true
	# 청크 스트리밍: 멀리 이동했다가 되돌아온다.
	for position in [Vector2(60000.0, 40000.0), Vector2(-40000.0, 80000.0), Vector2(0.0, -250.0)]:
		_gs.update_exploration(position, Vector2.RIGHT, 0.016)
	_check(_gs.argo_investigated == bool(before["argo"]), "청크 재방문 후 아르고 조사 유지")
	_check(_gs.landing_count == int(before["landing"]), "청크 재방문 후 착륙 기록 유지")
	_check(_gs.mining_count == int(before["mining"]), "청크 재방문 후 채굴 기록 유지")
	_check(_gs.decoder_ready == bool(before["decoder"]), "청크 재방문 후 해독기 유지")
	_check(_gs.can_recover_exium(), "청크 재방문 후에도 엑시움 회수 가능 상태 유지")
	var restored = _gs.procedural.get_body_by_id("tutorial_exium")
	_check(restored != null and restored.reward_claimed, "회수한 경계 신호 상태가 유지된다")
	# 장면 전환(행성 → 우주) 후에도 유지
	var planet_scene = load("res://scenes/planet_scene.tscn").instantiate()
	_gs.current_planet = _gs.get_landable_index("roca")
	_gs.handoff_angle = 0.0
	_gs.handoff_ship_angle = 0.0
	root.add_child(planet_scene)
	await process_frame
	planet_scene.set_process(false)
	planet_scene.set_physics_process(false)
	_check(_gs.decoder_ready and _gs.argo_investigated, "행성 장면 진입 후 진행 상태 유지")
	planet_scene.queue_free()
	await process_frame
	var scene = await _make_space_scene()
	_check(_gs.decoder_ready and _gs.argo_investigated and _gs.mining_count == int(before["mining"]), "우주 장면 복귀 후 진행 상태 유지")
	_check(_gs.next_objective().contains("엑시움"), "다음 목표가 엑시움 회수로 갱신된다")
	await _free_scene(scene)


# ---------------------------------------------------------------- 5) 복구 가능성
func _test_recovery_after_spending() -> void:
	_gs.generate_procedural_universe(999)
	_gs.reset_progress()
	_gs.investigate_argo()
	_gs.on_landed(0)
	_gs.gain_resource("iron_ore", 2, "mining")
	_check(not _gs.decoder_ready, "해독기 제작 전 상태")
	# 해독기 재료와 모든 철광석 노드를 소모한 최악의 경우
	_gs.resource_counts["iron_ore"] = 0
	for body in _gs.landable_bodies:
		if String(body.resource_id) != "iron_ore":
			continue
		for i in body.node_count:
			_gs.set_resource_node_remaining(body.id, i, 0)
	_check(_gs.remaining_resource_total("iron_ore") == 0, "철광석 광맥이 고갈된 상황")
	_check(_gs.argo_salvage_amount() == 2, "아르고 잔해 보충이 결정론적으로 열린다")
	var salvage: Dictionary = _gs.investigate_argo()
	_check(bool(salvage["salvage"]), "아르고 재조사로 철광석을 보충한다")
	_check(_gs.get_resource_count("iron_ore") == 2, "보충 수량이 해독기 재료와 일치한다")
	_check(bool(_gs.craft_recipe(Tuning.DECODER_RECIPE_INDEX)["success"]), "보충 후 해독기를 제작할 수 있다")
	_check(_gs.argo_salvage_amount() == 0, "보충은 한 번만 열린다")
	# 회복 제작이 필수 재료를 태워 진행을 막지 않는다.
	_gs.reset_progress()
	_gs.investigate_argo()
	_gs.gain_resource("iron_ore", 1, "mining")
	for body in _gs.landable_bodies:
		if String(body.resource_id) != "iron_ore":
			continue
		for i in body.node_count:
			_gs.set_resource_node_remaining(body.id, i, 0)
	_gs.hull = 40.0
	_check(String(_gs.crafting_unavailable_reason(2)) == "필수 재료 보존", "광맥이 고갈되면 필수 재료를 보존한다")
	_check(_gs.get_resource_count("iron_ore") == 1, "보존 판정은 자원을 소모하지 않는다")
	# 구조 사고도 엑시움과 필수 재료를 지운다면 안 된다.
	_gs.reset_progress()
	_gs.investigate_argo()
	_gs.gain_resource("exium", 2, "beacon")
	_gs.gain_resource("iron_ore", 3, "mining")
	_gs.set_oxygen(0.0)
	_gs.rescue_from_oxygen_depletion()
	_check(_gs.get_resource_count("exium") == 2, "구조 사고로 엑시움이 사라지지 않는다")
	_check(_gs.get_resource_count("iron_ore") >= 2, "구조 사고로 해독기 재료가 사라지지 않는다")
	_check(_gs.hull < ShipScript.MAX_HULL and _gs.fuel < ShipScript.MAX_FUEL, "구조에는 선체·연료 비용이 든다")
	var hull_after_first: float = _gs.hull
	var lost_first: float = ShipScript.MAX_HULL - hull_after_first
	_gs.set_oxygen(0.0)
	_gs.rescue_from_oxygen_depletion()
	_check(ShipScript.MAX_HULL - _gs.hull > lost_first, "구조가 반복되면 손실이 커진다")


func _test_boundary_signal_rearm() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_gs.investigate_argo()
	_gs.on_landed(0)
	_gs.gain_resource("iron_ore", 2, "mining")
	_gs.craft_recipe(Tuning.DECODER_RECIPE_INDEX)
	var scene = await _make_space_scene()
	var beacon = _find_body(scene, "tutorial_exium")
	if beacon == null:
		await _free_scene(scene)
		_check(false, "재동조 테스트용 경계 신호가 없다")
		return
	scene.ship.position = beacon.position
	scene.ship.velocity = Vector2.ZERO
	scene._try_docking()
	_check(_gs.get_resource_count("exium") == 2, "엑시움 회수 성공")
	# 엑시움을 잃은 최악의 경우(회복 제작·사고 등)에도 진행이 막히지 않는다.
	_gs.resource_counts["exium"] = 0
	scene._try_docking()
	_check(not beacon.data.reward_claimed, "필요하면 경계 신호가 다시 동조된다")
	scene._try_docking()
	_check(_gs.get_resource_count("exium") == 2, "재동조된 신호에서 다시 회수한다")
	await _free_scene(scene)


# ---------------------------------------------------------------- 6) 긴급 자원 정책
func _test_assisted_mode_policy() -> void:
	var generator = ProceduralUniverseScript.new()
	generator.assisted_mode = false
	generator.initialize(11)
	var base_result: Dictionary = generator.update_exploration(Vector2.ZERO, Vector2.RIGHT, 0.0, {"oxygen": 10.0, "ice": 0})
	_check(String(base_result["emergency_resource"]).is_empty(), "기본 모드에서는 위기 자원을 자동 생성하지 않는다")
	_check(generator.get_body_by_id("emergency_%d_1" % generator.used_seed) == null, "기본 모드에는 긴급 화물이 없다")
	var assisted = ProceduralUniverseScript.new()
	assisted.assisted_mode = true
	assisted.initialize(11)
	var assisted_result: Dictionary = assisted.update_exploration(Vector2.ZERO, Vector2.RIGHT, 0.0, {"oxygen": 10.0, "ice": 0})
	_check(String(assisted_result["emergency_resource"]) == "ice", "assisted_mode에서만 기존 긴급 자원이 동작한다")
	# GameState 경유 정책
	_gs.reset_progress()
	_gs.set_assisted_mode(false)
	_gs.set_oxygen(10.0)
	var blocked: Dictionary = _gs.update_exploration(Vector2.ZERO, Vector2.RIGHT, 0.0)
	_check(String(blocked["emergency_resource"]).is_empty(), "GameState 기본 모드도 자동 생성하지 않는다")
	_gs.set_assisted_mode(true)
	var allowed: Dictionary = _gs.update_exploration(Vector2.ZERO, Vector2.RIGHT, 11.0)
	_check(String(allowed["emergency_resource"]) == "ice", "GameState assisted_mode는 긴급 자원을 생성한다")
	_gs.set_assisted_mode(false)
	_gs.reset_progress()


# ---------------------------------------------------------------- 7) 관문·충돌
func _test_nav_gates_and_swept_collision() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_gs.drive_ready = true
	_gs.drive_active = true
	var scene = await _make_space_scene()
	var first = NavGateLaneScript.new()
	var second = NavGateLaneScript.new()
	first.begin(2026, Vector2(0.0, -250.0), Vector2.UP)
	second.begin(2026, Vector2(0.0, -250.0), Vector2.UP)
	for index in 6:
		_check(first.gate_center(index).distance_to(second.gate_center(index)) < 0.001, "관문 배치가 결정론적이다 (%d)" % index)
	_check(first.gate_radius(Tuning.NAV_GATE_MIN_CLEARED - 1) < Tuning.UNIVERSE_EDGE_DISTANCE, "최소 관문 수가 엣지 앞에 배치된다")
	_check(first.all_reachable(Tuning.DRIVE_SPEED_CAP), "드라이브 최고 속도에서 모든 관문이 회피 가능한 배치다")
	# 통과/놓침/역방향 판정
	var lane_direction: Vector2 = first.lane_direction()
	var side := Vector2(-lane_direction.y, lane_direction.x)
	var center := first.gate_center(0)
	var pass_result: Dictionary = first.update(center - lane_direction * 1500.0, center + lane_direction * 1500.0)
	_check(int(pass_result["cleared"]) == 1 and first.cleared == 1, "관문 안쪽 통과는 성공으로 판정된다")
	var miss_lane = NavGateLaneScript.new()
	miss_lane.begin(2026, Vector2(0.0, -250.0), Vector2.UP)
	var miss_center: Vector2 = miss_lane.gate_center(0)
	var miss_offset := side * (Tuning.NAV_GATE_CAPTURE_RADIUS + 900.0)
	var miss_result: Dictionary = miss_lane.update(miss_center - lane_direction * 1500.0 + miss_offset, miss_center + lane_direction * 1500.0 + miss_offset)
	_check(int(miss_result["missed"]) == 1 and miss_lane.missed == 1, "관문 밖 통과는 놓침으로 판정된다")
	var reverse_lane = NavGateLaneScript.new()
	reverse_lane.begin(2026, Vector2(0.0, -250.0), Vector2.UP)
	var reverse_center: Vector2 = reverse_lane.gate_center(0)
	var reverse_result: Dictionary = reverse_lane.update(reverse_center + lane_direction * 1500.0, reverse_center - lane_direction * 1500.0)
	_check(int(reverse_result["cleared"]) == 0 and int(reverse_result["missed"]) == 0, "역방향 통과는 판정하지 않는다")
	# swept 충돌: 1,200px 이동 중 32px 원을 관통하는 경우
	var swept: Dictionary = scene.segment_hits_circle(Vector2(-600.0, 0.0), Vector2(600.0, 0.0), Vector2.ZERO, 32.0)
	_check(bool(swept["hit"]), "고속 이동에서도 swept 판정이 충돌을 감지한다")
	_check(not bool(scene.segment_hits_circle(Vector2(-600.0, 0.0), Vector2(600.0, 0.0), Vector2(0.0, 400.0), 32.0)["hit"]), "빗나간 통과는 충돌이 아니다")
	var asteroid = null
	for node in scene._body_nodes:
		if node.data.body_type == "asteroid" and node.data.collidable:
			asteroid = node
			break
	_check(asteroid != null, "충돌 검증용 소행성이 존재한다")
	if asteroid != null:
		scene.ship.hull = ShipScript.MAX_HULL
		scene._collision_invulnerability = 0.0
		scene.ship.velocity = Vector2.RIGHT * Tuning.DRIVE_SPEED_CAP
		scene.ship.position = asteroid.position + Vector2.RIGHT * 600.0
		scene._check_obstacle_collisions(asteroid.position - Vector2.RIGHT * 600.0)
		_check(scene.ship.hull < ShipScript.MAX_HULL, "고속 통과에서도 소행성 충돌 피해가 적용된다")
		var buried := false
		for node in scene._body_nodes:
			if not node.data.collidable:
				continue
			if scene.ship.position.distance_to(node.position) < float(node.data.radius) + ShipScript.SHIP_RADIUS - 0.5:
				buried = true
		_check(not buried, "충돌 후 어떤 충돌체에도 파묻히지 않는다")
	# 고속 표면 접촉: 착륙 판정을 끄지 않고 손상·감속으로 귀결
	var planet = null
	for node in scene._planets:
		if node.data.id == "kerban":
			planet = node
			break
	if planet == null and not scene._planets.is_empty():
		planet = scene._planets[0]
	_check(planet != null, "표면 접촉 검증용 행성이 존재한다")
	if planet != null:
		scene._phase = scene.Phase.PLAYING
		scene._landing_grace = 0.0
		scene._collision_invulnerability = 0.0
		scene.ship.hull = ShipScript.MAX_HULL
		var outward := Vector2.from_angle(0.0)
		var surface: float = planet.surface_radius_at(0.0) + ShipScript.SHIP_RADIUS - 4.0
		scene.ship.position = planet.position + outward * surface
		scene.ship.velocity = -outward * Tuning.DRIVE_SPEED_CAP
		scene._check_landing(planet.position + outward * (surface + 900.0))
		_check(scene._phase == scene.Phase.PLAYING, "고속 표면 접촉은 착륙 장면으로 넘어가지 않는다")
		_check(scene.ship.hull < ShipScript.MAX_HULL, "고속 표면 접촉은 선체 손상을 준다")
		_check(scene.ship.velocity.length() < Tuning.DRIVE_SPEED_CAP, "고속 표면 접촉은 급감속된다")
	await _free_scene(scene)


# ---------------------------------------------------------------- 계측용 실측
func _test_high_speed_measurement() -> void:
	var ship = ShipScript.new()
	ship.reset(Vector2(0.0, -1500.0))
	ship.speed_cap = Tuning.DRIVE_SPEED_CAP
	ship.thrust_acceleration = Tuning.DRIVE_THRUST_ACCEL
	ship.fuel_burn_rate = Tuning.DRIVE_FUEL_BURN_RATE
	var lane = NavGateLaneScript.new()
	lane.begin(2026, ship.position, Vector2.UP)
	var delta := 1.0 / 60.0
	var elapsed := 0.0
	var guard := 0
	while ship.position.length() < Tuning.UNIVERSE_EDGE_DISTANCE and elapsed < 240.0 and guard < 60000:
		guard += 1
		var index: int = lane.next_gate_index(ship.position)
		var aim: Vector2
		if index >= 0:
			aim = lane.gate_center(index)
		else:
			aim = ship.position.normalized() * (ship.position.length() + 5000.0)
		ship.set_stick((aim - ship.position).normalized())
		var previous: Vector2 = ship.position
		ship.integrate(delta)
		var result: Dictionary = lane.update(previous, ship.position)
		if int(result["missed"]) > 0:
			ship.velocity *= Tuning.NAV_GATE_MISS_SLOW
		elapsed += delta
	_measured["high_speed_seconds"] = snappedf(elapsed, 0.1)
	_measured["nav_gates_cleared"] = lane.cleared
	_measured["nav_gates_missed"] = lane.missed
	_measured["top_speed"] = snappedf(ship.velocity.length(), 1.0)
	_check(elapsed >= 60.0, "고속 항해 구간이 60초 이상이다 (측정 %.1f초)" % elapsed)
	_check(lane.cleared >= Tuning.NAV_GATE_MIN_CLEARED, "고속 항해 중 최소 3회 관문을 통과한다 (통과 %d)" % lane.cleared)
	_check(lane.missed <= 2, "링을 겨냥한 조종으로 대부분의 관문을 통과한다 (놓침 %d)" % lane.missed)
	_check(ship.position.length() >= Tuning.UNIVERSE_EDGE_DISTANCE, "측정 주행이 우주 끝까지 도달한다")
	ship.free()


# ---------------------------------------------------------------- 크리티컬 패스 측정
## 실제 상수(이동 거리·전환 시간·채굴 홀드)로 1회차 크리티컬 패스 시간을 추정한다.
## 대화·제작 UI 조작 시간은 사람 기준 가정값이며 _measured에 함께 남긴다.
func _test_critical_path_estimate() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var argo_position := Vector2(650.0, -420.0)
	var roca_position := Vector2(-280.0, -1750.0)
	var boundary_position := Vector2(40.0, -1420.0)
	var leg_start := _leg_seconds(_gs.ship_start, argo_position)
	var leg_argo_roca := _leg_seconds(argo_position, roca_position)
	var leg_roca_signal := _leg_seconds(roca_position, boundary_position)
	var prologue := 7.0 * 4.0
	var dialogue := 3.0 * 8.0
	var craft_ui := 2.0 * 4.0
	var transition := Tuning.EARTH_LAUNCH_DURATION + Tuning.LANDING_BOUNCE_DURATION + Tuning.TRANSITION_DURATION + Tuning.TAKEOFF_DURATION
	var angles: Array = load("res://scripts/resource_node.gd").generate_angles(37)
	var nearest_angle := 0.0
	for angle in angles:
		nearest_angle = minf(absf(float(angle)), nearest_angle if nearest_angle > 0.0 else TAU)
	var walk := nearest_angle * Tuning.PLANET_SURFACE_RADIUS / Tuning.WALK_SPEED
	var mining := 2.0 * (0.9 + 0.2)
	var high_speed := float(_measured.get("high_speed_seconds", 0.0))
	var total := prologue + leg_start + dialogue + leg_argo_roca + transition + walk + mining + leg_roca_signal + dialogue + craft_ui + high_speed
	_measured["critical_path_seconds"] = snappedf(total, 1.0)
	_measured["critical_path_minutes"] = snappedf(total / 60.0, 0.1)
	_measured["leg_earth_argo_seconds"] = snappedf(leg_start, 1.0)
	_measured["leg_argo_roca_seconds"] = snappedf(leg_argo_roca, 1.0)
	_measured["leg_roca_signal_seconds"] = snappedf(leg_roca_signal, 1.0)
	# 최소 동선(숙련자 기준) 추정. 15~20분 목표는 콘텐츠 볼륨(M9) 과제로 남긴다.
	_check(total > 120.0, "최소 크리티컬 패스가 2분 이상이다 (측정 %.0f초)" % total)
	_check(total < 900.0, "최소 크리티컬 패스가 15분을 넘지 않는다 (측정 %.0f초)" % total)
	_check(high_speed >= 60.0, "고속 항해만 60초 이상이다 (측정 %.1f초)" % high_speed)


func _leg_seconds(from: Vector2, to: Vector2) -> float:
	var ship = ShipScript.new()
	ship.reset(from)
	var delta := 1.0 / 60.0
	var elapsed := 0.0
	while ship.position.distance_to(to) > 60.0 and elapsed < 90.0:
		ship.set_stick((to - ship.position).normalized())
		ship.integrate(delta)
		elapsed += delta
	var result := elapsed
	ship.free()
	return result


# ---------------------------------------------------------------- 계측 opt-in
func _test_telemetry_opt_in() -> void:
	_check(not TelemetryScript.requested_from_command_line(), "실행 인자 없이 계측이 켜지지 않는다")
	var absolute := ProjectSettings.globalize_path(TelemetryScript.TEST_PATH)
	if FileAccess.file_exists(absolute):
		DirAccess.remove_absolute(absolute)
	_gs.set_telemetry_enabled(true, TelemetryScript.TEST_PATH)
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_gs.telemetry_event("prologue_complete")
	_gs.telemetry_event("first_landing", {"result": 0})
	_gs.telemetry_event("ending", _gs.run_summary())
	_gs.telemetry.close()
	var events: Array = TelemetryScript.read_events(absolute)
	_check(events.size() >= 4, "JSONL 이벤트가 기록된다 (%d)" % events.size())
	if not events.is_empty():
		var record: Dictionary = events[events.size() - 1]
		for key in ["event", "ts", "run_id", "world_seed", "distance_from_earth", "resources", "oxygen", "fuel", "hull"]:
			_check(record.has(key), "이벤트에 %s 필드가 있다" % key)
		for key in ["name", "email", "user", "device_id"]:
			_check(not record.has(key), "개인 식별 정보(%s)를 수집하지 않는다" % key)
		_check(String(record["run_id"]) == String(_gs.run_id()), "런 ID가 일관된다")
	var before_disable: int = _gs.telemetry.written_events
	_gs.set_telemetry_enabled(false)
	_gs.telemetry_event("ending")
	_check(_gs.telemetry.written_events == before_disable, "계측을 끄면 더 기록하지 않는다")
	_gs.telemetry.enabled = false
	if FileAccess.file_exists(absolute):
		DirAccess.remove_absolute(absolute)
