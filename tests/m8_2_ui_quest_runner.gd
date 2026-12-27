extends SceneTree

## M8.2 "플레이테스트 버그 수정" 헤드리스 테스트.
##
## 검증(사용자 보고 5대 우선순위 + 확인된 버그):
##  1) 퀘스트 목표가 정해진 순서가 아니라 실제 진행을 추종한다
##  2) 엑시움 스포일러 차단(해독기 전 UI 노출 금지)과 조우 시 해제
##  3) 이름 표기 중복 제거(label_text)
##  4) 생성 천체 겹침 방지(행성·위성·로그 행성, 여러 시드 전수)
##  5) 도킹 범위 축소와 도킹 안내(거리·속도)
##  6) 사망 원인 문구가 실제 원인과 일치 + 런 요약 관문 분모 일치
##  7) 프롤로그: 타자기 잔상 방지 설정·단어 줄바꿈·종료 시 즉시 숨김·대사 수정
##  8) 모달(제작·이야기) 중 뒤쪽 HUD 숨김
##  9) 자원 HUD 위치가 상태 패널과 겹치지 않음
## 10) 목표 방향 마커가 퀘스트 상태와 같은 머신을 공유한다
## 11) 첫 관문 거리 단축과 착륙 판정선 헬퍼

const ShipScript = preload("res://scripts/ship.gd")
const ProceduralUniverseScript = preload("res://scripts/procedural_universe.gd")
const PlanetDataScript = preload("res://scripts/planet_data.gd")
const NavGateLaneScript = preload("res://scripts/nav_gate_lane.gd")

var _failures: Array[String] = []
var _gs: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node("GameState")
	_gs.auto_change_scenes = false
	_test_quest_follows_progress()
	_test_exium_spoiler_gate()
	_test_label_text_dedup()
	_test_generation_clearance()
	await _test_docking_range()
	await _test_death_cause_texts()
	await _test_prologue_fixes()
	await _test_modal_hud_suppression()
	_test_resource_hud_layout()
	await _test_objective_marker()
	_test_gate_and_ring_helpers()
	if _failures.is_empty():
		print("M8.2 ui/quest tests passed")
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


# ---------------------------------------------------------------- 1) 퀘스트 추종
func _test_quest_follows_progress() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	# 시작: 안내는 행성 착륙.
	_check(_gs.next_objective().contains("착륙"), "시작 목표는 행성 착륙이다: %s" % _gs.next_objective())
	_check(_gs.next_objective_kind() == "planet", "시작 목표 대상은 행성")
	# 아르고를 먼저 조사해도 목표가 그 사실을 인정하고 바로 바뀐다.
	_gs.investigate_argo()
	_check(_gs.next_objective().contains("철광석"), "아르고 우선 조사 후 목표가 철광석 채굴로 바뀐다: %s" % _gs.next_objective())
	_check(_gs.next_objective_kind() == "planet", "아르고 우선 조사 후 대상은 철광석 행성")
	# 착륙·채굴을 먼저 한 경우 아르고 조사가 다음 목표가 된다.
	_gs.reset_progress()
	_gs.on_landed(0)
	_gs.gain_resource("iron_ore", 2, "mining")
	_check(_gs.next_objective().contains("아르고"), "착륙·채굴 우선 후 목표가 아르고 조사다: %s" % _gs.next_objective())
	_check(_gs.next_objective_kind() == "argo", "착륙·채굴 우선 후 대상은 아르고")
	_check(_gs.current_blocker_text() == "아르고 조사", "블로커도 아르고 조사로 따라온다")
	# 해독기 제작 후 엑시움 회수가 목표가 된다.
	_gs.investigate_argo()
	_gs.craft_recipe(Tuning.DECODER_RECIPE_INDEX)
	_check(_gs.next_objective().contains("엑시움"), "해독기 제작 후 목표가 엑시움 회수다: %s" % _gs.next_objective())
	_check(_gs.next_objective_kind() == "exium", "해독기 제작 후 대상은 엑시움 신호")
	# 드라이브 제작 후에는 켜기 → 관문 → 우주 끝 순서.
	_gs.gain_resource("exium", 2, "signal")
	_gs.craft_recipe(Tuning.DRIVE_RECIPE_INDEX)
	_check(_gs.next_objective().contains("켜기"), "드라이브 제작 후 목표는 드라이브 켜기: %s" % _gs.next_objective())
	_gs.set_drive_active(true)
	_check(_gs.next_objective_kind() == "gate", "드라이브 ON 후 대상은 관문")
	_gs.nav_gates_cleared = Tuning.NAV_GATE_MIN_CLEARED
	_check(_gs.next_objective_kind() == "edge", "관문 충족 후 대상은 우주 끝 방향")
	_gs.reset_progress()


# ---------------------------------------------------------------- 2) 엑시움 스포일러
func _test_exium_spoiler_gate() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_check(not _gs.exium_revealed(), "시작 시 엑시움 UI는 숨겨진다")
	_gs.note_exium_encounter()
	_check(_gs.exium_revealed(), "신호를 마주치면 엑시움 UI가 열린다")
	_gs.reset_progress()
	_check(not _gs.exium_revealed(), "재시작하면 엑시움 UI가 다시 숨겨진다")
	_gs.investigate_argo()
	_gs.on_landed(0)
	_gs.gain_resource("iron_ore", 2, "mining")
	_gs.craft_recipe(Tuning.DECODER_RECIPE_INDEX)
	_check(_gs.exium_revealed(), "해독기 제작으로 엑시움 UI가 열린다")
	_gs.reset_progress()


# ---------------------------------------------------------------- 3) 이름 중복 제거
func _test_label_text_dedup() -> void:
	var asteroid := PlanetDataScript.new({"id": "a1", "name": "소행성", "body_type": "asteroid", "pos": Vector2.ZERO, "radius": 10.0})
	_check(asteroid.label_text() == "소행성", "소행성 · 소행성 중복이 제거된다: %s" % asteroid.label_text())
	var metallic := PlanetDataScript.new({"id": "a2", "name": "철질 소행성", "body_type": "asteroid", "pos": Vector2.ZERO, "radius": 10.0})
	_check(metallic.label_text() == "철질 소행성", "철질 소행성 중복이 제거된다: %s" % metallic.label_text())
	var argo := PlanetDataScript.new({"id": "a3", "name": "폐우주선 아르고", "body_type": "derelict", "pos": Vector2.ZERO, "radius": 28.0})
	_check(argo.label_text() == "폐우주선 아르고", "폐우주선 아르고 · 폐우주선 중복이 제거된다: %s" % argo.label_text())
	var metia := PlanetDataScript.new({"id": "metia", "name": "메티아", "body_type": "planet", "resource": "methane", "pos": Vector2.ZERO, "radius": 92.0, "seed": 23})
	_check(metia.label_text() == "메티아 · 메탄 행성", "행성은 이름·종류를 함께 유지한다: %s" % metia.label_text())
	var signal_body := PlanetDataScript.new({"id": "a4", "name": "경계 신호 · 엑시움", "body_type": "exotic_matter", "resource": "exium", "pos": Vector2.ZERO, "radius": 38.0})
	_check(signal_body.label_text() == "경계 신호 · 엑시움", "엑시움 신호 중복이 제거된다: %s" % signal_body.label_text())


# ---------------------------------------------------------------- 4) 생성 겹침 방지
func _test_generation_clearance() -> void:
	for seed_value in [7, 42, 2026, 4242, 999]:
		var generator = ProceduralUniverseScript.new()
		generator.initialize(seed_value)
		var seen: Dictionary = {}
		for x in range(-3, 4):
			for y in range(-3, 4):
				var position := Vector2(float(x), float(y)) * ProceduralUniverseScript.CHUNK_SIZE
				generator.update_exploration(position, Vector2.RIGHT, 0.0, {})
				for body in generator.bodies:
					seen[body.id] = body
		var bodies: Array = seen.values()
		var overlaps := 0
		for i in bodies.size():
			for j in range(i + 1, bodies.size()):
				var a = bodies[i]
				var b = bodies[j]
				if not a.landable or not b.landable:
					continue
				if a.space_position.distance_to(b.space_position) < float(a.radius) + float(b.radius) - 0.5:
					overlaps += 1
		_check(overlaps == 0, "시드 %d에서 착륙 가능 천체 겹침이 없다 (%d건)" % [seed_value, overlaps])
		# 위성은 모행성과 반지름 합 이상 떨어져 있다.
		for body in bodies:
			if body.body_type != "moon":
				continue
			var parent = generator.get_body_by_id(body.parent_id)
			if parent == null:
				continue
			var dist: float = body.space_position.distance_to(parent.space_position)
			_check(dist >= float(body.radius) + float(parent.radius) - 0.5, "시드 %d 위성 %s가 모행성과 겹치지 않는다" % [seed_value, body.id])


# ---------------------------------------------------------------- 5) 도킹 범위
func _test_docking_range() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var scene = await _make_space_scene()
	var argo = _find_body(scene, "starting_derelict")
	_check(argo != null, "도킹 테스트용 아르고가 있다")
	if argo == null:
		await _free_scene(scene)
		return
	# M8.2: 160m 떨어져서는 도킹 안내·판정이 동작하지 않는다.
	scene.ship.position = argo.position + Vector2.RIGHT * (argo.data.radius + 160.0)
	scene.ship.velocity = Vector2.ZERO
	scene._try_docking()
	_check(not _gs.argo_investigated, "160m 거리에서는 도킹이 되지 않는다")
	# 가까운 거리+정지에서는 정상 도킹된다.
	scene.ship.position = argo.position + Vector2.RIGHT * (argo.data.radius + 50.0)
	scene._try_docking()
	_check(_gs.argo_investigated, "도킹 범위 안에서는 정상 도킹된다")
	if scene._is_story_open():
		scene._close_story_panel()
	await _free_scene(scene)
	_gs.reset_progress()


# ---------------------------------------------------------------- 6) 사망 원인 문구
func _test_death_cause_texts() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var scene = await _make_space_scene()
	# 소행성 충돌 사망
	var asteroid = null
	for node in scene._body_nodes:
		if node.data.body_type == "asteroid" and node.data.collidable:
			asteroid = node
			break
	if asteroid != null:
		scene.ship.hull = 5.0
		scene._collision_invulnerability = 0.0
		var minimum: float = asteroid.data.radius + ShipScript.SHIP_RADIUS
		scene.ship.position = asteroid.position + Vector2.RIGHT * (minimum - 10.0)
		scene.ship.velocity = Vector2.LEFT * 200.0
		scene._check_obstacle_collisions(asteroid.position + Vector2.RIGHT * (minimum + 50.0))
		_check(scene._phase == scene.Phase.GAME_OVER, "소행성 충돌로 게임 오버가 된다")
		_check(scene._result_detail.text.contains("소행성 충돌"), "사망 문구가 소행성 충돌을 명시한다: %s" % scene._result_detail.text)
	# 고속 표면 충돌 사망
	scene._phase = scene.Phase.PLAYING
	scene._result_root.visible = false
	var planet = null
	for node in scene._planets:
		if node.data.id == "kerban":
			planet = node
			break
	if planet != null:
		scene.ship.hull = 5.0
		scene._landing_grace = 0.0
		scene._collision_invulnerability = 0.0
		var outward := Vector2.from_angle(0.0)
		var surface: float = planet.surface_radius_at(0.0) + ShipScript.SHIP_RADIUS
		scene.ship.position = planet.position + outward * (surface - 1.0)
		scene.ship.velocity = -outward * Tuning.DRIVE_SPEED_CAP
		scene._check_landing(planet.position + outward * (surface + 30.0))
		_check(scene._phase == scene.Phase.GAME_OVER, "고속 표면 충돌로 게임 오버가 된다")
		_check(scene._result_detail.text.contains("표면 충돌"), "사망 문구가 고속 표면 충돌을 명시한다: %s" % scene._result_detail.text)
	# 관문 이탈 누적 사망
	scene._phase = scene.Phase.PLAYING
	scene._result_root.visible = false
	_gs.drive_ready = true
	_gs.drive_active = true
	scene._apply_drive_state()
	scene.ship.reset(Vector2(0.0, -1500.0))
	scene._apply_drive_state()
	scene.ship.velocity = Vector2.UP * Tuning.DRIVE_SPEED_CAP
	scene._update_high_speed(scene.ship.position, 0.016)
	var lane = scene._gate_lane
	var dir: Vector2 = lane.lane_direction()
	var side := Vector2(-dir.y, dir.x)
	var center: Vector2 = lane.gate_center(0)
	var miss_offset := side * (Tuning.NAV_GATE_CAPTURE_RADIUS + 900.0)
	scene.ship.hull = 5.0
	scene.ship.position = center + dir * 1500.0 + miss_offset
	scene.ship.velocity = Vector2.UP * Tuning.DRIVE_SPEED_CAP
	scene._update_high_speed(center - dir * 1500.0 + miss_offset, 0.016)
	_check(scene._phase == scene.Phase.GAME_OVER, "관문 이탈 누적으로 게임 오버가 된다")
	_check(scene._result_detail.text.contains("관문 이탈"), "사망 문구가 관문 이탈 누적을 명시한다: %s" % scene._result_detail.text)
	# 런 요약의 관문 분모가 HUD(통과/필요 수)와 일치한다.
	_gs.nav_gates_cleared = 1
	_gs.nav_gates_missed = 1
	var summary: String = _gs.run_summary_text()
	_check(summary.contains("관문 1/%d" % Tuning.NAV_GATE_MIN_CLEARED), "런 요약 관문 분모가 필요 통과 수와 일치한다: %s" % summary)
	_check(summary.contains("이탈 1"), "런 요약에 이탈 횟수가 별도 표기된다: %s" % summary)
	await _free_scene(scene)
	_gs.reset_progress()


# ---------------------------------------------------------------- 7) 프롤로그
func _test_prologue_fixes() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var prologue = load("res://scenes/prologue.tscn").instantiate()
	root.add_child(prologue)
	await process_frame
	prologue.set_process(false)
	_check(prologue._dialogue.visible_characters_behavior == TextServer.VC_CHARS_AFTER_SHAPING, "타자기 연출이 전체 문장 셰이핑 후 글자를 가려 잔상을 막는다")
	_check(prologue._dialogue.autowrap_mode == TextServer.AUTOWRAP_WORD, "한글 단어 중간 줄바꿈을 막기 위해 단어 단위 줄바꿈이다")
	_check(not String(prologue.LINES[0]["text"]).contains("30분"), "이륙 30분 전 설정과 즉시 이륙의 모순이 제거됐다")
	var mystery_found := false
	for line in prologue.LINES:
		if String(line["text"]).contains("표류"):
			mystery_found = true
	_check(mystery_found, "아르고 잔해의 지구 궤도 표류 경위가 대사에 설명된다")
	# 종료 시 화면이 즉시 숨겨져 건너뛰기 버튼 잔류가 없다.
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	prologue._input(esc)
	_check(not prologue.visible, "프롤로그 종료 시 화면이 즉시 숨겨진다")
	_check(_gs.prologue_seen and _gs.earth_launch_pending, "종료 후에도 이륙 준비가 정상 진행된다")
	prologue.queue_free()
	await process_frame
	_gs.reset_progress()


# ---------------------------------------------------------------- 8) 모달 HUD 억제
func _test_modal_hud_suppression() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var scene = await _make_space_scene()
	_check(scene.hud.visible and scene.resource_hud.visible, "기본 상태에서 HUD가 보인다")
	scene._open_crafting()
	_check(not scene.hud.visible and not scene.resource_hud.visible, "제작 패널이 열리면 뒤쪽 HUD가 숨겨진다")
	scene._close_crafting()
	_check(scene.hud.visible and scene.resource_hud.visible, "제작 패널을 닫으면 HUD가 복귀한다")
	scene._open_story_record("테스트", "모달 억제 확인", "확인")
	_check(not scene.hud.visible and not scene.resource_hud.visible, "이야기 창이 열리면 뒤쪽 HUD가 숨겨진다")
	scene._close_story_panel()
	_check(scene.hud.visible and scene.resource_hud.visible, "이야기 창을 닫으면 HUD가 복귀한다")
	await _free_scene(scene)
	_gs.reset_progress()


# ---------------------------------------------------------------- 9) 자원 HUD 위치
func _test_resource_hud_layout() -> void:
	var resource_hud = load("res://scripts/resource_hud.gd").new()
	# 우주 씬 좌측 상태 패널은 Rect2(8,8,256,206) — 자원창이 그 아래에서 시작해야 겹치지 않는다.
	_check(resource_hud.panel_offset.y >= 214.0, "자원 HUD가 상태 패널 아래에서 시작한다 (y=%.0f)" % resource_hud.panel_offset.y)
	resource_hud.free()


# ---------------------------------------------------------------- 10) 목표 마커
func _test_objective_marker() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var scene = await _make_space_scene()
	# 시작: 가장 가까운 행성 방향
	scene._update_objective_marker()
	_check(not scene.hud.objective_marker.is_empty(), "시작 시 목표 마커가 있다")
	_check(String(scene.hud.objective_marker.get("label", "")).length() > 0, "목표 마커에 라벨이 있다")
	# 착륙·채굴 후 아르고 미조사: 아르고 방향
	_gs.on_landed(0)
	_gs.gain_resource("iron_ore", 2, "mining")
	scene._update_objective_marker()
	var argo = _find_body(scene, "starting_derelict")
	_check(String(scene.hud.objective_marker.get("label", "")).contains("아르고"), "채굴 후 목표 마커가 아르고를 가리킨다: %s" % String(scene.hud.objective_marker.get("label", "")))
	if argo != null:
		var marker_pos: Vector2 = scene.hud.objective_marker.get("pos", Vector2.ZERO)
		_check(marker_pos.distance_to(argo.position) < 1.0, "목표 마커 위치가 아르고 실제 위치와 일치한다")
	# 해독기 제작 후: 엑시움 신호 방향
	_gs.investigate_argo()
	_gs.craft_recipe(Tuning.DECODER_RECIPE_INDEX)
	scene._update_objective_marker()
	_check(String(scene.hud.objective_marker.get("label", "")).contains("엑시움"), "해독기 제작 후 목표 마커가 엑시움 신호를 가리킨다")
	# 경계 항해 중: 다음 관문 방향 + 항로 이탈 정보
	_gs.gain_resource("exium", 2, "signal")
	_gs.craft_recipe(Tuning.DRIVE_RECIPE_INDEX)
	_gs.set_drive_active(true)
	scene._apply_drive_state()
	scene.ship.reset(Vector2(0.0, -1500.0))
	scene._apply_drive_state()
	scene.ship.velocity = Vector2.UP * Tuning.DRIVE_SPEED_CAP
	scene._update_high_speed(scene.ship.position, 0.016)
	scene._update_objective_marker()
	_check(String(scene.hud.objective_marker.get("label", "")).contains("관문"), "경계 항해 중 목표 마커가 다음 관문을 가리킨다")
	_check(bool(scene.hud.cruise_info.get("active", false)), "경계 항해 정보가 HUD에 전달된다")
	_check(scene.hud.cruise_info.has("gate_distance") and scene.hud.cruise_info.has("lateral"), "관문 거리·항로 이탈량이 포함된다")
	await _free_scene(scene)
	_gs.reset_progress()


# ---------------------------------------------------------------- 11) 관문·판정선 헬퍼
func _test_gate_and_ring_helpers() -> void:
	_check(Tuning.NAV_GATE_FIRST_DISTANCE <= 8000.0, "첫 관문 거리가 단축됐다 (%d)" % int(Tuning.NAV_GATE_FIRST_DISTANCE))
	var lane = NavGateLaneScript.new()
	lane.begin(2026, Vector2(0.0, -1500.0), Vector2.UP)
	_check(lane.gate_radius(0) - 1500.0 <= Tuning.NAV_GATE_FIRST_DISTANCE + 0.01, "첫 관문이 시작점에서 가까운 거리에 놓인다")
	_check(Tuning.DOCKING_RANGE <= 70.0, "도킹 범위가 축소됐다 (%d)" % int(Tuning.DOCKING_RANGE))
	# 착륙 판정선 헬퍼: 중력권 안에서는 행성을, 밖에서는 null을 반환한다.
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var scene = await _make_space_scene()
	var planet = null
	for node in scene._planets:
		if node.data.id == "kerban":
			planet = node
			break
	if planet != null:
		scene.ship.position = planet.position + Vector2.RIGHT * (planet.data.radius + 100.0)
		_check(scene._nearest_planet_for_ring() == planet, "중력권 안에서 착륙 판정선 대상 행성이 잡힌다")
		scene.ship.position = planet.position + Vector2.RIGHT * (planet.gravity_radius() * 3.0)
		_check(scene._nearest_planet_for_ring() == null, "중력권 밖에서는 판정선 대상이 없다")
	await _free_scene(scene)
	_gs.reset_progress()
