extends Node

signal scene_change_requested(scene_name: String)
signal resource_gained(resource_id: String, amount: int)
signal resources_reset
signal resource_counts_changed
signal oxygen_changed(value: float)
signal stats_changed
signal rescue_requested
signal craft_completed(recipe_index: int, feedback: String)
signal core_loop_changed
signal drive_state_changed(active: bool)

const ShipScript = preload("res://scripts/ship.gd")
const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")
const ResourceNodeScript = preload("res://scripts/resource_node.gd")
const UniverseGeneratorScript = preload("res://scripts/universe_generator.gd")
const GalaxyGeneratorScript = preload("res://scripts/galaxy_generator.gd")
const StoryStateScript = preload("res://scripts/story_state.gd")
const ProceduralUniverseScript = preload("res://scripts/procedural_universe.gd")
const TelemetryScript = preload("res://scripts/telemetry.gd")
const KnowledgeScript = preload("res://scripts/knowledge.gd")

const SPACE_SCENE_PATH := "res://scenes/space_scene.tscn"
const PLANET_SCENE_PATH := "res://scenes/planet_scene.tscn"

var fuel := ShipScript.MAX_FUEL
var hull := ShipScript.MAX_HULL
var oxygen := Tuning.OXYGEN_START
var player_in_ship := true
var current_planet := 0
var last_landing_result := -1
var returning_to_space := false
var return_planet_index := 0
var return_angle := 0.0        # 이륙한 행성 각도 (우주 복귀 위치)
var handoff_zoom := 1.0
var handoff_angle := 0.0
var handoff_ship_angle := 0.0
var handoff_contact_screen := Vector2(0.0, 129.6)
var handoff_starfield_focus := Vector2.ZERO
var planets: Array = []
var bodies: Array = []
var landable_bodies: Array = []
var universe_seed := 0
var galaxy_seed := 0
var galaxy_systems: Array[Dictionary] = []
var current_system_id := ""
var _saved_body_states: Dictionary = {}
var ship_start := Vector2(1200, 0)
var resource_counts: Dictionary = {}
var resource_node_states: Dictionary = {}
var story = StoryStateScript.new()
var procedural := ProceduralUniverseScript.new()
var procedural_mode := true
var prologue_seen := false
var earth_launch_pending := false
var drive_ready := false
var drive_upgrade_1 := false
var drive_upgrade_2 := false
## R3: 지식(해금)과 보유(제작 완료)는 다르다. 재료를 써서 만든 뒤에 효과가 붙는다.
var has_signal_amplifier := false
var has_long_scanner := false
var knowledge = KnowledgeScript.new()
## R3: 조사한 표면 랜드마크("planet_id:index"). 같은 곳을 다시 조사해도 조각이 늘지 않는다.
var investigated_landmarks: Dictionary = {}
## M8.1: 제작 여부(drive_ready)와 현재 가동 여부(drive_active)를 분리한다.
## 제작 직후에도 자동으로 켜지지 않고, 플레이어가 Q 키/모바일 버튼으로 토글한다.
var drive_active := false
var distance_from_earth := 0.0
var max_distance_from_earth := 0.0

# --- 탐험 통계 상태 -------------------------------------------------------
# 개방형 루프: 순서를 강제하지 않고, 통계는 엔딩 요약·계측에만 쓴다.
var landing_count := 0
var mining_count := 0
var craft_count := 0
var high_speed_seconds := 0.0
var high_speed_entries := 0
var nav_gates_cleared := 0
var nav_gates_missed := 0
var rescue_count := 0
var run_elapsed := 0.0
var assisted_mode := Tuning.ASSISTED_MODE_DEFAULT
var telemetry = TelemetryScript.new()
var _milestones: Dictionary = {}
var _exium_seen := false

var auto_change_scenes := true


func _ready() -> void:
	_setup_input_actions()
	_setup_debug_flags()
	generate_procedural_universe()
	reset_progress()
	scene_change_requested.connect(_on_scene_change_requested)


func _process(delta: float) -> void:
	run_elapsed += maxf(delta, 0.0)


func _setup_debug_flags() -> void:
	assisted_mode = OS.get_cmdline_args().has(Tuning.ASSISTED_FLAG)
	telemetry.configure(TelemetryScript.requested_from_command_line())
	if assisted_mode:
		print("EDGEWARD M8 ASSISTED=on")
	if telemetry.enabled:
		print("EDGEWARD M8 TELEMETRY=on path=%s" % telemetry.path)


func generate_procedural_universe(seed_value: int = Tuning.UNIVERSE_SEED) -> void:
	procedural_mode = true
	procedural.initialize(seed_value)
	universe_seed = procedural.used_seed
	galaxy_seed = universe_seed
	galaxy_systems.clear()
	current_system_id = "procedural"
	story.configure(galaxy_systems)
	_saved_body_states.clear()
	_sync_procedural_bodies()
	current_planet = 0
	return_planet_index = 0
	returning_to_space = false
	player_in_ship = true


func _sync_procedural_bodies() -> void:
	bodies = procedural.bodies
	planets = procedural.planets
	landable_bodies = procedural.landable_bodies
	ship_start = procedural.ship_start


func update_exploration(player_position: Vector2, direction: Vector2, delta: float) -> Dictionary:
	if not procedural_mode:
		return {"changed": false, "emergency_resource": ""}
	var needs := {
		"oxygen": oxygen,
		"fuel": fuel,
		"hull": hull,
		"ice": get_resource_count(ResourceCatalogScript.ICE),
		"methane": get_resource_count(ResourceCatalogScript.METHANE),
		"iron_ore": get_resource_count(ResourceCatalogScript.IRON_ORE),
		"exium": get_resource_count(ResourceCatalogScript.EXIUM),
		"seek_exium": max_distance_from_earth > 1800.0 and not drive_ready and get_resource_count(ResourceCatalogScript.EXIUM) < 2,
		"assisted_mode": assisted_mode,
	}
	var result: Dictionary = procedural.update_exploration(player_position, direction, delta, needs)
	_sync_procedural_bodies()
	distance_from_earth = player_position.length()
	max_distance_from_earth = maxf(max_distance_from_earth, distance_from_earth)
	story.on_procedural_distance(max_distance_from_earth)
	return result


func complete_prologue() -> void:
	prologue_seen = true
	if not procedural_mode:
		generate_procedural_universe()
	earth_launch_pending = true
	returning_to_space = false
	player_in_ship = true
	telemetry_event("prologue_complete")
	if auto_change_scenes:
		get_tree().change_scene_to_file(SPACE_SCENE_PATH)


func begin_edge_crossing() -> bool:
	if not procedural_mode or not drive_ready:
		return false
	return story.begin_procedural_crossing()


## M8.1 경계 드라이브 실시간 토글. 제작된 상태에서만 켤 수 있고,
## 켜고 끌 때마다 로컬 계측(opt-in)에 속도·연료·선체·관문 진행도를 남긴다.
## 장면(우주 씬)이 PLAYING/모달 여부를 먼저 검사한 뒤 호출한다.
func set_drive_active(value: bool, context: Dictionary = {}) -> bool:
	if value == drive_active:
		return false
	if value and not drive_ready:
		return false
	drive_active = value
	var payload := {
		"speed": snappedf(float(context.get("speed", 0.0)), 0.1),
		"nav_gates_cleared": nav_gates_cleared,
		"nav_gates_missed": nav_gates_missed,
		"drive_active": drive_active,
	}
	payload.merge(context, true)
	telemetry_event("drive_activated" if value else "drive_deactivated", payload)
	drive_state_changed.emit(drive_active)
	core_loop_changed.emit()
	return true


## 제작 패널·HUD에 표시하는 드라이브 상태 문구. "제작됨"과 "가동 중"을 구분한다.
func drive_status_text() -> String:
	if not drive_ready:
		return "미제작"
	if drive_active:
		return "제작됨 · 현재 가동 중"
	return "제작됨 · 현재 꺼짐 (Q 키/버튼으로 켜기)"


# --- 탐험 통계 -----------------------------------------------------------

func on_landed(result: int = 0) -> void:
	landing_count += 1
	var first := _mark_milestone("first_landing")
	if first:
		telemetry_event("first_landing", {"result": result, "planet": _current_planet_id()})
	core_loop_changed.emit()


func on_mined(resource_id: String, amount: int = 1) -> void:
	mining_count += amount
	if _mark_milestone("first_mine"):
		telemetry_event("first_mine", {"resource": resource_id, "amount": amount})
	core_loop_changed.emit()


func on_crafted(recipe_index: int) -> void:
	craft_count += 1
	if _mark_milestone("first_craft"):
		telemetry_event("first_craft", {"recipe_index": recipe_index})
	core_loop_changed.emit()


func on_high_speed_enter() -> void:
	high_speed_entries += 1
	telemetry_event("high_speed_enter", {"entry": high_speed_entries})


func on_high_speed_exit(seconds: float) -> void:
	high_speed_seconds += maxf(seconds, 0.0)
	telemetry_event("high_speed_exit", {"seconds": seconds, "total_seconds": high_speed_seconds})


func on_nav_gate_result(cleared: bool) -> void:
	if cleared:
		nav_gates_cleared += 1
	else:
		nav_gates_missed += 1
	core_loop_changed.emit()


## 엑시움 관련 UI(자원 카운터·힌트)를 보여도 되는지. 마주치거나 획득하기
## 전에는 이름을 노출하지 않고 미지 물질로만 표기한다.
func exium_revealed() -> bool:
	return _exium_seen or get_resource_count(ResourceCatalogScript.EXIUM) > 0


## 엑시움 신호를 실제로 마주쳤을 때 호출해 관련 UI를 연다.
func note_exium_encounter() -> void:
	_exium_seen = true


func set_assisted_mode(value: bool) -> void:
	assisted_mode = value
	procedural.assisted_mode = value


func set_telemetry_enabled(value: bool, path: String = "") -> void:
	telemetry.configure(value, path)
	if value:
		telemetry.begin_run(run_id())


func run_id() -> String:
	if telemetry.run_id.is_empty():
		telemetry.run_id = "run_%d_%d" % [universe_seed, int(Time.get_unix_time_from_system())]
	return telemetry.run_id


func telemetry_event(event_name: String, payload: Dictionary = {}) -> void:
	if not telemetry.enabled:
		return
	var record := {
		"world_seed": universe_seed,
		"distance_from_earth": int(distance_from_earth),
		"elapsed": snappedf(run_elapsed, 0.01),
		"resources": {
			"ice": get_resource_count(ResourceCatalogScript.ICE),
			"methane": get_resource_count(ResourceCatalogScript.METHANE),
			"iron_ore": get_resource_count(ResourceCatalogScript.IRON_ORE),
			"exium": get_resource_count(ResourceCatalogScript.EXIUM),
		},
		"oxygen": snappedf(oxygen, 0.1),
		"fuel": snappedf(fuel, 0.1),
		"hull": snappedf(hull, 0.1),
	}
	record.merge(payload, true)
	telemetry.write(event_name, record)


## 엔딩·게임 오버에서 보여주는 짧은 런 요약(로컬 전용).
func run_summary() -> Dictionary:
	return {
		"elapsed": run_elapsed,
		"landings": landing_count,
		"mined": mining_count,
		"crafts": craft_count,
		"high_speed_seconds": high_speed_seconds,
		"high_speed_entries": high_speed_entries,
		"nav_gates_cleared": nav_gates_cleared,
		"nav_gates_missed": nav_gates_missed,
		"rescues": rescue_count,
		"resources": resource_counts.duplicate(),
	}


func run_summary_text() -> String:
	var summary := run_summary()
	var seconds := float(summary["elapsed"])
	var time_text := "%d:%02d" % [int(seconds / 60.0), int(seconds) % 60]
	return "플레이 %s · 착륙 %d · 채굴 %d · 제작 %d · 고속 항해 %.0f초 · 지구 거리 %d m" % [
		time_text, int(summary["landings"]), int(summary["mined"]), int(summary["crafts"]),
		float(summary["high_speed_seconds"]), int(max_distance_from_earth),
	]


func _current_planet_id() -> String:
	if current_planet >= 0 and current_planet < landable_bodies.size():
		return String(landable_bodies[current_planet].id)
	return ""


func _mark_milestone(name: String) -> bool:
	if _milestones.has(name):
		return false
	_milestones[name] = true
	return true


func generate_universe(seed_value: int = Tuning.UNIVERSE_SEED) -> void:
	procedural_mode = false
	var galaxy_generator := GalaxyGeneratorScript.new()
	var galaxy_result: Dictionary = galaxy_generator.generate(seed_value)
	if galaxy_result.is_empty():
		push_error("Failed to generate EDGEWARD galaxy")
		return
	galaxy_seed = int(galaxy_result["seed"])
	galaxy_systems = galaxy_result["systems"]
	story.configure(galaxy_systems)
	_saved_body_states.clear()
	for index in galaxy_systems.size():
		var system: Dictionary = galaxy_systems[index]
		system["config"] = _system_generation_config(system, index)
		system["visited"] = index == 0
	current_system_id = String(galaxy_systems[0]["id"])
	if not _load_system(galaxy_systems[0]):
		push_error("Failed to load starting star system")
		return
	universe_seed = galaxy_seed
	current_planet = 0
	return_planet_index = 0


func _system_generation_config(system: Dictionary, index: int) -> Dictionary:
	var kind := String(system["type"])
	var counts := {"iron_ore": 4, "methane": 5, "ice": 6}
	var config := {
		"id_prefix": "" if index == 0 else String(system["id"]),
		"star_name": String(system["name"]),
		"star_scale": float(system["star_scale"]),
		"star_color": system["star_color"],
		"guaranteed_planets": index == 0,
		"planet_counts": counts,
		"planet_scale_min": 0.85,
		"planet_scale_max": 1.2,
		"node_multiplier": 1.0,
		"asteroid_multiplier": 1.0,
		"moon_count": -1,
		"comet_count": 2,
		"derelict_count": 2,
		"nebula_count": 2,
		"story_site": String(system["id"]) == story.story_system_id,
	}
	if index > 0:
		match kind:
			"ice":
				counts = {"iron_ore": 2, "methane": 3, "ice": 9}
				config["comet_count"] = 4
				config["derelict_count"] = 1
				config["nebula_count"] = 1
			"methane":
				counts = {"iron_ore": 3, "methane": 9, "ice": 3}
				config["comet_count"] = 1
				config["derelict_count"] = 2
				config["nebula_count"] = 1
			"metal":
				counts = {"iron_ore": 9, "methane": 3, "ice": 2}
				config["comet_count"] = 0
				config["derelict_count"] = 2
				config["nebula_count"] = 0
				config["asteroid_multiplier"] = 1.8
			"mixed":
				counts = {"iron_ore": 4, "methane": 4, "ice": 4}
				config["moon_count"] = 6
				config["comet_count"] = 0
				config["derelict_count"] = 2
				config["nebula_count"] = 1
			"ruin":
				counts = {"iron_ore": 3, "methane": 3, "ice": 3}
				config["comet_count"] = 0
				config["derelict_count"] = 5
				config["nebula_count"] = 2
			"nebula":
				counts = {"iron_ore": 3, "methane": 4, "ice": 5}
				config["comet_count"] = 0
				config["derelict_count"] = 2
				config["nebula_count"] = 4
		config["guaranteed_planets"] = false
	var distance := Vector2(system["position"]).distance_to(Vector2(galaxy_systems[0]["position"]))
	if distance > Tuning.GALAXY_NODE_DISTANCE_FAR:
		config["node_multiplier"] = Tuning.GALAXY_NODE_MULTIPLIER_FAR
	elif distance >= Tuning.GALAXY_NODE_DISTANCE_MID:
		config["node_multiplier"] = Tuning.GALAXY_NODE_MULTIPLIER_MID
	config["planet_counts"] = counts
	if int(config["moon_count"]) < 0:
		config.erase("moon_count")
	return config


func _load_system(system: Dictionary) -> bool:
	var generator := UniverseGeneratorScript.new()
	var result: Dictionary = generator.generate(int(system["seed"]), system["config"])
	if result.is_empty():
		push_error("Failed to generate star system %s" % String(system["id"]))
		return false
	bodies = result["bodies"]
	planets = result["planets"]
	landable_bodies = result["landable_bodies"]
	ship_start = result["ship_start"]
	system["bodies"] = bodies
	system["planets"] = planets
	system["landable_bodies"] = landable_bodies
	system["ship_start"] = ship_start
	var saved: Dictionary = _saved_body_states.get(String(system["id"]), {})
	for body in bodies:
		if saved.has(body.id):
			var state: Dictionary = saved[body.id]
			body.reward_claimed = bool(state.get("reward_claimed", false))
			body.node_states = state.get("node_states", {}).duplicate(true)
	universe_seed = int(system["seed"])
	return true


func _save_current_system_state() -> void:
	var snapshot: Dictionary = {}
	for body in bodies:
		snapshot[body.id] = {
			"reward_claimed": body.reward_claimed,
			"node_states": body.node_states.duplicate(true),
		}
	_saved_body_states[current_system_id] = snapshot


func get_system_by_id(system_id: String) -> Dictionary:
	for system in galaxy_systems:
		if String(system["id"]) == system_id:
			return system
	return {}


func switch_system(system_id: String) -> bool:
	if system_id == current_system_id:
		return false
	var destination := get_system_by_id(system_id)
	if destination.is_empty():
		return false
	_save_current_system_state()
	if not _load_system(destination):
		return false
	current_system_id = system_id
	story.on_normal_warp_completed(system_id)
	destination["visited"] = true
	current_planet = 0
	return_planet_index = 0
	returning_to_space = false
	player_in_ship = true
	return true


func restart_universe(seed_value: int = Tuning.UNIVERSE_SEED) -> void:
	telemetry_event("restart", {"reason": "restart"})
	if procedural_mode:
		generate_procedural_universe(seed_value)
	else:
		generate_universe(seed_value)
	reset_progress()


func get_body_by_id(body_id: String):
	for body in bodies:
		if body.id == body_id:
			return body
	return null


func get_landable_index(body_id: String) -> int:
	for i in landable_bodies.size():
		if landable_bodies[i].id == body_id:
			return i
	return -1


func reset_progress() -> void:
	if procedural_mode and procedural.used_seed != 0:
		generate_procedural_universe(universe_seed)
	story.reset_progress()
	prologue_seen = false
	earth_launch_pending = false
	drive_ready = false
	drive_upgrade_1 = false
	drive_upgrade_2 = false
	has_signal_amplifier = false
	has_long_scanner = false
	knowledge.reset()
	investigated_landmarks.clear()
	drive_active = false
	distance_from_earth = 0.0
	max_distance_from_earth = 0.0
	landing_count = 0
	mining_count = 0
	craft_count = 0
	high_speed_seconds = 0.0
	high_speed_entries = 0
	nav_gates_cleared = 0
	nav_gates_missed = 0
	rescue_count = 0
	run_elapsed = 0.0
	_milestones.clear()
	_exium_seen = false
	procedural.assisted_mode = assisted_mode
	telemetry.begin_run("run_%d_%d" % [universe_seed, int(Time.get_unix_time_from_system())])
	telemetry_event("run_start", {"assisted": assisted_mode})
	fuel = ShipScript.MAX_FUEL
	hull = ShipScript.MAX_HULL
	oxygen = Tuning.OXYGEN_START
	player_in_ship = true
	current_planet = 0
	last_landing_result = -1
	returning_to_space = false
	return_planet_index = 0
	return_angle = 0.0
	handoff_zoom = 1.0
	handoff_angle = 0.0
	handoff_ship_angle = 0.0
	handoff_contact_screen = Vector2(0.0, 129.6)
	handoff_starfield_focus = Vector2.ZERO
	reset_resource_progress()
	for body in bodies:
		if body.body_type == "derelict":
			body.reward_claimed = false
	oxygen_changed.emit(oxygen)
	stats_changed.emit()


func resource_node_key(planet_id: String, node_index: int) -> String:
	return "%s:%d" % [planet_id, node_index]


func get_resource_count(resource_id: String) -> int:
	return int(resource_counts.get(resource_id, 0))


func gain_resource(resource_id: String, amount: int = 1, source: String = "") -> void:
	if not ResourceCatalogScript.IDS.has(resource_id) or amount <= 0:
		return
	resource_counts[resource_id] = get_resource_count(resource_id) + amount
	if resource_id == ResourceCatalogScript.EXIUM:
		if story.stage == StoryStateScript.Stage.SEARCHING:
			story.on_material_discovered()
		if _mark_milestone("exium_acquired"):
			telemetry_event("exium_acquired", {"amount": amount, "source": source})
	if source == "mining":
		on_mined(resource_id, amount)
	resource_gained.emit(resource_id, amount)
	resource_counts_changed.emit()


func get_resource_node_state(planet_id: String, node_index: int) -> Dictionary:
	var key := resource_node_key(planet_id, node_index)
	if not resource_node_states.has(key):
		resource_node_states[key] = {"remaining": ResourceNodeScript.RESOURCES_PER_NODE}
	var state: Dictionary = resource_node_states[key]
	var body = get_body_by_id(planet_id)
	if body != null:
		body.node_states[node_index] = state
	return state


func set_resource_node_remaining(planet_id: String, node_index: int, remaining: int) -> void:
	var state := get_resource_node_state(planet_id, node_index)
	state["remaining"] = clampi(remaining, 0, ResourceNodeScript.RESOURCES_PER_NODE)


func reset_resource_progress() -> void:
	resource_counts.clear()
	resource_node_states.clear()
	for resource_id in ResourceCatalogScript.IDS:
		resource_counts[resource_id] = 0
	var state_bodies: Array = landable_bodies if not landable_bodies.is_empty() else planets
	for body in state_bodies:
		body.node_states.clear()
		var angles := ResourceNodeScript.generate_angles(body.terrain_seed, body.node_count)
		for i in angles.size():
			var state := {"remaining": ResourceNodeScript.RESOURCES_PER_NODE}
			resource_node_states[resource_node_key(body.id, i)] = state
			body.node_states[i] = state
	resources_reset.emit()
	resource_counts_changed.emit()


func get_stat_value(stat_id: String) -> float:
	match stat_id:
		"oxygen":
			return oxygen
		"fuel":
			return fuel
		"hull":
			return hull
		"drive":
			return 1.0 if drive_ready else 0.0
		"signal_amplifier":
			return 1.0 if has_signal_amplifier else 0.0
		"long_scanner":
			return 1.0 if has_long_scanner else 0.0
		"drive_upgrade_1":
			return 1.0 if drive_upgrade_1 else 0.0
		"drive_upgrade_2":
			return 1.0 if drive_upgrade_2 else 0.0
		_:
			return 0.0


func get_stat_max(stat_id: String) -> float:
	match stat_id:
		"oxygen":
			return Tuning.OXYGEN_MAX
		"fuel":
			return ShipScript.MAX_FUEL
		"hull":
			return ShipScript.MAX_HULL
		"drive":
			return 1.0
		"signal_amplifier":
			return 1.0
		"long_scanner":
			return 1.0
		"drive_upgrade_1":
			return 1.0
		"drive_upgrade_2":
			return 1.0
		_:
			return 0.0


func set_oxygen(value: float) -> void:
	oxygen = clampf(value, 0.0, Tuning.OXYGEN_MAX)
	oxygen_changed.emit(oxygen)


func restore_stat(stat_id: String, amount: float) -> float:
	var before := get_stat_value(stat_id)
	var maximum := get_stat_max(stat_id)
	if maximum <= 0.0:
		return 0.0
	match stat_id:
		"oxygen":
			oxygen = clampf(oxygen + amount, 0.0, maximum)
		"fuel":
			fuel = clampf(fuel + amount, 0.0, maximum)
		"hull":
			hull = clampf(hull + amount, 0.0, maximum)
		_:
			return 0.0
	stats_changed.emit()
	if stat_id == "oxygen":
		oxygen_changed.emit(oxygen)
	return get_stat_value(stat_id) - before


func drain_oxygen(delta: float, active: bool, rate_multiplier: float = 1.0) -> void:
	if not active or delta <= 0.0:
		return
	if oxygen <= 0.0:
		rescue_from_oxygen_depletion()
		return
	oxygen = maxf(oxygen - Tuning.OXYGEN_DRAIN_RATE * delta * maxf(rate_multiplier, 0.0), 0.0)
	oxygen_changed.emit(oxygen)
	if oxygen <= 0.0:
		rescue_from_oxygen_depletion()


func rescue_from_oxygen_depletion() -> void:
	if oxygen > 0.0:
		return
	# M8: 구조는 무료가 아니다. 회차마다 선체 손실이 커지고, 연료도 함께 소모된다.
	rescue_count += 1
	oxygen = Tuning.OXYGEN_EMERGENCY
	for resource_id in ResourceCatalogScript.IDS:
		if resource_id == ResourceCatalogScript.EXIUM:
			continue  # 엑시움은 진행 필수 자원이므로 구조 사고로 사라지지 않는다.
		resource_counts[resource_id] = int(floor(float(get_resource_count(resource_id)) * Tuning.OXYGEN_RESCUE_KEEP_RATIO))
	var hull_cost := Tuning.OXYGEN_RESCUE_HULL_COST * (1.0 + Tuning.OXYGEN_RESCUE_ESCALATION * float(rescue_count - 1))
	hull = maxf(hull - hull_cost, 0.0)
	fuel = maxf(fuel - Tuning.OXYGEN_RESCUE_FUEL_COST, 0.0)
	resource_counts_changed.emit()
	oxygen_changed.emit(oxygen)
	stats_changed.emit()
	telemetry_event("rescue", {"count": rescue_count, "hull_cost": hull_cost})
	rescue_requested.emit()


func can_open_crafting(distance_to_ship: float) -> bool:
	return player_in_ship or distance_to_ship <= Tuning.SHIP_INTERACT_RANGE


## R3: 미발견 레시피는 목록에 노출되지 않는다. 직접 호출되면 "지식 부족"으로 막는다.
func crafting_unavailable_reason(recipe_index: int) -> String:
	if recipe_index < 0 or recipe_index >= KnowledgeScript.RECIPES.size():
		return "제작할 수 없음"
	var recipe: Dictionary = KnowledgeScript.RECIPES[recipe_index]
	if not knowledge.known(String(recipe["id"])):
		return "지식 부족"
	var stat_id := String(recipe["stat"])
	var resource_id := String(recipe["resource_id"])
	var resource_amount := int(recipe["resource_amount"])
	if get_stat_value(stat_id) >= get_stat_max(stat_id) - 0.001:
		# 한 번만 만드는 장비는 "이미 제작됨", 회복 게이지는 "가득 참"으로 구분한다.
		return "이미 제작됨" if is_one_shot_stat(stat_id) else "게이지 가득 참"
	if get_resource_count(resource_id) < resource_amount:
		return "재료 부족"
	return ""


## 반복 생산이 아니라 한 번만 만드는 장비인지.
func is_one_shot_stat(stat_id: String) -> bool:
	return stat_id in ["drive", "signal_amplifier", "long_scanner", "drive_upgrade_1", "drive_upgrade_2"]


func craft_recipe(recipe_index: int) -> Dictionary:
	var reason := crafting_unavailable_reason(recipe_index)
	if not reason.is_empty():
		return {"success": false, "reason": reason}
	var recipe: Dictionary = KnowledgeScript.RECIPES[recipe_index]
	var resource_id := String(recipe["resource_id"])
	var resource_amount := int(recipe["resource_amount"])
	resource_counts[resource_id] = get_resource_count(resource_id) - resource_amount
	var stat_id := String(recipe["stat"])
	var restored := 0.0
	match stat_id:
		"drive":
			drive_ready = true
			if story.stage == StoryStateScript.Stage.SEARCHING:
				story.on_material_discovered()
			story.install_boundary_drive()
			restored = 1.0
			stats_changed.emit()
			telemetry_event("drive_crafted")
		"signal_amplifier":
			has_signal_amplifier = true
			restored = 1.0
			stats_changed.emit()
		"long_scanner":
			has_long_scanner = true
			procedural.set_scanner_bonus(true)
			restored = 1.0
			stats_changed.emit()
		"drive_upgrade_1":
			drive_upgrade_1 = true
			restored = 1.0
			stats_changed.emit()
		"drive_upgrade_2":
			drive_upgrade_2 = true
			restored = 1.0
			stats_changed.emit()
		_:
			restored = restore_stat(stat_id, float(recipe["restore"]))
	on_crafted(recipe_index)
	var feedback := String(recipe["feedback"])
	resource_counts_changed.emit()
	craft_completed.emit(recipe_index, feedback)
	return {"success": true, "feedback": feedback, "restored": restored}


# --- R3 지식·발견 -------------------------------------------------------

## 신호 증폭기 보유 여부. 엑시움 신호 도킹 판정 반경을 넓힌다.
func signal_amplifier_ready() -> bool:
	return has_signal_amplifier


func long_scanner_ready() -> bool:
	return has_long_scanner


## 드라이브 최고 속도. 개량 단계가 더해진다.
func drive_speed_cap() -> float:
	var cap := Tuning.DRIVE_SPEED_CAP
	if drive_upgrade_1:
		cap += Tuning.DRIVE_MK2_SPEED_BONUS
	if drive_upgrade_2:
		cap += Tuning.DRIVE_MK3_SPEED_BONUS
	return cap


func drive_fuel_burn() -> float:
	var burn := Tuning.DRIVE_FUEL_BURN_RATE
	if drive_upgrade_1:
		burn *= Tuning.DRIVE_MK2_FUEL_SCALE
	return burn


## 경계 조향 이상 상쇄 비율 0..1. 개량 II가 절반을 상쇄한다.
func turn_anomaly_relief() -> float:
	return Tuning.DRIVE_MK3_TURN_RELIEF if drive_upgrade_2 else 0.0


## 조각 획득. source_kind: derelict / cluster / signal / landmark.
## 반환: {"recipe_id", "fragment_id", "added"} 또는 빈 사전.
func acquire_fragment(source_kind: String, source_id: String) -> Dictionary:
	var result := knowledge.collect(source_kind, source_id, universe_seed)
	if result.is_empty():
		return result
	if bool(result["added"]):
		var recipe_id := String(result["recipe_id"])
		var entry := KnowledgeScript.recipe(recipe_id)
		telemetry_event("knowledge_fragment", {
			"source": source_kind,
			"source_id": source_id,
			"recipe": recipe_id,
			"known": knowledge.known(recipe_id),
		})
		core_loop_changed.emit()
		if knowledge.known(recipe_id) and not entry.is_empty():
			craft_completed.emit(-1, "지식 해금 · %s" % String(entry["display_name"]))
	return result


func landmark_investigated(key: String) -> bool:
	return investigated_landmarks.has(key)


## 표면 랜드마크 조사. 처음 조사하는 곳이면 지식 조각을 얻는다.
func investigate_landmark(planet_id: String, landmark_index: int) -> Dictionary:
	var key := "%s:%d" % [planet_id, landmark_index]
	if investigated_landmarks.has(key):
		return {"first": false, "fragment": {}}
	investigated_landmarks[key] = true
	var fragment := acquire_fragment(KnowledgeScript.SOURCE_LANDMARK, key)
	return {"first": true, "fragment": fragment}


func knowledge_summary_text() -> String:
	return knowledge.summary_text()


func request_planet_scene() -> void:
	scene_change_requested.emit("planet")


func request_space_scene() -> void:
	scene_change_requested.emit("space")


func _on_scene_change_requested(scene_name: String) -> void:
	if not auto_change_scenes:
		return
	match scene_name:
		"planet":
			get_tree().change_scene_to_file(PLANET_SCENE_PATH)
		"space":
			get_tree().change_scene_to_file(SPACE_SCENE_PATH)


func _setup_input_actions() -> void:
	_add_key_action("move_left", [KEY_A, KEY_LEFT])
	_add_key_action("move_right", [KEY_D, KEY_RIGHT])
	_add_key_action("move_up", [KEY_W, KEY_UP])
	_add_key_action("move_down", [KEY_S, KEY_DOWN])
	_add_key_action("jump", [KEY_SPACE, KEY_W])
	_add_key_action("interact", [KEY_E])
	_add_key_action("mine", [KEY_F])
	_add_key_action("brake", [KEY_SPACE, KEY_SHIFT])
	_add_key_action("craft", [KEY_C])
	_add_key_action("toggle_drive", [KEY_Q])


func _add_key_action(action: StringName, keys: Array) -> void:
	if InputMap.has_action(action):
		InputMap.erase_action(action)
	InputMap.add_action(action, Tuning.INPUT_DEADZONE)
	for key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		InputMap.action_add_event(action, event)
