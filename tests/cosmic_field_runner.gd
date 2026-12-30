extends SceneTree

## R2 "환경 단서" 헤드리스 테스트.
##
## 검증:
##  1) 별 밀도가 거리에 대해 단조 감소하고 존 경계에서 값이 튀지 않는다
##  2) 존 판정이 밀도 경계와 일치한다
##  3) 정착권·외곽 성계(d < 60,000)에서는 중력 이상과 조향 이상이 정확히 없다
##  4) 중력 이상은 위치·시드로 결정되고 최대치를 넘지 않는다
##  5) 청크 생성 가중치가 밀도를 따라가고 합이 1이다
##  6) 같은 시드·좌표는 항상 같은 천체를 만든다(밀도 변조 후에도 재현성 유지)
##  7) 먼 구역이 가까운 구역보다 실제로 별이 적다
##  8) 배경 별 레이어가 밀도를 따라 실제로 줄어든다

const ProceduralUniverseScript = preload("res://scripts/procedural_universe.gd")

var _failures: Array[String] = []
var _measured: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_density_curve()
	_test_zones()
	_test_anomaly_absence_in_home_bands()
	_test_gravity_field()
	_test_turn_scale()
	_test_nav_noise()
	_test_chunk_weights()
	_test_chunk_reproducibility()
	_test_star_density_in_chunks()
	await _test_starfield_layers()
	print("R2 measured: %s" % JSON.stringify(_measured))
	if _failures.is_empty():
		print("Environment cues (R2) tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


# ---------------------------------------------------------------- 1) 밀도 곡선
func _test_density_curve() -> void:
	_check(is_equal_approx(CosmicField.star_density(0.0), 1.0), "지구에서 별 밀도는 100%")
	_check(is_equal_approx(CosmicField.star_density(Tuning.STAR_DENSITY_HOME), 1.0), "정착권 경계까지 100%")
	_check(is_equal_approx(CosmicField.star_density(Tuning.STAR_DENSITY_OUTER), 0.60), "외곽 경계에서 60%")
	_check(is_equal_approx(CosmicField.star_density(Tuning.STAR_DENSITY_FRINGE), 0.30), "전조 경계에서 30%")
	_check(is_equal_approx(CosmicField.star_density(Tuning.STAR_DENSITY_ABYSS), 0.08), "심연 경계에서 8%")
	_check(is_equal_approx(CosmicField.star_density(340000.0), Tuning.STAR_DENSITY_EDGE_FLOOR), "끝단에서 5% 하한")

	var previous := 1.0
	var monotonic := true
	var in_range := true
	var continuous := true
	var distance := 0.0
	while distance <= 340000.0:
		var value := CosmicField.star_density(distance)
		if value > previous + 0.0001:
			monotonic = false
		if value > 1.0 + 0.0001 or value < Tuning.STAR_DENSITY_EDGE_FLOOR - 0.0001:
			in_range = false
		if distance >= 1.0 and absf(CosmicField.star_density(distance + 1.0) - CosmicField.star_density(distance - 1.0)) > 0.01:
			continuous = false
		previous = value
		distance += 250.0
	_check(monotonic, "별 밀도는 거리에 대해 단조 감소한다")
	_check(in_range, "별 밀도는 0.05~1.0 범위에 머문다")
	_check(continuous, "별 밀도는 존 경계에서 튀지 않는다")
	_measured["density_home"] = CosmicField.star_density(24000.0)
	_measured["density_abyss"] = CosmicField.star_density(250000.0)


# ---------------------------------------------------------------- 2) 존 판정
func _test_zones() -> void:
	_check(CosmicField.zone_of(0.0) == CosmicField.ZONE_HOME, "지구는 정착권")
	_check(CosmicField.zone_of(11999.0) == CosmicField.ZONE_HOME, "12,000 미만은 정착권")
	_check(CosmicField.zone_of(12001.0) == CosmicField.ZONE_OUTER, "12,000 초과는 외곽 성계")
	_check(CosmicField.zone_of(90000.0) == CosmicField.ZONE_FRINGE, "90,000은 경계 전조")
	_check(CosmicField.zone_of(200000.0) == CosmicField.ZONE_ABYSS, "200,000은 심연")
	_check(CosmicField.zone_of(320000.0) == CosmicField.ZONE_EDGE, "320,000은 끝단")


# ------------------------------------------------- 3) 정착권·외곽은 평범한 물리
func _test_anomaly_absence_in_home_bands() -> void:
	var zero_everywhere := true
	for sample in [Vector2(0, 0), Vector2(4000, -3000), Vector2(20000, 8000), Vector2(-50000, 10000), Vector2(0, -59000)]:
		if not CosmicField.gravity_at(sample, 4242).is_zero_approx():
			zero_everywhere = false
	_check(zero_everywhere, "d < 60,000에서는 중력 이상이 정확히 0이다")
	_check(is_equal_approx(CosmicField.turn_scale(0.0), 1.0), "지구에서 조향 계수는 1.0")
	_check(is_equal_approx(CosmicField.turn_scale(59000.0), 1.0), "외곽 성계까지 조향 계수는 1.0")
	_check(is_equal_approx(CosmicField.nav_noise(0.0), 0.0), "지구에서 항법 잡음은 0")


# ---------------------------------------------------------------- 4) 중력장
func _test_gravity_field() -> void:
	# 매듭 사이 빈 지점도 있으므로, 실제로 힘이 걸리는 지점을 찾아 검사한다.
	var probes: Array[Vector2] = []
	var max_magnitude := 0.0
	var anchor := Vector2.ZERO
	var search := 60000.0
	while search <= 310000.0 and anchor.is_zero_approx():
		var angle := 0.0
		while angle < TAU:
			var point := Vector2.from_angle(angle) * search
			var value := CosmicField.gravity_at(point, 4242)
			if not value.is_zero_approx():
				probes.append(point)
				if anchor.is_zero_approx():
					anchor = point
			angle += PI / 12.0
		search += 6000.0
	_check(not anchor.is_zero_approx(), "심연에서는 중력 이상이 실제로 작동한다")
	if not anchor.is_zero_approx():
		_check(CosmicField.gravity_at(anchor, 4242).is_equal_approx(CosmicField.gravity_at(anchor, 4242)), "같은 위치·시드는 같은 중력 이상을 준다")

	var seed_delta := false
	for index in mini(probes.size(), 12):
		var point: Vector2 = probes[index * maxi(probes.size() / 12, 1)] if probes.size() > 0 else anchor
		if not CosmicField.gravity_at(point, 4242).is_equal_approx(CosmicField.gravity_at(point, 777)):
			seed_delta = true
	_check(seed_delta, "월드 시드가 다르면 이상 패턴이 달라진다")
	var distinct_directions := {}
	var distance := 60000.0
	while distance <= 310000.0:
		var angle := 0.0
		while angle < TAU:
			var point := Vector2.from_angle(angle) * distance
			var value := CosmicField.gravity_at(point, 4242)
			max_magnitude = maxf(max_magnitude, value.length())
			if not value.is_zero_approx():
				distinct_directions[int(rad_to_deg(value.angle())) / 15] = true
			angle += PI / 12.0
		distance += 12000.0
	_check(max_magnitude <= Tuning.GRAVITY_ANOMALY_MAX + 0.001, "중력 이상 최대치는 %.0f px/s² 이하다 (측정 %.1f)" % [Tuning.GRAVITY_ANOMALY_MAX, max_magnitude])
	_check(max_magnitude >= Tuning.GRAVITY_ANOMALY_MAX * 0.5, "심연에서는 최대치의 절반 이상이 걸리는 지점이 있다 (측정 %.1f)" % max_magnitude)
	_check(distinct_directions.size() >= 6, "중력 이상 방향이 한 방향으로 고정되지 않는다 (%d방향)" % distinct_directions.size())
	_measured["gravity_max"] = snappedf(max_magnitude, 0.1)


# ---------------------------------------------------------------- 5) 조향·잡음
func _test_turn_scale() -> void:
	_check(is_equal_approx(CosmicField.turn_scale(Tuning.STAR_DENSITY_ABYSS), Tuning.TURN_ANOMALY_FLOOR), "심연 끝에서 조향 계수가 하한이다")
	var previous := 1.0
	var monotonic := true
	var distance := 0.0
	while distance <= 320000.0:
		var value := CosmicField.turn_scale(distance)
		if value > previous + 0.0001:
			monotonic = false
		previous = value
		distance += 2500.0
	_check(monotonic, "조향 계수는 거리에 대해 단조 감소한다")


func _test_nav_noise() -> void:
	_check(is_equal_approx(CosmicField.nav_noise(Tuning.STAR_DENSITY_ABYSS), 1.0), "우주 끝에서 항법 잡음은 1")
	var previous := 0.0
	var monotonic := true
	var in_range := true
	var distance := 0.0
	while distance <= 320000.0:
		var value := CosmicField.nav_noise(distance)
		if value < previous - 0.0001:
			monotonic = false
		if value < -0.0001 or value > 1.0001:
			in_range = false
		previous = value
		distance += 2500.0
	_check(monotonic, "항법 잡음은 거리에 대해 단조 증가한다")
	_check(in_range, "항법 잡음은 0~1 범위다")


# ------------------------------------------------------------ 6) 청크 가중치
func _test_chunk_weights() -> void:
	var sums_ok := true
	var positive_ok := true
	for step in 20:
		var density := 0.05 + 0.95 * float(step) / 19.0
		var weights := CosmicField.chunk_weights(density)
		var total := 0.0
		for key in weights:
			var value := float(weights[key])
			total += value
			if value < -0.0001:
				positive_ok = false
		if absf(total - 1.0) > 0.0001:
			sums_ok = false
	_check(sums_ok, "청크 가중치 합은 1이다")
	_check(positive_ok, "청크 가중치는 음수가 아니다")

	var dense := CosmicField.chunk_weights(1.0)
	var sparse := CosmicField.chunk_weights(0.1)
	# R10: 항성계는 청크가 아니라 시스템 셀이 소유한다.
	_check(not dense.has("star_system"), "청크 가중치에 항성계가 없다(시스템 셀로 승격)")
	_check(CosmicField.system_chance(1.0) > CosmicField.system_chance(0.1), "별이 적은 구역에서 항성계 확률이 낮다")
	_check(CosmicField.system_chance(0.0) <= 1.0 and CosmicField.system_chance(1.0) > 0.5, "시스템 셀 확률은 0..1 범위다")
	_check(float(sparse["empty"]) > float(dense["empty"]), "별이 적은 구역에서 빈 구역 확률이 높다")
	_check(float(sparse["meteor"]) > float(dense["meteor"]), "별이 적은 구역에서 소행성대 확률이 높다")
	_check(CosmicField.exium_chance(0.1) > CosmicField.exium_chance(1.0), "엑시움 신호는 별이 적은 구역에서 더 흔하다")
	_check(CosmicField.exium_chance(0.0) <= 0.45 and CosmicField.exium_chance(1.0) >= 0.05, "엑시움 확률은 상한 안에 있다")


# ------------------------------------------------------- 7) 재현성·실제 분포
func _test_chunk_reproducibility() -> void:
	var first := ProceduralUniverseScript.new()
	first.initialize(777)
	var second := ProceduralUniverseScript.new()
	second.initialize(777)
	var ids_a: Array = []
	var ids_b: Array = []
	for body in first.bodies:
		ids_a.append(body.id)
	for body in second.bodies:
		ids_b.append(body.id)
	_check(ids_a == ids_b, "같은 시드는 같은 천체 목록을 만든다")
	_check(first.bodies.size() == second.bodies.size(), "같은 시드는 같은 천체 수를 만든다")


func _count_stars(generator, ring_distance: float, samples: int) -> int:
	var stars := 0
	for index in samples:
		var angle := TAU * float(index) / float(samples)
		var coord: Vector2i = generator.chunk_coord(Vector2.from_angle(angle) * ring_distance)
		if generator._chunks.has(coord):
			continue
		generator._generate_chunk(coord)
		for body in generator._chunks.get(coord, []):
			if String(body.body_type) == "star":
				stars += 1
	return stars


func _test_star_density_in_chunks() -> void:
	var near := ProceduralUniverseScript.new()
	near.initialize(777)
	var far := ProceduralUniverseScript.new()
	far.initialize(777)
	var near_stars := _count_stars(near, 24000.0, 16)
	var far_stars := _count_stars(far, 250000.0, 16)
	_measured["stars_near_24k"] = near_stars
	_measured["stars_far_250k"] = far_stars
	_check(far_stars < near_stars, "먼 구역의 별이 가까운 구역보다 적다 (가까움 %d, 먼 곳 %d)" % [near_stars, far_stars])


# --------------------------------------------------------- 8) 배경 별 레이어
func _count_visible(starfield) -> int:
	var visible := 0
	for layer in starfield._layers:
		for star in layer.stars:
			if float(star.keep) <= starfield.star_density:
				visible += 1
	return visible


func _test_starfield_layers() -> void:
	var starfield = load("res://scripts/starfield.gd").new()
	root.add_child(starfield)
	await process_frame
	starfield.set_star_density(1.0)
	var full := _count_visible(starfield)
	starfield.set_star_density(0.5)
	var half := _count_visible(starfield)
	starfield.set_star_density(0.05)
	var deep := _count_visible(starfield)
	starfield.set_star_density(-3.0)
	var clamped := _count_visible(starfield)
	_measured["stars_visible_full"] = full
	_measured["stars_visible_half"] = half
	_measured["stars_visible_deep"] = deep
	_check(full >= 200, "정착권에서는 배경 별이 충분히 보인다 (%d개)" % full)
	_check(half < full, "별 밀도 0.5에서 배경 별이 줄어든다 (%d -> %d)" % [full, half])
	_check(deep < half, "심연에서는 배경 별이 더 줄어든다 (%d개)" % deep)
	_check(clamped <= deep, "밀도는 0 아래로 내려가지 않는다 (%d개)" % clamped)
	starfield.queue_free()
	await process_frame
