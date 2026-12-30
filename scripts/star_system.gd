class_name StarSystem
extends RefCounted

## R10 항성계를 우주 생성의 1급 단위로 승격한다.
##
## 청크(2,200px)는 소행성·성운·잔해 같은 "지나가는 풍경"을 계속 맡고,
## 시스템 셀(11,000px)은 항성계 하나를 통째로 소유한다.
##
## `plan()`은 순수 함수다. 같은 월드 시드·같은 셀 좌표는 언제나 같은 항성계를
## 돌려주므로, 저장에는 결과를 넣지 않고 "무엇을 발견했는지"만 남긴다.
##
## R11: 행성이 실제로 공전한다. 공전 궤도는 **중심에서의 거리 하나**로만
## 결정되므로, 두 천체의 궤도 거리 차이가 두 반지름의 합보다 크면 어떤 각도에서도
## 겹치지 않는다. 단성계는 항성 중심, 쌍성계는 두 항성의 중점(바리센터)을 중심으로
## 삼아 한 시스템의 행성이 모두 같은 중심을 돌게 했다. 이 규칙 덕분에
## "겹침 0 · 셀 이탈 0"을 정지 배치가 아니라 **공전 내내** 만족한다.

const CELL_SIZE := 11000.0
const BINARY_CHANCE := 0.15
const PLANET_MIN := 2
const PLANET_MAX := 6
const MOON_MAX := 3
const BELT_CHANCE := 0.5
const BELT_MIN := 4
const BELT_MAX := 6
const STAR_CENTER_JITTER := 1200.0
const ORBIT_MIN := 1200.0
const ORBIT_MAX := 3600.0
const BELT_MIN_RADIUS := 4200.0
const BELT_MAX_RADIUS := 4900.0
const CELL_MARGIN := 8.0
const BODY_GAP := 24.0
const MIN_MOON_CLEARANCE := 40.0
## 위성을 계획한 행성은 이웃 궤도에 이만큼의 자리를 미리 비워 둔다.
## 그래야 위성을 잃지 않고도(0~3 유지) 이웃 행성과 겹치지 않는다.
const MOON_RESERVE := 450.0
## 행성 공전 각속도(rad/s) = ORBIT_SPEED_K / 궤도거리^1.5. 안쪽 행성이 빠르다.
const ORBIT_SPEED_K := 2162.0
const ORBIT_SPEED_MIN := 0.006
const ORBIT_SPEED_MAX := 0.09
## 위성은 행성 둘레를 더 빠르게 돈다. 거리(px)에 반비례한다.
const MOON_SPEED_K := 2.5
const MOON_SPEED_MIN := 0.05
const MOON_SPEED_MAX := 0.35
const NAME_SPACE := 1000
const NAME_PREFIXES := ["아", "벨", "카", "드", "에", "프", "기", "노", "루", "세"]
const NAME_MIDDLES := ["라", "미", "세", "노", "바", "시", "투", "리", "안", "토"]
const NAME_SUFFIXES := ["론", "리아", "카이", "테", "미르", "온", "바", "엑스", "니", "울"]

var id := ""
var display_name := ""
var cell := Vector2i.ZERO
var center := Vector2.ZERO
var star_ids: Array = []
var member_ids: Array = []
var grade := 1
var zone := ""
var binary := false
var planet_count := 0
var moon_count := 0
var has_belt := false
var discovered := false


static func cell_of(position: Vector2) -> Vector2i:
	return Vector2i(floori(position.x / CELL_SIZE), floori(position.y / CELL_SIZE))


static func cell_center(cell_coord: Vector2i) -> Vector2:
	return Vector2(float(cell_coord.x) + 0.5, float(cell_coord.y) + 0.5) * CELL_SIZE


static func cell_seed(world_seed: int, cell_coord: Vector2i) -> int:
	var mixed := world_seed ^ (cell_coord.x * 92837111) ^ (cell_coord.y * 689287499)
	return absi(mixed) % 2147483647


static func id_for(cell_coord: Vector2i) -> String:
	return "sys_%d_%d" % [cell_coord.x, cell_coord.y]


## 셀 중심 기준으로 별 밀도를 읽는다. 지터를 넣지 않아 존 경계가 흔들리지 않는다.
static func density_at(cell_coord: Vector2i) -> float:
	return CosmicField.star_density(cell_center(cell_coord).length())


## 이 셀에 항성계가 있는지. 밀도만으로 정해지는 결정론적 판정이다(R2 존 연속성).
static func has_system(world_seed: int, cell_coord: Vector2i) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = cell_seed(world_seed, cell_coord)
	return rng.randf() < CosmicField.system_chance(density_at(cell_coord))


## 항성계 하나의 설계도. 없으면 빈 사전.
static func plan(world_seed: int, cell_coord: Vector2i) -> Dictionary:
	if not has_system(world_seed, cell_coord):
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = cell_seed(world_seed, cell_coord)
	rng.randf()
	var center := cell_center(cell_coord)
	var zone := CosmicField.zone_of(center.length())
	var binary := rng.randf() < BINARY_CHANCE
	var star_count := 2 if binary else 1
	var stars: Array = []
	var system_name := name_for_cell(cell_coord)
	var primary := center + Vector2(
		rng.randf_range(-STAR_CENTER_JITTER, STAR_CENTER_JITTER),
		rng.randf_range(-STAR_CENTER_JITTER, STAR_CENTER_JITTER)
	)
	primary = _clamp_inside(cell_coord, primary, 420.0)
	stars.append({
		"name": "%s A" % system_name,
		"pos": primary,
		"radius": rng.randf_range(120.0, 190.0),
		"seed": rng.randi(),
	})
	if star_count == 2:
		var offset := rng.randf_range(1000.0, 1600.0)
		var angle := rng.randf() * TAU
		var companion := _clamp_inside(cell_coord, primary + Vector2.from_angle(angle) * offset, 420.0)
		stars.append({
			"name": "%s B" % system_name,
			"pos": companion,
			"radius": rng.randf_range(80.0, 140.0),
			"seed": rng.randi(),
		})
	# R11 궤도 중심. 단성계는 항성, 쌍성계는 두 항성의 중점(바리센터)이다.
	# 바리센터 주위에 행성을 놓을 공간이 없으면(셀 경계에 붙은 셀) 항성 중심으로 돌아간다.
	var orbit_center: Vector2 = stars[0]["pos"]
	var orbit_hosts: Array = [stars[0]]
	if star_count == 2:
		var barycenter: Vector2 = ((stars[0]["pos"] as Vector2) + (stars[1]["pos"] as Vector2)) * 0.5
		var probe := orbit_bounds(cell_coord, barycenter, stars, 58.0)
		if float(probe["min"]) <= float(probe["max"]):
			orbit_center = barycenter
			orbit_hosts = stars
	var orbit_direction := orbit_direction_for(cell_coord)
	var planet_total := rng.randi_range(PLANET_MIN, PLANET_MAX)
	var moon_budget := rng.randi_range(0, MOON_MAX)
	var planets: Array = []
	# 이미 놓인 행성의 궤도 반경. 새 행성은 이 간격을 비켜 놓는다.
	var bands: Array = []
	for host in orbit_hosts:
		var host_distance: float = Vector2(host["pos"]).distance_to(orbit_center)
		if host_distance > 0.001:
			bands.append({"center": host_distance, "radius": float(host["radius"]), "reserve": 0.0})
	for index in planet_total:
		var jitter := rng.randf_range(0.15, 0.85)
		var angle := rng.randf() * TAU
		var host_index := rng.randi_range(0, stars.size() - 1)
		var radius := rng.randf_range(58.0, 112.0)
		var bounds := orbit_bounds(cell_coord, orbit_center, orbit_hosts, radius)
		var floor_orbit := float(bounds["min"])
		var span := maxf(float(bounds["max"]) - floor_orbit, 0.0)
		var desired := floor_orbit + span * clampf((float(index) + jitter) / float(planet_total), 0.0, 1.0)
		var orbit := _choose_orbit(floor_orbit, float(bounds["max"]), desired, radius, bands)
		if orbit < 0.0:
			# 위성 자리를 미리 비워 둔 탓에 자리가 없으면 예약을 풀고 한 번 더 시도한다.
			# (그 경우 이웃 행성의 위성은 조여지거나 생략된다. 행성은 잃지 않는다.)
			orbit = _choose_orbit(floor_orbit, float(bounds["max"]), desired, radius, _relaxed(bands))
		if orbit < 0.0:
			# 셀 경계·항성·이미 놓인 행성 사이에 자리가 없으면 이 행성은 만들지 않는다.
			continue
		var planet := {
			"name": random_name(rng),
			"resource": planet_resource(rng),
			"orbit": orbit,
			"angle": angle,
			"radius": radius,
			"seed": rng.randi(),
			"star_index": host_index,
			"speed": orbit_speed_for(orbit, orbit_direction),
			"moons": [],
		}
		if moon_budget > 0:
			moon_budget -= 1
			var moon_radius: float = radius * rng.randf_range(0.30, 0.46)
			var moon_angle := angle + rng.randf_range(1.0, 2.4)
			var moon_distance: float = radius + moon_radius + rng.randf_range(140.0, 300.0)
			planet["moon_pending"] = {
				"radius": moon_radius,
				"angle": moon_angle,
				"distance": moon_distance,
				"seed": rng.randi(),
			}
		planets.append(planet)
		var reserve := MOON_RESERVE if planet.has("moon_pending") else 0.0
		bands.append({"center": orbit, "radius": radius, "reserve": reserve})
	# 위성은 행성 배치가 모두 끝난 뒤에 만든다. 위성 궤도는 "이웃 행성과의 간격"에서
	# 한 번 더 조여야 공전 중에도 이웃 행성과 겹치지 않는다.
	var moons_placed: Array = []
	for index in planets.size():
		var planet: Dictionary = planets[index]
		if not planet.has("moon_pending"):
			continue
		var pending: Dictionary = planet["moon_pending"]
		var moon_radius := float(pending["radius"])
		var planet_orbit := float(planet["orbit"])
		var limit := _moon_distance_limit(cell_coord, orbit_center, orbit_hosts, planets, index, moon_radius, moons_placed)
		var distance := minf(float(pending["distance"]), limit)
		if distance < float(planet["radius"]) + moon_radius + MIN_MOON_CLEARANCE:
			continue
		(planet["moons"] as Array).append({
			"name": "%s의 위성" % String(planet["name"]),
			"resource": moon_resource(String(planet["resource"]), rng),
			"angle": float(pending["angle"]),
			"distance": distance,
			"radius": moon_radius,
			"speed": moon_speed_for(distance, orbit_direction),
			"seed": int(pending["seed"]),
		})
		moons_placed.append({"orbit": planet_orbit, "distance": distance, "radius": moon_radius})
	for planet in planets:
		(planet as Dictionary).erase("moon_pending")
	var asteroids: Array = []
	if rng.randf() < BELT_CHANCE:
		var count := rng.randi_range(BELT_MIN, BELT_MAX)
		var belt_radius := rng.randf_range(BELT_MIN_RADIUS, BELT_MAX_RADIUS)
		for index in count:
			var angle := TAU * (float(index) + rng.randf_range(0.0, 0.5)) / float(count)
			asteroids.append({
				"pos": _clamp_inside(cell_coord, center + Vector2.from_angle(angle) * belt_radius, 220.0),
				"radius": rng.randf_range(16.0, 34.0),
				"seed": rng.randi(),
				"metallic": rng.randf() < 0.4,
			})
	# 소행성대는 공전하는 행성의 궤도 띠를 피한다. 행성이 지나가며 바위를 뚫고
	# 보이지 않도록, 궤도 띠와 겹치는 바위는 만들지 않는다(대역은 유지된다).
	var cleared_asteroids: Array = []
	for asteroid in asteroids:
		var distance: float = Vector2(asteroid["pos"]).distance_to(orbit_center)
		var clash := false
		for planet in planets:
			if absf(float(planet["orbit"]) - distance) < float(planet["radius"]) + float(asteroid["radius"]) + BODY_GAP:
				clash = true
				break
		if not clash:
			cleared_asteroids.append(asteroid)
	asteroids = cleared_asteroids
	var moon_total := 0
	for planet in planets:
		moon_total += (planet["moons"] as Array).size()
	var grade := 1
	if binary:
		grade += 1
	if planets.size() >= 5:
		grade += 1
	if not asteroids.is_empty():
		grade += 1
	if zone == CosmicField.ZONE_EDGE:
		grade += 1
	return {
		"id": id_for(cell_coord),
		"name": system_name,
		"cell": cell_coord,
		"center": primary,
		"zone": zone,
		"grade": clampi(grade, 1, 5),
		"binary": binary,
		"stars": stars,
		"planets": planets,
		"asteroids": asteroids,
		"planet_count": planets.size(),
		"moon_count": moon_total,
		"has_belt": not asteroids.is_empty(),
		"orbit_center": orbit_center,
		"orbit_direction": orbit_direction,
	}


static func from_plan(data: Dictionary) -> StarSystem:
	var system := StarSystem.new()
	system.id = String(data.get("id", ""))
	system.display_name = String(data.get("name", ""))
	system.cell = data.get("cell", Vector2i.ZERO)
	system.center = data.get("center", Vector2.ZERO)
	system.zone = String(data.get("zone", ""))
	system.grade = int(data.get("grade", 1))
	system.binary = bool(data.get("binary", false))
	system.planet_count = int(data.get("planet_count", 0))
	system.moon_count = int(data.get("moon_count", 0))
	system.has_belt = bool(data.get("has_belt", false))
	for star_index in (data.get("stars", []) as Array).size():
		system.star_ids.append("%s_star_%d" % [system.id, star_index])
	var planets: Array = data.get("planets", [])
	for index in planets.size():
		system.member_ids.append("%s_planet_%d" % [system.id, index])
		var moons: Array = planets[index].get("moons", [])
		for moon_index in moons.size():
			system.member_ids.append("%s_moon_%d_%d" % [system.id, index, moon_index])
	var asteroids: Array = data.get("asteroids", [])
	for index in asteroids.size():
		system.member_ids.append("%s_belt_%d" % [system.id, index])
	return system


## 저장에는 설계도가 아니라 "발견 여부"만 남긴다. 설계도는 시드로 다시 만들 수 있다.
func to_state() -> Dictionary:
	return {
		"name": display_name,
		"zone": zone,
		"grade": grade,
		"planets": planet_count,
		"seen": discovered,
	}


func apply_state(data: Dictionary) -> void:
	discovered = bool(data.get("seen", false))


## R11: 항성계 이름은 셀 좌표에서 **전역 유일**하게 나온다.
## 칸토어 페어링으로 셀 좌표를 유일한 정수로 접고, 그 정수를 기본 이름 1000종과
## 번호로 나눈다. 계산은 O(1)이라 우주 어디에서도 전체 탐색이 필요 없다.
static func name_for_cell(cell_coord: Vector2i) -> String:
	var ordinal := cell_ordinal(cell_coord)
	var index := ordinal % NAME_SPACE
	var prefix := String(NAME_PREFIXES[index / 100])
	var middle := String(NAME_MIDDLES[(index / 10) % 10])
	var suffix := String(NAME_SUFFIXES[index % 10])
	var base := prefix + middle + suffix
	var designation := ordinal / NAME_SPACE
	if designation == 0:
		return base
	return "%s %d" % [base, designation + 1]


## 셀 좌표 → 0 이상의 유일한 정수(칸토어 페어링). 음수 좌표는 지그재그로 옮긴다.
static func cell_ordinal(cell_coord: Vector2i) -> int:
	var a := _zigzag(cell_coord.x)
	var b := _zigzag(cell_coord.y)
	var sum := a + b
	return sum * (sum + 1) / 2 + b


static func _zigzag(value: int) -> int:
	return value * 2 if value >= 0 else (-value * 2 - 1)


static func random_name(rng: RandomNumberGenerator) -> String:
	return String(NAME_PREFIXES[rng.randi_range(0, NAME_PREFIXES.size() - 1)]) + String(NAME_SUFFIXES[rng.randi_range(0, NAME_SUFFIXES.size() - 1)])


## 행성 종류 7종을 고르게 뽑아 자원을 정한다. R9의 종류별 팔레트·바이옴을 그대로 쓴다.
static func planet_resource(rng: RandomNumberGenerator) -> String:
	var kind_values: Array = PlanetData.KIND_DEFS.keys()
	var kind := int(kind_values[rng.randi_range(0, kind_values.size() - 1)])
	return ResourceCatalog.for_planet_kind(kind)


static func moon_resource(parent_resource: String, rng: RandomNumberGenerator) -> String:
	var candidates: Array = []
	for kind in PlanetData.KIND_DEFS.keys():
		var resource_id := ResourceCatalog.for_planet_kind(int(kind))
		if resource_id != parent_resource:
			candidates.append(resource_id)
	if candidates.is_empty():
		return parent_resource
	return String(candidates[rng.randi_range(0, candidates.size() - 1)])


## 공전 방향. 시스템마다 한 방향으로 통일해 행성 궤도가 서로 엇갈리지 않게 한다.
static func orbit_direction_for(cell_coord: Vector2i) -> float:
	return 1.0 if posmod(cell_coord.x * 31 + cell_coord.y * 17, 2) == 0 else -1.0


## 케플러 근사. 가까운 행성일수록 빠르다(행성별 속도가 모두 다르다).
static func orbit_speed_for(orbit_radius: float, direction: float) -> float:
	var speed := ORBIT_SPEED_K / pow(maxf(orbit_radius, 1.0), 1.5)
	return clampf(speed, ORBIT_SPEED_MIN, ORBIT_SPEED_MAX) * signf(direction)


static func moon_speed_for(distance: float, direction: float) -> float:
	var speed := MOON_SPEED_K / sqrt(maxf(distance, 1.0))
	return clampf(speed, MOON_SPEED_MIN, MOON_SPEED_MAX) * signf(direction)


## 셀 경계까지 남은 거리. 이보다 먼 궤도는 셀을 벗어난다.
## 항성 위치가 셀 중심에서 멀수록(특히 쌍성 동반성) 이 값이 작아진다.
static func max_orbit_inside(cell_coord: Vector2i, host_position: Vector2, margin: float) -> float:
	var origin := Vector2(cell_coord) * CELL_SIZE
	var local := host_position - origin
	var to_left := local.x - margin
	var to_right := CELL_SIZE - margin - local.x
	var to_top := local.y - margin
	var to_bottom := CELL_SIZE - margin - local.y
	return minf(minf(to_left, to_right), minf(to_top, to_bottom))


## 궤도 반경의 허용 구간. 아래는 항성 표면, 위는 셀 경계가 정한다.
## 두 값이 뒤집히면(공간 없음) min > max가 되고 호출부가 다른 중심을 고른다.
static func orbit_bounds(cell_coord: Vector2i, orbit_center: Vector2, hosts: Array, radius: float) -> Dictionary:
	var limit := max_orbit_inside(cell_coord, orbit_center, radius + CELL_MARGIN)
	var minimum := ORBIT_MIN
	for host in hosts:
		var distance := Vector2(host["pos"]).distance_to(orbit_center)
		minimum = maxf(minimum, distance + radius + float(host["radius"]) + BODY_GAP)
	return {"min": minimum, "max": minf(ORBIT_MAX, limit)}


## 1차원 궤도 배치. 중심에서의 거리만 보고 이웃과의 간격을 확보한다.
## 겹침 검사가 아니라 구간 검사이므로, 공전하는 어떤 각도에서도 성립한다.
static func _choose_orbit(floor_orbit: float, ceiling_orbit: float, desired: float, radius: float, bands: Array) -> float:
	if ceiling_orbit < floor_orbit:
		return -1.0
	var value := clampf(desired, floor_orbit, ceiling_orbit)
	if not _orbit_blocked(value, radius, bands):
		return value
	var candidates: Array = [floor_orbit, ceiling_orbit]
	for band in bands:
		var reach: float = float(band["radius"]) + float(band["reserve"]) + radius + BODY_GAP
		candidates.append(clampf(float(band["center"]) - reach - 0.001, floor_orbit, ceiling_orbit))
		candidates.append(clampf(float(band["center"]) + reach + 0.001, floor_orbit, ceiling_orbit))
	var best := -1.0
	var best_distance := INF
	for candidate in candidates:
		if _orbit_blocked(candidate, radius, bands):
			continue
		var distance := absf(float(candidate) - desired)
		if distance < best_distance:
			best_distance = distance
			best = float(candidate)
	return best


## 위성 예약만 걷어 낸 궤도 구간. 자리가 모자랄 때만 쓴다(행성 간 간격은 그대로 지킨다).
static func _relaxed(bands: Array) -> Array:
	var out: Array = []
	for band in bands:
		out.append({"center": float(band["center"]), "radius": float(band["radius"]), "reserve": 0.0})
	return out


static func _orbit_blocked(value: float, radius: float, bands: Array) -> bool:
	for band in bands:
		var reach: float = float(band["radius"]) + float(band["reserve"]) + radius + BODY_GAP
		if absf(value - float(band["center"])) < reach:
			return true
	return false


## 위성 궤도 상한. 이웃 행성·이미 만든 위성과의 거리, 셀 경계, 항성 표면을 모두 만족한다.
static func _moon_distance_limit(cell_coord: Vector2i, orbit_center: Vector2, hosts: Array, planets: Array, index: int, moon_radius: float, moons: Array) -> float:
	var planet: Dictionary = planets[index]
	var planet_orbit := float(planet["orbit"])
	var limit := max_orbit_inside(cell_coord, orbit_center, moon_radius + CELL_MARGIN) - planet_orbit
	for other_index in planets.size():
		if other_index == index:
			continue
		var other: Dictionary = planets[other_index]
		var gap := absf(planet_orbit - float(other["orbit"])) - float(other["radius"]) - moon_radius - BODY_GAP
		limit = minf(limit, gap)
	for other in moons:
		var gap := absf(planet_orbit - float(other["orbit"])) - float(other["distance"]) - float(other["radius"]) - moon_radius - BODY_GAP
		limit = minf(limit, gap)
	for host in hosts:
		var distance := Vector2(host["pos"]).distance_to(orbit_center)
		limit = minf(limit, (planet_orbit - distance) - (moon_radius + float(host["radius"]) + BODY_GAP))
	return limit


## 천체가 자기 셀을 벗어나면 소유가 흔들려 재생성이 어긋난다. 셀 안쪽으로 밀어 넣는다.
static func _clamp_inside(cell_coord: Vector2i, position: Vector2, radius: float) -> Vector2:
	var origin := Vector2(cell_coord) * CELL_SIZE
	var local := position - origin
	var margin := radius + 8.0
	return origin + Vector2(
		clampf(local.x, margin, CELL_SIZE - margin),
		clampf(local.y, margin, CELL_SIZE - margin)
	)
