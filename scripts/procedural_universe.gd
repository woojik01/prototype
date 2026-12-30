class_name ProceduralUniverse
extends RefCounted

const PlanetDataScript = preload("res://scripts/planet_data.gd")
const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")
const StarSystemScript = preload("res://scripts/star_system.gd")
## 청크는 지나가는 풍경(성단·성운·소행성대·잔해)만 맡는다.
const CHUNK_SIZE := 2200.0
const ACTIVE_RADIUS := 1
## R10: 항성계는 시스템 셀 하나가 통째로 소유한다.
const SYSTEM_CELL_SIZE := StarSystemScript.CELL_SIZE
const ACTIVE_SYSTEM_RADIUS := 1
const FORWARD_LOOKAHEAD := 900.0
const EMERGENCY_COOLDOWN := 10.0
const EMERGENCY_MIN_DISTANCE := 520.0
const EMERGENCY_MAX_DISTANCE := 860.0

var used_seed := 0
## R3: 장거리 스캐너를 만들면 활성 청크 반경이 한 겹 늘어 더 멀리 보인다.
var active_radius := ACTIVE_RADIUS
## M8: 위기 자원 자동 생성은 기본으로 꺼져 있다. 접근성/테스트에서만 명시적으로 켠다.
var assisted_mode := Tuning.ASSISTED_MODE_DEFAULT
var bodies: Array = []
var planets: Array = []
var landable_bodies: Array = []
var ship_start := Vector2(0.0, -250.0)

var systems: Array = []
## 시스템 셀 좌표 -> StarSystem
var _systems: Dictionary = {}
var _system_bodies: Dictionary = {}
var _active_cells: Dictionary = {}
var _body_by_id: Dictionary = {}
## 겹침 검사용 공간 인덱스. 버킷은 청크 크기(2,200px)다.
## 시스템 셀(11,000px)로 묶으면 3x3 질의가 활성 천체 대부분을 다시 훑게 되어
## 이득이 없었다(측정: 시스템 셀 인덱스 2.68ms vs 전체 순회 1.91ms).
var _cell_index: Dictionary = {}
var _clearance_checks := 0
var _rng := RandomNumberGenerator.new()
var _chunks: Dictionary = {}
var _persistent_chunks: Dictionary = {}
var _active_coords: Dictionary = {}
var _retired_states: Dictionary = {}
var _retired_system_states: Dictionary = {}
var _emergency_bodies: Dictionary = {}
var _emergency_cooldown := 0.0
var _emergency_serial := 0
## R11 공전 시각. 천체 위치는 이 값(과 시드)의 순수 함수다.
var orbit_time := 0.0


func initialize(seed_value: int = Tuning.UNIVERSE_SEED) -> void:
	if seed_value == 0:
		_rng.randomize()
		used_seed = _rng.randi()
	else:
		used_seed = seed_value
	_rng.seed = used_seed
	active_radius = ACTIVE_RADIUS
	chunks_clear()
	_create_starting_region()
	for coord in _chunks.keys():
		_persistent_chunks[coord] = true
	update_exploration(ship_start, Vector2.UP, 0.0, {})
	print("EDGEWARD PROCEDURAL_SEED=%d" % used_seed)


func chunks_clear() -> void:
	bodies.clear()
	planets.clear()
	landable_bodies.clear()
	systems.clear()
	_systems.clear()
	_system_bodies.clear()
	_active_cells.clear()
	_body_by_id.clear()
	_cell_index.clear()
	_clearance_checks = 0
	_chunks.clear()
	_persistent_chunks.clear()
	_active_coords.clear()
	_retired_states.clear()
	_retired_system_states.clear()
	_emergency_bodies.clear()
	_emergency_cooldown = 0.0
	_emergency_serial = 0
	orbit_time = 0.0


## R3/R11 스캐너. 등급이 오를수록 청크 활성 반경이 한 겹씩 넓어진다(최대 +3).
## R10 이전 호출 호환: true/false도 받는다(true = +1).
func set_scanner_bonus(level: int) -> void:
	active_radius = ACTIVE_RADIUS + clampi(level, 0, Tuning.SCANNER_ACTIVE_RADIUS_BONUS)


func active_radius_value() -> int:
	return active_radius


func update_exploration(player_position: Vector2, direction: Vector2, delta: float, needs: Dictionary = {}) -> Dictionary:
	_emergency_cooldown = maxf(_emergency_cooldown - maxf(delta, 0.0), 0.0)
	var forward := direction.normalized() if direction.length_squared() > 0.0001 else Vector2.ZERO
	var focus := player_position + forward * FORWARD_LOOKAHEAD
	var center := chunk_coord(focus)
	var desired: Array[Vector2i] = []
	for x in range(center.x - active_radius, center.x + active_radius + 1):
		for y in range(center.y - active_radius, center.y + active_radius + 1):
			desired.append(Vector2i(x, y))
	desired.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return chunk_center(a).distance_squared_to(focus) < chunk_center(b).distance_squared_to(focus)
	)
	var changed := false
	var desired_lookup: Dictionary = {}
	for coord in desired:
		desired_lookup[coord] = true
		if not _chunks.has(coord):
			_generate_chunk(coord)
			changed = true
		if not _active_coords.has(coord):
			changed = true
	for key in _active_coords.keys():
		var coord: Vector2i = key
		if desired_lookup.has(coord):
			continue
		_retire_chunk(coord)
		changed = true
	_active_coords = desired_lookup
	if _update_system_cells(focus):
		changed = true
	var emergency_resource := _maybe_spawn_emergency(player_position, forward, needs)
	if not emergency_resource.is_empty():
		changed = true
	_rebuild_active_bodies()
	return {"changed": changed, "emergency_resource": emergency_resource}


func chunk_coord(world_position: Vector2) -> Vector2i:
	return Vector2i(floori(world_position.x / CHUNK_SIZE), floori(world_position.y / CHUNK_SIZE))


func chunk_center(coord: Vector2i) -> Vector2:
	return Vector2(float(coord.x), float(coord.y)) * CHUNK_SIZE + Vector2.ONE * (CHUNK_SIZE * 0.5)


func active_chunk_count() -> int:
	return _active_coords.size()


func get_body_by_id(body_id: String):
	return _body_by_id.get(body_id)


func _create_starting_region() -> void:
	_store_body(PlanetDataScript.new({
		"id": "kerban", "name": "케르반", "kind": PlanetDataScript.Kind.ICE,
		"resource": "ice", "body_type": "planet", "pos": Vector2(-620.0, -1050.0),
		"radius": 76.0, "gravity": 0.8, "seed": 11,
		"surface": Color(0.43, 0.72, 0.73), "surface2": Color(0.84, 0.96, 0.97),
		"accent": Color(0.88, 0.98, 1.0), "atmo": Color(0.48, 0.76, 0.92),
		"landable": true, "guaranteed": true,
	}))
	_store_body(PlanetDataScript.new({
		"id": "metia", "name": "메티아", "kind": PlanetDataScript.Kind.METHANE,
		"resource": "methane", "body_type": "planet", "pos": Vector2(540.0, -1220.0),
		"radius": 92.0, "gravity": 0.65, "seed": 23,
		"surface": Color(0.32, 0.62, 0.43), "surface2": Color(0.62, 0.88, 0.68),
		"accent": Color(0.62, 0.94, 0.72), "atmo": Color(0.42, 0.72, 0.55),
		"landable": true, "guaranteed": true,
	}))
	_store_body(PlanetDataScript.new({
		"id": "roca", "name": "로카", "kind": PlanetDataScript.Kind.ROCKY,
		"resource": "iron_ore", "body_type": "planet", "pos": Vector2(-280.0, -1750.0),
		"radius": 110.0, "gravity": 1.1, "seed": 37,
		"surface": Color(0.62, 0.39, 0.25), "surface2": Color(0.82, 0.67, 0.47),
		"accent": Color(0.90, 0.72, 0.50), "atmo": Color(0.82, 0.55, 0.38),
		"landable": true, "guaranteed": true,
	}))
	_store_body(PlanetDataScript.new({
		"id": "earth", "name": "지구", "body_type": "earth", "resource": "",
		"pos": Vector2.ZERO, "radius": 170.0, "landable": false, "dockable": false,
		"collidable": false, "node_count": 0, "seed": 1,
		"surface": Color(0.12, 0.35, 0.62), "surface2": Color(0.32, 0.72, 0.62),
		"atmo": Color(0.30, 0.62, 1.0), "star_color": Color(0.55, 0.78, 1.0),
	}))
	_store_body(_make_star("starting_star", "태양", Vector2(1450.0, -1750.0), 135.0, 91))
	var argo := _make_derelict("starting_derelict", "폐우주선 아르고", Vector2(650.0, -420.0), 92)
	argo.story_role = "argo"
	_store_body(argo)
	_store_body(_make_nebula("starting_nebula", "먼 성운", Vector2(-1050.0, -350.0), 330.0, 92))
	var signal_body := _make_exotic("tutorial_exium", Vector2(40.0, -1420.0), 93, false)
	signal_body.display_name = "경계 신호 · 엑시움"
	_store_body(signal_body)
	for index in 12:
		var angle := TAU * float(index) / 12.0
		var pos := Vector2.from_angle(angle) * _rng.randf_range(780.0, 980.0) + Vector2(0.0, -700.0)
		_store_body(_make_asteroid("starting_asteroid_%d" % index, pos, 9, 100 + index, index % 4 == 0))


func _generate_chunk(coord: Vector2i) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = chunk_seed(used_seed, coord)
	var center := chunk_center(coord)
	var prefix := "%d_%d" % [coord.x, coord.y]
	# R2 환경 단서: 청크 내용물의 확률표가 지구 거리의 별 밀도를 따라간다.
	# 좌표 -> 밀도 -> 내용이 모두 결정론적이므로 같은 시드·좌표는 항상 같다.
	var density := CosmicField.star_density(center.length())
	var roll := rng.randf()
	match _pick_chunk_kind(roll, density):
		"cluster":
			_generate_cluster(coord, center, prefix, rng)
		"nebula":
			_generate_nebula_field(coord, center, prefix, rng)
		"meteor":
			_generate_meteor_field(coord, center, prefix, rng)
		"rogue":
			_generate_rogue_planets(coord, center, prefix, rng)
		"derelict":
			_generate_derelict_field(coord, center, prefix, rng)
		_:
			_generate_empty_region(coord, center, prefix, rng, density)
	if rng.randf() < CosmicField.exium_chance(density):
		_store_body(_make_exotic("%s_exium" % prefix, _random_position(center, 260.0, rng), rng.randi(), false))


## 가중치 누적 분포로 청크 종류를 고른다. 순서를 고정해 결정성을 유지한다.
func _pick_chunk_kind(roll: float, density: float) -> String:
	var weights := CosmicField.chunk_weights(density)
	var accumulated := 0.0
	for kind in ["cluster", "nebula", "meteor", "rogue", "derelict", "empty"]:
		accumulated += float(weights[kind])
		if roll < accumulated:
			return String(kind)
	return "empty"


## 시스템 셀(11,000px) 하나를 만든다. 항성 1~2개, 행성 2~6개, 위성 0~3개,
## 소행성대 0~1개. 설계도는 StarSystem.plan()이 시드와 셀만으로 만들어 준다.
func _generate_system_cell(cell_coord: Vector2i) -> void:
	var plan: Dictionary = StarSystemScript.plan(used_seed, cell_coord)
	if plan.is_empty():
		_systems[cell_coord] = null
		_system_bodies[cell_coord] = []
		return
	var system: StarSystem = StarSystemScript.from_plan(plan)
	var stored: Array = []
	var stars: Array = plan["stars"]
	for index in stars.size():
		var star_data: Dictionary = stars[index]
		var star_body := _make_star("%s_star_%d" % [system.id, index], String(star_data["name"]), star_data["pos"], float(star_data["radius"]), int(star_data["seed"]))
		star_body.parent_id = system.id
		star_body.system_name = system.display_name
		stored.append(star_body)
	var planets: Array = plan["planets"]
	for index in planets.size():
		var planet_data: Dictionary = planets[index]
		var star_data: Dictionary = stars[int(planet_data["star_index"])]
		var orbit_center: Vector2 = plan.get("orbit_center", star_data["pos"])
		var position: Vector2 = orbit_center + Vector2.from_angle(float(planet_data["angle"])) * float(planet_data["orbit"])
		var planet := _make_planet("%s_planet_%d" % [system.id, index], String(planet_data["name"]), String(planet_data["resource"]), position, float(planet_data["radius"]), int(planet_data["seed"]))
		planet.orbit_radius = float(planet_data["orbit"])
		planet.orbit_angle = float(planet_data["angle"])
		planet.orbit_phase = float(planet_data["angle"])
		planet.orbit_speed = float(planet_data.get("speed", 0.0))
		planet.orbit_center = orbit_center
		planet.parent_id = system.id
		planet.system_name = system.display_name
		stored.append(planet)
		var moons: Array = planet_data["moons"]
		for moon_index in moons.size():
			var moon_data: Dictionary = moons[moon_index]
			var moon_position: Vector2 = position + Vector2.from_angle(float(moon_data["angle"])) * float(moon_data["distance"])
			var moon := _make_planet("%s_moon_%d_%d" % [system.id, index, moon_index], String(moon_data["name"]), String(moon_data["resource"]), moon_position, float(moon_data["radius"]), int(moon_data["seed"]))
			moon.body_type = "moon"
			moon.orbit_radius = float(moon_data["distance"])
			moon.orbit_angle = float(moon_data["angle"])
			moon.orbit_phase = float(moon_data["angle"])
			moon.orbit_speed = float(moon_data.get("speed", 0.0))
			moon.orbit_host_id = planet.id
			moon.orbit_center = position
			moon.parent_id = planet.id
			moon.gravity_scale = 0.45
			moon.system_name = system.display_name
			stored.append(moon)
	var belt: Array = plan["asteroids"]
	for index in belt.size():
		var belt_data: Dictionary = belt[index]
		var asteroid := _make_asteroid("%s_belt_%d" % [system.id, index], belt_data["pos"], float(belt_data["radius"]), int(belt_data["seed"]), bool(belt_data["metallic"]))
		asteroid.parent_id = system.id
		asteroid.system_name = system.display_name
		stored.append(asteroid)
	var saved_state: Dictionary = _retired_system_states.get(system.id, {})
	if not saved_state.is_empty():
		system.discovered = bool(saved_state.get("seen", false))
	_systems[cell_coord] = system
	_system_bodies[cell_coord] = []
	for body in stored:
		_store_system_body(cell_coord, body)


## R11 공전 시각을 정하고 활성 천체 위치를 다시 계산한다.
## 위치는 시각의 순수 함수이므로 셀을 나갔다 들어와도, 저장을 불러와도 같은 자리에 있다.
func set_orbit_time(value: float) -> void:
	orbit_time = maxf(value, 0.0)
	_apply_orbits()


func advance_orbit_time(delta: float) -> void:
	if delta <= 0.0:
		return
	set_orbit_time(orbit_time + delta)


## 활성 천체만 움직인다. 별·소행성은 제자리이고, 위성은 자기 행성을 따라간다.
## 노드를 다시 만들지 않으므로(위치는 PlanetData가 들고 있다) 비용은 산술 연산뿐이다.
func _apply_orbits() -> void:
	if bodies.is_empty():
		return
	var planet_positions: Dictionary = {}
	for body in bodies:
		if body.orbit_speed == 0.0 or not body.orbit_host_id.is_empty():
			continue
		body.apply_orbit(body.orbit_center, orbit_time)
		planet_positions[body.id] = body.space_position
	for body in bodies:
		if body.orbit_speed == 0.0 or body.orbit_host_id.is_empty():
			continue
		var host_position: Vector2 = planet_positions.get(body.orbit_host_id, body.orbit_center)
		body.apply_orbit(host_position, orbit_time)


func _update_system_cells(focus: Vector2) -> bool:
	var center := StarSystemScript.cell_of(focus)
	var desired: Dictionary = {}
	for x in range(center.x - ACTIVE_SYSTEM_RADIUS, center.x + ACTIVE_SYSTEM_RADIUS + 1):
		for y in range(center.y - ACTIVE_SYSTEM_RADIUS, center.y + ACTIVE_SYSTEM_RADIUS + 1):
			desired[Vector2i(x, y)] = true
	var changed := false
	for key in desired:
		var cell_coord: Vector2i = key
		if not _systems.has(cell_coord):
			_generate_system_cell(cell_coord)
			changed = true
		if not _active_cells.has(cell_coord):
			changed = true
	for key in _active_cells.keys():
		var cell_coord: Vector2i = key
		if desired.has(cell_coord):
			continue
		_retire_system_cell(cell_coord)
		changed = true
	_active_cells = desired
	return changed


func _store_system_body(cell_coord: Vector2i, body: PlanetData) -> void:
	if not _system_bodies.has(cell_coord):
		_system_bodies[cell_coord] = []
	var saved: Dictionary = _retired_states.get(body.id, {})
	if not saved.is_empty():
		body.reward_claimed = bool(saved.get("reward_claimed", false))
		body.node_states = saved.get("node_states", {}).duplicate(true)
	_system_bodies[cell_coord].append(body)


func _retire_system_cell(cell_coord: Vector2i) -> void:
	var system: StarSystem = _systems.get(cell_coord)
	if system != null:
		_retired_system_states[system.id] = system.to_state()
	for body in _system_bodies.get(cell_coord, []):
		_retired_states[body.id] = {
			"reward_claimed": body.reward_claimed,
			"node_states": body.node_states.duplicate(true),
		}
	_system_bodies.erase(cell_coord)
	_systems.erase(cell_coord)


## 지금 활성인 시스템 셀의 항성계. 화면·일지가 읽는다.
func active_systems() -> Array:
	var out: Array = []
	for key in _active_cells:
		var system: StarSystem = _systems.get(key)
		if system != null:
			out.append(system)
	out.sort_custom(func(a: StarSystem, b: StarSystem) -> bool:
		return a.id < b.id
	)
	return out


## 위치가 속한 셀의 항성계. 없으면 null.
func system_at_position(position: Vector2) -> StarSystem:
	var cell_coord := StarSystemScript.cell_of(position)
	var system: StarSystem = _systems.get(cell_coord)
	if system == null and not _systems.has(cell_coord):
		_generate_system_cell(cell_coord)
		system = _systems.get(cell_coord)
	return system


## 항성계 발견 상태 저장용. 설계도는 저장하지 않는다(시드로 재현된다).
func systems_state() -> Dictionary:
	var out: Dictionary = {}
	for key in _systems:
		var system: StarSystem = _systems[key]
		if system != null and system.discovered:
			out[system.id] = system.to_state()
	for system_id in _retired_system_states:
		if bool(_retired_system_states[system_id].get("seen", false)) and not out.has(system_id):
			out[String(system_id)] = _retired_system_states[system_id]
	return out


func apply_systems_state(data: Dictionary) -> void:
	_retired_system_states.clear()
	for key in data:
		var state: Dictionary = data[key]
		if typeof(state) != TYPE_DICTIONARY:
			continue
		_retired_system_states[String(key)] = state.duplicate(true)
	for cell_coord in _systems:
		var system: StarSystem = _systems[cell_coord]
		if system == null:
			continue
		if _retired_system_states.has(system.id):
			system.apply_state(_retired_system_states[system.id])


func mark_system_discovered(system_id: String) -> void:
	for cell_coord in _systems:
		var system: StarSystem = _systems[cell_coord]
		if system != null and system.id == system_id:
			system.discovered = true
			_retired_system_states[system_id] = system.to_state()
			return


func active_cell_count() -> int:
	return _active_cells.size()


func active_body_count() -> int:
	return bodies.size()


## 겹침 검사가 실제로 몇 개의 천체를 봤는지. 공간 인덱스 효과를 측정한다.
func clearance_checks() -> int:
	return _clearance_checks


func reset_clearance_checks() -> void:
	_clearance_checks = 0


func _index_body(body: PlanetData) -> void:
	var cell_coord := chunk_coord(body.space_position)
	if not _cell_index.has(cell_coord):
		_cell_index[cell_coord] = []
	_cell_index[cell_coord].append(body)


## 후보 위치의 인접 셀(3x3, 청크 크기)에 있는 천체만 모은다(전체 월드 순회 금지).
## 가장 큰 천체는 항성(반지름 ≤ 190px)이라 2,200px 버킷 3x3이면 충분하다.
func _clearance_bodies_near(position: Vector2) -> Array:
	var center := chunk_coord(position)
	var out: Array = []
	for x in range(center.x - 1, center.x + 2):
		for y in range(center.y - 1, center.y + 2):
			var bucket: Array = _cell_index.get(Vector2i(x, y), [])
			if not bucket.is_empty():
				out.append_array(bucket)
	_clearance_checks += out.size()
	return out


## 청크 경계를 넘지 않게 배치한다. 경계를 넘으면 소유 청크가 바뀌어
## 같은 청크를 다시 만들 때 이전 천체와 겹치거나 중복 ID가 생긴다.
func _inside_chunk(pos: Vector2, radius: float) -> bool:
	var coord := chunk_coord(pos)
	var local := pos - Vector2(coord) * CHUNK_SIZE
	var margin: float = radius + 8.0
	return local.x >= margin and local.x <= CHUNK_SIZE - margin and local.y >= margin and local.y <= CHUNK_SIZE - margin


## 후보 위치가 배치된 천체들과 반지름 합+여유 이상 떨어져 있는지 검사한다.
func _position_clear_of(pos: Vector2, radius: float, placed: Array) -> bool:
	for other in placed:
		var min_dist: float = radius + float(other.radius) + 24.0
		if pos.distance_to(other.space_position) < min_dist:
			return false
	return true


func _generate_cluster(coord: Vector2i, center: Vector2, prefix: String, rng: RandomNumberGenerator) -> void:
	var cluster_pos := _random_position(center, 360.0, rng)
	_store_body(PlanetDataScript.new({
		"id": "%s_cluster" % prefix, "name": "%s 성단" % _random_name(rng),
		"body_type": "cluster", "resource": "", "pos": cluster_pos,
		"radius": rng.randf_range(190.0, 280.0), "landable": false, "dockable": false,
		"collidable": false, "node_count": 0, "seed": rng.randi(),
		"star_color": Color.from_hsv(rng.randf(), 0.42, 1.0),
	}))
	for index in rng.randi_range(3, 6):
		var pos := cluster_pos + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(220.0, 430.0)
		_store_body(_make_star("%s_cluster_star_%d" % [prefix, index], _random_name(rng), pos, rng.randf_range(35.0, 72.0), rng.randi()))


func _generate_nebula_field(coord: Vector2i, center: Vector2, prefix: String, rng: RandomNumberGenerator) -> void:
	for index in rng.randi_range(1, 3):
		_store_body(_make_nebula("%s_nebula_%d" % [prefix, index], _random_name(rng), _random_position(center, 280.0, rng), rng.randf_range(260.0, 470.0), rng.randi()))
	if rng.randf() < 0.75:
		_store_body(_make_exotic("%s_nebula_exium" % prefix, _random_position(center, 300.0, rng), rng.randi(), false))
	for index in rng.randi_range(2, 5):
		_store_body(_make_asteroid("%s_dust_%d" % [prefix, index], _random_position(center, 180.0, rng), 10, rng.randi(), false))


func _generate_meteor_field(coord: Vector2i, center: Vector2, prefix: String, rng: RandomNumberGenerator) -> void:
	for index in rng.randi_range(9, 15):
		var pos := _random_position(center, 150.0, rng)
		if index % 4 == 0:
			_store_body(_make_meteor("%s_meteor_%d" % [prefix, index], _random_resource(rng), pos, rng.randi()))
		else:
			_store_body(_make_asteroid("%s_asteroid_%d" % [prefix, index], pos, 11, rng.randi(), false))


func _generate_rogue_planets(coord: Vector2i, center: Vector2, prefix: String, rng: RandomNumberGenerator) -> void:
	# M8.2: 로그 행성끼리 겹쳐 생성되지 않게 배치 여유를 검사한다.
	var placed: Array = []
	for index in rng.randi_range(1, 3):
		var resource_id := _random_resource(rng)
		var body: PlanetData = null
		for attempt in 16:
			var pos := _random_position(center, 300.0, rng)
			var radius := rng.randf_range(62.0, 125.0)
			if not _inside_chunk(pos, radius) or not _position_clear_of(pos, radius, placed):
				continue
			body = _make_planet("%s_rogue_%d" % [prefix, index], _random_name(rng), resource_id, pos, radius, rng.randi())
			break
		if body != null:
			_store_body(body)
			placed.append(body)
	if rng.randf() < 0.5:
		_store_body(_make_derelict("%s_derelict" % prefix, "폐우주선 %s" % _random_name(rng), _random_position(center, 240.0, rng), rng.randi()))


func _generate_derelict_field(coord: Vector2i, center: Vector2, prefix: String, rng: RandomNumberGenerator) -> void:
	for index in rng.randi_range(1, 3):
		_store_body(_make_derelict("%s_derelict_%d" % [prefix, index], "폐우주선 %s" % _random_name(rng), _random_position(center, 240.0, rng), rng.randi()))
	_store_body(_make_exotic("%s_derelict_exium" % prefix, _random_position(center, 260.0, rng), rng.randi(), false))


func _generate_empty_region(coord: Vector2i, center: Vector2, prefix: String, rng: RandomNumberGenerator, density: float) -> void:
	for index in rng.randi_range(2, 5):
		_store_body(_make_asteroid("%s_dust_%d" % [prefix, index], _random_position(center, 180.0, rng), 12, rng.randi(), false))
	# 별이 적은 구역에서는 멀리 보이는 항성도 그만큼 드물다.
	if rng.randf() < 0.45 * clampf(density, 0.0, 1.0):
		_store_body(_make_star("%s_distant_star" % prefix, _random_name(rng), _random_position(center, 350.0, rng), rng.randf_range(45.0, 85.0), rng.randi()))


func _maybe_spawn_emergency(player_position: Vector2, forward: Vector2, needs: Dictionary) -> String:
	# M8: 기본 모드에서는 위기 자원을 자동 생성하지 않는다.
	# assisted_mode(테스트·접근성용)에서만 이전 M7 동작을 그대로 사용한다.
	if not assisted_mode and not bool(needs.get("assisted_mode", false)):
		return ""
	if forward.length_squared() < 0.0001 or _emergency_cooldown > 0.0:
		return ""
	var resource_id := _needed_resource(needs)
	if resource_id.is_empty():
		return ""
	_emergency_serial += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = chunk_seed(used_seed, Vector2i(_emergency_serial, 7919))
	var pos := player_position + forward * EMERGENCY_MIN_DISTANCE
	for attempt in 16:
		var direction := forward.rotated(rng.randf_range(-0.32, 0.32))
		var candidate := player_position + direction * rng.randf_range(EMERGENCY_MIN_DISTANCE, EMERGENCY_MAX_DISTANCE)
		pos = candidate
		if _emergency_position_clear(candidate):
			break
	var id := "emergency_%d_%s" % [used_seed, _emergency_serial]
	var body: PlanetData
	if resource_id == ResourceCatalogScript.EXIUM:
		body = _make_exotic(id, pos, rng.randi(), true)
	else:
		body = PlanetDataScript.new({
			"id": id, "name": "긴급 구조 화물 · %s" % ResourceCatalogScript.display_name(resource_id),
			"body_type": "cache", "resource": resource_id, "pos": pos, "radius": 34.0,
			"landable": false, "dockable": true, "collidable": false, "node_count": 0,
			"seed": rng.randi(), "reward_amount": 4, "emergency": true,
		})
	_emergency_bodies[id] = body
	_emergency_cooldown = EMERGENCY_COOLDOWN
	return resource_id


## 인접 셀 인덱스만 본다. 예전에는 활성 천체 전체를 매번 훑었다.
func _emergency_position_clear(candidate: Vector2) -> bool:
	for body in _clearance_bodies_near(candidate):
		if body.body_type in ["nebula", "cluster", "exotic_matter", "cache"]:
			continue
		if candidate.distance_to(body.space_position) < float(body.radius) + 90.0:
			return false
	for body in _emergency_bodies.values():
		if candidate.distance_to(body.space_position) < 120.0:
			return false
	return true


func _needed_resource(needs: Dictionary) -> String:
	if needs.is_empty():
		return ""
	if float(needs.get("oxygen", 100.0)) <= Tuning.OXYGEN_LOW_THRESHOLD and int(needs.get("ice", 0)) <= 0:
		return ResourceCatalogScript.ICE
	if float(needs.get("fuel", 100.0)) <= 22.0 and int(needs.get("methane", 0)) <= 0:
		return ResourceCatalogScript.METHANE
	if float(needs.get("hull", 100.0)) <= 28.0 and int(needs.get("iron_ore", 0)) <= 0:
		return ResourceCatalogScript.IRON_ORE
	if bool(needs.get("seek_exium", false)) and int(needs.get("exium", 0)) < 2:
		return ResourceCatalogScript.EXIUM
	return ""


func _rebuild_active_bodies() -> void:
	bodies.clear()
	for coord in _active_coords.keys():
		for body in _chunks.get(coord, []):
			bodies.append(body)
	for cell_coord in _active_cells.keys():
		for body in _system_bodies.get(cell_coord, []):
			bodies.append(body)
	for body in _emergency_bodies.values():
		if _active_coords.has(chunk_coord(body.space_position)):
			bodies.append(body)
	_body_by_id.clear()
	_cell_index.clear()
	for body in bodies:
		_body_by_id[body.id] = body
		_index_body(body)
	bodies.sort_custom(func(a: PlanetData, b: PlanetData) -> bool:
		var a_priority := _body_priority(a)
		var b_priority := _body_priority(b)
		if a_priority == b_priority:
			return a.id < b.id
		return a_priority < b_priority
	)
	planets.clear()
	landable_bodies.clear()
	systems.clear()
	for body in bodies:
		if body.body_type == "planet":
			planets.append(body)
		if body.landable:
			landable_bodies.append(body)
	systems = active_systems()


func _body_priority(body: PlanetData) -> int:
	match body.id:
		"kerban":
			return 0
		"metia":
			return 1
		"roca":
			return 2
		"earth":
			return 3
		_:
			return 10


func _store_body(body: PlanetData) -> void:
	var coord := chunk_coord(body.space_position)
	if not _chunks.has(coord):
		_chunks[coord] = []
	var saved: Dictionary = _retired_states.get(body.id, {})
	if not saved.is_empty():
		body.reward_claimed = bool(saved.get("reward_claimed", false))
		body.node_states = saved.get("node_states", {}).duplicate(true)
	_chunks[coord].append(body)


## R4: 보상 수령 상태를 저장/복원한다. 아직 생성되지 않은 청크도 기억한다.
func claimed_state() -> Dictionary:
	var out := {}
	for coord in _chunks:
		for body in _chunks[coord]:
			if body.reward_claimed:
				out[String(body.id)] = true
	for body_id in _retired_states:
		if bool(_retired_states[body_id].get("reward_claimed", false)):
			out[String(body_id)] = true
	return out


func apply_claimed_state(claimed: Dictionary) -> void:
	for body_id in claimed:
		if not bool(claimed[body_id]):
			continue
		var key := String(body_id)
		if not _retired_states.has(key):
			_retired_states[key] = {"reward_claimed": true, "node_states": {}}
		else:
			_retired_states[key]["reward_claimed"] = true
	for coord in _chunks:
		for body in _chunks[coord]:
			if bool(claimed.get(String(body.id), false)):
				body.reward_claimed = true


func _retire_chunk(coord: Vector2i) -> void:
	for body in _chunks.get(coord, []):
		_retired_states[body.id] = {
			"reward_claimed": body.reward_claimed,
			"node_states": body.node_states.duplicate(true),
		}
	if not _persistent_chunks.has(coord):
		_chunks.erase(coord)


func _make_planet(id: String, display_name: String, resource_id: String, pos: Vector2, radius: float, terrain_seed: int) -> PlanetData:
	var planet_kind := _kind_for_resource(resource_id)
	var template: Dictionary = PlanetDataScript.KIND_DEFS[planet_kind].duplicate(true)
	template["id"] = id
	template["name"] = display_name
	template["kind"] = planet_kind
	template["resource"] = resource_id
	template["body_type"] = "planet"
	template["pos"] = pos
	template["radius"] = radius
	template["seed"] = terrain_seed
	template["landable"] = true
	template["dockable"] = false
	template["collidable"] = false
	template["guaranteed"] = false
	return PlanetDataScript.new(template)


func _make_star(id: String, display_name: String, pos: Vector2, radius: float, terrain_seed: int) -> PlanetData:
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain_seed
	return PlanetDataScript.new({
		"id": id, "name": display_name, "body_type": "star", "resource": "",
		"pos": pos, "radius": radius, "star_color": Color.from_hsv(rng.randf_range(0.08, 0.16), 0.55, 1.0),
		"landable": false, "dockable": false, "collidable": false,
		"node_count": 0, "zone": "star", "seed": terrain_seed,
	})


func _make_nebula(id: String, display_name: String, pos: Vector2, radius: float, terrain_seed: int) -> PlanetData:
	return PlanetDataScript.new({
		"id": id, "name": display_name, "body_type": "nebula", "resource": "",
		"pos": pos, "radius": radius, "landable": false, "dockable": false,
		"collidable": false, "node_count": 0, "zone": "nebula", "seed": terrain_seed,
		"star_color": Color(0.55, 0.42, 0.82),
	})


func _make_asteroid(id: String, pos: Vector2, radius: float, terrain_seed: int, metallic: bool) -> PlanetData:
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain_seed
	var actual_radius := radius * rng.randf_range(0.75, 1.35)
	var points := PackedVector2Array()
	var vertices := rng.randi_range(5, 8)
	for index in vertices:
		points.append(Vector2.from_angle(TAU * float(index) / float(vertices)) * actual_radius * rng.randf_range(0.78, 1.15))
	return PlanetDataScript.new({
		"id": id, "name": "철질 소행성" if metallic else "소행성", "body_type": "asteroid",
		"resource": "iron_ore" if metallic else "", "pos": pos, "radius": actual_radius,
		"landable": false, "dockable": false, "collidable": true, "node_count": 0,
		"seed": terrain_seed, "shape_seed": terrain_seed, "shape_points": points,
		"angular_speed": rng.randf_range(-0.35, 0.35),
	})


func _make_meteor(id: String, resource_id: String, pos: Vector2, terrain_seed: int) -> PlanetData:
	var body := _make_asteroid(id, pos, 24.0, terrain_seed, resource_id == ResourceCatalogScript.IRON_ORE)
	body.body_type = "meteor"
	body.display_name = "자원 운석 · %s" % ResourceCatalogScript.display_name(resource_id)
	body.resource_id = resource_id
	body.resource_display_name = ResourceCatalogScript.display_name(resource_id)
	body.resource_color = ResourceCatalogScript.color(resource_id)
	body.dockable = true
	body.reward_amount = 3
	return body


func _make_derelict(id: String, display_name: String, pos: Vector2, terrain_seed: int) -> PlanetData:
	return PlanetDataScript.new({
		"id": id, "name": display_name, "body_type": "derelict", "resource": "",
		"pos": pos, "radius": 28.0, "landable": false, "dockable": true,
		"collidable": true, "node_count": 0, "zone": "derelict", "seed": terrain_seed,
		"reward_amount": 2,
	})


func _make_exotic(id: String, pos: Vector2, terrain_seed: int, emergency: bool) -> PlanetData:
	return PlanetDataScript.new({
		"id": id, "name": "긴급 엑시움 신호" if emergency else "미지 우주물질 · 엑시움",
		"body_type": "exotic_matter", "resource": ResourceCatalogScript.EXIUM,
		"pos": pos, "radius": 38.0, "landable": false, "dockable": true,
		"collidable": false, "node_count": 0, "seed": terrain_seed,
		"reward_amount": 3 if emergency else 2, "emergency": emergency,
		"star_color": Color(0.64, 0.40, 1.0),
	})


func _kind_for_resource(resource_id: String) -> int:
	for planet_kind in PlanetDataScript.KIND_DEFS:
		if ResourceCatalogScript.for_planet_kind(int(planet_kind)) == resource_id:
			return int(planet_kind)
	return PlanetDataScript.Kind.ROCKY


## R9: 행성 종류 7종을 고르게 뽑는다(얼음·메탄·철광석에 수정·화산·바다·사막 포함).
func _random_resource(rng: RandomNumberGenerator) -> String:
	return StarSystemScript.planet_resource(rng)


func _random_position(center: Vector2, margin: float, rng: RandomNumberGenerator) -> Vector2:
	var half := CHUNK_SIZE * 0.5 - margin
	return center + Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))


func _random_name(rng: RandomNumberGenerator) -> String:
	return StarSystemScript.random_name(rng)


static func chunk_seed(world_seed: int, coord: Vector2i) -> int:
	var mixed := world_seed ^ (coord.x * 73856093) ^ (coord.y * 19349663)
	return absi(mixed) % 2147483647
