extends SceneTree

## R11 행성 공전 검증.
##
## 1) 공전 시각 -> 천체 위치가 순수 함수다(프레임레이트·호출 횟수와 무관)
## 2) 시간 배속(orbit_rate)과 일시정지(delta 0) 계약이 지켜진다
## 3) 공전이 천체·노드 목록을 다시 만들지 않는다
## 4) 오래 공전해도 모든 천체가 자기 셀 안에 있고 서로 겹치지 않는다
## 5) 공전 갱신 비용을 실제로 잰다(프레임 예산 대비)

const StarSystemScript = preload("res://scripts/star_system.gd")

const SEED := 424242

var _failures: Array[String] = []
var _gs: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node("GameState")
	_gs.auto_change_scenes = false
	_gs.generate_procedural_universe(SEED)
	_test_clock_contract()
	_test_frame_rate_independence()
	_test_no_rebuild()
	_test_long_orbit_containment()
	_test_orbit_cost()
	_cleanup()
	if _failures.is_empty():
		print("R11 orbit tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _cleanup() -> void:
	_gs.orbit_time = 0.0
	_gs.orbit_rate = 1.0
	_gs.procedural.set_orbit_time(0.0)


## 현재 활성 천체 위치 스냅숏.
func _positions() -> Dictionary:
	var out: Dictionary = {}
	for body in _gs.bodies:
		out[body.id] = body.space_position
	return out


func _largest_motion(before: Dictionary) -> Dictionary:
	var moved := 0
	var worst := 0.0
	var missing := 0
	for body in _gs.bodies:
		if not before.has(body.id):
			missing += 1
			continue
		var distance: float = body.space_position.distance_to(before[body.id])
		worst = maxf(worst, distance)
		if distance > 0.001:
			moved += 1
	return {"moved": moved, "worst": worst, "missing": missing}


# ---------------------------------------------------------- 1) 시계 계약
## 일시정지는 트리 pause가 _physics_process를 멈춰 delta가 오지 않는 방식이고,
## 시간 배속은 orbit_rate가 담당한다. 여기서는 그 계약을 직접 확인한다.
func _test_clock_contract() -> void:
	_gs.orbit_rate = 1.0
	_gs.orbit_time = 0.0
	_gs.procedural.set_orbit_time(0.0)
	var resting := _positions()
	# delta 0(일시정지·제작 패널과 같은 상태)에서는 아무것도 움직이지 않는다.
	_gs.update_exploration(_gs.player_position, Vector2.RIGHT, 0.0)
	var still := _largest_motion(resting)
	_check(absf(_gs.orbit_time) < 0.0001, "delta 0이면 공전 시각이 그대로다 (%.4f)" % _gs.orbit_time)
	_check(still["moved"] == 0, "delta 0이면 천체가 움직이지 않는다 (%d개)" % int(still["moved"]))

	# 1배속 0.5초 -> 시각 +0.5, 천체가 실제로 움직인다.
	_gs.update_exploration(_gs.player_position, Vector2.RIGHT, 0.5)
	_check(absf(_gs.orbit_time - 0.5) < 0.001, "1배속 0.5초면 공전 시각이 0.5다 (%.4f)" % _gs.orbit_time)
	var after_step := _largest_motion(resting)
	_check(int(after_step["moved"]) > 5, "0.5초 공전으로 천체가 실제로 움직인다 (%d개)" % int(after_step["moved"]))
	_check(float(after_step["worst"]) > 1.0 and float(after_step["worst"]) < 400.0, "0.5초 이동량이 합리적이다 (%.2fpx)" % float(after_step["worst"]))

	# 3배속 0.5초 -> +1.5
	_gs.orbit_rate = 3.0
	var before_rate: float = _gs.orbit_time
	_gs.update_exploration(_gs.player_position, Vector2.RIGHT, 0.5)
	_check(absf((_gs.orbit_time - before_rate) - 1.5) < 0.001, "3배속 0.5초면 +1.5다 (%.4f)" % (_gs.orbit_time - before_rate))

	# 0배속(배속 정지) -> 변화 없음
	_gs.orbit_rate = 0.0
	var frozen := _positions()
	var before_paused: float = _gs.orbit_time
	_gs.update_exploration(_gs.player_position, Vector2.RIGHT, 2.0)
	_check(absf(_gs.orbit_time - before_paused) < 0.0001, "0배속이면 시각이 멈춘다 (%.4f)" % (_gs.orbit_time - before_paused))
	_check(int(_largest_motion(frozen)["moved"]) == 0, "0배속이면 천체가 움직이지 않는다")
	_gs.orbit_rate = 1.0


# ---------------------------------------------------------- 2) 프레임레이트 독립
## 10초를 "0.02초 500회"와 "0.01초 1000회"로 나눠 진행한 위치가 같아야 한다.
func _test_frame_rate_independence() -> void:
	var slow = _gs.procedural
	slow.set_orbit_time(0.0)
	var start := _positions()
	for step in 500:
		slow.advance_orbit_time(0.02)
	var slow_positions := _positions()
	slow.set_orbit_time(0.0)
	for step in 1000:
		slow.advance_orbit_time(0.01)
	var fast_positions := _positions()
	var worst := 0.0
	for body_id in slow_positions:
		if fast_positions.has(body_id):
			worst = maxf(worst, (slow_positions[body_id] as Vector2).distance_to(fast_positions[body_id]))
	_check(worst < 1.0, "같은 시각이면 프레임레이트와 무관하게 같은 자리다 (최대 차이 %.4fpx)" % worst)
	var reference_worst := 0.0
	for body_id in slow_positions:
		if start.has(body_id):
			reference_worst = maxf(reference_worst, (slow_positions[body_id] as Vector2).distance_to(start[body_id]))
	_check(reference_worst > 1.0, "10초 공전하면 위치가 실제로 달라진다 (최대 %.1fpx)" % reference_worst)


# ---------------------------------------------------------- 3) 재생성 없음
func _test_no_rebuild() -> void:
	var instances: Dictionary = {}
	for body in _gs.bodies:
		instances[body.id] = body.get_instance_id()
	var cells: int = _gs.procedural.active_cell_count()
	var count: int = _gs.bodies.size()
	for step in 30:
		_gs.procedural.advance_orbit_time(0.5)
	var recreated := 0
	for body in _gs.bodies:
		if int(instances.get(body.id, 0)) != body.get_instance_id():
			recreated += 1
	_check(recreated == 0, "공전이 천체 객체를 다시 만들지 않는다 (%d건)" % recreated)
	_check(_gs.bodies.size() == count, "공전 중 천체 수가 그대로다 (%d)" % _gs.bodies.size())
	_check(_gs.procedural.active_cell_count() == cells, "공전 중 활성 셀 수가 그대로다 (%d)" % _gs.procedural.active_cell_count())


# ---------------------------------------------------------- 4) 장시간 안정성
## 오래 공전시켜도 천체가 자기 셀을 벗어나지 않고, 같은 셀 천체끼리 겹치지 않는다.
func _test_long_orbit_containment() -> void:
	var out_of_cell := 0
	var overlaps := 0
	var samples := 0
	var tracked := 0
	for step in 24:
		_gs.procedural.set_orbit_time(float(step) * 137.0)
		var origin_of: Dictionary = {}
		var bodies_of: Dictionary = {}
		for system in _gs.procedural.active_systems():
			var origin := Vector2(system.cell) * StarSystemScript.CELL_SIZE
			origin_of[system.id] = origin
			bodies_of[system.id] = []
		for body in _gs.bodies:
			if not origin_of.has(body.parent_id) and not bodies_of.has(body.parent_id):
				continue
			var owner := String(body.parent_id)
			if not origin_of.has(owner):
				var planet_system := owner.get_slice("_planet_", 0)
				var moon_system := owner.get_slice("_moon_", 0)
				if origin_of.has(moon_system):
					owner = moon_system
				elif origin_of.has(planet_system):
					owner = planet_system
				else:
					continue
			(bodies_of[owner] as Array).append(body)
			tracked += 1
			var local: Vector2 = body.space_position - (origin_of[owner] as Vector2)
			var margin: float = body.radius + StarSystemScript.CELL_MARGIN
			samples += 1
			if local.x < margin - 0.01 or local.y < margin - 0.01:
				out_of_cell += 1
			elif local.x > StarSystemScript.CELL_SIZE - margin + 0.01 or local.y > StarSystemScript.CELL_SIZE - margin + 0.01:
				out_of_cell += 1
		for system_id in bodies_of:
			var list: Array = bodies_of[system_id]
			for i in list.size():
				for j in range(i + 1, list.size()):
					if list[i].body_type == "moon" or list[j].body_type == "moon":
						continue
					if list[i].space_position.distance_to(list[j].space_position) < list[i].radius + list[j].radius:
						overlaps += 1
	_check(samples > 500, "장시간 공전 표본이 충분하다 (%d개 위치)" % samples)
	_check(out_of_cell == 0, "공전 중 천체가 셀 경계를 넘지 않는다 (위반 %d건)" % out_of_cell)
	_check(overlaps == 0, "공전 중 행성·항성이 겹치지 않는다 (겹침 %d건)" % overlaps)


# ---------------------------------------------------------- 5) 갱신 비용
## 프레임당 공전 갱신 비용(9셀, 활성 천체 전부)을 실제로 잰다.
func _test_orbit_cost() -> void:
	var bodies: int = _gs.bodies.size()
	var samples: Array = []
	for round_index in 7:
		var started := Time.get_ticks_usec()
		for step in 200:
			_gs.procedural.set_orbit_time(100.0 + float(round_index) * 10.0 + float(step) * 0.016)
		samples.append(float(Time.get_ticks_usec() - started) / 1000.0 / 200.0)
	var best := INF
	var total := 0.0
	for sample in samples:
		best = minf(best, float(sample))
		total += float(sample)
	var average := total / float(samples.size())
	_check(bodies > 100, "측정 표본에 천체가 충분하다 (%d개)" % bodies)
	_check(best < 1.0, "공전 갱신 1회가 1ms 미만이다 (최소 %.3fms, 평균 %.3fms)" % [best, average])
	_check(average < 2.0, "공전 갱신 평균이 2ms 미만이다 (%.3fms)" % average)
	print("R11 orbit cost: bodies=%d cells=%d best=%.3fms avg=%.3fms" % [bodies, _gs.procedural.active_cell_count(), best, average])
	_gs.procedural.set_orbit_time(0.0)
