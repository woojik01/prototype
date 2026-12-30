class_name ProceduralUniverse
extends RefCounted

const PlanetDataScript = preload("res://scripts/planet_data.gd")
const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")
const CHUNK_SIZE := 2200.0
const ACTIVE_RADIUS := 1
const FORWARD_LOOKAHEAD := 900.0
const EMERGENCY_COOLDOWN := 10.0
const EMERGENCY_MIN_DISTANCE := 520.0
const EMERGENCY_MAX_DISTANCE := 860.0
const NAME_PREFIXES := ["아", "벨", "카", "드", "에", "프", "기", "노", "루", "세"]
const NAME_SUFFIXES := ["론", "리아", "카이", "테", "미르", "온", "바", "엑스", "니", "울"]

var used_seed := 0
## R3: 장거리 스캐너를 만들면 활성 청크 반경이 한 겹 늘어 더 멀리 보인다.
var active_radius := ACTIVE_RADIUS
## M8: 위기 자원 자동 생성은 기본으로 꺼져 있다. 접근성/테스트에서만 명시적으로 켠다.
var assisted_mode := Tuning.ASSISTED_MODE_DEFAULT
var bodies: Array = []
var planets: Array = []
var landable_bodies: Array = []
var ship_start := Vector2(0.0, -250.0)

var _rng := RandomNumberGenerator.new()
var _chunks: Dictionary = {}
var _persistent_chunks: Dictionary = {}
var _active_coords: Dictionary = {}
var _retired_states: Dictionary = {}
var _emergency_bodies: Dictionary = {}
var _emergency_cooldown := 0.0
var _emergency_serial := 0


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
	_chunks.clear()
	_persistent_chunks.clear()
	_active_coords.clear()
	_retired_states.clear()
	_emergency_bodies.clear()
	_emergency_cooldown = 0.0
	_emergency_serial = 0


## R3 장거리 스캐너. 청크 활성 반경을 늘려 옅게나마 더 먼 우주까지 보이게 한다.
func set_scanner_bonus(enabled: bool) -> void:
	active_radius = ACTIVE_RADIUS + (Tuning.SCANNER_ACTIVE_RADIUS_BONUS if enabled else 0)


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
	for body in bodies:
		if body.id == body_id:
			return body
	return null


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
		"star_system":
			_generate_star_system(coord, center, prefix, rng)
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
	for kind in ["star_system", "cluster", "nebula", "meteor", "rogue", "derelict", "empty"]:
		accumulated += float(weights[kind])
		if roll < accumulated:
			return String(kind)
	return "empty"


func _generate_star_system(coord: Vector2i, center: Vector2, prefix: String, rng: RandomNumberGenerator) -> void:
	var star_pos := _random_position(center, 420.0, rng)
	var star_radius := rng.randf_range(95.0, 155.0)
	var star_body := _make_star("%s_star" % prefix, _random_name(rng), star_pos, star_radius, rng.randi())
	_store_body(star_body)
	# M8.2: 생성 천체 겹침 방지. 이미 배치된 천체(같은 청크+이웃 청크+시작 지역)와
	# 반지름 합+여유 이상 떨어진 위치만 채택한다. "행성이 두 개 겹쳐 보이는" 버그의 근본 원인이다.
	var placed: Array = [star_body]
	var planet_count := rng.randi_range(2, 4)
	for index in planet_count:
		var body: PlanetData = null
		for attempt in 16:
			var angle := rng.randf() * TAU
			var distance := rng.randf_range(330.0, 780.0)
			var pos := star_pos + Vector2.from_angle(angle) * distance
			var radius := rng.randf_range(58.0, 112.0)
			if not _inside_chunk(pos, radius) or not _position_clear_of(pos, radius, placed):
				continue
			var resource_id := _random_resource(rng)
			body = _make_planet("%s_planet_%d" % [prefix, index], _random_name(rng), resource_id, pos, radius, rng.randi())
			body.orbit_radius = distance
			body.orbit_angle = angle
			body.parent_id = "%s_star" % prefix
			break
		if body == null:
			continue
		_store_body(body)
		placed.append(body)
		if index == 0 and rng.randf() < 0.65:
			var moon_resource := _moon_resource(String(body.resource_id))
			var moon_radius: float = body.radius * 0.42
			# 위성도 모행성뿐 아니라 형제 행성·항성·이웃 청크 천체와 겹치지 않게 배치한다.
			for attempt in 12:
				var moon_angle: float = body.orbit_angle + 1.4 + rng.randf_range(-0.6, 0.6)
				var moon_distance: float = body.radius + moon_radius + rng.randf_range(36.0, 96.0)
				var moon_pos: Vector2 = body.space_position + Vector2.from_angle(moon_angle) * moon_distance
				if not _inside_chunk(moon_pos, moon_radius) or not _position_clear_of(moon_pos, moon_radius, placed):
					continue
				var moon := _make_planet("%s_moon" % prefix, "%s의 위성" % body.display_name, moon_resource, moon_pos, moon_radius, rng.randi())
				moon.body_type = "moon"
				moon.parent_id = body.id
				moon.gravity_scale = 0.45
				_store_body(moon)
				placed.append(moon)
				break
	if rng.randf() < 0.55:
		_store_body(_make_nebula("%s_nebula" % prefix, _random_name(rng), _random_position(center, 300.0, rng), rng.randf_range(240.0, 390.0), rng.randi()))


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


func _emergency_position_clear(candidate: Vector2) -> bool:
	for body in bodies:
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
	for body in _emergency_bodies.values():
		if _active_coords.has(chunk_coord(body.space_position)):
			bodies.append(body)
	bodies.sort_custom(func(a: PlanetData, b: PlanetData) -> bool:
		var a_priority := _body_priority(a)
		var b_priority := _body_priority(b)
		if a_priority == b_priority:
			return a.id < b.id
		return a_priority < b_priority
	)
	planets.clear()
	landable_bodies.clear()
	for body in bodies:
		if body.body_type == "planet":
			planets.append(body)
		if body.landable:
			landable_bodies.append(body)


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


func _random_resource(rng: RandomNumberGenerator) -> String:
	var resources := [ResourceCatalogScript.ICE, ResourceCatalogScript.METHANE, ResourceCatalogScript.IRON_ORE]
	return String(resources[rng.randi_range(0, resources.size() - 1)])


func _moon_resource(parent_resource: String) -> String:
	match parent_resource:
		ResourceCatalogScript.ICE:
			return ResourceCatalogScript.IRON_ORE
		ResourceCatalogScript.METHANE:
			return ResourceCatalogScript.ICE
		_:
			return ResourceCatalogScript.METHANE


func _random_position(center: Vector2, margin: float, rng: RandomNumberGenerator) -> Vector2:
	var half := CHUNK_SIZE * 0.5 - margin
	return center + Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))


func _random_name(rng: RandomNumberGenerator) -> String:
	return String(NAME_PREFIXES[rng.randi_range(0, NAME_PREFIXES.size() - 1)]) + String(NAME_SUFFIXES[rng.randi_range(0, NAME_SUFFIXES.size() - 1)])


static func chunk_seed(world_seed: int, coord: Vector2i) -> int:
	var mixed := world_seed ^ (coord.x * 73856093) ^ (coord.y * 19349663)
	return absi(mixed) % 2147483647
