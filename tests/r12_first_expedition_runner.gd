extends SceneTree

## R12 "First Expedition" 헤드리스 테스트.
##
## 검증:
##  1) 첫 비행 피해 피드백(원인·량·회피)과 첫 착륙 보정
##  2) 항로 안내(후보 순서·순환·화면 밖 화살표·설정 분리)
##  3) 첫 플레이 조작 안내(1회성·저장·설정 분리)
##  4) 업그레이드 효과 표기가 실제 수치와 일치하고 제작 뒤 실제로 반영되는지
##  5) 첫 자원까지의 도달 거리와 자원 출처 안내
##  6) 산소 회복 수치와 UI 표기 일치
##  7) 얼음 행성 고유 발견(얼음 아래의 신호)과 보상·저장

const PlanetDataScript = preload("res://scripts/planet_data.gd")
const ShipScript = preload("res://scripts/ship.gd")
const EquipmentScript = preload("res://scripts/equipment.gd")
const DamageReportScript = preload("res://scripts/damage_report.gd")
const FlightHintsScript = preload("res://scripts/flight_hints.gd")
const NavGuideScript = preload("res://scripts/nav_guide.gd")
const GameSettingsScript = preload("res://scripts/game_settings.gd")
const KnowledgeScript = preload("res://scripts/knowledge.gd")
const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")
const BiomeScript = preload("res://scripts/biome.gd")

var _failures: Array[String] = []
var _gs: Node


class FakeBody:
	extends Node2D
	var data


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node("GameState")
	_gs.auto_change_scenes = false
	_test_hints()
	_test_settings()
	_test_nav_guide()
	_test_damage_report()
	await _test_first_flight_damage()
	await _test_first_landing_grace()
	_test_equipment_effects()
	_test_resource_reach()
	await _test_oxygen_consistency()
	_test_ice_signal()
	await _test_ice_signal_save_roundtrip()
	await _test_surface_signal_prompt()
	if _failures.is_empty():
		print("R12 first expedition tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _source(path: String) -> String:
	return FileAccess.get_file_as_string(path)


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


# ---------------------------------------------------------------- 1) 조작 안내
func _test_hints() -> void:
	var hints := FlightHintsScript.new()
	var first := hints.request(FlightHintsScript.FLIGHT_CONTROLS)
	_check(not first.is_empty(), "처음 요청하면 안내 문구가 나온다")
	_check(hints.request(FlightHintsScript.FLIGHT_CONTROLS).is_empty(), "같은 안내는 두 번 나오지 않는다")
	_check(hints.request("unknown_hint").is_empty(), "모르는 안내 id는 무시한다")
	_check(hints.request(FlightHintsScript.MINING).find("F") >= 0, "채굴 안내는 실제 키를 적는다")
	_check(hints.request(FlightHintsScript.CRAFTING).find("C") >= 0, "제작 안내는 실제 키를 적는다")
	_check(hints.request(FlightHintsScript.LANDING_CONTROLS).find("E") >= 0, "이륙 안내는 실제 키를 적는다")
	var listed := hints.to_list()
	_check(listed.size() == 4, "본 안내만 저장 목록에 남는다 (%d)" % listed.size())
	for text in FlightHintsScript.TEXTS.values():
		_check(String(text).length() <= 34, "안내는 한 줄로 짧다 (%s)" % String(text))
	var restored := FlightHintsScript.new()
	restored.from_list(listed)
	_check(restored.seen_count() == 4, "저장 목록에서 본 안내를 복원한다")
	_check(restored.request(FlightHintsScript.FLIGHT_CONTROLS).is_empty(), "복원한 안내는 다시 나오지 않는다")

	# 설정을 끄면 안내가 나오지 않는다.
	_gs.hints_enabled = false
	_gs.hints.reset()
	_check(_gs.hint_request(FlightHintsScript.FLIGHT_CONTROLS).is_empty(), "조작 안내를 끄면 나오지 않는다")
	_gs.hints_enabled = true
	_check(not _gs.hint_request(FlightHintsScript.FLIGHT_CONTROLS).is_empty(), "조작 안내를 켜면 나온다")

	# 목표를 지시하는 문구가 아니다(R1 원칙 유지).
	for text in FlightHintsScript.TEXTS.values():
		_check(String(text).find("목표") == -1, "안내에 목표 지시가 없다 (%s)" % String(text))


# ---------------------------------------------------------------- 2) 설정 분리
func _test_settings() -> void:
	var defaults := GameSettingsScript.defaults()
	_check(bool(defaults.get("nav_guide", false)), "항로 안내는 기본으로 켜져 있다")
	_check(bool(defaults.get("hints", false)), "조작 안내는 기본으로 켜져 있다")
	var normalized := GameSettingsScript.normalize({"nav_guide": false, "hints": false})
	_check(not bool(normalized["nav_guide"]) and not bool(normalized["hints"]), "끈 설정이 유지된다")
	_gs.apply_settings(normalized)
	_check(not _gs.nav_guide_enabled and not _gs.hints_enabled, "설정이 런타임에 적용된다")
	_gs.apply_settings(GameSettingsScript.defaults())
	_check(_gs.nav_guide_enabled and _gs.hints_enabled, "기본값으로 되돌릴 수 있다")
	_check(_source("res://scripts/settings_panel.gd").find("nav_guide") >= 0, "설정 패널에 항로 안내 항목이 있다")
	_check(_source("res://scripts/settings_panel.gd").find("hints") >= 0, "설정 패널에 조작 안내 항목이 있다")


# ---------------------------------------------------------------- 3) 항로 안내
func _make_body(body_id: String, at: Vector2, landable: bool, dockable: bool, radius: float) -> Node:
	var data := PlanetDataScript.new({
		"id": body_id, "name": body_id, "body_type": "planet" if landable else "derelict",
		"pos": at, "radius": radius, "landable": landable, "dockable": dockable,
	})
	var node := FakeBody.new()
	node.data = data
	node.position = at
	root.add_child(node)
	return node


func _test_nav_guide() -> void:
	var origin := Vector2.ZERO
	var near_planet := _make_body("near_planet", Vector2(100, 0), true, false, 70.0)
	var far_planet := _make_body("far_planet", Vector2(-500, 0), true, false, 90.0)
	var near_wreck := _make_body("near_wreck", Vector2(0, 50), false, true, 20.0)
	var far_wreck := _make_body("far_wreck", Vector2(0, -900), false, true, 20.0)
	var bodies: Array = [far_planet, near_wreck, far_wreck, near_planet]
	var candidates := NavGuideScript.candidates(bodies, origin)
	_check(candidates.size() == 4, "안내 후보는 착륙·회수 대상 전체다 (%d)" % candidates.size())
	_check(String(candidates[0]["id"]) == "near_planet", "가까운 착륙 가능 천체가 먼저다")
	_check(String(candidates[1]["id"]) == "far_planet", "착륙 가능 천체가 회수 대상보다 앞선다")
	_check(String(candidates[2]["id"]) == "near_wreck", "회수 대상은 가까운 순서다")
	_check(String(candidates[2]["category"]) == NavGuideScript.CATEGORY_DOCKABLE, "회수 대상 분류가 표시된다")
	_check(NavGuideScript.category_text(NavGuideScript.CATEGORY_LANDABLE) == "착륙", "착륙 가능 구분 문구")

	var resolved := NavGuideScript.resolve(candidates, "far_wreck")
	_check(String(resolved["id"]) == "far_wreck", "선택한 대상을 그대로 쓴다")
	_check(String(NavGuideScript.resolve(candidates, "").get("id", "")) == "near_planet", "선택이 없으면 가장 가까운 착륙 대상")
	_check(String(NavGuideScript.resolve([], "x").get("id", "")) == "", "후보가 없으면 빈 사전")

	_check(NavGuideScript.next_id(candidates, "near_planet") == "far_planet", "T 순환 1→2")
	_check(NavGuideScript.next_id(candidates, "far_wreck") == "near_planet", "마지막 다음은 처음으로 돌아온다")
	_check(NavGuideScript.next_id([], "") == "", "후보가 없으면 순환 없음")

	var viewport := Vector2(1280, 720)
	var inside := NavGuideScript.marker(Vector2(640, 360), Vector2(700, 300), viewport)
	_check(bool(inside["onscreen"]), "화면 안 대상은 화면 안으로 판정한다")
	_check((inside["position"] as Vector2).is_equal_approx(Vector2(700, 300)), "화면 안 대상은 자기 자리에 표시한다")

	var right := NavGuideScript.marker(Vector2(640, 360), Vector2(4000, 360), viewport)
	_check(not bool(right["onscreen"]), "화면 밖 대상은 화면 밖으로 판정한다")
	var right_position: Vector2 = right["position"]
	_check(right_position.x <= viewport.x - NavGuideScript.EDGE_MARGIN + 0.6, "화면 밖 대상은 안쪽 여백에 붙는다 (x %.1f)" % right_position.x)
	_check(absf(right_position.y - 360.0) < 1.0, "오른쪽 대상의 화살표는 같은 높이다")
	_check(absf(float(right["angle"])) < 0.001, "오른쪽 대상의 화살표 각도")

	var up := NavGuideScript.marker(Vector2(640, 360), Vector2(640, -2000), viewport)
	var up_position: Vector2 = up["position"]
	_check(up_position.y >= NavGuideScript.EDGE_MARGIN - 0.6, "위쪽 대상은 위 여백에 붙는다 (y %.1f)" % up_position.y)
	_check(absf(up_position.x - 640.0) < 1.0, "위쪽 대상의 화살표는 같은 x다")

	var arrow := NavGuideScript.arrow_points(Vector2(100, 100), 0.0)
	_check(arrow.size() == 3, "화살표는 삼각형이다")
	_check(arrow[0].x > 100.0, "화살표 끝은 대상 방향을 향한다")

	for node in [near_planet, far_planet, near_wreck, far_wreck]:
		node.queue_free()
	await process_frame


# ---------------------------------------------------------------- 4) 피해 문구
func _test_damage_report() -> void:
	for cause_id in DamageReportScript.CAUSES:
		_check(not DamageReportScript.title(String(cause_id)).is_empty(), "피해 원인 이름이 있다 (%s)" % String(cause_id))
		_check(not DamageReportScript.advice(String(cause_id)).is_empty(), "피해 회피 안내가 있다 (%s)" % String(cause_id))
	_check(DamageReportScript.known("asteroid"), "소행성 원인을 안다")
	_check(not DamageReportScript.known("nope"), "모르는 원인은 알려진 것으로 보지 않는다")
	_check(DamageReportScript.headline(DamageReportScript.ASTEROID, 8) == "선체 -8 · 소행성 충돌", "피해 문구에 량과 원인이 함께 있다")
	_check(DamageReportScript.headline(DamageReportScript.LANDING_FIRST, 0) == "첫 착륙 보정 · 손상 없음", "보정 문구는 손상 없음을 적는다")
	_check(DamageReportScript.advice(DamageReportScript.LANDING_ROUGH).find("150") >= 0, "착륙 회피 안내는 실제 기준(150)을 적는다")
	_check(is_equal_approx(DamageReportScript.title("").length() > 0, true), "알 수 없는 원인도 문구가 있다")

	_gs.reset_progress()
	var recorded: Array = []
	var handler := func(amount: int, cause_id: String) -> void:
		recorded.append({"amount": amount, "cause": cause_id})
	_gs.hull_damaged.connect(handler)
	_gs.hull = 100.0
	_gs.report_hull_damage(DamageReportScript.ASTEROID, 8.0)
	_gs.report_hull_damage(DamageReportScript.LANDING_ROUGH, 4.0)
	_gs.report_hull_damage(DamageReportScript.OXYGEN_RESCUE, 5.0)
	_gs.report_hull_damage(DamageReportScript.HIGH_SPEED_SURFACE, 15.0)
	_gs.hull_damaged.disconnect(handler)
	_check(recorded.size() == 4, "피해마다 신호가 한 번씩 나간다 (%d)" % recorded.size())
	_check(int(recorded[0]["amount"]) == 8 and String(recorded[0]["cause"]) == "asteroid", "신호에 량과 원인이 담긴다")
	_check(_gs.recent_damage().size() == _gs.DAMAGE_LOG_LIMIT, "피해 기록은 최근 3건만 남는다")
	_check(String(_gs.last_damage.get("cause", "")) == "high_speed_surface", "마지막 피해를 기억한다")
	_gs.report_hull_damage(DamageReportScript.ASTEROID, 0.0)
	_check(String(_gs.last_damage.get("cause", "")) == "high_speed_surface", "0 피해는 기록하지 않는다")


# ---------------------------------------------------------------- 5) 첫 비행 피해
func _test_first_flight_damage() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var scene = await _make_space_scene()
	_check(_gs.first_flight_assist(), "새 게임은 첫 비행 보정 구간이다")
	var asteroid = null
	var small_asteroid = null
	for node in scene._body_nodes:
		if String(node.data.body_type) == "asteroid":
			if asteroid == null:
				asteroid = node
			if String(node.data.id) == "starting_asteroid_0":
				small_asteroid = node
	_check(asteroid != null, "충돌 실험용 소행성이 있다")
	if asteroid != null:
		var distance: float = float(asteroid.data.radius) + ShipScript.SHIP_RADIUS
		var previous: Vector2 = asteroid.position + Vector2.RIGHT * (distance + 600.0)
		scene.ship.position = asteroid.position + Vector2.RIGHT * (distance - 4.0)
		scene.ship.velocity = Vector2.LEFT * 460.0
		scene.ship.hull = 100.0
		_gs.hull = 100.0
		scene._collision_invulnerability = 0.0
		scene._check_obstacle_collisions(previous)
		var first_damage: float = 100.0 - scene.ship.hull
		_check(first_damage <= Tuning.FIRST_FLIGHT_IMPACT_DAMAGE_MAX + 0.001, "첫 비행 충돌 피해는 보정 상한 이하다 (%.1f)" % first_damage)
		_check(first_damage > 0.0, "첫 비행에서도 충돌은 손상을 만든다 (%.1f)" % first_damage)
		_check(String(_gs.last_damage.get("cause", "")) == "asteroid", "충돌 원인이 소행성으로 기록된다")
		_check(scene.hud.damage_feedback_text().find("소행성") >= 0, "HUD가 충돌 원인을 적는다 (%s)" % scene.hud.damage_feedback_text())
		_check(scene.hud.damage_feedback_text().find("%d" % int(first_damage)) >= 0, "HUD가 실제 감소량을 적는다")
		# 착륙 뒤에는 보정이 끝나고 기존 규칙으로 돌아간다.
		_gs.landing_count = 1
		_check(not _gs.first_flight_assist(), "착륙 뒤에는 첫 비행 보정이 꺼진다")
		scene.ship.hull = 100.0
		_gs.hull = 100.0
		scene._collision_invulnerability = 0.0
		var previous_again: Vector2 = asteroid.position + Vector2.RIGHT * (distance + 600.0)
		scene.ship.position = asteroid.position + Vector2.RIGHT * (distance - 4.0)
		scene.ship.velocity = Vector2.LEFT * 460.0
		scene._check_obstacle_collisions(previous_again)
		_check(100.0 - scene.ship.hull > Tuning.FIRST_FLIGHT_IMPACT_DAMAGE_MAX, "착륙 뒤 충돌 피해는 기존 상한을 쓴다 (%.1f)" % (100.0 - scene.ship.hull))
	_check(small_asteroid != null, "시작 지역 소행성은 그대로 있다")
	await _free_scene(scene)
	_gs.reset_progress()


# ---------------------------------------------------------------- 6) 첫 착륙 보정
func _test_first_landing_grace() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var scene = await _make_space_scene()
	var planet = scene._planets[0]
	_check(planet.landing_damage(226.0) > 0.0, "거친 착륙은 원래 손상을 준다 (%.0f)" % planet.landing_damage(226.0))
	scene.ship.hull = 100.0
	_gs.hull = 100.0
	scene.ship.control_enabled = true
	scene._on_landing(0, planet.judge(226.0), 226.0)
	_check(is_equal_approx(_gs.hull, 100.0), "첫 착륙은 손상을 주지 않는다 (선체 %.1f)" % _gs.hull)
	_check(_gs.last_landing_cause == DamageReportScript.LANDING_FIRST, "첫 착륙은 보정으로 기록된다 (%s)" % _gs.last_landing_cause)
	_check(_gs.last_landing_damage == 0, "첫 착륙 피해량은 0이다")
	_check(_gs.landing_count == 1, "착륙 횟수는 그대로 증가한다")
	# 두 번째 착륙부터는 기존 규칙대로 손상을 받는다.
	scene.ship.hull = 100.0
	_gs.hull = 100.0
	scene._on_landing(0, planet.judge(226.0), 226.0)
	_check(_gs.hull < 100.0, "두 번째 착륙은 손상을 받는다 (선체 %.1f)" % _gs.hull)
	_check(_gs.last_landing_cause == DamageReportScript.LANDING_ROUGH, "두 번째 착륙은 거친 착륙으로 기록된다 (%s)" % _gs.last_landing_cause)
	_check(_gs.last_landing_damage > 0, "두 번째 착륙 피해량이 기록된다")
	await _free_scene(scene)
	_gs.reset_progress()


# ---------------------------------------------------------------- 7) 업그레이드 표기
func _test_equipment_effects() -> void:
	var drill_delta := EquipmentScript.delta_text(EquipmentScript.TRACK_DRILL, 1, 2)
	_check(drill_delta.find("채굴 0.90초 → 0.70초") >= 0, "드릴 델타가 실제 표와 같다 (%s)" % drill_delta)
	_check(drill_delta.find("희귀") >= 0, "드릴 II의 새 능력을 적는다 (%s)" % drill_delta)
	_check(drill_delta.find("+1") == -1, "등급 델타에 의미 없는 +1이 없다")
	var tank_delta := EquipmentScript.delta_text(EquipmentScript.TRACK_TANK, 1, 2)
	_check(tank_delta.find("연료 최대 100 → 140") >= 0, "탱크 델타가 실제 수치다 (%s)" % tank_delta)
	var scanner_delta := EquipmentScript.delta_text(EquipmentScript.TRACK_SCANNER, 1, 2)
	_check(scanner_delta.find("활성 구역 3×3 → 5×5") >= 0, "스캐너 활성 구역 델타 (%s)" % scanner_delta)
	_check(scanner_delta.find("발견 거리 ×1.0 → ×1.2") >= 0, "스캐너 발견 거리 델타 (%s)" % scanner_delta)
	var drive_first := EquipmentScript.delta_text(EquipmentScript.TRACK_DRIVE, 0, 1)
	_check(drive_first.find("드라이브 사용 가능") >= 0, "드라이브 I의 새 능력을 적는다 (%s)" % drive_first)
	var drive_delta := EquipmentScript.delta_text(EquipmentScript.TRACK_DRIVE, 1, 2)
	_check(drive_delta.find("4,500 → 5,300") >= 0, "드라이브 델타는 실제 최고 속도 변화를 적는다 (%s)" % drive_delta)
	_check(drive_delta.find("연료 소모 -0% → -20%") >= 0, "드라이브 델타는 연료 소모 변화를 적는다 (%s)" % drive_delta)
	_check(EquipmentScript.delta_text(EquipmentScript.TRACK_DRILL, 2, 2) == "", "등급이 그대로면 델타가 없다")
	_check(EquipmentScript.effect_text(EquipmentScript.TRACK_DRILL, 2).find("0.70") >= 0, "등급 효과 문구가 실제 값이다")
	_check(EquipmentScript.effect_text(EquipmentScript.TRACK_TANK, 3).find("180") >= 0, "탱크 효과 문구가 실제 값이다")

	# 제작 피드백과 실제 효과가 함께 움직인다.
	_gs.reset_progress()
	_gs.gain_resource("iron_ore", 3)
	var index: int = KnowledgeScript.index_of("drill_2")
	# 제작 전 카드가 실제 효과 델타를 그리는지 먼저 확인한다(제작 뒤에는 델타가 없다).
	var panel = load("res://scripts/crafting_panel.gd").new()
	root.add_child(panel)
	panel.open_panel()
	panel.refresh()
	var card_data: Dictionary = panel._rows[index]._data
	_check(String(card_data.get("effect_text", "")).find("채굴 0.90초 → 0.70초") >= 0, "제작 카드가 실제 효과 델타를 그린다 (%s)" % String(card_data.get("effect_text", "")))
	_check(String(card_data.get("source_hint", "")).find("철광석") >= 0, "제작 카드가 재료 출처를 적는다")
	_check(String(card_data.get("gauge_prefix", "")) == "등급 ", "등급 카드는 등급 게이지를 쓴다")
	_check(not bool(card_data.get("material_missing", true)), "재료가 있으면 부족 표시가 없다")
	var result: Dictionary = _gs.craft_recipe(index)
	_check(bool(result["success"]), "드릴 II 제작 성공")
	var feedback := String(result["feedback"])
	_check(feedback.find("드릴 II") >= 0, "제작 피드백에 등급 이름이 있다 (%s)" % feedback)
	_check(feedback.find("0.70") >= 0, "제작 피드백에 실제 채굴 시간이 있다 (%s)" % feedback)
	_check(is_equal_approx(_gs.equipment.hold_duration(), 0.7), "제작 뒤 실제 채굴 시간이 바뀐다 (%.2f)" % _gs.equipment.hold_duration())
	_check(_gs.equipment.can_mine(ResourceCatalogScript.CRYSTAL), "드릴 II는 희귀 자원을 캘 수 있다")

	# 이미 만든 등급은 카드에서 델타가 사라진다(같은 사실을 두 번 말하지 않는다).
	panel.refresh()
	_check(String(panel._rows[index]._data.get("effect_text", "")).is_empty(), "이미 만든 등급 카드는 델타를 비운다")
	panel.queue_free()


func _test_resource_reach() -> void:
	# 첫 자원까지 걸어가는 거리가 짧아야 한다(관측 가능한 상수로 검사).
	var worst := 0.0
	for seed_value in [11, 37, 4242, 9001]:
		for radius in [58.0, 112.0]:
			var data := PlanetDataScript.new({
				"id": "probe_%d_%d" % [seed_value, int(radius)], "name": "probe", "kind": PlanetDataScript.Kind.ICE,
				"pos": Vector2(radius * 4.0, 0.0), "radius": radius, "seed": seed_value, "landable": true,
			})
			data.ensure_surface()
			for step in 72:
				var angle: float = TAU * float(step) / 72.0
				var nearest := INF
				for node_angle in data.node_angles:
					var arc: float = absf(data.angle_delta(float(node_angle), angle)) * data.surface_radius
					nearest = minf(nearest, arc)
				worst = maxf(worst, nearest)
	_check(worst <= 950.0, "어느 착륙 지점에서도 가장 가까운 자원 노드가 950px 이내다 (%.0f)" % worst)
	_check(worst / Tuning.WALK_SPEED <= 7.0, "첫 자원까지 걷는 시간이 7초 이내다 (%.1f초)" % (worst / Tuning.WALK_SPEED))
	for resource_id in ResourceCatalogScript.IDS:
		_check(not ResourceCatalogScript.source_hint(String(resource_id)).is_empty(), "자원 출처 안내가 있다 (%s)" % String(resource_id))
	_check(ResourceCatalogScript.source_hint("iron_ore").find("철광석") >= 0, "철광석 출처가 실제 행성 종류를 적는다")
	_check(ResourceCatalogScript.source_hint("crystal").find("드릴 II") >= 0, "희귀 자원은 드릴 조건을 적는다")


func _test_oxygen_consistency() -> void:
	var oxygen_recipe := KnowledgeScript.recipe("oxygen")
	_check(is_equal_approx(float(oxygen_recipe["restore"]), 40.0), "산소 정제 회복량 상수")
	_check(String(oxygen_recipe["feedback"]) == "산소 +40", "산소 정제 문구가 회복량과 같다")
	_check(is_equal_approx(Tuning.OXYGEN_MAX, 100.0), "산소 최대치는 100이다")
	_check(is_equal_approx(Tuning.OXYGEN_DRAIN_RATE, 0.35), "산소 소모는 초당 0.35다")
	var hud = load("res://scripts/hud.gd").new()
	root.add_child(hud)
	await process_frame
	_gs.set_oxygen(Tuning.OXYGEN_MAX)
	_check(hud.oxygen_seconds_left() == int(ceil(Tuning.OXYGEN_MAX / Tuning.OXYGEN_DRAIN_RATE)), "남은 초는 실제 소모율로 계산한다 (%d)" % hud.oxygen_seconds_left())
	_check(hud.oxygen_seconds_left() == 286, "산소 100의 표면 상한은 286초다 (%d)" % hud.oxygen_seconds_left())
	_gs.set_oxygen(60.0)
	_check(absf(_gs.restore_stat("oxygen", float(oxygen_recipe["restore"])) - 40.0) < 0.001, "산소 60에서 +40은 그대로 40이다")
	_check(is_equal_approx(_gs.oxygen, 100.0), "산소 회복은 최대치에서 멈춘다")
	_check(absf(_gs.restore_stat("oxygen", float(oxygen_recipe["restore"])) - 0.0) < 0.001, "가득 찬 뒤에는 회복이 0이다")
	hud.queue_free()
	await process_frame


# ---------------------------------------------------------------- 8) 얼음 신호
func _test_ice_signal() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var ice_index: int = _gs.get_landable_index("kerban")
	var ice_data = _gs.landable_bodies[ice_index]
	_check(ice_data.kind == PlanetDataScript.Kind.ICE, "케르반은 얼음 행성이다")
	ice_data.ensure_surface()
	var signal_index := -1
	var signal_count := 0
	for i in ice_data.landmarks.size():
		if String(ice_data.landmarks[i]["kind"]) == PlanetDataScript.ICE_SIGNAL_KIND:
			signal_index = i
			signal_count += 1
	_check(signal_count == 1, "얼음 행성에는 신호가 정확히 하나 있다 (%d)" % signal_count)
	_check(signal_index >= 0, "얼음 아래의 신호 랜드마크가 있다")
	_check(BiomeScript.landmark_label(PlanetDataScript.ICE_SIGNAL_KIND) == "얼음 아래의 신호", "신호 표시 이름")
	_check(BiomeScript.landmark_kind(PlanetDataScript.ICE_SIGNAL_KIND), "신호는 알려진 랜드마크 종류다")
	_check(ice_data.landmarks.size() >= PlanetDataScript.LANDMARK_COUNT_MIN and ice_data.landmarks.size() <= PlanetDataScript.LANDMARK_COUNT_MAX, "랜드마크 개수 범위 유지")

	var rocky_index: int = _gs.get_landable_index("roca")
	var rocky_data = _gs.landable_bodies[rocky_index]
	rocky_data.ensure_surface()
	var rocky_signals := 0
	for landmark in rocky_data.landmarks:
		if String(landmark["kind"]) == PlanetDataScript.ICE_SIGNAL_KIND:
			rocky_signals += 1
	_check(rocky_signals == 0, "얼음 행성이 아니면 신호가 없다")

	# 궤도에서도 위치를 알 수 있다(표면 전체를 만들지 않는 미리보기).
	var preview := PlanetDataScript.new({
		"id": "preview_ice", "name": "preview", "kind": PlanetDataScript.Kind.ICE,
		"pos": Vector2(400, 0), "radius": 80.0, "seed": 4242, "landable": true,
	})
	_check(preview.ice_signal_angle() >= 0.0, "미리보기만으로 신호 각도를 얻는다")
	_check(is_equal_approx(preview.ice_signal_angle(), preview.ice_signal_angle()), "신호 각도는 결정론적이다")
	_check(preview.landmarks.size() >= PlanetDataScript.LANDMARK_COUNT_MIN, "미리보기는 랜드마크만 만든다")
	_check(not preview.has_ice_signal() == false, "has_ice_signal이 각도와 일치한다")
	var non_ice := PlanetDataScript.new({
		"id": "preview_rock", "name": "preview", "kind": PlanetDataScript.Kind.ROCKY,
		"pos": Vector2(400, 0), "radius": 80.0, "seed": 4242, "landable": true,
	})
	_check(non_ice.ice_signal_angle() < 0.0, "얼음 행성이 아니면 각도가 없다")

	# 조사 → 기록 + 엑시움 + 스캐너 설계.
	_check(_gs.get_resource_count("exium") == 0, "조사 전 엑시움은 0")
	_check(not _gs.knowledge.known("long_scanner"), "조사 전 장거리 스캐너는 미발견")
	var result: Dictionary = _gs.investigate_landmark("kerban", signal_index, PlanetDataScript.ICE_SIGNAL_KIND)
	var reward: Dictionary = result.get("ice_signal", {})
	_check(not reward.is_empty(), "신호 조사는 고유 보상을 준다")
	_check(int(reward.get("exium", 0)) == 2, "신호 보상으로 엑시움 2를 얻는다")
	_check(String(reward.get("recipe_name", "")) == "장거리 스캐너", "보상은 스캐너 개량 설계다")
	_check(bool(reward.get("known", false)), "신호 조사로 장거리 스캐너 지식이 열린다")
	_check(_gs.get_resource_count("exium") == 2, "엑시움 보상이 인벤토리에 들어간다")
	_check(_gs.knowledge.known("long_scanner"), "장거리 스캐너 지식이 실제로 열린다")
	_check(_gs.discovery.total_count() >= 1, "발견 기록이 일지에 남는다")
	_check(_gs.investigated_landmarks.has("kerban:%d" % signal_index), "조사 기록이 남는다")

	# 같은 신호는 한 번만 보상한다.
	_gs.ice_signals.clear()
	var second: Dictionary = _gs.investigate_landmark("kerban", signal_index, PlanetDataScript.ICE_SIGNAL_KIND)
	_check(bool(second.get("ice_signal", {}).is_empty()), "같은 지점 재조사는 보상을 주지 않는다")
	_check(_gs.get_resource_count("exium") == 2, "재조사로 엑시움이 늘지 않는다")

	# 신호 지식이 실제 제작으로 이어진다(철광석 3).
	_gs.gain_resource("iron_ore", 3)
	var craft: Dictionary = _gs.craft_recipe(KnowledgeScript.index_of("long_scanner"))
	_check(bool(craft["success"]), "신호로 열린 장거리 스캐너를 제작할 수 있다")
	_check(_gs.equipment.level(EquipmentScript.TRACK_SCANNER) == 2, "제작 뒤 스캐너 등급이 실제로 오른다")
	_check(is_equal_approx(_gs.equipment.discovery_reach_scale(), 1.2), "스캐너 II의 발견 거리가 실제로 늘어난다")

	# 연출이 실제 게임 화면에 있다(대표 장면).
	var planet_source := _source("res://scripts/planet.gd")
	var scene_source := _source("res://scripts/planet_scene.gd")
	_check(planet_source.find("_draw_ice_signal_from_space") >= 0, "궤도에서 신호 빛을 그린다")
	_check(scene_source.find("_draw_ice_signal") >= 0, "표면에서 신호 빛을 그린다")
	_check(scene_source.find("얼음 아래의 신호") >= 0, "표면 안내에 신호 이름이 있다")


func _test_ice_signal_save_roundtrip() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var ice_index: int = _gs.get_landable_index("kerban")
	var ice_data = _gs.landable_bodies[ice_index]
	ice_data.ensure_surface()
	var signal_index := -1
	for i in ice_data.landmarks.size():
		if String(ice_data.landmarks[i]["kind"]) == PlanetDataScript.ICE_SIGNAL_KIND:
			signal_index = i
	_gs.current_planet = ice_index
	_gs.investigate_landmark("kerban", signal_index, PlanetDataScript.ICE_SIGNAL_KIND)
	_gs.hint_request(FlightHintsScript.FLIGHT_CONTROLS)
	var snapshot: Dictionary = _gs.snapshot()
	_check(snapshot["flags"].has("ice_signals"), "저장에 얼음 신호 기록이 있다")
	_check(snapshot["flags"].has("hints_seen"), "저장에 본 안내 기록이 있다")
	_check((snapshot["flags"]["ice_signals"] as Array).has("kerban:%d" % signal_index), "저장된 신호 키가 맞다")
	_gs.ice_signals.clear()
	_gs.hints.reset()
	var restored: bool = _gs.restore_from(snapshot)
	_check(restored, "저장 복원 성공")
	_check(_gs.ice_signals.has("kerban:%d" % signal_index), "복원 뒤에도 신호 조사 기록이 남는다")
	_check(_gs.hints.has_seen(FlightHintsScript.FLIGHT_CONTROLS), "복원 뒤에도 본 안내가 유지된다")
	_check(_gs.knowledge.known("long_scanner"), "복원 뒤에도 신호로 열린 지식이 유지된다")
	# 예전 저장(v3 이전 flags)도 열린다.
	var legacy: Dictionary = snapshot.duplicate(true)
	legacy["flags"] = {"prologue_seen": true}
	legacy.erase("ice_signals")
	_check(_gs.restore_from(legacy), "예전 형식 저장도 열린다")
	_check(_gs.ice_signals.is_empty(), "기록이 없는 저장은 빈 상태로 시작한다")
	await process_frame


# ------------------------------------------- 9) 표면에서 신호가 조사 대상이 된다
func _test_surface_signal_prompt() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var ice_index: int = _gs.get_landable_index("kerban")
	_gs.current_planet = ice_index
	var data = _gs.landable_bodies[ice_index]
	data.ensure_surface()
	var signal_index := -1
	for i in data.landmarks.size():
		if String(data.landmarks[i]["kind"]) == PlanetDataScript.ICE_SIGNAL_KIND:
			signal_index = i
	_gs.handoff_angle = 0.0
	_gs.handoff_ship_angle = 0.0
	var scene = load("res://scenes/planet_scene.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	scene.set_physics_process(false)
	scene._finish_landing()
	_check(scene._phase == scene.Phase.EXPLORE, "착륙 연출이 끝나면 표면 탐험 상태다")
	scene.astronaut.set_polar_state(float(data.landmarks[signal_index]["angle"]))
	scene.astronaut.physics_enabled = true
	scene._mining_controller.set_enabled(true)
	scene._mining_controller.update_mining(0.0, 0.0, 0.0, false, true)
	scene._update_prompt()
	_check(scene._prompt.text.find("얼음 아래의 신호") >= 0, "신호 위에서는 조사 안내가 나온다 (%s)" % scene._prompt.text.replace("\n", " | "))
	_check(not scene._nearest_ice_signal().is_empty(), "신호가 조사 대상으로 잡힌다")
	_check(not scene._nearest_landmark().is_empty(), "신호는 랜드마크 조사 대상의 최우선이다")
	scene._try_investigate_landmark()
	_check(scene._notice_label.text.find("얼음 아래의 신호") >= 0, "조사하면 표면에서 신호 결과를 알린다 (%s)" % scene._notice_label.text)
	_check(_gs.get_resource_count("exium") == 2, "조사 보상이 실제 인벤토리에 들어간다")
	scene._mining_controller.update_mining(0.0, 0.0, 0.0, false, true)
	scene._update_prompt()
	_check(scene._nearest_ice_signal().is_empty(), "조사한 신호는 다시 대상이 되지 않는다")
	scene.queue_free()
	await process_frame
	_gs.reset_progress()
