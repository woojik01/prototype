extends SceneTree

## M5.5 워프/은하 지도 통합 검증.
## 검증 항목: 워프 연료 공식, 워프 범위, 연료 부족 차단, 귀환 연료 경고 조건,
## 미확인 신호 판정, 워프 도착 위치/속도, 워프 중 입력 차단, 항성계 왕복 상태 유지.

const GalaxyGeneratorScript = preload("res://scripts/galaxy_generator.gd")
const ShipScript = preload("res://scripts/ship.gd")

var _failures: Array[String] = []
var _gs: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node("GameState")
	_gs.auto_change_scenes = false
	_gs.generate_universe(20261226)
	_gs.reset_progress()
	_test_cost_formula()
	_test_known_logic()
	_test_return_risk_logic()
	await _test_warp_flow()
	await _test_zone_dwell_and_asteroid_cap()
	if _failures.is_empty():
		print("M5.5 warp tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _test_cost_formula() -> void:
	var systems: Array = _gs.galaxy_systems
	for i in systems.size():
		for j in systems.size():
			if i == j:
				continue
			var distance: float = Vector2(systems[i].position).distance_to(Vector2(systems[j].position))
			var expected := int(round(8.0 + distance * 0.45))
			_check(GalaxyGeneratorScript.warp_fuel_cost(distance) == expected, "warp cost formula %.2f" % distance)
	_check(GalaxyGeneratorScript.warp_fuel_cost(0.0) == 8, "warp cost base")
	_check(GalaxyGeneratorScript.warp_fuel_cost(42.0) == int(round(8.0 + 42.0 * 0.45)), "warp cost at max range")


func _test_known_logic() -> void:
	var systems: Array = _gs.galaxy_systems
	var current: Dictionary = systems[0]
	_check(GalaxyGeneratorScript.is_system_known(current, current), "current system known")
	var far_unvisited: Dictionary = {}
	var near_unvisited: Dictionary = {}
	for index in range(1, systems.size()):
		var system: Dictionary = systems[index]
		var distance: float = Vector2(current.position).distance_to(Vector2(system.position))
		if distance > Tuning.GALAXY_SCAN_REVEAL_DISTANCE and far_unvisited.is_empty():
			far_unvisited = system
		if distance <= Tuning.GALAXY_SCAN_REVEAL_DISTANCE and near_unvisited.is_empty():
			near_unvisited = system
	_check(not far_unvisited.is_empty(), "exists far unvisited system")
	if not far_unvisited.is_empty():
		_check(not GalaxyGeneratorScript.is_system_known(far_unvisited, current), "far unvisited is 미확인 신호")
		far_unvisited.visited = true
		_check(GalaxyGeneratorScript.is_system_known(far_unvisited, current), "visited system known")
		far_unvisited.visited = false
	if not near_unvisited.is_empty():
		_check(GalaxyGeneratorScript.is_system_known(near_unvisited, current), "near system known")


func _test_return_risk_logic() -> void:
	_check(not GalaxyGeneratorScript.warp_return_risky(100.0, 20), "enough fuel for return")
	_check(GalaxyGeneratorScript.warp_return_risky(39.0, 20), "return fuel risky below double cost")
	_check(GalaxyGeneratorScript.warp_return_risky(20.0, 20), "return fuel risky at exact cost")
	_check(not GalaxyGeneratorScript.warp_return_risky(40.0, 20), "return fuel safe at double cost")


func _find_system_at_distance(min_d: float, max_d: float) -> Dictionary:
	var current: Dictionary = _gs.get_system_by_id(_gs.current_system_id)
	for system in _gs.galaxy_systems:
		if String(system.id) == String(current.id):
			continue
		var distance: float = Vector2(current.position).distance_to(Vector2(system.position))
		if distance >= min_d and distance <= max_d:
			return system
	return {}


func _spawn_space() -> Node:
	var scene = load("res://scenes/space_scene.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	scene.set_physics_process(false)
	return scene


func _test_warp_flow() -> void:
	var start_system: Dictionary = _gs.get_system_by_id(_gs.current_system_id)
	var start_id: String = String(start_system.id)
	var target := _find_system_at_distance(1.0, GalaxyGeneratorScript.WARP_RANGE)
	_check(not target.is_empty(), "warp target within range exists")
	var far := _find_system_at_distance(GalaxyGeneratorScript.WARP_RANGE + 1.0, 10000.0)
	_check(not far.is_empty(), "out of range system exists")
	if target.is_empty() or far.is_empty():
		return
	var target_id: String = String(target.id)
	var far_id: String = String(far.id)
	var distance: float = Vector2(start_system.position).distance_to(Vector2(target.position))
	var cost := GalaxyGeneratorScript.warp_fuel_cost(distance)

	# 왕복 상태 유지 확인용: 시작계에서 노드 채굴 + 폐우주선 보상 사전 설정
	var mined_body = _gs.landable_bodies[0]
	var mined_id: String = mined_body.id
	_gs.set_resource_node_remaining(mined_id, 0, 0)
	var derelict = null
	for body in _gs.bodies:
		if body.body_type == "derelict":
			derelict = body
			break
	_check(derelict != null, "start system derelict exists")
	if derelict != null:
		derelict.reward_claimed = true

	var space = await _spawn_space()
	_check(space._phase == space.Phase.PLAYING, "space scene playing")

	# 키 입력 배선: M 열기/닫기, Esc 닫기
	var key_m := InputEventKey.new()
	key_m.keycode = KEY_M
	key_m.pressed = true
	space._input(key_m)
	_check(space._galaxy_map.visible, "M key opens galaxy map")
	space._input(key_m)
	_check(not space._galaxy_map.visible, "M key closes galaxy map")
	space._input(key_m)
	var key_esc := InputEventKey.new()
	key_esc.keycode = KEY_ESCAPE
	key_esc.pressed = true
	space._input(key_esc)
	_check(not space._galaxy_map.visible, "Esc closes galaxy map")

	# 은하 지도 열기: 우주선 이동 정지 확인
	space._open_galaxy_map()
	_check(space._galaxy_map.visible, "galaxy map opens")
	var frozen_position: Vector2 = space.ship.position
	space._physics_process(0.016)
	_check(space.ship.position == frozen_position, "ship frozen while map open")
	space._close_galaxy_map()
	_check(not space._galaxy_map.visible, "galaxy map closes")

	# 워프 범위 밖 대상: 차단 + 연료 불변
	space.ship.fuel = 100.0
	_gs.fuel = 100.0
	space._request_warp(far_id)
	_check(space._phase == space.Phase.PLAYING, "out of range warp blocked")
	_check(is_equal_approx(space.ship.fuel, 100.0), "out of range warp keeps fuel")
	_check(space.hud.notice_text.find("범위") >= 0, "out of range notice")

	# 연료 부족: 차단 + 부족량 안내
	space.ship.fuel = float(cost - 1)
	_gs.fuel = space.ship.fuel
	space._request_warp(target_id)
	_check(space._phase == space.Phase.PLAYING, "insufficient fuel warp blocked")
	_check(is_equal_approx(space.ship.fuel, float(cost - 1)), "insufficient fuel keeps fuel")
	_check(space.hud.notice_text.find("부족") >= 0, "insufficient fuel notice")

	# 정상 워프: 지도에서 항성계 선택 후 Enter (실제 입력 경로)
	var oxygen_before: float = _gs.oxygen
	var hull_before: float = space.ship.hull
	space.ship.fuel = 100.0
	_gs.fuel = 100.0
	space._open_galaxy_map()
	space._galaxy_map.selected_system_id = target_id
	var key_enter := InputEventKey.new()
	key_enter.keycode = KEY_ENTER
	key_enter.pressed = true
	space._input(key_enter)
	_check(space._phase == space.Phase.WARP, "Enter key starts warp from map")
	_check(is_equal_approx(space.ship.fuel, 100.0 - float(cost)), "warp fuel deducted")
	var warp_position: Vector2 = space.ship.position
	space._physics_process(0.016)
	_check(space.ship.position == warp_position, "ship frozen during warp")
	space._update_warp(2.0)
	_check(space._phase == space.Phase.PLAYING, "warp completes")
	_check(String(_gs.current_system_id) == target_id, "arrived at target system")
	_check(bool(_gs.get_system_by_id(target_id).visited), "target marked visited")
	_check(is_equal_approx(space.ship.fuel, 100.0 - float(cost)), "fuel preserved after arrival")
	_check(is_equal_approx(space.ship.hull, hull_before), "hull unchanged by warp")
	_check(is_equal_approx(_gs.oxygen, oxygen_before), "oxygen unchanged by warp")
	_check(space.ship.velocity == Vector2.ZERO, "arrival velocity zero")
	_check(space.ship.position == _gs.ship_start, "arrival at system ship_start")
	var arrival_notice: String = space.hud.notice_text
	_check(arrival_notice.find(String(target.name)) >= 0, "arrival notice shows system name")

	# 도착 위치: 중간/바깥 구역 사이 + 모든 천체로부터 250m 클리어런스
	var radial: float = space.ship.position.length()
	_check(radial >= 1550.0 - 0.01 and radial <= 1800.0 + 0.01, "arrival between middle and outer zones (r=%.1f)" % radial)
	for body in _gs.bodies:
		var clearance: float = space.ship.position.distance_to(body.space_position) - float(body.radius)
		_check(clearance >= 250.0 - 0.01, "arrival clearance from %s (%.1f)" % [body.id, clearance])

	# 복귀 워프: 시작계로 돌아와 상태 유지 확인
	var return_distance: float = Vector2(target.position).distance_to(Vector2(start_system.position))
	var return_cost := GalaxyGeneratorScript.warp_fuel_cost(return_distance)
	space.ship.fuel = 100.0
	_gs.fuel = 100.0
	space._request_warp(start_id)
	_check(space._phase == space.Phase.WARP, "return warp starts")
	space._update_warp(2.0)
	_check(String(_gs.current_system_id) == start_id, "returned to start system")
	_check(is_equal_approx(space.ship.fuel, 100.0 - float(return_cost)), "return fuel cost")
	_check(int(_gs.get_resource_node_state(mined_id, 0)["remaining"]) == 0, "mined node state persists")
	if derelict != null:
		_check(_gs.get_body_by_id(derelict.id).reward_claimed, "derelict reward persists")
	space.queue_free()
	await process_frame


func _test_zone_dwell_and_asteroid_cap() -> void:
	_gs.generate_universe(20261226)
	_gs.reset_progress()
	var space = await _spawn_space()

	# 구역 이름: 경계를 빠르게 오가도 0.5초 미만이면 바뀌지 않는다.
	space.ship.position = Vector2(700, 0)
	space._current_zone = ""
	space._pending_zone = ""
	space._pending_zone_time = 0.0
	space._update_environment(0.1)
	for i in 10:
		space._update_environment(0.1)
	_check(space._current_zone == "inner", "zone settles after 0.5s dwell")
	# 경계 왕복 (안쪽<->공백)이 0.5초 미만이면 구역 유지
	for i in 4:
		space.ship.position = Vector2(960, 0)
		space._update_environment(0.1)
		space.ship.position = Vector2(700, 0)
		space._update_environment(0.1)
	_check(space._current_zone == "inner", "zone name does not flicker at boundary")
	# 새 구역에 0.5초 이상 머물면 변경
	space.ship.position = Vector2(1300, 0)
	for i in 6:
		space._update_environment(0.1)
	_check(space._current_zone == "middle", "zone changes after 0.5s in new zone")

	# 소행성 충돌 피해 상한 8 + 1초 무적
	var asteroid = null
	for node in space._body_nodes:
		if node.data.body_type == "asteroid":
			asteroid = node
			break
	_check(asteroid != null, "asteroid exists for damage cap test")
	if asteroid != null:
		# 다른 충돌 천체와 겹치지 않는 접근 방향을 찾는다.
		var approach := Vector2.ZERO
		for i in 8:
			var dir := Vector2.from_angle(TAU * float(i) / 8.0)
			var candidate: Vector2 = asteroid.position + dir * (asteroid.data.radius + ShipScript.SHIP_RADIUS - 2.0)
			var clear := true
			for node in space._body_nodes:
				if node is Planet or not node.data.collidable or node == asteroid:
					continue
				if candidate.distance_to(node.position) < float(node.data.radius) + ShipScript.SHIP_RADIUS:
					clear = false
					break
			if clear:
				approach = dir
				break
		_check(approach != Vector2.ZERO, "clear asteroid approach direction")
		if approach != Vector2.ZERO:
			space.ship.position = asteroid.position + approach * (asteroid.data.radius + ShipScript.SHIP_RADIUS - 2.0)
			space.ship.velocity = -approach * 900.0
			space.ship.hull = 100.0
			space._collision_invulnerability = 0.0
			space._check_obstacle_collisions()
			var damage: float = 100.0 - space.ship.hull
			_check(damage > 0.0 and damage <= Tuning.ASTEROID_COLLISION_DAMAGE_MAX, "asteroid damage capped at 8 (got %.1f)" % damage)
			_check(space.ship.velocity.dot(approach) > 0.0, "asteroid bounce preserved")
			var hull_after: float = space.ship.hull
			space.ship.position = asteroid.position + approach * (asteroid.data.radius + ShipScript.SHIP_RADIUS - 2.0)
			space.ship.velocity = -approach * 900.0
			space._check_obstacle_collisions()
			_check(is_equal_approx(space.ship.hull, hull_after), "asteroid invulnerability window")
	space.queue_free()
	await process_frame
