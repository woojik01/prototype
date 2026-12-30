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
## 8) R11: 이름은 우주 전체에서 유일하고, 행성은 행성마다 다른 속도로 공전하며,
##    공전 궤도 전체가 셀 안에 있고 다른 천체와 겹치지 않는다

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
	_test_orbits()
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
	# R11: 이름은 인접 3x3이 아니라 우주 전체에서 유일하다.
	var global_names: Dictionary = {}
	var collisions := 0
	var sampled := 0
	for x in range(-60, 61):
		for y in range(-60, 61):
			var label := StarSystemScript.name_for_cell(Vector2i(x, y))
			sampled += 1
			if global_names.has(label):
				collisions += 1
			global_names[label] = true
	_check(sampled > 14000 and collisions == 0, "이름은 %d개 셀에서 겹치지 않는다(중복 %d건)" % [sampled, collisions])
	var ordinals: Dictionary = {}
	var ordinal_duplicates := 0
	for x in range(-30, 31):
		for y in range(-30, 31):
			var ordinal := StarSystemScript.cell_ordinal(Vector2i(x, y))
			if ordinals.has(ordinal):
				ordinal_duplicates += 1
			ordinals[ordinal] = true
	_check(ordinal_duplicates == 0, "셀 -> 정수 변환이 단사다(중복 %d건)" % ordinal_duplicates)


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
	var orbit_center: Vector2 = plan.get("orbit_center", Vector2.ZERO)
	out["orbit_center"] = [snappedf(orbit_center.x, 0.01), snappedf(orbit_center.y, 0.01)]
	out["orbit_direction"] = snappedf(float(plan.get("orbit_direction", 0.0)), 0.001)
	for planet in plan["planets"]:
		out["planets"].append([String(planet["name"]), String(planet["resource"]), snappedf(float(planet["orbit"]), 0.01), snappedf(float(planet["angle"]), 0.001), snappedf(float(planet["radius"]), 0.01), snappedf(float(planet["speed"]), 0.000001)])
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
			var orbit_center: Vector2 = plan["orbit_center"]
			for planet in plan["planets"]:
				for step in 8:
					var angle := float(step) * TAU / 8.0
					var position: Vector2 = orbit_center + Vector2.from_angle(angle) * float(planet["orbit"])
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
				var start_center: Vector2 = plan["orbit_center"]
				var position: Vector2 = start_center + Vector2.from_angle(float(planet["angle"])) * float(planet["orbit"])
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
				var orbit_center: Vector2 = plan["orbit_center"]
				for planet in plan["planets"]:
					planets_checked += 1
					if int(planet["star_index"]) == 1:
						companion_planets += 1
					# 공전 내내 셀 안에 있어야 한다. 최악 위치는 궤도 위의 임의 각도,
					# 위성은 행성에서 바깥쪽으로 놓인 경우다.
					for step in 6:
						var sweep_angle := float(step) * TAU / 6.0
						var position: Vector2 = orbit_center + Vector2.from_angle(sweep_angle) * float(planet["orbit"])
						var excess := _cell_excess(position, float(planet["radius"]), origin)
						worst = maxf(worst, excess)
						if excess > 0.0:
							violations += 1
						for moon in planet["moons"]:
							var far: Vector2 = orbit_center + Vector2.from_angle(sweep_angle) * (float(planet["orbit"]) + float(moon["distance"]))
							var far_excess := _cell_excess(far, float(moon["radius"]), origin)
							worst = maxf(worst, far_excess)
							if far_excess > 0.0:
								violations += 1
					for moon in planet["moons"]:
						moons_checked += 1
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
		var sample_center: Vector2 = sample["orbit_center"]
		for planet in sample["planets"]:
			var limit := StarSystemScript.max_orbit_inside(Vector2i(0, 0), sample_center, float(planet["radius"]) + 8.0)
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
## R11: 행성이 공전하므로 "지금 배치"가 아니라 **궤도 전체**가 겹치지 않아야 한다.
## 한 시스템의 행성은 모두 같은 중심(항성 또는 바리센터)을 돌기 때문에, 두 궤도의
## 최소 거리는 |R1 - R2|다. 그 값으로 검사하고 같은 규칙을 6각도 샘플로 교차 확인한다.
func _test_placement_clearance() -> void:
	var overlaps := 0
	var pairs := 0
	var minimum_gap := INF
	var sampled_pairs := 0
	var sampled_overlaps := 0
	for world_seed in [SEED_A, SEED_B, 777]:
		for x in range(-8, 9):
			for y in range(-8, 9):
				var plan := StarSystemScript.plan(world_seed, Vector2i(x, y))
				if plan.is_empty():
					continue
				var orbit_center: Vector2 = plan["orbit_center"]
				var stars: Array = plan["stars"]
				var planets: Array = plan["planets"]
				for asteroid in plan["asteroids"]:
					var belt_distance: float = Vector2(asteroid["pos"]).distance_to(orbit_center)
					for planet in planets:
						pairs += 1
						var belt_gap := absf(float(planet["orbit"]) - belt_distance) - (float(planet["radius"]) + float(asteroid["radius"]))
						minimum_gap = minf(minimum_gap, belt_gap)
						if belt_gap < 0.0:
							overlaps += 1
				for planet in planets:
					for star in stars:
						pairs += 1
						var distance: float = Vector2(star["pos"]).distance_to(orbit_center)
						var gap := absf(float(planet["orbit"]) - distance) - (float(planet["radius"]) + float(star["radius"]))
						minimum_gap = minf(minimum_gap, gap)
						if gap < 0.0:
							overlaps += 1
				for i in planets.size():
					for j in range(i + 1, planets.size()):
						pairs += 1
						var gap := absf(float(planets[i]["orbit"]) - float(planets[j]["orbit"])) - (float(planets[i]["radius"]) + float(planets[j]["radius"]))
						minimum_gap = minf(minimum_gap, gap)
						if gap < 0.0:
							overlaps += 1
					for moon in planets[i]["moons"]:
						pairs += 1
						var own_gap := float(moon["distance"]) - (float(planets[i]["radius"]) + float(moon["radius"]))
						minimum_gap = minf(minimum_gap, own_gap)
						if own_gap < 0.0:
							overlaps += 1
						for j in planets.size():
							if j == i:
								continue
							var ring := absf(float(planets[i]["orbit"]) - float(planets[j]["orbit"]))
							pairs += 1
							var planet_gap := ring - float(moon["distance"]) - (float(moon["radius"]) + float(planets[j]["radius"]))
							minimum_gap = minf(minimum_gap, planet_gap)
							if planet_gap < 0.0:
								overlaps += 1
							for other in planets[j]["moons"]:
								pairs += 1
								var moon_gap := ring - float(moon["distance"]) - float(other["distance"]) - (float(moon["radius"]) + float(other["radius"]))
								minimum_gap = minf(minimum_gap, moon_gap)
								if moon_gap < 0.0:
									overlaps += 1
				# 샘플 교차 검증: 행성마다 위상을 달리해 공전시켜 본다.
				for step in 6:
					var tick := float(step) * TAU / 6.0
					var placed: Array = []
					for star in stars:
						placed.append({"pos": star["pos"], "radius": float(star["radius"])})
					for i in planets.size():
						var planet_pos: Vector2 = orbit_center + Vector2.from_angle(tick + float(i) * 0.9) * float(planets[i]["orbit"])
						for other in placed:
							sampled_pairs += 1
							if planet_pos.distance_to(other["pos"]) < float(planets[i]["radius"]) + float(other["radius"]):
								sampled_overlaps += 1
						placed.append({"pos": planet_pos, "radius": float(planets[i]["radius"])})
						for moon in planets[i]["moons"]:
							var moon_pos: Vector2 = planet_pos + Vector2.from_angle(tick * 1.7 + float(i) * 0.6) * float(moon["distance"])
							for other in placed:
								sampled_pairs += 1
								if moon_pos.distance_to(other["pos"]) < float(moon["radius"]) + float(other["radius"]):
									sampled_overlaps += 1
							placed.append({"pos": moon_pos, "radius": float(moon["radius"])})
	_check(pairs > 1000, "겹침 검사 표본이 충분하다 (%d쌍)" % pairs)
	_check(overlaps == 0, "궤도 전체에서 항성·행성·위성이 겹치지 않는다(겹침 %d건, 최소 간격 %.1fpx)" % [overlaps, minimum_gap])
	_check(sampled_pairs > 10000 and sampled_overlaps == 0, "공전 샘플에서도 겹침이 없다 (%d쌍 중 %d건)" % [sampled_pairs, sampled_overlaps])


# ------------------------------------------- 6c-2) 공전(R11)
## 행성마다 속도가 다르고, 위치는 경과 시간의 순수 함수이며, 공전이 천체를
## 다시 만들지 않는다는 것을 확인한다.
func _test_orbits() -> void:
	var systems_with_speeds := 0
	var sampled_systems := 0
	var duplicate_speeds := 0
	var wrong_direction := 0
	var moons_with_speed := 0
	for x in range(-6, 7):
		for y in range(-6, 7):
			var plan := StarSystemScript.plan(SEED_A, Vector2i(x, y))
			if plan.is_empty():
				continue
			sampled_systems += 1
			var speeds: Dictionary = {}
			for planet in plan["planets"]:
				var speed := float(planet["speed"])
				if speeds.has(snappedf(speed, 0.000001)):
					duplicate_speeds += 1
				speeds[snappedf(speed, 0.000001)] = true
				if signf(speed) != signf(float(plan["orbit_direction"])):
					wrong_direction += 1
				for moon in planet["moons"]:
					moons_with_speed += 1
					if absf(float(moon["speed"])) <= 0.0:
						wrong_direction += 1
			if speeds.size() >= 2:
				systems_with_speeds += 1
	_check(sampled_systems > 100, "공전 검증 표본이 충분하다 (%d개 항성계)" % sampled_systems)
	_check(systems_with_speeds > 80, "행성마다 공전 속도가 다르다 (%d/%d 시스템)" % [systems_with_speeds, sampled_systems])
	_check(duplicate_speeds == 0, "한 항성계 안에서 공전 속도가 겹치지 않는다 (%d건)" % duplicate_speeds)
	_check(wrong_direction == 0, "공전 방향이 시스템 방향과 같다 (%d건)" % wrong_direction)
	_check(moons_with_speed > 100, "위성도 공전 속도를 가진다 (%d개)" % moons_with_speed)

	# 위치는 누적이 아니라 시간의 함수다: 한 번에 10초 = 0.016초 x 625회.
	var single := ProceduralUniverseScript.new()
	single.initialize(SEED_A)
	single.update_exploration(Vector2.ZERO, Vector2.RIGHT, 0.0, {})
	single.set_orbit_time(10.0)
	var once: Dictionary = {}
	for body in single.bodies:
		once[body.id] = body.space_position
	var stepped := ProceduralUniverseScript.new()
	stepped.initialize(SEED_A)
	stepped.update_exploration(Vector2.ZERO, Vector2.RIGHT, 0.0, {})
	for step in 625:
		stepped.advance_orbit_time(0.016)
	var worst := 0.0
	var missing := 0
	for body in stepped.bodies:
		if not once.has(body.id):
			missing += 1
			continue
		worst = maxf(worst, body.space_position.distance_to(once[body.id]))
	_check(missing == 0, "공전 스텝 비교에서 천체가 빠지지 않는다 (%d개)" % missing)
	_check(worst < 0.5, "공전 위치는 경과 시간의 순수 함수다(오차 %.3fpx)" % worst)

	# 공전은 천체 객체를 다시 만들지 않는다(증분 갱신 유지).
	var instances: Dictionary = {}
	for body in single.bodies:
		instances[body.id] = body.get_instance_id()
	single.set_orbit_time(97.5)
	var recreated := 0
	for body in single.bodies:
		if int(instances.get(body.id, 0)) != body.get_instance_id():
			recreated += 1
	_check(recreated == 0, "공전이 천체 객체를 다시 만들지 않는다 (%d건)" % recreated)
	# 실제로 움직였는지도 확인한다(정지 상태를 공전이라고 보고하지 않기 위해).
	var moved := 0
	for body in single.bodies:
		if once.has(body.id) and body.space_position.distance_to(once[body.id]) > 1.0:
			moved += 1
	_check(moved > 5, "공전 시각이 바뀌면 천체가 실제로 움직인다 (%d개)" % moved)

	# 공전 중에도 셀 밖으로 나가지 않는다.
	var out_of_cell := 0
	var checked := 0
	for x in range(-4, 5):
		for y in range(-4, 5):
			var cell := Vector2i(x, y)
			var plan := StarSystemScript.plan(SEED_A, cell)
			if plan.is_empty():
				continue
			var origin := Vector2(cell) * StarSystemScript.CELL_SIZE
			var orbit_center: Vector2 = plan["orbit_center"]
			for planet in plan["planets"]:
				for step in 8:
					var angle := float(step) * TAU / 8.0
					var position: Vector2 = orbit_center + Vector2.from_angle(angle) * float(planet["orbit"])
					checked += 1
					if _cell_excess(position, float(planet["radius"]), origin) > 0.0:
						out_of_cell += 1
					for moon in planet["moons"]:
						var far: Vector2 = orbit_center + Vector2.from_angle(angle) * (float(planet["orbit"]) + float(moon["distance"]))
						checked += 1
						if _cell_excess(far, float(moon["radius"]), origin) > 0.0:
							out_of_cell += 1
	_check(checked > 2000, "공전 스윕 표본이 충분하다 (%d개 위치)" % checked)
	_check(out_of_cell == 0, "공전하는 천체도 셀을 벗어나지 않는다(위반 %d건)" % out_of_cell)
	print("R11 orbit sweep: systems=%d samples=%d out_of_cell=%d duplicate_speeds=%d" % [sampled_systems, checked, out_of_cell, duplicate_speeds])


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
