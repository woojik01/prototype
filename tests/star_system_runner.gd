extends SceneTree

## R10 항성계 1급화 검증.
##
## 1) 셀 좌표 → 셀 중심·시드·이름이 결정론적이고 인접 3x3에서 이름이 겹치지 않는다
## 2) 항성 1~2개(쌍성 15%), 행성 2~6개, 위성 0~3개, 소행성대 0~1개
## 3) 같은 시드·같은 셀은 항상 같은 설계도, 다른 시드는 다른 세계
## 4) 별 밀도(존)가 확률에 그대로 반영된다(존 연속성)
## 5) 천체는 자기 셀을 벗어나지 않는다
## 6) 유니버스가 활성 셀 9개·천체 상한 안에서 시스템을 스트리밍한다
## 7) 셀 경계를 넘나들어도 천체 ID·위치가 그대로다

const StarSystemScript = preload("res://scripts/star_system.gd")
const ProceduralUniverseScript = preload("res://scripts/procedural_universe.gd")

const SEED_A := 424242
const SEED_B := 919191

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_cell_math()
	_test_name_uniqueness()
	_test_plan_shape()
	_test_determinism()
	_test_binary_and_zone_probability()
	_test_inside_cell()
	_test_boundary_multi_seed()
	_test_placement_clearance()
	_test_body_ids_stable()
	_test_streaming_bounds()
	_test_boundary_crossing()
	_test_systems_state()
	if _failures.is_empty():
		print("R10 star system tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


# --------------------------------------------------------------- 1) 셀 수학
func _test_cell_math() -> void:
	_check(is_equal_approx(StarSystemScript.CELL_SIZE, 11000.0), "시스템 셀은 11,000px다")
	_check(StarSystemScript.cell_of(Vector2.ZERO) == Vector2i(0, 0), "원점은 셀 0,0")
	_check(StarSystemScript.cell_of(Vector2(-1.0, -1.0)) == Vector2i(-1, -1), "음수 좌표는 내림 처리")
	_check(StarSystemScript.cell_of(Vector2(10999.0, 10999.0)) == Vector2i(0, 0), "셀 안쪽은 같은 셀")
	_check(StarSystemScript.cell_of(Vector2(11000.0, 0.0)) == Vector2i(1, 0), "경계는 다음 셀")
	var center := StarSystemScript.cell_center(Vector2i(2, -3))
	_check(center.distance_to(Vector2(27500.0, -27500.0)) < 0.001, "셀 중심 계산")
	_check(StarSystemScript.id_for(Vector2i(2, -3)) == "sys_2_-3", "시스템 ID 규칙")
	_check(StarSystemScript.cell_seed(SEED_A, Vector2i(1, 1)) == StarSystemScript.cell_seed(SEED_A, Vector2i(1, 1)), "셀 시드는 결정론적")
	_check(StarSystemScript.cell_seed(SEED_A, Vector2i(1, 1)) != StarSystemScript.cell_seed(SEED_A, Vector2i(1, 2)), "이웃 셀은 다른 시드")


# --------------------------------------------------------------- 2) 이름
func _test_name_uniqueness() -> void:
	var seen: Dictionary = {}
	var unique := true
	for x in range(-1, 2):
		for y in range(-1, 2):
			var name := StarSystemScript.name_for_cell(Vector2i(x, y))
			if name.is_empty() or seen.has(name):
				unique = false
			seen[name] = true
	_check(unique, "인접 3x3 셀의 항성계 이름은 겹치지 않는다")
	_check(StarSystemScript.name_for_cell(Vector2i(3, 4)) == StarSystemScript.name_for_cell(Vector2i(3, 4)), "이름은 셀에서 결정론적으로 나온다")
	var name_count := 0
	var names: Dictionary = {}
	for x in range(40):
		for y in range(25):
			names[StarSystemScript.name_for_cell(Vector2i(x, y))] = true
			name_count += 1
	_check(names.size() >= 200, "이름 공간이 충분히 넓다 (%d종)" % names.size())


# --------------------------------------------------------------- 3) 구성
func _test_plan_shape() -> void:
	var systems := 0
	var planets_min := 99
	var planets_max := 0
	var moons_min := 99
	var moons_max := 0
	var stars_min := 99
	var stars_max := 0
	var belts := 0
	var grades: Dictionary = {}
	var bad := 0
	for x in range(-6, 7):
		for y in range(-6, 7):
			var plan := StarSystemScript.plan(SEED_A, Vector2i(x, y))
			if plan.is_empty():
				continue
			systems += 1
			var planet_count := int(plan["planet_count"])
			var star_count := (plan["stars"] as Array).size()
			if star_count < 1 or star_count > 2:
				bad += 1
			if planet_count < StarSystemScript.PLANET_MIN or planet_count > StarSystemScript.PLANET_MAX:
				bad += 1
			var moons: int = int(plan["moon_count"])
			if moons < 0 or moons > StarSystemScript.MOON_MAX:
				bad += 1
			if (plan["asteroids"] as Array).size() > StarSystemScript.BELT_MAX:
				bad += 1
			planets_min = mini(planets_min, planet_count)
			planets_max = maxi(planets_max, planet_count)
			moons_min = mini(moons_min, moons)
			moons_max = maxi(moons_max, moons)
			stars_min = mini(stars_min, star_count)
			stars_max = maxi(stars_max, star_count)
			if bool(plan["has_belt"]):
				belts += 1
			grades[int(plan["grade"])] = true
			if String(plan["id"]) != StarSystemScript.id_for(Vector2i(x, y)):
				bad += 1
			if String(plan["name"]).is_empty():
				bad += 1
	_check(systems > 100, "169개 셀에서 항성계가 충분히 생성된다 (%d개)" % systems)
	_check(bad == 0, "항성계 구성이 범위를 지킨다(위반 %d건)" % bad)
	_check(planets_min == StarSystemScript.PLANET_MIN and planets_max == StarSystemScript.PLANET_MAX, "행성 수는 2~6을 모두 쓴다 (%d~%d)" % [planets_min, planets_max])
	_check(moons_min == 0 and moons_max <= StarSystemScript.MOON_MAX and moons_max >= 2, "위성 수는 0~3 범위다 (%d~%d)" % [moons_min, moons_max])
	_check(stars_min == 1 and stars_max == 2, "항성 수는 1~2다 (%d~%d)" % [stars_min, stars_max])
	_check(belts > 0 and belts < systems, "소행성대는 일부 항성계에만 있다 (%d/%d)" % [belts, systems])
	_check(grades.size() >= 3, "등급이 1~5로 갈린다 (%d종)" % grades.size())


# --------------------------------------------------------------- 4) 결정론
func _test_determinism() -> void:
	var same := true
	var different := false
	for x in range(-3, 4):
		for y in range(-3, 4):
			var cell := Vector2i(x, y)
			var first := StarSystemScript.plan(SEED_A, cell)
			var second := StarSystemScript.plan(SEED_A, cell)
			if JSON.stringify(_comparable(first)) != JSON.stringify(_comparable(second)):
				same = false
			var other := StarSystemScript.plan(SEED_B, cell)
			if JSON.stringify(_comparable(first)) != JSON.stringify(_comparable(other)):
				different = true
	_check(same, "같은 시드·같은 셀은 항상 같은 항성계다")
	_check(different, "다른 시드는 다른 항성계를 만든다")


## 위치·색은 JSON으로 비교할 수 없으므로 수치만 문자열로 뽑는다.
func _comparable(plan: Dictionary) -> Dictionary:
	if plan.is_empty():
		return {}
	var out := {
		"id": String(plan["id"]),
		"name": String(plan["name"]),
		"grade": int(plan["grade"]),
		"binary": bool(plan["binary"]),
		"planets": [],
		"stars": [],
		"asteroids": [],
	}
	for star in plan["stars"]:
		out["stars"].append([snappedf(star["pos"].x, 0.01), snappedf(star["pos"].y, 0.01), snappedf(float(star["radius"]), 0.01)])
	for planet in plan["planets"]:
		out["planets"].append([String(planet["name"]), String(planet["resource"]), snappedf(float(planet["orbit"]), 0.01), snappedf(float(planet["angle"]), 0.001), snappedf(float(planet["radius"]), 0.01)])
	for asteroid in plan["asteroids"]:
		out["asteroids"].append([snappedf(asteroid["pos"].x, 0.01), snappedf(asteroid["pos"].y, 0.01)])
	return out


# --------------------------------------------------------------- 5) 확률·존
func _test_binary_and_zone_probability() -> void:
	var total := 0
	var binaries := 0
	for x in range(-20, 21):
		for y in range(-20, 21):
			var plan := StarSystemScript.plan(SEED_A, Vector2i(x, y))
			if plan.is_empty():
				continue
			total += 1
			if bool(plan["binary"]):
				binaries += 1
	_check(total > 800, "표본이 충분하다 (%d개 항성계)" % total)
	var ratio := float(binaries) / float(total)
	_check(absf(ratio - StarSystemScript.BINARY_CHANCE) < 0.06, "쌍성 비율이 15%% 근처다 (%.1f%%)" % (ratio * 100.0))

	# 존 연속성: 가까운 셀일수록 항성계가 많다.
	var near := _system_ratio(8.0)
	var mid := _system_ratio(80000.0)
	var far := _system_ratio(320000.0)
	_check(near > mid, "정착권이 외곽보다 항성계가 많다 (%.2f > %.2f)" % [near, mid])
	_check(mid > far, "외곽이 심연보다 항성계가 많다 (%.2f > %.2f)" % [mid, far])
	var chance_home := CosmicField.system_chance(1.0)
	var chance_deep := CosmicField.system_chance(0.1)
	_check(chance_home > chance_deep, "시스템 셀 확률은 밀도에 단조 증가한다")
	_check(absf(chance_home - 0.94) < 0.001 and absf(chance_deep - 0.346) < 0.01, "확률 상·하한이 문서와 같다 (%.2f / %.2f)" % [chance_home, chance_deep])


## 반지름 distance 근처 셀들을 훑어 항성계가 있는 비율을 잰다.
func _system_ratio(distance: float) -> float:
	var found := 0
	var samples := 0
	for step in 40:
		var angle := TAU * float(step) / 40.0
		var center := Vector2.from_angle(angle) * distance
		var cell := StarSystemScript.cell_of(center)
		samples += 1
		if StarSystemScript.has_system(SEED_A, cell):
			found += 1
	return float(found) / float(samples)


# --------------------------------------------------------------- 6) 셀 내부
func _test_inside_cell() -> void:
	var violations := 0
	for x in range(-5, 6):
		for y in range(-5, 6):
			var cell := Vector2i(x, y)
			var plan := StarSystemScript.plan(SEED_A, cell)
			if plan.is_empty():
				continue
			var origin := Vector2(cell) * StarSystemScript.CELL_SIZE
			for star in plan["stars"]:
				if StarSystemScript.cell_of(star["pos"]) != cell:
					violations += 1
			for planet in plan["planets"]:
				var star_data: Dictionary = plan["stars"][int(planet["star_index"])]
				var position: Vector2 = star_data["pos"] + Vector2.from_angle(float(planet["angle"])) * float(planet["orbit"])
				if StarSystemScript.cell_of(position) != cell:
					violations += 1
				var planet_local := position - origin
				if planet_local.x < 0.0 or planet_local.y < 0.0 or planet_local.x > StarSystemScript.CELL_SIZE or planet_local.y > StarSystemScript.CELL_SIZE:
					violations += 1
	_check(violations == 0, "항성·행성은 자기 셀 안에 있다(위반 %d건)" % violations)

	# 지구(원점) 주변은 시작 지역이므로 시스템 천체가 끼어들지 않는다.
	var nearest := INF
	for x in range(-2, 3):
		for y in range(-2, 3):
			var plan := StarSystemScript.plan(SEED_A, Vector2i(x, y))
			if plan.is_empty():
				continue
			for planet in plan["planets"]:
				var star_data: Dictionary = plan["stars"][int(planet["star_index"])]
				var position: Vector2 = star_data["pos"] + Vector2.from_angle(float(planet["angle"])) * float(planet["orbit"])
				nearest = minf(nearest, position.length())
	_check(nearest > 1800.0, "시스템 행성은 시작 지역(지구 반경 1,800px)을 침범하지 않는다 (%.0fpx)" % nearest)


# ------------------------------------------- 6b) 경계 검증(다중 시드·전 천체)
## 쌍성 동반성 주위를 도는 행성은 "동반성 오프셋 + 행성 궤도"가 더해져 셀을
## 벗어나기 쉽다. 그 조합을 포함해 항성·행성·위성·소행성대를 모두 검사한다.
func _test_boundary_multi_seed() -> void:
	var seeds := [SEED_A, SEED_B, 1, 42, 777, 20260214]
	var violations := 0
	var worst := 0.0
	var systems := 0
	var stars_checked := 0
	var planets_checked := 0
	var companion_planets := 0
	var moons_checked := 0
	var belt_checked := 0
	for world_seed in seeds:
		for x in range(-10, 11):
			for y in range(-10, 11):
				var cell := Vector2i(x, y)
				var plan := StarSystemScript.plan(world_seed, cell)
				if plan.is_empty():
					continue
				systems += 1
				var origin := Vector2(cell) * StarSystemScript.CELL_SIZE
				for star in plan["stars"]:
					stars_checked += 1
					var excess := _cell_excess(star["pos"], float(star["radius"]), origin)
					worst = maxf(worst, excess)
					if excess > 0.0:
						violations += 1
				for planet in plan["planets"]:
					planets_checked += 1
					if int(planet["star_index"]) == 1:
						companion_planets += 1
					var host: Dictionary = plan["stars"][int(planet["star_index"])]
					var position: Vector2 = host["pos"] + Vector2.from_angle(float(planet["angle"])) * float(planet["orbit"])
					var excess := _cell_excess(position, float(planet["radius"]), origin)
					worst = maxf(worst, excess)
					if excess > 0.0:
						violations += 1
					for moon in planet["moons"]:
						moons_checked += 1
						var moon_position: Vector2 = position + Vector2.from_angle(float(moon["angle"])) * float(moon["distance"])
						var moon_excess := _cell_excess(moon_position, float(moon["radius"]), origin)
						worst = maxf(worst, moon_excess)
						if moon_excess > 0.0:
							violations += 1
				for asteroid in plan["asteroids"]:
					belt_checked += 1
					var belt_excess := _cell_excess(asteroid["pos"], float(asteroid["radius"]), origin)
					worst = maxf(worst, belt_excess)
					if belt_excess > 0.0:
						violations += 1
	_check(systems > 1000, "경계 검증 표본이 충분하다 (%d개 항성계)" % systems)
	_check(companion_planets > 100, "쌍성 동반성 궤도 행성이 표본에 포함된다 (%d개)" % companion_planets)
	_check(stars_checked > systems, "항성이 검사되었다 (%d개)" % stars_checked)
	_check(moons_checked > 100 and belt_checked > 100, "위성·소행성대도 검사되었다 (%d/%d)" % [moons_checked, belt_checked])
	_check(violations == 0, "모든 천체가 자기 셀(반지름 여유 포함) 안에 있다(위반 %d건, 최악 초과 %.1fpx)" % [violations, worst])
	print("R10 boundary sweep: systems=%d planets=%d(companion %d) moons=%d belt=%d violations=%d" % [systems, planets_checked, companion_planets, moons_checked, belt_checked, violations])

	# 중심에서 먼 항성일수록 허용 궤도가 작다(경계 규칙의 근거).
	var sample := StarSystemScript.plan(SEED_A, Vector2i(0, 0))
	if not sample.is_empty():
		var cell_origin := Vector2.ZERO
		for planet in sample["planets"]:
			var host: Dictionary = sample["stars"][int(planet["star_index"])]
			var limit := StarSystemScript.max_orbit_inside(Vector2i(0, 0), host["pos"], float(planet["radius"]) + 8.0)
			_check(float(planet["orbit"]) <= limit + 0.01, "행성 궤도는 셀 경계 한도 이하다 (%.0f <= %.0f)" % [float(planet["orbit"]), limit])
		_check(cell_origin == Vector2.ZERO, "셀 원점 기준 계산")


func _cell_excess(position: Vector2, radius: float, origin: Vector2) -> float:
	var local := position - origin
	var margin := radius + StarSystemScript.CELL_MARGIN
	var cell := StarSystemScript.CELL_SIZE
	return maxf(
		maxf(margin - local.x, margin - local.y),
		maxf(local.x - (cell - margin), local.y - (cell - margin))
	)


# ------------------------------------------- 6c) 천체 겹침(항성·행성·위성)
func _test_placement_clearance() -> void:
	var overlaps := 0
	var pairs := 0
	var minimum_gap := INF
	for world_seed in [SEED_A, SEED_B, 777]:
		for x in range(-8, 9):
			for y in range(-8, 9):
				var plan := StarSystemScript.plan(world_seed, Vector2i(x, y))
				if plan.is_empty():
					continue
				var placed: Array = []
				for star in plan["stars"]:
					placed.append({"pos": star["pos"], "radius": float(star["radius"])})
				for planet in plan["planets"]:
					var host: Dictionary = plan["stars"][int(planet["star_index"])]
					var position: Vector2 = host["pos"] + Vector2.from_angle(float(planet["angle"])) * float(planet["orbit"])
					var radius := float(planet["radius"])
					for other in placed:
						pairs += 1
						var gap: float = position.distance_to(other["pos"]) - (radius + float(other["radius"]))
						minimum_gap = minf(minimum_gap, gap)
						if gap < 0.0:
							overlaps += 1
					placed.append({"pos": position, "radius": radius})
					for moon in planet["moons"]:
						var moon_position: Vector2 = position + Vector2.from_angle(float(moon["angle"])) * float(moon["distance"])
						var moon_radius := float(moon["radius"])
						for other in placed:
							pairs += 1
							var gap: float = moon_position.distance_to(other["pos"]) - (moon_radius + float(other["radius"]))
							minimum_gap = minf(minimum_gap, gap)
							if gap < 0.0:
								overlaps += 1
						placed.append({"pos": moon_position, "radius": moon_radius})
	_check(pairs > 1000, "겹침 검사 표본이 충분하다 (%d쌍)" % pairs)
	_check(overlaps == 0, "항성·행성·위성이 서로 겹치지 않는다(겹침 %d건, 최소 간격 %.1fpx)" % [overlaps, minimum_gap])


# ------------------------------------------- 6d) ID·저장 호환
func _test_body_ids_stable() -> void:
	var plan := StarSystemScript.plan(SEED_A, Vector2i(3, -2))
	_check(not plan.is_empty(), "ID 검사용 항성계가 있다")
	if plan.is_empty():
		return
	var system := StarSystemScript.from_plan(plan)
	_check(system.id == "sys_3_-2", "항성계 ID 규칙이 유지된다 (%s)" % system.id)
	var expected_stars := (plan["stars"] as Array).size()
	var expected_members := (plan["planets"] as Array).size()
	for planet in plan["planets"]:
		expected_members += (planet["moons"] as Array).size()
	expected_members += (plan["asteroids"] as Array).size()
	_check(system.star_ids.size() == expected_stars, "항성 ID 개수가 맞다 (%d)" % system.star_ids.size())
	_check(system.member_ids.size() == expected_members, "구성 천체 ID 개수가 맞다 (%d)" % system.member_ids.size())
	_check(String(system.star_ids[0]).begins_with("%s_star_" % system.id), "항성 ID 접두사가 유지된다")
	_check(String(system.member_ids[0]).begins_with("%s_planet_0" % system.id), "행성 ID 규칙이 유지된다 (%s)" % String(system.member_ids[0]))
	# 설계도를 다시 만들어도 ID·개수가 같다(저장된 채굴 키 호환).
	var again := StarSystemScript.from_plan(StarSystemScript.plan(SEED_A, Vector2i(3, -2)))
	_check(JSON.stringify(again.member_ids) == JSON.stringify(system.member_ids), "재생성해도 ID 목록이 같다")
	# 저장 상태에는 설계도가 아니라 발견 여부만 들어간다(위치가 바뀌어도 저장은 그대로).
	var state := system.to_state()
	_check(not state.has("planets_data") and not state.has("positions"), "저장 상태에 천체 좌표가 없다")


# --------------------------------------------------------------- 7) 스트리밍
func _test_streaming_bounds() -> void:
	var universe := ProceduralUniverseScript.new()
	universe.initialize(SEED_A)
	universe.update_exploration(Vector2.ZERO, Vector2.RIGHT, 0.0, {})
	_check(universe.active_cell_count() == 9, "활성 시스템 셀은 3x3 = 9개다 (%d)" % universe.active_cell_count())
	_check(universe.active_chunk_count() <= 9, "활성 청크도 상한 안이다 (%d)" % universe.active_chunk_count())
	_check(universe.systems.size() > 0, "활성 셀에 항성계가 있다 (%d개)" % universe.systems.size())
	for system in universe.systems:
		_check(not system.id.is_empty() and not system.display_name.is_empty(), "항성계에 ID와 이름이 있다")
		_check(system.planet_count >= StarSystemScript.PLANET_MIN, "스트리밍된 항성계도 행성 2개 이상")
	var maximum_nodes := 0
	var maximum_cells := 0
	var position := Vector2.ZERO
	for step in 40:
		position += Vector2.from_angle(float(step) * 0.7) * 5200.0
		universe.update_exploration(position, Vector2.RIGHT, 0.016, {})
		maximum_nodes = maxi(maximum_nodes, universe.bodies.size())
		maximum_cells = maxi(maximum_cells, universe.active_cell_count())
	_check(maximum_cells == 9, "이동 중에도 활성 셀은 9개를 넘지 않는다 (%d)" % maximum_cells)
	_check(maximum_nodes <= 250, "활성 천체는 250개 이하다 (최대 %d개)" % maximum_nodes)
	_check(universe.bodies.size() > 40, "긴 항해에서도 천체가 유지된다 (%d개)" % universe.bodies.size())


# --------------------------------------------------------------- 8) 경계
func _test_boundary_crossing() -> void:
	var universe := ProceduralUniverseScript.new()
	universe.initialize(SEED_A)
	var inside := StarSystemScript.cell_center(Vector2i(0, 0))
	universe.update_exploration(inside, Vector2.RIGHT, 0.0, {})
	var before: Dictionary = {}
	for body in universe.bodies:
		before[body.id] = body.space_position
	# 셀 경계를 여러 번 넘나든다.
	var across := inside
	for step in 12:
		across += Vector2(StarSystemScript.CELL_SIZE * 0.34, 0.0)
		universe.update_exploration(across, Vector2.RIGHT, 0.0, {})
	universe.update_exploration(inside, Vector2.RIGHT, 0.0, {})
	var matched := 0
	var missing := 0
	for body_id in before:
		var body = universe.get_body_by_id(body_id)
		if body == null:
			missing += 1
			continue
		if body.space_position.distance_to(before[body_id]) < 0.001:
			matched += 1
	_check(missing == 0, "경계를 넘나들어도 천체가 다시 만들어진다(누락 %d건)" % missing)
	_check(matched == before.size(), "재생성된 천체 위치가 같다 (%d/%d)" % [matched, before.size()])
	var ids: Dictionary = {}
	var duplicated := 0
	for body in universe.bodies:
		if ids.has(body.id):
			duplicated += 1
		ids[body.id] = true
	_check(duplicated == 0, "천체 ID가 중복되지 않는다 (%d건)" % duplicated)


# --------------------------------------------------------------- 9) 저장 상태
func _test_systems_state() -> void:
	var universe := ProceduralUniverseScript.new()
	universe.initialize(SEED_A)
	universe.update_exploration(Vector2.ZERO, Vector2.RIGHT, 0.0, {})
	var target: StarSystem = null
	for system in universe.active_systems():
		target = system
		break
	_check(target != null, "발견 표시할 항성계가 있다")
	if target == null:
		return
	universe.mark_system_discovered(target.id)
	var state := universe.systems_state()
	_check(state.has(target.id), "발견한 항성계가 저장 상태에 들어간다")
	_check(bool(state[target.id].get("seen", false)), "저장 상태에 seen=true가 남는다")
	_check(not state[target.id].has("stars"), "설계도는 저장하지 않는다(시드로 재현)")
	var other := ProceduralUniverseScript.new()
	other.initialize(SEED_A)
	other.update_exploration(Vector2.ZERO, Vector2.RIGHT, 0.0, {})
	other.apply_systems_state(state)
	var restored := false
	for system in other.active_systems():
		if system.id == target.id:
			restored = system.discovered
	_check(restored, "복원 후에도 발견 상태가 유지된다")
