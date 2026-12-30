class_name StarSystem
extends RefCounted

## R10 항성계를 우주 생성의 1급 단위로 승격한다.
##
## 청크(2,200px)는 소행성·성운·잔해 같은 "지나가는 풍경"을 계속 맡고,
## 시스템 셀(11,000px)은 항성계 하나를 통째로 소유한다.
##
## `plan()`은 순수 함수다. 같은 월드 시드·같은 셀 좌표는 언제나 같은 항성계를
## 돌려주므로, 저장에는 결과를 넣지 않고 "무엇을 발견했는지"만 남긴다.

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
	var planet_total := rng.randi_range(PLANET_MIN, PLANET_MAX)
	var moon_budget := rng.randi_range(0, MOON_MAX)
	var planets: Array = []
	for index in planet_total:
		var orbit := ORBIT_MIN + (ORBIT_MAX - ORBIT_MIN) * (float(index) + rng.randf_range(0.15, 0.85)) / float(planet_total)
		var angle := rng.randf() * TAU
		var host: Dictionary = stars[rng.randi_range(0, stars.size() - 1)]
		var radius := rng.randf_range(58.0, 112.0)
		var planet := {
			"name": random_name(rng),
			"resource": planet_resource(rng),
			"orbit": orbit,
			"angle": angle,
			"radius": radius,
			"seed": rng.randi(),
			"star_index": stars.find(host),
			"moons": [],
		}
		if moon_budget > 0:
			moon_budget -= 1
			var moon_radius: float = radius * rng.randf_range(0.30, 0.46)
			planet["moons"].append({
				"name": "%s의 위성" % String(planet["name"]),
				"resource": moon_resource(String(planet["resource"]), rng),
				"angle": angle + rng.randf_range(1.0, 2.4),
				"distance": radius + moon_radius + rng.randf_range(140.0, 300.0),
				"radius": moon_radius,
				"seed": rng.randi(),
			})
		planets.append(planet)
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
	var moon_total := 0
	for planet in planets:
		moon_total += (planet["moons"] as Array).size()
	var grade := 1
	if binary:
		grade += 1
	if planet_total >= 5:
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
		"planet_count": planet_total,
		"moon_count": moon_total,
		"has_belt": not asteroids.is_empty(),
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


## 항성계 이름은 셀 좌표에서 바로 나온다. 이름 공간은 1000개이고 격자 간격이
## 13/7이라 **인접 3x3 셀 안에서는 이름이 절대 겹치지 않는다**.
## (같은 이름의 두 항성계가 동시에 화면·일지에 뜨는 상황을 만들지 않는다.)
static func name_for_cell(cell_coord: Vector2i) -> String:
	var index := posmod(cell_coord.x * 13 + cell_coord.y * 7, 1000)
	var prefix := String(NAME_PREFIXES[int(index) / 100])
	var middle := String(NAME_MIDDLES[(int(index) / 10) % 10])
	var suffix := String(NAME_SUFFIXES[int(index) % 10])
	return prefix + middle + suffix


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


## 천체가 자기 셀을 벗어나면 소유가 흔들려 재생성이 어긋난다. 셀 안쪽으로 밀어 넣는다.
static func _clamp_inside(cell_coord: Vector2i, position: Vector2, radius: float) -> Vector2:
	var origin := Vector2(cell_coord) * CELL_SIZE
	var local := position - origin
	var margin := radius + 8.0
	return origin + Vector2(
		clampf(local.x, margin, CELL_SIZE - margin),
		clampf(local.y, margin, CELL_SIZE - margin)
	)
