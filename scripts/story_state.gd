extends RefCounted

enum Stage {
	SEARCHING,
	MATERIAL_FOUND,
	DRIVE_READY,
	CROSSING,
	ENDED,
}

enum EarthLink {
	CONNECTED,
	DELAYED,
	ONE_WAY,
	LOST,
}

const BOUNDARY_ID := "__boundary__"
const MATERIAL_ROLE := "material_source"

var stage: int = Stage.SEARCHING
var earth_link: int = EarthLink.CONNECTED
var story_system_id := ""
var boundary_position := Vector2.ZERO
var boundary_drive_charges := 0
var normal_warp_count := 0
var intro_seen := false


func configure(systems: Array) -> void:
	story_system_id = select_story_system(systems)
	var story_system := _find_system(systems, story_system_id)
	var direction := Vector2.RIGHT
	if not story_system.is_empty():
		var system_position := Vector2(story_system.position)
		if system_position.length_squared() > 0.001:
			direction = system_position.normalized()
	boundary_position = direction * (Tuning.GALAXY_MAP_RADIUS + Tuning.STORY_BOUNDARY_OFFSET)
	reset_progress()


func reset_progress() -> void:
	stage = Stage.SEARCHING
	earth_link = EarthLink.CONNECTED
	boundary_drive_charges = 0
	normal_warp_count = 0
	intro_seen = false


func on_normal_warp_completed(system_id: String) -> void:
	normal_warp_count += 1
	if earth_link == EarthLink.CONNECTED:
		earth_link = EarthLink.DELAYED
	if system_id == story_system_id and earth_link != EarthLink.LOST:
		earth_link = EarthLink.ONE_WAY


func on_material_discovered() -> bool:
	if stage != Stage.SEARCHING:
		return false
	stage = Stage.MATERIAL_FOUND
	earth_link = EarthLink.LOST
	return true


func install_boundary_drive() -> bool:
	if stage != Stage.MATERIAL_FOUND:
		return false
	stage = Stage.DRIVE_READY
	boundary_drive_charges = 1
	return true


func boundary_signal_visible() -> bool:
	return stage == Stage.DRIVE_READY


func can_cross_boundary(current_system_id: String) -> bool:
	return stage == Stage.DRIVE_READY and boundary_drive_charges == 1 and current_system_id == story_system_id and earth_link == EarthLink.LOST


func begin_boundary_crossing(current_system_id: String) -> bool:
	if not can_cross_boundary(current_system_id):
		return false
	stage = Stage.CROSSING
	boundary_drive_charges = 0
	return true


func on_procedural_distance(distance: float) -> void:
	if distance >= Tuning.EARTH_LINK_ONE_WAY_DISTANCE and earth_link != EarthLink.LOST:
		earth_link = EarthLink.ONE_WAY
	elif distance >= Tuning.EARTH_LINK_DELAY_DISTANCE and earth_link == EarthLink.CONNECTED:
		earth_link = EarthLink.DELAYED


func begin_procedural_crossing() -> bool:
	if stage != Stage.DRIVE_READY or boundary_drive_charges != 1:
		return false
	stage = Stage.CROSSING
	boundary_drive_charges = 0
	return true


func finish_ending() -> void:
	if stage == Stage.CROSSING:
		stage = Stage.ENDED


func earth_link_text() -> String:
	match earth_link:
		EarthLink.CONNECTED:
			return "연결"
		EarthLink.DELAYED:
			return "지연"
		EarthLink.ONE_WAY:
			return "일방 수신"
		EarthLink.LOST:
			return "단절"
		_:
			return "알 수 없음"


static func select_story_system(systems: Array) -> String:
	if systems.is_empty():
		return ""
	var start_id := String(systems[0].id)
	var hops := warp_hops(systems, start_id)
	for minimum_hops in [2, 1]:
		var best_id := ""
		var best_distance := -1.0
		for system in systems:
			var system_id := String(system.id)
			if system_id == start_id or not hops.has(system_id):
				continue
			var hop_count := int(hops[system_id])
			if hop_count < minimum_hops or hop_count > Tuning.STORY_MAX_WARP_HOPS:
				continue
			var distance := float(system.distance_from_start)
			if best_id.is_empty() or distance > best_distance + 0.001 or (absf(distance - best_distance) <= 0.001 and system_id < best_id):
				best_id = system_id
				best_distance = distance
		if not best_id.is_empty():
			return best_id
	return ""


static func warp_hops(systems: Array, start_id: String) -> Dictionary:
	var hops: Dictionary = {}
	var start := _find_system(systems, start_id)
	if start.is_empty():
		return hops
	hops[start_id] = 0
	var queue: Array[String] = [start_id]
	var index := 0
	while index < queue.size():
		var current_id := queue[index]
		index += 1
		var current := _find_system(systems, current_id)
		for candidate in systems:
			var candidate_id := String(candidate.id)
			if hops.has(candidate_id):
				continue
			var distance := Vector2(current.position).distance_to(Vector2(candidate.position))
			if distance <= Tuning.GALAXY_WARP_RANGE:
				hops[candidate_id] = int(hops[current_id]) + 1
				queue.append(candidate_id)
	return hops


static func _find_system(systems: Array, system_id: String) -> Dictionary:
	for system in systems:
		if String(system.id) == system_id:
			return system
	return {}
