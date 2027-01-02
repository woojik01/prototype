extends Node

signal scene_change_requested(scene_name: String)
signal resource_gained(resource_id: String, amount: int)
signal resources_reset
signal resource_counts_changed
signal oxygen_changed(value: float)
signal stats_changed
signal rescue_requested
signal craft_completed(recipe_index: int, feedback: String)
signal discovery_logged(category: String, display_name: String)
signal core_loop_changed
signal drive_state_changed(active: bool)
## R12 피해 피드백. 원인 문자열과 실제 감소량을 함께 알린다.
signal hull_damaged(amount: int, cause_id: String)

const ShipScript = preload("res://scripts/ship.gd")
const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")
const ResourceNodeScript = preload("res://scripts/resource_node.gd")
const StoryStateScript = preload("res://scripts/story_state.gd")
const ProceduralUniverseScript = preload("res://scripts/procedural_universe.gd")
const TelemetryScript = preload("res://scripts/telemetry.gd")
const KnowledgeScript = preload("res://scripts/knowledge.gd")
const SaveSystemScript = preload("res://scripts/save_system.gd")
const DiscoveryLogScript = preload("res://scripts/discovery_log.gd")
const EquipmentScript = preload("res://scripts/equipment.gd")
const GameSettingsScript = preload("res://scripts/game_settings.gd")
const DamageReportScript = preload("res://scripts/damage_report.gd")
const FlightHintsScript = preload("res://scripts/flight_hints.gd")
const PlanetDataScript = preload("res://scripts/planet_data.gd")

const SPACE_SCENE_PATH := "res://scenes/space_scene.tscn"
const PLANET_SCENE_PATH := "res://scenes/planet_scene.tscn"
const TITLE_SCENE_PATH := "res://scenes/title.tscn"

var fuel := ShipScript.MAX_FUEL
var hull := ShipScript.MAX_HULL
var oxygen := Tuning.OXYGEN_START
var player_in_ship := true
var current_planet := 0
var last_landing_result := -1
## R12: 마지막 착륙의 피해 원인·량. 표면 장면이 착륙 직후 같은 문구를 그린다.
var last_landing_cause := ""
var last_landing_damage := 0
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
var ship_start := Vector2(1200, 0)
var resource_counts: Dictionary = {}
var resource_node_states: Dictionary = {}
var story = StoryStateScript.new()
var procedural := ProceduralUniverseScript.new()
var prologue_seen := false
## R5: Past(회상) 블록까지 지나갔는지. 프롤로그 본문이 채워지기 전에는 함께 표시된다.
var past_seen := false
var earth_launch_pending := false
var drive_ready := false
var drive_upgrade_1 := false
var drive_upgrade_2 := false
## R3: 지식(해금)과 보유(제작 완료)는 다르다. 재료를 써서 만든 뒤에 효과가 붙는다.
var has_signal_amplifier := false
var has_long_scanner := false
var knowledge = KnowledgeScript.new()
## R12 첫 플레이 안내. 한 번 본 안내는 저장에 남아 다시 나오지 않는다.
var hints = FlightHintsScript.new()
## R10 항해 일지. 실제로 만난 대상만 기록한다.
var discovery = DiscoveryLogScript.new()
## R11 장비 트리. 등급이 효과의 단일 출처다(아래 불리언은 호환용 사본).
var equipment = EquipmentScript.new()
## R3: 조사한 표면 랜드마크("planet_id:index"). 같은 곳을 다시 조사해도 조각이 늘지 않는다.
var investigated_landmarks: Dictionary = {}
## R12: 조사한 얼음 신호("planet_id:index"). 같은 신호의 보상은 한 번만 지급한다.
var ice_signals: Dictionary = {}
## R14: 조사한 지점("planet_id:site:index"). 같은 지점의 보상은 한 번만 지급한다.
var investigated_sites: Dictionary = {}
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
## Near-Miss 누적 기록과 일시적 탐사 스캔 보상. 활성 chain은 우주 씬이 소유한다.
var near_miss_count := 0
var near_miss_best_chain := 0
var near_miss_scan_boost := 0.0
var near_miss_scan_bonus := 0.0
var rescue_count := 0
var run_elapsed := 0.0
## R7 설정. 값 자체는 GameSettings 파일이 보관하고, 여기에는 적용된 결과만 둔다.
var assisted_mode := Tuning.ASSISTED_MODE_DEFAULT
var touch_mode := GameSettingsScript.TOUCH_AUTO
var autosave_enabled := true
## R12 안내 설정. 항로 안내와 조작 안내는 기본으로 켜지고, 숙련 플레이어가 끌 수 있다.
var nav_guide_enabled := true
var hints_enabled := true
var telemetry = TelemetryScript.new()
var _milestones: Dictionary = {}
var _exium_seen := false
var _discovery_cooldown := 0.0
## R12 피해 기록. 최근 피해를 원인·량과 함께 남겨 HUD가 같은 문구를 그린다(저장하지 않는다).
const DAMAGE_LOG_LIMIT := 3
var damage_log: Array = []
var last_damage: Dictionary = {}
## R11 공전 시각. 시각 -> 위치가 순수 함수라 프레임레이트와 무관하고, 저장에도 이 값만 남긴다.
var orbit_time := 0.0
## 시간 배속. 일시정지는 트리 pause가 멈추고, 배속은 이 값이 담당한다.
var orbit_rate := 1.0

var auto_change_scenes := true

# --- R4 저장·이어하기 상태 -------------------------------------------------
var current_slot := 1
var save_enabled := true
var game_started := false
## 현재 플레이 컨텍스트. 씬이 매 프레임 갱신하고, 저장 시 그대로 기록한다.
var current_scene_kind := "space"
var player_position := Vector2.ZERO
var player_heading := 0.0
var player_velocity := Vector2.ZERO
var surface_angle := 0.0
## 복원 요청. 씬이 _ready에서 소비한 뒤 restore_pending을 false로 되돌린다.
var restore_pending := false
var restore_surface_angle := -1.0
var restore_heading := 0.0
var restore_velocity := Vector2.ZERO
var ending_seen := false
## 발견 판정 거리. 항성계는 셀 안쪽에 들어와야, 행성은 가까이 다가가야 기록된다.
const DISCOVERY_SYSTEM_RADIUS := 4500.0
const DISCOVERY_PLANET_RADIUS := 1400.0
const DISCOVERY_CHECK_INTERVAL := 0.25
## 위험한 항로를 통과한 지역마다 하나씩만 남기는 짧은 탐사 단서.
## 기존 랜드마크 카테고리를 재사용해 저장 스키마와 일지 화면을 바꾸지 않는다.
const NEAR_MISS_CLUES := {
	"home": "항해 기록 · 가까운 궤적에서 스캐너의 위상이 잠깐 정렬된다",
	"outer": "항해 기록 · 잔해의 궤적이 같은 방향을 가리킨다",
	"fringe": "항해 기록 · 성운 밖에서 들리던 신호가 여기서 더 선명하다",
	"abyss": "항해 기록 · 항법 잡음 속에 규칙적인 간격이 있다",
	"edge": "항해 기록 · 경계 너머의 좌표가 응답한다",
}
const NEAR_MISS_ZONE_NAMES := {
	"home": "정착권",
	"outer": "외곽",
	"fringe": "성운 경계",
	"abyss": "심우주",
	"edge": "우주 끝",
}
const AUTOSAVE_INTERVAL := 30.0
const AUTOSAVE_DEBOUNCE := 2.0
var _autosave_pending := 0.0
var _autosave_interval := 0.0


func _ready() -> void:
	_setup_input_actions()
	load_settings()
	_setup_debug_flags()
	generate_procedural_universe()
	reset_progress()
	scene_change_requested.connect(_on_scene_change_requested)


func _process(delta: float) -> void:
	run_elapsed += maxf(delta, 0.0)
	_tick_autosave(delta)


func _setup_debug_flags() -> void:
	# 명령줄 플래그는 설정보다 우선한다(테스트·계측 실행용).
	if OS.get_cmdline_args().has(Tuning.ASSISTED_FLAG):
		assisted_mode = true
		procedural.assisted_mode = true
	telemetry.configure(TelemetryScript.requested_from_command_line())
	if assisted_mode:
		print("EDGEWARD M8 ASSISTED=on")
	if telemetry.enabled:
		print("EDGEWARD M8 TELEMETRY=on path=%s" % telemetry.path)


func generate_procedural_universe(seed_value: int = Tuning.UNIVERSE_SEED) -> void:
	orbit_time = 0.0
	procedural.initialize(seed_value)
	universe_seed = procedural.used_seed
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


## 공전과 스트리밍의 시간 진행을 분리한다. 충돌 판정이 같은 프레임의
## 이전/현재 천체 위치를 모두 볼 수 있도록 우주 씬이 먼저 호출한다.
func advance_orbit(delta: float) -> void:
	if delta <= 0.0:
		return
	orbit_time += delta * maxf(orbit_rate, 0.0)
	procedural.set_orbit_time(orbit_time)


## Near-Miss 보상은 자원 대신 일시적인 발견 거리 강화와 지역 탐사 기록이다.
func on_near_miss(event: Dictionary) -> Dictionary:
	near_miss_count += 1
	var chain_value := maxi(int(event.get("chain", 1)), 1)
	near_miss_best_chain = maxi(near_miss_best_chain, chain_value)
	var duration := Tuning.NEAR_MISS_SCAN_BOOST_DURATION + minf(float(chain_value - 1) * Tuning.NEAR_MISS_SCAN_CHAIN_DURATION, Tuning.NEAR_MISS_SCAN_CHAIN_DURATION_MAX)
	var bonus := minf(Tuning.NEAR_MISS_SCAN_BOOST_SCALE + float(chain_value - 1) * Tuning.NEAR_MISS_SCAN_CHAIN_SCALE, Tuning.NEAR_MISS_SCAN_BOOST_SCALE_MAX)
	near_miss_scan_boost = maxf(near_miss_scan_boost, duration)
	near_miss_scan_bonus = maxf(near_miss_scan_bonus, bonus)
	var position: Vector2 = event.get("position", player_position)
	var distance := float(event.get("distance", position.length()))
	var zone := String(event.get("zone", ""))
	if not NEAR_MISS_CLUES.has(zone):
		zone = CosmicField.zone_of(distance)
	var clue := ""
	var key := "near_miss:" + zone
	var zone_name := String(NEAR_MISS_ZONE_NAMES.get(zone, zone))
	var label := "근접 항해 · " + zone_name
	if discovery.record(DiscoveryLogScript.CATEGORY_LANDMARK, key, label, String(NEAR_MISS_CLUES.get(zone, "")), zone, distance):
		clue = String(NEAR_MISS_CLUES.get(zone, ""))
		discovery_logged.emit(DiscoveryLogScript.CATEGORY_LANDMARK, label)
	telemetry_event("near_miss", {
		"body_id": String(event.get("body_id", "")),
		"body_type": String(event.get("body_type", "")),
		"gap": snappedf(float(event.get("gap", 0.0)), 0.1),
		"speed": snappedf(float(event.get("speed", 0.0)), 0.1),
		"chain": chain_value,
		"zone": zone,
	})
	stats_changed.emit()
	core_loop_changed.emit()
	return {"clue": clue, "zone": zone, "label": label, "scan_bonus": near_miss_scan_bonus, "scan_boost": near_miss_scan_boost}


func tick_near_miss_scan(delta: float) -> void:
	if near_miss_scan_boost <= 0.0:
		return
	near_miss_scan_boost = maxf(near_miss_scan_boost - maxf(delta, 0.0), 0.0)
	if near_miss_scan_boost <= 0.0:
		near_miss_scan_bonus = 0.0
		stats_changed.emit()


func near_miss_scan_scale() -> float:
	return 1.0 + near_miss_scan_bonus if near_miss_scan_boost > 0.0 else 1.0


func clear_near_miss_transient() -> void:
	near_miss_scan_boost = 0.0
	near_miss_scan_bonus = 0.0


func update_exploration(player_position: Vector2, direction: Vector2, delta: float, advance_orbit_clock: bool = true) -> Dictionary:
	# 스캔 boost는 탐험 업데이트의 단일 소유자에서만 감소한다.
	tick_near_miss_scan(delta)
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
	# R11: 공전 시각을 진행시킨 뒤 위치를 다시 계산한다. 노드는 다시 만들지 않는다.
	# 우주 씬은 충돌 전 상대 이동 선분을 만들기 위해 advance_orbit_clock=false로 호출한다.
	if advance_orbit_clock:
		advance_orbit(delta)
	elif bool(result.get("changed", false)):
		# 스트리밍이 새 청크·항성계를 만든 경우에도 현재 공전 시각을 적용한다.
		# 그렇지 않으면 새 천체가 한 프레임 동안 초기 위상에 있다가 다음 프레임에
		# 긴 swept 선분으로 튀어 보여 충돌 판정이 불공정해진다.
		procedural.set_orbit_time(orbit_time)
	_sync_procedural_bodies()
	_observe_discoveries(player_position, delta)
	distance_from_earth = player_position.length()
	max_distance_from_earth = maxf(max_distance_from_earth, distance_from_earth)
	story.on_procedural_distance(max_distance_from_earth)
	return result


## R10 발견 기록. 생성된 세계 전체가 아니라 "지금 실제로 만난 것"만 남긴다.
func _observe_discoveries(position: Vector2, delta: float) -> void:
	_discovery_cooldown = maxf(_discovery_cooldown - maxf(delta, 0.0), 0.0)
	if _discovery_cooldown > 0.0:
		return
	_discovery_cooldown = DISCOVERY_CHECK_INTERVAL
	var distance := position.length()
	var reach := discovery_reach_scale()
	for system in procedural.active_systems():
		if position.distance_to(system.center) > DISCOVERY_SYSTEM_RADIUS * reach:
			continue
		if discovery.record_system(system, distance):
			procedural.mark_system_discovered(system.id)
			discovery_logged.emit(DiscoveryLogScript.CATEGORY_SYSTEM, system.display_name)
	for body in procedural.landable_bodies:
		if position.distance_to(body.space_position) > DISCOVERY_PLANET_RADIUS * reach:
			continue
		if discovery.record_planet(body, distance):
			discovery_logged.emit(DiscoveryLogScript.CATEGORY_PLANET, body.display_name)


func complete_prologue() -> void:
	prologue_seen = true
	past_seen = true
	earth_launch_pending = true
	returning_to_space = false
	player_in_ship = true
	player_position = procedural.ship_start
	current_scene_kind = "space"
	telemetry_event("prologue_complete")
	request_autosave("prologue")
	if auto_change_scenes:
		get_tree().change_scene_to_file(SPACE_SCENE_PATH)


## R6: 관문 통과는 엔딩 조건이 아니다. 드라이브를 켜고 우주 끝 거리에 닿으면 넘어간다.
func begin_edge_crossing() -> bool:
	return drive_ready


## 우주 끝 도달 자체를 기존 항해 일지의 한 번뿐인 발견으로 남긴다.
## 긴 대화나 반복 보상을 추가하지 않고, 경계 너머에 대한 짧은 관측 단서만 보존한다.
func record_edge_discovery() -> Dictionary:
	var distance := maxf(distance_from_earth, player_position.length())
	var label := "경계 항법 잔상"
	var detail := "지구 응답이 없는 좌표에서 이전 항적들이 하나의 별자리로 정렬된다. 경계 너머에도 항법 격자가 계속된다."
	var added: bool = discovery.record(DiscoveryLogScript.CATEGORY_LANDMARK, "edge_crossing", label, detail, CosmicField.ZONE_EDGE, distance)
	if added:
		discovery_logged.emit(DiscoveryLogScript.CATEGORY_LANDMARK, label)
	telemetry_event("edge_discovery", {
		"added": added,
		"distance": snappedf(distance, 0.1),
		"near_misses": near_miss_count,
		"near_miss_best_chain": near_miss_best_chain,
	})
	return {"added": added, "label": label, "detail": detail, "distance": distance}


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


## R12: 피해를 원인과 함께 기록하고 HUD에 알린다.
## 선체 수치 자체는 호출부가 이미 적용한 뒤 이 함수를 부른다(감소 로직을 두 곳에 두지 않는다).
func report_hull_damage(cause_id: String, amount: float) -> int:
	var rounded := int(roundf(amount))
	if rounded <= 0:
		return 0
	last_damage = {"cause": cause_id, "amount": rounded, "hull": int(hull), "at": run_elapsed}
	damage_log.append(last_damage)
	while damage_log.size() > DAMAGE_LOG_LIMIT:
		damage_log.pop_front()
	hull_damaged.emit(rounded, cause_id)
	telemetry_event("hull_damage", {"cause": cause_id, "amount": rounded})
	return rounded


func recent_damage() -> Array:
	return damage_log.duplicate()


## R12: 아직 착륙한 적이 없는 첫 비행 구간인지. 출항 보정과 첫 착륙 보정의 조건이다.
## R12: 아직 보지 않은 안내 문구를 돌려준다. 설정에서 끄면 항상 "".
func hint_request(hint_id: String) -> String:
	if not hints_enabled:
		return ""
	return hints.request(hint_id)


func first_flight_assist() -> bool:
	return landing_count == 0 and mining_count == 0


func on_mined(resource_id: String, amount: int = 1) -> void:
	mining_count += amount
	if ResourceCatalogScript.is_rare(resource_id) and discovery.record_resource(resource_id, distance_from_earth):
		discovery_logged.emit(DiscoveryLogScript.CATEGORY_RESOURCE, ResourceCatalogScript.display_name(resource_id))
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
		"near_misses": near_miss_count,
		"near_miss_best_chain": near_miss_best_chain,
		"rescues": rescue_count,
		"resources": resource_counts.duplicate(),
	}


func run_summary_text() -> String:
	var summary := run_summary()
	var seconds := float(summary["elapsed"])
	var time_text := "%d:%02d" % [int(seconds / 60.0), int(seconds) % 60]
	var base := "플레이 %s · 착륙 %d · 채굴 %d · 제작 %d · 고속 항해 %.0f초 · 지구 거리 %d m" % [
		time_text, int(summary["landings"]), int(summary["mined"]), int(summary["crafts"]),
		float(summary["high_speed_seconds"]), int(max_distance_from_earth),
	]
	if int(summary["near_misses"]) > 0:
		base += " · Near-Miss %d(최고 %d)" % [int(summary["near_misses"]), int(summary["near_miss_best_chain"])]
	return base


func _current_planet_id() -> String:
	if current_planet >= 0 and current_planet < landable_bodies.size():
		return String(landable_bodies[current_planet].id)
	return ""


func _mark_milestone(name: String) -> bool:
	if _milestones.has(name):
		return false
	_milestones[name] = true
	return true


func restart_universe(seed_value: int = Tuning.UNIVERSE_SEED) -> void:
	telemetry_event("restart", {"reason": "restart"})
	generate_procedural_universe(seed_value)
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
	if procedural.used_seed != 0:
		generate_procedural_universe(universe_seed)
	story.reset_progress()
	prologue_seen = false
	past_seen = false
	earth_launch_pending = false
	equipment.reset()
	_sync_legacy_flags()
	knowledge.reset()
	hints.reset()
	discovery.reset()
	investigated_landmarks.clear()
	ice_signals.clear()
	investigated_sites.clear()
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
	near_miss_count = 0
	near_miss_best_chain = 0
	near_miss_scan_boost = 0.0
	near_miss_scan_bonus = 0.0
	rescue_count = 0
	run_elapsed = 0.0
	_milestones.clear()
	_exium_seen = false
	damage_log.clear()
	last_damage = {}
	procedural.assisted_mode = assisted_mode
	telemetry.begin_run("run_%d_%d" % [universe_seed, int(Time.get_unix_time_from_system())])
	telemetry_event("run_start", {"assisted": assisted_mode})
	fuel = fuel_max()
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
		# R10: 노드 배치는 표면 데이터에 있다. 새 게임·초기화 시점에 한 번 만든다.
		body.ensure_surface()
		var angles: Array = body.node_angles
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
		"drive_upgrade_3":
			return 1.0 if equipment.level(Equipment.TRACK_DRIVE) >= 4 else 0.0
		"drill":
			return float(equipment.level(Equipment.TRACK_DRILL))
		"scanner":
			return float(equipment.level(Equipment.TRACK_SCANNER))
		"tank":
			return float(equipment.level(Equipment.TRACK_TANK))
		_:
			return 0.0


func get_stat_max(stat_id: String) -> float:
	match stat_id:
		"oxygen":
			return Tuning.OXYGEN_MAX
		"fuel":
			return fuel_max()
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
		"drive_upgrade_3":
			return 1.0
		"drill":
			return float(Equipment.max_level(Equipment.TRACK_DRILL))
		"scanner":
			return float(Equipment.max_level(Equipment.TRACK_SCANNER))
		"tank":
			return float(Equipment.max_level(Equipment.TRACK_TANK))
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
	var hull_cost: float = Tuning.OXYGEN_RESCUE_HULL_COST
	hull = maxf(hull - hull_cost, 0.0)
	fuel = maxf(fuel - Tuning.OXYGEN_RESCUE_FUEL_COST, 0.0)
	resource_counts_changed.emit()
	oxygen_changed.emit(oxygen)
	stats_changed.emit()
	telemetry_event("rescue", {"count": rescue_count, "hull_cost": hull_cost})
	report_hull_damage(DamageReportScript.OXYGEN_RESCUE, hull_cost)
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
	if recipe.has("track"):
		var track := String(recipe["track"])
		var target := int(recipe.get("level", 0))
		if equipment.level(track) >= target:
			return "이미 제작됨"
		var missing := String(recipe["resource_id"])
		if get_resource_count(missing) < int(recipe["resource_amount"]):
			return "재료 부족"
		return ""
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
	return stat_id in ["signal_amplifier", "drive", "long_scanner", "drive_upgrade_1", "drive_upgrade_2", "drive_upgrade_3"]


func craft_recipe(recipe_index: int) -> Dictionary:
	var reason := crafting_unavailable_reason(recipe_index)
	if not reason.is_empty():
		return {"success": false, "reason": reason}
	var recipe: Dictionary = KnowledgeScript.RECIPES[recipe_index]
	var resource_id := String(recipe["resource_id"])
	var resource_amount := int(recipe["resource_amount"])
	resource_counts[resource_id] = get_resource_count(resource_id) - resource_amount
	if recipe.has("track"):
		var track := String(recipe["track"])
		var previous_level := equipment.level(track)
		equipment.upgrade(track, int(recipe.get("level", 0)))
		_sync_legacy_flags()
		if track == Equipment.TRACK_DRIVE:
			telemetry_event("drive_crafted", {"level": equipment.level(track)})
		on_crafted(recipe_index)
		# R12: 제작 피드백은 설명문이 아니라 실제로 바뀐 수치다(표와 UI가 같은 출처).
		var delta := EquipmentScript.delta_text(track, previous_level, equipment.level(track))
		var equipment_feedback := "%s · %s" % [equipment.grade_text(track), delta] if not delta.is_empty() else String(recipe["feedback"])
		resource_counts_changed.emit()
		stats_changed.emit()
		craft_completed.emit(recipe_index, equipment_feedback)
		return {"success": true, "feedback": equipment_feedback, "restored": 1.0}
	var stat_id := String(recipe["stat"])
	var restored := 0.0
	# 등급 레시피는 위에서 처리했으므로 여기 남는 것은 회복형과 신호 증폭기뿐이다.
	match stat_id:
		"signal_amplifier":
			has_signal_amplifier = true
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
	return equipment.level(Equipment.TRACK_SCANNER) >= 2


## 드라이브 최고 속도. 장비 등급표(equipment.gd)가 유일한 출처다.
func drive_speed_cap() -> float:
	return equipment.drive_cap()


func drive_fuel_burn() -> float:
	return Tuning.DRIVE_FUEL_BURN_RATE * equipment.drive_fuel_scale()


## 경계 조향 이상 상쇄 비율 0..1. 드라이브 III부터 절반을 상쇄한다.
func turn_anomaly_relief() -> float:
	return equipment.turn_relief()


## 연료 최대치. 탱크 등급을 따른다.
func fuel_max() -> float:
	return equipment.fuel_max()


## 채굴 유지 시간과 1회 채굴량. 드릴 등급을 따른다.
func mining_hold_duration() -> float:
	return equipment.hold_duration()


func mining_yield() -> int:
	return equipment.yield_per_hold()


## 희귀 자원은 드릴 II부터. 등급이 모자라면 채굴 대상에서 제외한다.
func can_mine_resource(resource_id: String) -> bool:
	return equipment.can_mine(resource_id)


func required_drill_grade(resource_id: String) -> int:
	return equipment.required_drill_grade(resource_id)


## 스캐너 등급에 따른 발견 판정 거리 배율. 기준 거리는 DISCOVERY_SYSTEM_RADIUS/PLANET_RADIUS.
func discovery_reach_scale() -> float:
	return equipment.discovery_reach_scale() * near_miss_scan_scale()


func equipment_summary_text() -> String:
	return equipment.summary_text()


## 불리언 플래그는 저장·기존 코드 호환용 사본이다. 등급에서 파생해 갱신한다.
func _sync_legacy_flags() -> void:
	var drive_level := equipment.level(Equipment.TRACK_DRIVE)
	drive_ready = drive_level >= 1
	drive_upgrade_1 = drive_level >= 2
	drive_upgrade_2 = drive_level >= 3
	has_long_scanner = equipment.level(Equipment.TRACK_SCANNER) >= 2
	procedural.set_scanner_bonus(equipment.scanner_radius_bonus())


## 등급에 맞춰 연료를 최대치로 채운다(탱크 개량 직후).
func refill_fuel_to_max() -> void:
	fuel = fuel_max()
	stats_changed.emit()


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
func investigate_landmark(planet_id: String, landmark_index: int, landmark_kind: String = "") -> Dictionary:
	var key := "%s:%d" % [planet_id, landmark_index]
	if investigated_landmarks.has(key):
		return {"first": false, "fragment": {}}
	investigated_landmarks[key] = true
	var fragment := acquire_fragment(KnowledgeScript.SOURCE_LANDMARK, key)
	var label := Biome.landmark_label(landmark_kind) if not landmark_kind.is_empty() else "랜드마크"
	var planet_name := planet_id
	var planet_index := get_landable_index(planet_id)
	if planet_index >= 0:
		planet_name = String(landable_bodies[planet_index].display_name)
	var signal_reward: Dictionary = {}
	if landmark_kind == PlanetDataScript.ICE_SIGNAL_KIND:
		signal_reward = _ice_signal_reward(key)
	if discovery.record_landmark(key, label, planet_name, distance_from_earth):
		discovery_logged.emit(DiscoveryLogScript.CATEGORY_LANDMARK, label)
	return {"first": true, "fragment": fragment, "ice_signal": signal_reward}


## R12 얼음 행성 고유 발견: 얼음 아래 신호를 조사하면 엑시움과 스캐너 개량 설계가 나온다.
## 같은 신호는 한 번만 보상하고, 이미 조사한 곳은 빈 사전을 돌려준다.
func _ice_signal_reward(key: String) -> Dictionary:
	if ice_signals.has(key):
		return {}
	ice_signals[key] = true
	var exium_amount := 2
	gain_resource(ResourceCatalogScript.EXIUM, exium_amount, "ice_signal")
	var recipe_id := "long_scanner"
	var unlocked := false
	for index in 2:
		if knowledge.add_fragment_for(recipe_id, "ice_signal:%s:%d" % [key, index]):
			unlocked = knowledge.known(recipe_id)
	var entry := KnowledgeScript.recipe(recipe_id)
	telemetry_event("ice_signal_investigated", {"key": key, "exium": exium_amount, "known": unlocked})
	return {
		"exium": exium_amount,
		"recipe_id": recipe_id,
		"recipe_name": String(entry.get("display_name", recipe_id)),
		"known": unlocked,
	}


## R14 표면 조사 지점. 종류마다 보상이 다르고, 같은 지점은 한 번만 보상한다.
func site_investigated(site_id: String) -> bool:
	return investigated_sites.has(site_id)


func investigate_site(planet_id: String, site_index: int, site_kind: String, biome_resource: String) -> Dictionary:
	var key := "%s:site:%d" % [planet_id, site_index]
	var reward := SiteCatalog.reward(site_kind, biome_resource)
	if investigated_sites.has(key):
		return {"first": false, "label": String(reward["label"])}
	investigated_sites[key] = true
	var planet_name := planet_id
	var planet_index := get_landable_index(planet_id)
	if planet_index >= 0:
		planet_name = String(landable_bodies[planet_index].display_name)
	# 자원 보상
	var resources: Dictionary = reward["resources"]
	for resource_id in resources:
		gain_resource(String(resource_id), int(resources[resource_id]), "site")
	# 엑시움
	if int(reward["exium"]) > 0:
		gain_resource(ResourceCatalogScript.EXIUM, int(reward["exium"]), "site")
	# 연료
	if float(reward["fuel"]) > 0.0:
		fuel = clampf(fuel + float(reward["fuel"]), 0.0, fuel_max())
		stats_changed.emit()
	# 지식 조각
	for i in int(reward["fragments"]):
		acquire_fragment(KnowledgeScript.SOURCE_LANDMARK, "%s:frag%d" % [key, i])
	# 탐사 스캔 증폭(우주로 돌아가면 발견 거리가 실제로 넓어진다)
	if float(reward["scan"]) > 0.0:
		near_miss_scan_boost = maxf(near_miss_scan_boost, float(reward["scan"]))
		near_miss_scan_bonus = maxf(near_miss_scan_bonus, Tuning.NEAR_MISS_SCAN_BOOST_SCALE)
	if discovery.record_landmark(key, String(reward["label"]), planet_name, distance_from_earth):
		discovery_logged.emit(DiscoveryLogScript.CATEGORY_LANDMARK, String(reward["label"]))
	telemetry_event("site_investigated", {
		"planet": planet_id, "kind": site_kind, "index": site_index,
	})
	core_loop_changed.emit()
	return {
		"first": true,
		"label": String(reward["label"]),
		"detail": String(reward["detail"]),
		"text": SiteCatalog.reward_text(reward),
		"reveals": bool(reward["reveals"]),
	}


## 일지 요약. 타이틀·일시정지가 같은 문구를 쓴다.
func discovery_summary_text() -> String:
	return "항해 일지 · %d건" % discovery.total_count()


func knowledge_summary_text() -> String:
	return knowledge.summary_text()


# --- R4 저장·이어하기 -----------------------------------------------------

func start_new_game(slot: int, seed_value: int = Tuning.UNIVERSE_SEED) -> void:
	current_slot = clampi(slot, 1, SaveSystemScript.SLOT_COUNT)
	generate_procedural_universe(seed_value)
	reset_progress()
	game_started = true
	restore_pending = false
	current_scene_kind = "space"
	player_position = procedural.ship_start
	player_heading = 0.0
	player_velocity = Vector2.ZERO
	surface_angle = 0.0
	save_now("new_game")


func continue_from_slot(slot: int) -> bool:
	var data := SaveSystemScript.read_slot(slot)
	if data.is_empty():
		return false
	current_slot = clampi(slot, 1, SaveSystemScript.SLOT_COUNT)
	if not restore_from(data):
		return false
	game_started = true
	return true


func slot_summary(slot: int) -> Dictionary:
	return SaveSystemScript.slot_summary(slot)


func has_any_save() -> bool:
	return SaveSystemScript.has_any_slot()


func delete_slot(slot: int) -> void:
	SaveSystemScript.delete_slot(slot)


## 현재 상태를 저장 스키마로 만든다(기획서 6.2).
func inventory_snapshot() -> Dictionary:
	var out := {}
	for resource_id in ResourceCatalogScript.IDS:
		out[resource_id] = get_resource_count(resource_id)
	return out


func snapshot() -> Dictionary:
	var scene_data := {
		"kind": current_scene_kind,
		"planet_id": "",
		"ship_position": [player_position.x, player_position.y],
		"ship_heading": player_heading,
		"ship_velocity": [snappedf(player_velocity.x, 0.1), snappedf(player_velocity.y, 0.1)],
		"surface_angle": surface_angle,
	}
	if current_scene_kind == "planet" and current_planet >= 0 and current_planet < landable_bodies.size():
		scene_data["planet_id"] = String(landable_bodies[current_planet].id)
		scene_data["surface_angle"] = surface_angle
	# R10: 가득 찬 노드는 저장하지 않는다. 기본값으로 다시 만들 수 있어 슬롯이 작아진다.
	var nodes := {}
	for key in resource_node_states:
		var remaining := int(resource_node_states[key].get("remaining", ResourceNodeScript.RESOURCES_PER_NODE))
		if remaining >= ResourceNodeScript.RESOURCES_PER_NODE:
			continue
		nodes[String(key)] = remaining
	var claimed := procedural.claimed_state()
	var landmarks: Array = []
	for key in investigated_landmarks:
		landmarks.append(String(key))
	return {
		"saved_at_unix": int(Time.get_unix_time_from_system()),
		"play_seconds": snappedf(run_elapsed, 0.01),
		"world": {"seed": universe_seed, "orbit_time": snappedf(orbit_time, 0.01)},
		"scene": scene_data,
		"stats": {
			"fuel": snappedf(fuel, 0.1),
			"hull": snappedf(hull, 0.1),
			"oxygen": snappedf(oxygen, 0.1),
		},
		"inventory": inventory_snapshot(),
		"knowledge": {
			"recipes": knowledge.to_dict()["recipes"],
			"landmarks_investigated": landmarks,
		},
		"progress": {
			"drive_ready": drive_ready,
			"drive_level": (2 if drive_upgrade_2 else 1 if drive_upgrade_1 else 0) + (1 if drive_ready else 0),
			"drive_upgrade_1": drive_upgrade_1,
			"drive_upgrade_2": drive_upgrade_2,
			"has_signal_amplifier": has_signal_amplifier,
			"has_long_scanner": has_long_scanner,
			"distance_from_earth": int(distance_from_earth),
			"max_distance_from_earth": int(max_distance_from_earth),
			"knowledge_known": knowledge.known_count(),
			"knowledge_total": knowledge.total_count(),
			"sites": investigated_sites.keys(),
			"landing_count": landing_count,
			"mining_count": mining_count,
			"craft_count": craft_count,
			"near_miss_count": near_miss_count,
			"near_miss_best_chain": near_miss_best_chain,
			"equipment": equipment.to_dict(),
		},
		"bodies": {"claimed": claimed, "nodes": nodes},
		"flags": {
			"prologue_seen": prologue_seen,
			"past_seen": past_seen,
			"ending_seen": ending_seen,
			"hints_seen": hints.to_list(),
			"ice_signals": ice_signals.keys(),
		},
		# R10 v2: 발견한 항성계와 항해 일지. 설계도는 시드로 재현되므로 넣지 않는다.
		"systems": procedural.systems_state(),
		"discovery": discovery.to_dict(),
	}


## 저장 스키마를 실제 상태로 되돌린다. 순서를 지켜야 상태가 깨지지 않는다.
func restore_from(data: Dictionary) -> bool:
	if data.is_empty():
		return false
	if int(data.get("version", 0)) > SaveSystemScript.VERSION:
		return false

	# 1) 월드
	var world: Dictionary = data.get("world", {})
	var seed_value := int(world.get("seed", Tuning.UNIVERSE_SEED))
	generate_procedural_universe(seed_value)
	# R11: 저장된 공전 시각으로 천체를 같은 자리에 되돌린다(v1 저장에는 없으므로 0).
	orbit_time = maxf(float(world.get("orbit_time", 0.0)), 0.0)
	procedural.set_orbit_time(orbit_time)

	# 2) 상태 기본값 정리(지식·수집 상태를 지우지 않도록 reset_progress를 쓰지 않는다)
	# 일시 Near-Miss 보상과 활성 chain은 복원하지 않고 새 항해 구간으로 시작한다.
	near_miss_scan_boost = 0.0
	near_miss_scan_bonus = 0.0
	story.reset_progress()
	earth_launch_pending = false
	drive_active = false
	returning_to_space = false
	_milestones.clear()
	_exium_seen = false
	prologue_seen = bool(data.get("flags", {}).get("prologue_seen", true))
	past_seen = bool(data.get("flags", {}).get("past_seen", prologue_seen))
	ending_seen = bool(data.get("flags", {}).get("ending_seen", false))
	# R12: 본 안내를 되살린다. 예전 저장에는 없으므로 빈 목록(처음부터 다시 안내)이다.
	hints.from_list(data.get("flags", {}).get("hints_seen", []))
	# R12: 조사한 얼음 신호. 예전 저장에는 없으므로 빈 상태다.
	ice_signals.clear()
	for key in data.get("flags", {}).get("ice_signals", []):
		ice_signals[String(key)] = true
	# R12: 복귀 직후 지난 착륙 안내가 다시 뜨지 않게 비운다(표면 장면이 새로 채운다).
	last_landing_cause = ""
	last_landing_damage = 0

	# 3) 수치·인벤토리
	var stats: Dictionary = data.get("stats", {})
	# 탱크 개량으로 최대치가 커질 수 있으므로 장비 복원 뒤에 다시 조인다(아래 5b).
	fuel = clampf(float(stats.get("fuel", ShipScript.MAX_FUEL)), 0.0, Equipment.TANK_MAX_FUEL[Equipment.TANK_MAX_FUEL.size() - 1])
	hull = clampf(float(stats.get("hull", ShipScript.MAX_HULL)), 0.0, ShipScript.MAX_HULL)
	oxygen = clampf(float(stats.get("oxygen", Tuning.OXYGEN_START)), 0.0, Tuning.OXYGEN_MAX)
	var inventory: Dictionary = data.get("inventory", {})
	resource_counts.clear()
	for resource_id in ResourceCatalogScript.IDS:
		resource_counts[resource_id] = int(inventory.get(resource_id, 0))

	# 4) 지식
	var knowledge_data: Dictionary = data.get("knowledge", {})
	knowledge.from_dict({"recipes": knowledge_data.get("recipes", {})})
	investigated_landmarks.clear()
	for key in knowledge_data.get("landmarks_investigated", []):
		investigated_landmarks[String(key)] = true

	# 4b) R14 조사 지점. v3 이전 저장에는 없으므로 빈 상태로 시작한다.
	var progress_sites: Dictionary = data.get("progress", {})
	investigated_sites.clear()
	for key in progress_sites.get("sites", []):
		investigated_sites[String(key)] = true

	var progress: Dictionary = data.get("progress", {})
	# 5b) R11 장비 등급. v1·v2 저장에는 없으므로 그때의 불리언 플래그를 등급으로 흡수한다.
	var equipment_data = progress.get("equipment", {})
	if typeof(equipment_data) == TYPE_DICTIONARY and not (equipment_data as Dictionary).is_empty():
		equipment.from_dict(equipment_data)
	else:
		equipment.migrate_from_flags(
			bool(progress.get("drive_ready", false)),
			bool(progress.get("drive_upgrade_1", false)),
			bool(progress.get("drive_upgrade_2", false)),
			bool(progress.get("has_long_scanner", false)),
			bool(progress.get("has_signal_amplifier", false))
		)
	has_signal_amplifier = bool(progress.get("has_signal_amplifier", false)) or equipment.level(Equipment.TRACK_SCANNER) >= 2
	_sync_legacy_flags()
	has_signal_amplifier = bool(progress.get("has_signal_amplifier", false)) or has_signal_amplifier
	fuel = clampf(fuel, 0.0, fuel_max())
	distance_from_earth = float(progress.get("distance_from_earth", 0.0))
	max_distance_from_earth = float(progress.get("max_distance_from_earth", distance_from_earth))
	landing_count = int(progress.get("landing_count", 0))
	mining_count = int(progress.get("mining_count", 0))
	craft_count = int(progress.get("craft_count", 0))
	near_miss_count = int(progress.get("near_miss_count", 0))
	near_miss_best_chain = int(progress.get("near_miss_best_chain", 0))
	run_elapsed = float(data.get("play_seconds", 0.0))

	# 5) 천체 상태. 활성 청크와 아직 생성되지 않은 청크 모두에 적용한다.
	var bodies_data: Dictionary = data.get("bodies", {})
	resource_node_states.clear()
	var nodes: Dictionary = bodies_data.get("nodes", {})
	for key in nodes:
		resource_node_states[String(key)] = {"remaining": int(nodes[key])}
	var claimed: Dictionary = bodies_data.get("claimed", {})
	procedural.apply_claimed_state(claimed)
	for body in bodies:
		if bool(claimed.get(body.id, false)):
			body.reward_claimed = true
	# R10: 저장된 노드 기록이 있는 행성만 표면 데이터를 만든다(로드 히치 방지).
	for key in resource_node_states.keys():
		var planet_id := String(key).get_slice(":", 0)
		var index := get_landable_index(planet_id)
		if index < 0:
			continue
		var body = landable_bodies[index]
		body.ensure_surface()
		var node_index := int(String(key).get_slice(":", 1))
		if node_index >= 0 and node_index < body.node_count:
			body.node_states[node_index] = resource_node_states[key]

	# 6) R10 항성계·항해 일지. v1 저장에는 이 절이 없거나 비어 있다.
	var discovery_data: Dictionary = data.get("discovery", {})
	discovery.from_dict(discovery_data)
	var systems_data: Dictionary = data.get("systems", {})
	procedural.apply_systems_state(systems_data)

	# 7) 장면 배치
	var scene_data: Dictionary = data.get("scene", {})
	current_scene_kind = String(scene_data.get("kind", "space"))
	var position_data: Array = scene_data.get("ship_position", [0.0, 0.0])
	player_position = Vector2(float(position_data[0]), float(position_data[1])) if position_data.size() >= 2 else Vector2.ZERO
	player_heading = float(scene_data.get("ship_heading", 0.0))
	surface_angle = float(scene_data.get("surface_angle", 0.0))
	var velocity_data: Array = scene_data.get("ship_velocity", [0.0, 0.0])
	restore_velocity = Vector2(float(velocity_data[0]), float(velocity_data[1])) if velocity_data.size() >= 2 else Vector2.ZERO
	player_velocity = restore_velocity
	restore_heading = player_heading
	restore_surface_angle = -1.0
	restore_pending = true
	if current_scene_kind == "planet":
		var planet_id := String(scene_data.get("planet_id", ""))
		var index := get_landable_index(planet_id)
		if index < 0:
			index = 0
		current_planet = index
		returning_to_space = true
		return_planet_index = index
		return_angle = surface_angle
		restore_surface_angle = surface_angle
		player_in_ship = false
	else:
		current_planet = 0
		returning_to_space = false
		earth_launch_pending = false
		# 프롤로그 직후처럼 아직 위치가 기록되지 않은 저장은 시작 지점을 그대로 쓴다.
		if player_position.length() < 1.0:
			player_position = procedural.ship_start
		ship_start = player_position
		player_in_ship = true
	resource_hud_needs_sync()
	return true


## 씬들이 화면을 다시 그리도록 알린다(값 자체는 씬이 읽는다).
func resource_hud_needs_sync() -> void:
	resource_counts_changed.emit()
	stats_changed.emit()
	oxygen_changed.emit(oxygen)


func save_now(reason: String = "") -> bool:
	if not save_enabled or not game_started:
		return false
	if hull <= 0.0:
		return false
	var ok := SaveSystemScript.write_slot(current_slot, snapshot())
	_autosave_pending = 0.0
	telemetry_event("save", {"slot": current_slot, "reason": reason, "ok": ok})
	return ok


## R8: 선체가 0이 되면 게임 오버 화면 대신 마지막 기록 지점에서 다시 시작한다.
## 저장이 없으면 현장 수리로 이어서 플레이한다.
func recover_from_wreck() -> bool:
	if not continue_from_slot(current_slot):
		emergency_repair()
		return false
	if hull <= 0.0:
		hull = Tuning.WRECK_REPAIR_HULL
	if auto_change_scenes:
		get_tree().change_scene_to_file(PLANET_SCENE_PATH if current_scene_kind == "planet" else SPACE_SCENE_PATH)
	return true


func emergency_repair() -> void:
	hull = Tuning.WRECK_REPAIR_HULL
	fuel = maxf(fuel, Tuning.WRECK_REPAIR_FUEL)
	oxygen = maxf(oxygen, Tuning.OXYGEN_EMERGENCY)
	stats_changed.emit()
	resource_hud_needs_sync()


## 자동 저장 요청. 실제 쓰기는 디바운스 뒤에 한 번만 일어난다.
func request_autosave(reason: String = "") -> void:
	if not save_enabled or not game_started or not autosave_enabled:
		return
	_autosave_pending = AUTOSAVE_DEBOUNCE
	_pending_reason = reason


var _pending_reason := ""


func _tick_autosave(delta: float) -> void:
	if not save_enabled or not game_started or not autosave_enabled:
		return
	if _autosave_pending > 0.0:
		_autosave_pending = maxf(_autosave_pending - delta, 0.0)
		if _autosave_pending <= 0.0:
			save_now(_pending_reason)
			_pending_reason = ""
			_autosave_interval = 0.0
			return
	_autosave_interval += delta
	if _autosave_interval >= AUTOSAVE_INTERVAL:
		_autosave_interval = 0.0
		save_now("interval")


# --- R7 설정 ----------------------------------------------------------------

func load_settings() -> void:
	apply_settings(GameSettingsScript.read_file())


func settings_snapshot() -> Dictionary:
	return {
		"version": GameSettingsScript.VERSION,
		"assisted_mode": assisted_mode,
		"touch_mode": touch_mode,
		"autosave": autosave_enabled,
		"nav_guide": nav_guide_enabled,
		"hints": hints_enabled,
	}


func apply_settings(data: Dictionary) -> void:
	var settings := GameSettingsScript.normalize(data)
	assisted_mode = bool(settings["assisted_mode"])
	procedural.assisted_mode = assisted_mode
	touch_mode = String(settings["touch_mode"])
	autosave_enabled = bool(settings["autosave"])
	nav_guide_enabled = bool(settings["nav_guide"])
	hints_enabled = bool(settings["hints"])


func save_settings() -> bool:
	return GameSettingsScript.write_file(settings_snapshot())


func reset_settings() -> void:
	apply_settings(GameSettingsScript.defaults())
	save_settings()


## 터치 조작을 강제로 켜고 끌 수 있다. "auto"면 기기 특성을 따른다.
func touch_input_enabled() -> bool:
	match touch_mode:
		GameSettingsScript.TOUCH_ON:
			return true
		GameSettingsScript.TOUCH_OFF:
			return false
		_:
			return OS.has_feature("mobile")


## 일시정지 메뉴의 "타이틀로". 그 시점의 진행을 저장하고 시작 화면으로 돌아간다.
func return_to_title() -> void:
	save_now("title")
	game_started = false
	get_tree().paused = false
	if auto_change_scenes:
		get_tree().change_scene_to_file(TITLE_SCENE_PATH)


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
	_add_key_action("nav_target", [KEY_T])
	_add_key_action("sprint", [KEY_SHIFT])


func _add_key_action(action: StringName, keys: Array) -> void:
	if InputMap.has_action(action):
		InputMap.erase_action(action)
	InputMap.add_action(action, Tuning.INPUT_DEADZONE)
	for key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		InputMap.action_add_event(action, event)
