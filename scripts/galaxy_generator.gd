class_name GalaxyGenerator
extends RefCounted

const SYSTEM_COUNT := Tuning.GALAXY_SYSTEM_COUNT
const MAP_RADIUS := Tuning.GALAXY_MAP_RADIUS
const MIN_SYSTEM_DISTANCE := Tuning.GALAXY_MIN_SYSTEM_DISTANCE
const WARP_RANGE := Tuning.GALAXY_WARP_RANGE
const START_DISTANCE_MIN := Tuning.GALAXY_START_DISTANCE_MIN
const START_DISTANCE_MAX := Tuning.GALAXY_START_DISTANCE_MAX
const STAR_NAMES := [
	"아스트라", "노바린", "세라", "오리온", "베일", "루멘", "카이라", "솔렌",
	"미라", "테온", "아벨", "리오나", "에덴", "코르", "나이라", "제피르",
]
const SYSTEM_TYPES := ["ice", "methane", "metal", "mixed", "ruin", "nebula"]
const STAR_COLORS := [
	Color("#f2f4ff"), Color("#ffe7a6"), Color("#ffc27a"),
	Color("#ff806f"), Color("#8dbbff"),
]

var used_seed := 0
var systems: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func generate(seed_value: int = 0) -> Dictionary:
	systems.clear()
	if seed_value == 0:
		_rng.randomize()
		used_seed = int(_rng.randi())
	else:
		used_seed = seed_value
	for layout_attempt in 8:
		systems.clear()
		_rng.seed = used_seed + layout_attempt * 104729
		var start_angle := _rng.randf() * TAU
		var start_position := Vector2.from_angle(start_angle) * _rng.randf_range(START_DISTANCE_MIN, START_DISTANCE_MAX)
		systems.append(_make_system(0, "start", start_position, 0))
		var placement_failed := false
		for index in range(1, SYSTEM_COUNT):
			var position := _place_connected_position()
			if position == Vector2.INF:
				placement_failed = true
				break
			systems.append(_make_system(index, "", position, index))
		if placement_failed:
			continue
		_assign_balanced_types()
		_update_distances()
		if validate_layout(systems):
			print("EDGEWARD GALAXY_SEED=%d" % used_seed)
			return {"seed": used_seed, "systems": systems.duplicate(true)}
	return {}


func _place_connected_position() -> Vector2:
	for attempt in 12000:
		var anchor: Dictionary = systems[_rng.randi_range(0, systems.size() - 1)]
		var angle := _rng.randf() * TAU
		var distance := _rng.randf_range(MIN_SYSTEM_DISTANCE, WARP_RANGE - 0.5)
		var candidate: Vector2 = anchor.position + Vector2.from_angle(angle) * distance
		if candidate.length() > MAP_RADIUS:
			continue
		var clear := true
		for existing in systems:
			if candidate.distance_to(existing.position) < MIN_SYSTEM_DISTANCE:
				clear = false
				break
		if clear:
			return candidate
	return Vector2.INF


func _make_system(index: int, system_type: String, position: Vector2, seed_offset: int) -> Dictionary:
	var system_seed := int(_rng.randi()) ^ (used_seed + seed_offset * 7919)
	if system_seed == 0:
		system_seed = used_seed + seed_offset + 1
	return {
		"id": "system_%02d" % index,
		"name": STAR_NAMES[index],
		"type": system_type,
		"position": position,
		"seed": system_seed,
		"star_color": STAR_COLORS[_rng.randi_range(0, STAR_COLORS.size() - 1)],
		"star_scale": _rng.randf_range(0.88, 1.16),
		"distance_from_start": 0.0,
		"visited": index == 0,
		"bodies": [],
		"planets": [],
		"landable_bodies": [],
		"ship_start": Vector2.ZERO,
	}


func _assign_balanced_types() -> void:
	var remaining := ["ice", "ice", "methane", "methane", "metal", "metal"]
	for index in range(7, SYSTEM_COUNT):
		remaining.append(SYSTEM_TYPES[_rng.randi_range(3, SYSTEM_TYPES.size() - 1)])
	for i in range(remaining.size() - 1, 0, -1):
		var swap_index := _rng.randi_range(0, i)
		var temporary: String = remaining[i]
		remaining[i] = remaining[swap_index]
		remaining[swap_index] = temporary
	for index in range(1, SYSTEM_COUNT):
		systems[index].type = remaining[index - 1]


func _update_distances() -> void:
	var start_position: Vector2 = systems[0].position
	for system in systems:
		system.distance_from_start = start_position.distance_to(system.position)


static func warp_fuel_cost(distance: float) -> int:
	return int(round(Tuning.GALAXY_WARP_FUEL_BASE + distance * Tuning.GALAXY_WARP_FUEL_PER_DISTANCE))


static func is_system_known(system: Dictionary, current: Dictionary) -> bool:
	if system.is_empty() or current.is_empty():
		return false
	if String(system.id) == String(current.id):
		return true
	if bool(system.visited):
		return true
	return Vector2(current.position).distance_to(Vector2(system.position)) <= Tuning.GALAXY_SCAN_REVEAL_DISTANCE


static func warp_return_risky(fuel: float, cost: int) -> bool:
	return fuel - float(cost) < float(cost)


static func validate_layout(candidate_systems: Array) -> bool:
	if candidate_systems.size() != SYSTEM_COUNT:
		return false
	if Vector2(candidate_systems[0].position).length() < START_DISTANCE_MIN:
		return false
	if Vector2(candidate_systems[0].position).length() > START_DISTANCE_MAX:
		return false
	for i in candidate_systems.size():
		var point: Vector2 = candidate_systems[i].position
		if point.length() > MAP_RADIUS:
			return false
		for j in range(i + 1, candidate_systems.size()):
			if point.distance_to(candidate_systems[j].position) < MIN_SYSTEM_DISTANCE - 0.001:
				return false
	var visited := {0: true}
	var frontier: Array[int] = [0]
	while not frontier.is_empty():
		var current: int = frontier.pop_front()
		for index in candidate_systems.size():
			if visited.has(index):
				continue
			if candidate_systems[current].position.distance_to(candidate_systems[index].position) <= WARP_RANGE:
				visited[index] = true
				frontier.append(index)
	if visited.size() != SYSTEM_COUNT:
		return false
	var counts := {"ice": 0, "methane": 0, "metal": 0}
	for index in range(1, candidate_systems.size()):
		var kind: String = candidate_systems[index].type
		if counts.has(kind):
			counts[kind] += 1
	for kind in counts:
		if counts[kind] < 2:
			return false
	return true
