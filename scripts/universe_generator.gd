class_name UniverseGenerator
extends RefCounted

const PlanetDataScript = preload("res://scripts/planet_data.gd")
const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")
const UNIVERSE_SEED := Tuning.UNIVERSE_SEED
const ORBIT_ZONES := Tuning.ORBIT_ZONES

var used_seed := 0
var bodies: Array = []
var planets: Array = []
var landable_bodies: Array = []
var ship_start := Vector2.ZERO

var _rng: RandomNumberGenerator
var _used_names: Dictionary = {}
var _serial := 0
var _config: Dictionary = {}


func generate(seed_value: int = UNIVERSE_SEED, system_config: Dictionary = {}) -> Dictionary:
	_config = system_config.duplicate(true)
	bodies.clear()
	planets.clear()
	landable_bodies.clear()
	_used_names.clear()
	_serial = 0
	_rng = RandomNumberGenerator.new()
	if seed_value == 0:
		_rng.randomize()
		used_seed = _rng.randi()
	else:
		used_seed = seed_value
	_rng.seed = used_seed
	print("EDGEWARD UNIVERSE_SEED=%d" % used_seed)
	_create_star()
	if bool(_config.get("story_site", false)):
		_create_story_derelict()
	_create_guaranteed_planets()
	_create_remaining_planets()
	_create_moons()
	_create_comets()
	_create_derelicts()
	if bool(_config.get("guaranteed_planets", true)):
		_create_nebulae()
		_create_asteroids()
		_create_ship_start()
	else:
		_create_ship_start()
		_create_nebulae()
		_create_asteroids()
	return {
		"bodies": bodies,
		"planets": planets,
		"landable_bodies": landable_bodies,
		"ship_start": ship_start,
		"seed": used_seed,
	}


func _create_star() -> void:
	var body := PlanetDataScript.new({
		"id": _body_id("star"), "name": String(_config.get("star_name", "항성")), "body_type": "star", "resource": "",
		"pos": Tuning.UNIVERSE_CENTER, "radius": Tuning.STAR_RADIUS * float(_config.get("star_scale", 1.0)),
		"star_color": _config.get("star_color", Color(1.0, 0.78, 0.42)),
		"landable": false, "dockable": false, "collidable": false,
		"node_count": 0, "zone": "star", "seed": 1,
	})
	_register(body)


func _create_guaranteed_planets() -> void:
	if not bool(_config.get("guaranteed_planets", true)):
		return
	var specs := [
		{"id": "kerban", "name": "케르반", "resource": "ice", "zone": "outer", "angle": deg_to_rad(20.0)},
		{"id": "metia", "name": "메티아", "resource": "methane", "zone": "middle", "angle": 0.0},
		{"id": "roca", "name": "로카", "resource": "iron_ore", "zone": "inner", "angle": deg_to_rad(-20.0)},
	]
	for spec in specs:
		var placement := _find_annulus_position(String(spec["zone"]), float(spec["angle"]), deg_to_rad(8.0), true)
		if placement.is_empty():
			placement = _find_annulus_position(String(spec["zone"]), float(spec["angle"]), PI, true)
		if placement.is_empty():
			continue
		var body := _make_planet(spec, placement)
		_register(body)


func _create_remaining_planets() -> void:
	for zone_id in ["inner", "middle", "outer"]:
		var zone: Dictionary = Tuning.ORBIT_ZONES[zone_id]
		var resource_id := String(zone["resource"])
		var pool: Array = Tuning.PLANET_NAME_POOLS[resource_id]
		var counts: Dictionary = _config.get("planet_counts", {})
		var target := int(counts.get(resource_id, zone["planet_count"]))
		while _count_planets_in_zone(zone_id) < target:
			var display_name := _next_name(pool)
			var placement := _find_annulus_position(zone_id, -999.0, PI, true)
			if placement.is_empty():
				break
			var spec := {
				"id": "%s_%02d" % [resource_id, _serial],
				"name": display_name,
				"resource": resource_id,
				"zone": zone_id,
			}
			_serial += 1
			_register(_make_planet(spec, placement))


func _make_planet(spec: Dictionary, placement: Dictionary) -> PlanetData:
	var resource_id := String(spec["resource"])
	var template := _template_for_resource(resource_id).duplicate(true)
	template["id"] = _body_id(String(spec["id"]))
	template["name"] = String(spec["name"])
	template["resource"] = resource_id
	template["body_type"] = "planet"
	template["zone"] = String(spec["zone"])
	template["pos"] = placement["pos"]
	template["orbit_radius"] = float(placement["radius"])
	template["orbit_angle"] = float(placement["angle"])
	template["node_count"] = int(round(float(Tuning.ORBIT_ZONES[String(spec["zone"])]["node_count"]) * float(_config.get("node_multiplier", 1.0))))
	template["seed"] = _rng.randi()
	template["radius"] = float(template["radius"]) * _rng.randf_range(float(_config.get("planet_scale_min", 1.0)), float(_config.get("planet_scale_max", 1.0)))
	template["guaranteed"] = bool(_config.get("guaranteed_planets", true)) and (spec["id"] == "kerban" or spec["id"] == "metia" or spec["id"] == "roca")
	template["landable"] = true
	template["dockable"] = false
	template["collidable"] = false
	_used_names[String(spec["name"])] = true
	return PlanetDataScript.new(template)


func _template_for_resource(resource_id: String) -> Dictionary:
	match resource_id:
		ResourceCatalogScript.ICE:
			return PlanetDataScript.DEFAULTS[0]
		ResourceCatalogScript.METHANE:
			return PlanetDataScript.DEFAULTS[1]
		_:
			return PlanetDataScript.DEFAULTS[2]


func _create_moons() -> void:
	if planets.is_empty():
		return
	var target := int(_config.get("moon_count", _rng.randi_range(Tuning.MOON_MIN_COUNT, Tuning.MOON_MAX_COUNT)))
	var chosen: Array = [planets[0]]
	while chosen.size() < target:
		var candidate = planets[_rng.randi_range(0, planets.size() - 1)]
		if not chosen.has(candidate):
			chosen.append(candidate)
	for parent in chosen:
		if _moon_count_for_parent(String(parent.id)) > 0:
			continue
		var moon_radius := float(parent.radius) * _rng.randf_range(0.45, 0.65)
		var placement := _find_moon_position(parent, moon_radius)
		if placement.is_empty():
			continue
		var resource_id := _moon_resource(String(parent.resource_id))
		var template := _template_for_resource(resource_id).duplicate(true)
		template["id"] = "%s_moon" % parent.id
		template["name"] = "%s의 위성" % parent.display_name
		template["resource"] = resource_id
		template["body_type"] = "moon"
		template["zone"] = parent.zone
		template["parent_id"] = parent.id
		template["pos"] = placement["pos"]
		template["orbit_radius"] = float(placement["radius"])
		template["orbit_angle"] = float(placement["angle"])
		template["radius"] = moon_radius
		template["gravity"] = 0.45
		template["node_count"] = int(round(float(Tuning.MOON_NODE_COUNT) * float(_config.get("node_multiplier", 1.0))))
		template["seed"] = _rng.randi()
		template["landable"] = true
		template["dockable"] = false
		template["collidable"] = false
		_register(PlanetDataScript.new(template))


func _find_moon_position(parent: PlanetData, moon_radius: float) -> Dictionary:
	for attempt in 1800:
		var min_orbit := maxf(Tuning.MOON_ORBIT_MIN, float(parent.radius) + moon_radius + 35.0)
		var orbit := _rng.randf_range(min_orbit, Tuning.MOON_ORBIT_MAX)
		var angle := _rng.randf() * TAU
		var pos: Vector2 = parent.space_position + Vector2.from_angle(angle) * orbit
		if _position_clear(pos, moon_radius, true):
			return {"pos": pos, "angle": angle, "radius": orbit}
	return {}


func _moon_resource(parent_resource: String) -> String:
	match parent_resource:
		ResourceCatalogScript.ICE:
			return ResourceCatalogScript.IRON_ORE
		ResourceCatalogScript.METHANE:
			return ResourceCatalogScript.ICE
		_:
			return ResourceCatalogScript.METHANE


func _create_comets() -> void:
	var names := ["벨라", "오르핀", "카론", "세레스"]
	for i in int(_config.get("comet_count", Tuning.COMET_COUNT)):
		var placement := _find_band_position(Tuning.ORBIT_ZONES["outer"], -999.0, PI, Tuning.COMET_RADIUS, false, true)
		if placement.is_empty():
			continue
		var direction := 1.0 if _rng.randf() < 0.5 else -1.0
		var angular_speed := _rng.randf_range(Tuning.COMET_ANGULAR_SPEED_MIN, Tuning.COMET_ANGULAR_SPEED_MAX) * direction
		var template := _template_for_resource(ResourceCatalogScript.ICE).duplicate(true)
		template["id"] = _body_id("comet_%d" % i)
		template["name"] = names[i]
		template["body_type"] = "comet"
		template["zone"] = "outer"
		template["pos"] = placement["pos"]
		template["orbit_radius"] = float(placement["radius"])
		template["orbit_angle"] = float(placement["angle"])
		template["radius"] = float(template["radius"]) * _rng.randf_range(0.35, 0.5) * float(_config.get("comet_scale", 1.0))
		template["gravity"] = 0.55
		template["node_count"] = int(round(float(Tuning.COMET_NODE_COUNT) * float(_config.get("node_multiplier", 1.0))))
		template["seed"] = _rng.randi()
		template["angular_speed"] = angular_speed
		template["velocity"] = Vector2.from_angle(float(placement["angle"]) + signf(angular_speed) * PI * 0.5) * (float(placement["radius"]) * absf(angular_speed))
		template["landable"] = true
		template["dockable"] = false
		template["collidable"] = false
		_register(PlanetDataScript.new(template))


func _create_story_derelict() -> void:
	var placement := _find_band_position(Tuning.DERELICT_BAND, -999.0, PI, 30.0, false, true)
	if placement.is_empty():
		var fallback_radius := float(Tuning.DERELICT_BAND["min_radius"])
		placement = {"pos": Vector2(fallback_radius, 0.0), "angle": 0.0, "radius": fallback_radius}
	_register(PlanetDataScript.new({
		"id": _body_id("story_icarus"), "name": "폐우주선 이카루스", "body_type": "derelict", "resource": "",
		"pos": placement["pos"], "orbit_radius": placement["radius"], "orbit_angle": placement["angle"],
		"radius": 30.0, "landable": false, "dockable": true, "collidable": true,
		"node_count": 0, "zone": "derelict", "seed": _rng.randi(), "story_role": "material_source",
	}))


func _create_derelicts() -> void:
	var names := ["폐우주선 아르고", "폐우주선 세렌", "폐우주선 노바", "폐우주선 패스파인더", "폐우주선 벡터"]
	var ids := ["argo", "seren", "nova", "pathfinder", "vector"]
	var count := int(_config.get("derelict_count", Tuning.DERELICT_COUNT))
	if bool(_config.get("story_site", false)):
		count = maxi(count - 1, 0)
	for i in count:
		var placement := _find_band_position(Tuning.DERELICT_BAND, -999.0, PI, 28.0, false, true)
		if placement.is_empty():
			continue
		_register(PlanetDataScript.new({
			"id": _body_id(ids[i]), "name": names[i], "body_type": "derelict", "resource": "",
			"pos": placement["pos"], "orbit_radius": float(placement["radius"]),
			"orbit_angle": float(placement["angle"]), "radius": 28.0,
			"landable": false, "dockable": true, "collidable": true,
			"node_count": 0, "zone": "derelict", "seed": _rng.randi(),
		}))


func _create_nebulae() -> void:
	for i in int(_config.get("nebula_count", Tuning.NEBULA_COUNT)):
		var nebula_radius := _rng.randf_range(Tuning.NEBULA_RADIUS_MIN, Tuning.NEBULA_RADIUS_MAX)
		var placement: Dictionary = {}
		for attempt in 120:
			var candidate := _find_band_position(Tuning.NEBULA_BAND, -999.0, PI, nebula_radius, true, false)
			if candidate.is_empty():
				continue
			if candidate["pos"].distance_to(ship_start) < nebula_radius + Tuning.GALAXY_ARRIVAL_CLEARANCE:
				continue
			placement = candidate
			break
		if placement.is_empty():
			continue
		_register(PlanetDataScript.new({
			"id": _body_id("nebula_%d" % i), "name": "성운 %d" % (i + 1), "body_type": "nebula", "resource": "",
			"pos": placement["pos"], "orbit_radius": float(placement["radius"]),
			"orbit_angle": float(placement["angle"]), "radius": nebula_radius,
			"landable": false, "dockable": false, "collidable": false,
			"node_count": 0, "zone": "nebula", "seed": _rng.randi(),
		}))


func _create_asteroids() -> void:
	var density := float(_config.get("asteroid_multiplier", 1.0))
	var count := int(round(float(_rng.randi_range(Tuning.ASTEROID_MIN_COUNT, Tuning.ASTEROID_MAX_COUNT)) * density))
	for i in count:
		var placed := false
		for attempt in 500:
			var angle := _rng.randf() * TAU
			if absf(_angle_delta(angle, 0.0)) < Tuning.ASTEROID_START_HALF_ANGLE and _rng.randf() > Tuning.ASTEROID_START_ACCEPTANCE:
				continue
			var radial := _rng.randf_range(Tuning.ASTEROID_BELT["min_radius"], Tuning.ASTEROID_BELT["max_radius"])
			var pos: Vector2 = Tuning.UNIVERSE_CENTER + Vector2.from_angle(angle) * radial
			var radius := _rng.randf_range(8.0, 20.0)
			if not _position_clear(pos, radius, true):
				continue
			var points := PackedVector2Array()
			var vertices := _rng.randi_range(5, 8)
			for j in vertices:
				var point_angle := TAU * float(j) / float(vertices)
				points.append(Vector2.from_angle(point_angle) * radius * _rng.randf_range(0.78, 1.15))
			_register(PlanetDataScript.new({
				"id": _body_id("asteroid_%02d" % i), "name": "소행성 %d" % (i + 1), "body_type": "asteroid", "resource": "",
				"pos": pos, "orbit_radius": radial, "orbit_angle": angle, "radius": radius,
				"landable": false, "dockable": false, "collidable": true,
				"node_count": 0, "zone": "asteroid_belt", "seed": _rng.randi(),
				"shape_seed": _rng.randi(), "shape_points": points,
				"angular_speed": _rng.randf_range(-0.35, 0.35),
			}))
			placed = true
			break
		if not placed:
			continue


func _create_ship_start() -> void:
	if _config.has("arrival_position"):
		ship_start = _config["arrival_position"]
		return
	var metia = _find_body_by_name("메티아")
	if metia == null:
		for attempt in 8000:
			var angle := _rng.randf() * TAU
			var radial := _rng.randf_range(1550.0, 1800.0)
			var candidate := Vector2.from_angle(angle) * radial
			if _arrival_position_clear(candidate):
				ship_start = candidate
				return
		ship_start = Vector2(1675.0, 0.0)
		return
	for attempt in 5000:
		var distance := _rng.randf_range(250.0, 350.0)
		var angle := _rng.randf() * TAU
		var pos: Vector2 = metia.space_position + Vector2.from_angle(angle) * distance
		var radial := pos.length()
		var zone: Dictionary = Tuning.ORBIT_ZONES["middle"]
		if radial < float(zone["min_radius"]) or radial > float(zone["max_radius"]):
			continue
		if _ship_position_clear(pos):
			ship_start = pos
			return
	for distance in [300.0, 280.0, 320.0, 250.0, 350.0]:
		for i in 72:
			var pos: Vector2 = metia.space_position + Vector2.from_angle(TAU * float(i) / 72.0) * float(distance)
			var radial := pos.length()
			var zone: Dictionary = Tuning.ORBIT_ZONES["middle"]
			if radial >= float(zone["min_radius"]) and radial <= float(zone["max_radius"]) and _ship_position_clear(pos):
				ship_start = pos
				return
	ship_start = metia.space_position + Vector2.from_angle(metia.orbit_angle + PI * 0.5) * 300.0


func _arrival_position_clear(pos: Vector2) -> bool:
	for body in bodies:
		var clearance := float(body.radius) + Tuning.GALAXY_ARRIVAL_CLEARANCE
		if pos.distance_to(body.space_position) < clearance:
			return false
	return true


func _ship_position_clear(pos: Vector2) -> bool:
	for body in bodies:
		var clearance := 20.0 + float(body.radius) + 24.0
		if body.body_type == "nebula":
			clearance = float(body.radius) + 30.0
		if pos.distance_to(body.space_position) < clearance:
			return false
	return true


func _find_annulus_position(zone_id: String, preferred_angle: float, angle_jitter: float, check_planet_distance: bool) -> Dictionary:
	var zone: Dictionary = Tuning.ORBIT_ZONES[zone_id]
	for attempt in Tuning.PLANET_PLACEMENT_ATTEMPTS:
		var angle := _rng.randf() * TAU
		if preferred_angle > -900.0:
			angle = preferred_angle + _rng.randf_range(-angle_jitter, angle_jitter)
		var radial := _rng.randf_range(float(zone["min_radius"]), float(zone["max_radius"]))
		var pos: Vector2 = Tuning.UNIVERSE_CENTER + Vector2.from_angle(angle) * radial
		if not _planet_position_clear(pos):
			continue
		if check_planet_distance and not _planet_distance_clear(pos):
			continue
		return {"pos": pos, "angle": fposmod(angle, TAU), "radius": radial}
	return {}


func _find_band_position(band: Dictionary, preferred_angle: float, angle_jitter: float, body_radius: float, avoid_guaranteed: bool, check_bodies: bool) -> Dictionary:
	for attempt in Tuning.PLANET_PLACEMENT_ATTEMPTS:
		var angle := _rng.randf() * TAU
		if preferred_angle > -900.0:
			angle = preferred_angle + _rng.randf_range(-angle_jitter, angle_jitter)
		var radial := _rng.randf_range(float(band["min_radius"]), float(band["max_radius"]))
		var pos: Vector2 = Tuning.UNIVERSE_CENTER + Vector2.from_angle(angle) * radial
		if avoid_guaranteed and _near_guaranteed_direction(angle):
			continue
		if check_bodies and not _position_clear(pos, body_radius, true):
			continue
		return {"pos": pos, "angle": fposmod(angle, TAU), "radius": radial}
	return {}


func _planet_position_clear(pos: Vector2) -> bool:
	for body in bodies:
		if body.body_type == "nebula":
			continue
		if pos.distance_to(body.space_position) < float(body.radius) + 100.0:
			return false
	return true


func _planet_distance_clear(pos: Vector2) -> bool:
	for planet in planets:
		if pos.distance_to(planet.space_position) < Tuning.MIN_PLANET_DISTANCE:
			return false
	return true


func _position_clear(pos: Vector2, radius: float, ignore_nebula: bool) -> bool:
	for body in bodies:
		if ignore_nebula and body.body_type == "nebula":
			continue
		if pos.distance_to(body.space_position) < radius + float(body.radius) + 35.0:
			return false
	return true


func _near_guaranteed_direction(angle: float) -> bool:
	for planet in planets:
		if planet.guaranteed and absf(_angle_delta(angle, planet.orbit_angle)) < deg_to_rad(28.0):
			return true
	return false


func _register(body: PlanetData) -> void:
	bodies.append(body)
	if body.body_type == "planet":
		planets.append(body)
	if body.landable:
		landable_bodies.append(body)


func _count_planets_in_zone(zone_id: String) -> int:
	var count := 0
	for planet in planets:
		if planet.zone == zone_id:
			count += 1
	return count


func _next_name(pool: Array) -> String:
	for name_value in pool:
		if not _used_names.has(name_value):
			return String(name_value)
	return "미명 %d" % (_serial + 1)


func _find_body_by_name(display_name: String):
	for body in bodies:
		if body.display_name == display_name:
			return body
	return null


func _moon_count_for_parent(parent_id: String) -> int:
	var count := 0
	for body in landable_bodies:
		if body.body_type == "moon" and body.parent_id == parent_id:
			count += 1
	return count


func _body_id(local_id: String) -> String:
	var prefix := String(_config.get("id_prefix", ""))
	return local_id if prefix.is_empty() else "%s_%s" % [prefix, local_id]


static func _angle_delta(angle: float, center: float) -> float:
	return fposmod(angle - center + PI, TAU) - PI
