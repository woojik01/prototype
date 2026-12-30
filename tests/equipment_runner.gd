extends SceneTree

## R11 장비 트리 검증.
##
## 1) 등급표가 단조롭다(탐험만 넓히고, 소모·위험을 늘리지 않는다)
## 2) 등급 레시피를 제작하면 등급이 오르고, 최대 등급·중복 제작은 막힌다
## 3) 등급이 실제 효과(채굴·스캐너 반경·드라이브 상한/연료·탱크 용량)로 이어진다
## 4) 희귀 자원은 드릴 II부터. 채굴 컨트롤러가 막힌 노드를 안내한다
## 5) 저장 v3 왕복과 v1·v2(등급 없음) 마이그레이션이 진행을 잃지 않는다
## 6) 제작 패널이 카테고리 표기를 유지하고 19종 카드를 만든다

const KnowledgeScript = preload("res://scripts/knowledge.gd")
const ResourceNodeScript = preload("res://scripts/resource_node.gd")
const MiningControllerScript = preload("res://scripts/mining_controller.gd")
const ShipScript = preload("res://scripts/ship.gd")
const SaveSystemScript = preload("res://scripts/save_system.gd")
const DiscoveryLogScript = preload("res://scripts/discovery_log.gd")

const TEST_SEED := 4242
const TEST_SLOT := 2

var _failures: Array[String] = []
var _gs: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node("GameState")
	_gs.auto_change_scenes = false
	_test_table()
	_test_craft_tree()
	_test_effects_wired()
	_test_rare_gate()
	_test_discovery_reach()
	_test_mining_gate()
	_test_fuel_capacity()
	_test_save_roundtrip()
	_test_legacy_saves()
	await _test_panel()
	_save_cleanup()
	if _failures.is_empty():
		print("R11 equipment tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _fresh() -> void:
	_gs.generate_procedural_universe(TEST_SEED)
	_gs.reset_progress()


func _learn(recipe_id: String) -> void:
	var entry := KnowledgeScript.recipe(recipe_id)
	for index in int(entry.get("fragments", 0)):
		_gs.knowledge.add_fragment_for(recipe_id, "%s:%d" % [recipe_id, index])


func _unlock_all() -> void:
	for entry in KnowledgeScript.RECIPES:
		_learn(String(entry["id"]))


# ------------------------------------------------------------------ 1) 등급표
func _test_table() -> void:
	_check(Equipment.TRACKS.size() == 4, "장비 트리는 4종이다 (%d)" % Equipment.TRACKS.size())
	var hold_prev := 99.0
	var yield_prev := 0
	var cap_prev := 0.0
	var fuel_prev := 0.0
	var radius_prev := -1
	var probe = Equipment.new()
	for level in range(1, Equipment.max_level(Equipment.TRACK_DRILL) + 1):
		probe.set_level(Equipment.TRACK_DRILL, level)
		var hold: float = probe.hold_duration()
		var yield_now: int = probe.yield_per_hold()
		_check(hold < hold_prev, "드릴 %d등급 채굴 시간이 줄어든다 (%.2fs)" % [level, hold])
		_check(yield_now >= yield_prev, "드릴 %d등급 1회 채굴량은 줄지 않는다 (%d)" % [level, yield_now])
		hold_prev = hold
		yield_prev = yield_now
	var reach_prev := 0.0
	for level in range(1, Equipment.max_level(Equipment.TRACK_SCANNER) + 1):
		probe.set_level(Equipment.TRACK_SCANNER, level)
		var bonus: int = probe.scanner_radius_bonus()
		_check(bonus >= radius_prev, "스캐너 %d등급 활성 반경은 줄지 않는다 (+%d)" % [level, bonus])
		radius_prev = bonus
		_check(probe.discovery_reach_scale() >= reach_prev, "스캐너 %d등급 발견 거리는 줄지 않는다 (x%.1f)" % [level, probe.discovery_reach_scale()])
		reach_prev = probe.discovery_reach_scale()
	_check(radius_prev <= Tuning.SCANNER_ACTIVE_RADIUS_BONUS, "활성 반경 보너스는 상한(5x5) 안이다 (+%d)" % radius_prev)
	_check(is_equal_approx(reach_prev, 2.0), "스캐너 최대 등급 발견 거리는 2배다 (x%.1f)" % reach_prev)
	for level in range(1, Equipment.max_level(Equipment.TRACK_DRIVE) + 1):
		probe.set_level(Equipment.TRACK_DRIVE, level)
		var cap: float = probe.drive_cap()
		_check(cap >= cap_prev, "드라이브 %d등급 최고 속도는 줄지 않는다 (%.0f)" % [level, cap])
		_check(probe.drive_fuel_scale() <= 1.0, "드라이브 %d등급 연료 계수는 1 이하다" % level)
		cap_prev = cap
	for level in range(1, Equipment.max_level(Equipment.TRACK_TANK) + 1):
		probe.set_level(Equipment.TRACK_TANK, level)
		var fuel_max: float = probe.fuel_max()
		_check(fuel_max >= fuel_prev, "탱크 %d등급 연료 최대치는 줄지 않는다 (%.0f)" % [level, fuel_max])
		fuel_prev = fuel_max
	_check(is_equal_approx(fuel_prev, 180.0), "탱크 최대 등급 연료는 180이다 (%.0f)" % fuel_prev)
	_check(is_equal_approx(cap_prev, 7300.0), "드라이브 최대 등급 속도는 7,300이다 (%.0f)" % cap_prev)
	_check(Equipment.grade_name(Equipment.TRACK_DRILL, 3) == "드릴 III", "등급 표기 규칙 (%s)" % Equipment.grade_name(Equipment.TRACK_DRILL, 3))
	_check(is_equal_approx(probe.drive_fuel_scale(), Equipment.DRIVE_FUEL_SCALE[Equipment.MAX_LEVEL[Equipment.TRACK_DRIVE]]), "연료 계수는 최대 등급에서 가장 낮다")


# ------------------------------------------------------------- 2) 제작·등급
func _test_craft_tree() -> void:
	_fresh()
	_unlock_all()
	_gs.gain_resource("iron_ore", 40)
	_gs.gain_resource("silicate", 40)
	_gs.gain_resource("crystal", 40)
	_gs.gain_resource("exium", 40)

	_check(_gs.equipment.level(Equipment.TRACK_DRILL) == 1, "드릴은 I에서 시작한다")
	var drill2 := KnowledgeScript.index_of("drill_2")
	_check(_gs.crafting_unavailable_reason(drill2) == "", "드릴 II는 기본 지식이라 바로 제작 가능하다")
	_check(bool(_gs.craft_recipe(drill2)["success"]), "드릴 II 제작 성공")
	_check(_gs.equipment.level(Equipment.TRACK_DRILL) == 2, "드릴이 II가 된다 (%d)" % _gs.equipment.level(Equipment.TRACK_DRILL))
	_check(_gs.crafting_unavailable_reason(drill2) == "이미 제작됨", "같은 등급을 다시 만들 수 없다")
	_check(not bool(_gs.craft_recipe(drill2)["success"]), "중복 제작은 실패한다")
	_check(_gs.get_resource_count("iron_ore") == 37, "실패한 제작은 재료를 쓰지 않는다 (%d)" % _gs.get_resource_count("iron_ore"))

	_check(bool(_gs.craft_recipe(KnowledgeScript.index_of("drill_3"))["success"]), "드릴 III 제작")
	_check(bool(_gs.craft_recipe(KnowledgeScript.index_of("drill_4"))["success"]), "드릴 IV 제작")
	_check(_gs.equipment.level(Equipment.TRACK_DRILL) == 4, "드릴 최대 등급은 IV다")
	_check(_gs.crafting_unavailable_reason(KnowledgeScript.index_of("drill_4")) == "이미 제작됨", "최대 등급에서는 더 만들 수 없다")

	_check(bool(_gs.craft_recipe(KnowledgeScript.index_of("long_scanner"))["success"]), "장거리 스캐너 제작")
	_check(_gs.equipment.level(Equipment.TRACK_SCANNER) == 2, "스캐너가 II가 된다")
	_check(_gs.long_scanner_ready(), "스캐너 II는 기존 long_scanner_ready와 호환된다")
	_check(bool(_gs.craft_recipe(KnowledgeScript.index_of("scanner_3"))["success"]), "스캐너 III 제작")
	_check(bool(_gs.craft_recipe(KnowledgeScript.index_of("scanner_4"))["success"]), "스캐너 IV 제작")
	_check(_gs.procedural.active_radius_value() == 1 + Equipment.SCANNER_RADIUS_BONUS[4], "스캐너 IV 반경은 %d" % (1 + Equipment.SCANNER_RADIUS_BONUS[4]))
	_check(is_equal_approx(_gs.discovery_reach_scale(), 2.0), "스캐너 IV는 두 배 멀리서 발견한다")

	_check(_gs.equipment.level(Equipment.TRACK_DRIVE) == 0, "드라이브는 없음에서 시작한다")
	_check(not _gs.drive_ready, "드라이브 없이는 drive_ready가 아니다")
	for recipe_id in ["drive_mk1", "drive_mk2", "drive_mk3", "drive_mk4"]:
		_check(bool(_gs.craft_recipe(KnowledgeScript.index_of(recipe_id))["success"]), "%s 제작" % recipe_id)
	_check(_gs.equipment.level(Equipment.TRACK_DRIVE) == 4, "드라이브 최대 등급은 IV다")
	_check(_gs.drive_ready and _gs.drive_upgrade_1 and _gs.drive_upgrade_2, "기존 드라이브 플래그가 등급에서 파생된다")

	_check(bool(_gs.craft_recipe(KnowledgeScript.index_of("tank_2"))["success"]), "탱크 II 제작")
	_check(bool(_gs.craft_recipe(KnowledgeScript.index_of("tank_3"))["success"]), "탱크 III 제작")
	_check(_gs.equipment.level(Equipment.TRACK_TANK) == 3, "탱크 최대 등급은 III다")
	_check(is_equal_approx(_gs.fuel_max(), 180.0), "탱크 III는 연료 최대 180이다 (%.0f)" % _gs.fuel_max())
	_check(is_equal_approx(_gs.get_stat_max("fuel"), 180.0), "연료 게이지 최대치도 180이다")
	_check(int(_gs.get_stat_value("drill")) == 4 and is_equal_approx(_gs.get_stat_max("drill"), 4.0), "드릴 등급이 stat API로 노출된다")


# -------------------------------------------------------------- 3) 효과 연결
func _test_effects_wired() -> void:
	_fresh()
	var base_hold: float = _gs.mining_hold_duration()
	var base_yield: int = _gs.mining_yield()
	_check(is_equal_approx(base_hold, 0.9), "드릴 I 채굴 시간은 0.9초다 (%.2f)" % base_hold)
	_check(base_yield == 1, "드릴 I 1회 채굴량은 1이다")
	_gs.equipment.set_level(Equipment.TRACK_DRILL, 3)
	_check(is_equal_approx(_gs.mining_hold_duration(), 0.5), "드릴 III 채굴 시간은 0.5초다 (%.2f)" % _gs.mining_hold_duration())
	_check(_gs.mining_yield() == 2, "드릴 III 1회 채굴량은 2다")

	_check(_gs.procedural.active_radius_value() == 1, "스캐너 I 활성 반경은 1")
	_check(is_equal_approx(_gs.discovery_reach_scale(), 1.0), "스캐너 I 발견 거리 배율은 1배")
	_gs.equipment.set_level(Equipment.TRACK_SCANNER, 3)
	_gs._sync_legacy_flags()
	_check(_gs.procedural.active_radius_value() == 1 + Equipment.SCANNER_RADIUS_BONUS[3], "스캐너 III도 5x5(반경 2)까지 본다 (%d)" % _gs.procedural.active_radius_value())
	_check(is_equal_approx(_gs.discovery_reach_scale(), 1.5), "스캐너 III 발견 거리는 1.5배")

	_check(is_equal_approx(_gs.drive_speed_cap(), 4500.0), "드라이브 없음/ I 상한은 4,500")
	_gs.equipment.set_level(Equipment.TRACK_DRIVE, 2)
	_check(is_equal_approx(_gs.drive_speed_cap(), 5300.0), "드라이브 II 상한은 5,300")
	_check(is_equal_approx(_gs.drive_fuel_burn(), Tuning.DRIVE_FUEL_BURN_RATE * 0.8), "드라이브 II 연료 소모는 80%")
	_check(is_zero_approx(_gs.turn_anomaly_relief()), "드라이브 II에는 조향 상쇄가 없다")
	_gs.equipment.set_level(Equipment.TRACK_DRIVE, 3)
	_check(is_equal_approx(_gs.drive_speed_cap(), 6500.0), "드라이브 III 상한은 6,500 (R10 개량 II와 동일)")
	_check(is_equal_approx(_gs.turn_anomaly_relief(), 0.5), "드라이브 III는 조향 이상을 절반 상쇄한다")
	_gs.equipment.set_level(Equipment.TRACK_DRIVE, 4)
	_check(is_equal_approx(_gs.drive_speed_cap(), 7300.0), "드라이브 IV 상한은 7,300")
	_check(is_equal_approx(_gs.drive_fuel_burn(), Tuning.DRIVE_FUEL_BURN_RATE * 0.55), "드라이브 IV 연료 소모는 55%")


# ------------------------------------------------------------ 4) 희귀 자원 게이트
func _test_rare_gate() -> void:
	_fresh()
	_check(_gs.can_mine_resource("ice"), "흔한 자원은 드릴 I로도 캔다")
	_check(not _gs.can_mine_resource("crystal"), "수정은 드릴 I로 캘 수 없다")
	_check(not _gs.can_mine_resource("silicate"), "규화물도 드릴 I로는 캘 수 없다")
	_check(_gs.required_drill_grade("crystal") == 2, "수정의 필요 등급은 II다")
	_gs.equipment.set_level(Equipment.TRACK_DRILL, 2)
	_check(_gs.can_mine_resource("crystal"), "드릴 II면 희귀 자원을 캔다")
	_check(_gs.required_drill_grade("ice") == 1, "흔한 자원의 필요 등급은 I이다")


# --------------------------------------------------- 4b) 스캐너 등급 = 발견 거리
func _test_discovery_reach() -> void:
	_fresh()
	_gs.discovery.reset()
	var system: StarSystem = null
	for candidate in _gs.procedural.active_systems():
		system = candidate
		break
	_check(system != null, "발견 거리 측정용 항성계가 있다")
	if system == null:
		return
	var probe_position: Vector2 = system.center + Vector2(8000.0, 0.0)
	_gs.update_exploration(probe_position, Vector2.RIGHT, 1.0)
	_check(not _gs.discovery.has(DiscoveryLogScript.CATEGORY_SYSTEM, system.id), "스캐너 I로는 8,000px 밖 항성계를 기록하지 않는다")
	_gs.equipment.set_level(Equipment.TRACK_SCANNER, 4)
	_gs._sync_legacy_flags()
	_gs.update_exploration(probe_position, Vector2.RIGHT, 1.0)
	_check(_gs.discovery.has(DiscoveryLogScript.CATEGORY_SYSTEM, system.id), "스캐너 IV는 8,000px에서도 항성계를 기록한다")
	_check(_gs.procedural.system_at_position(system.center) != null, "기록 후에도 항성계가 살아 있다")


# --------------------------------------------------------- 5) 채굴 컨트롤러 게이트
func _test_mining_gate() -> void:
	_fresh()
	var planet_data: PlanetData = _gs.planets[1]
	planet_data.ensure_surface()
	var angles: Array = ResourceNodeScript.generate_angles(planet_data.terrain_seed)
	var rare := ResourceNodeScript.new()
	rare.setup(planet_data, 0, angles[0], {"remaining": ResourceNodeScript.RESOURCES_PER_NODE})
	rare.resource_id = "crystal"
	rare.resource_display_name = "수정"
	var common := ResourceNodeScript.new()
	common.setup(planet_data, 1, angles[1], {"remaining": ResourceNodeScript.RESOURCES_PER_NODE})
	common.resource_id = "ice"
	common.resource_display_name = "얼음"
	var astronaut := Astronaut.new()
	astronaut.center = Vector2.ZERO
	astronaut.surface_radius = planet_data.surface_radius
	astronaut.height_query = Callable(planet_data, "height_at")
	astronaut.gravity = Tuning.BASE_GRAVITY * planet_data.gravity_scale
	astronaut.set_polar_state(angles[0])
	root.add_child(astronaut)
	astronaut.position = rare.position + Vector2(8, 0)
	common.position = rare.position + Vector2(120, 0)
	var controller := MiningControllerScript.new()
	root.add_child(controller)
	controller.setup(astronaut, [rare, common])
	controller.set_enabled(true)
	controller.update_mining(0.01, 1.0, 0.0, false, true)
	_check(controller.current_node == common, "드릴 I은 희귀 노드를 건너뛴다")
	_check(controller.blocked_node == rare, "막힌 희귀 노드를 안내 대상으로 남긴다")
	_gs.equipment.set_level(Equipment.TRACK_DRILL, 2)
	controller.refresh_equipment()
	controller.update_mining(0.01, 1.0, 0.0, false, true)
	_check(controller.current_node == rare, "드릴 II면 희귀 노드를 캔다")
	_check(controller.blocked_node == null, "막힌 노드가 없다")
	_check(is_equal_approx(controller.hold_duration, 0.7), "컨트롤러가 드릴 II 시간(0.7초)을 쓴다 (%.2f)" % controller.hold_duration)
	controller.cancel()
	controller.queue_free()
	astronaut.queue_free()
	rare.queue_free()
	common.queue_free()


# ------------------------------------------------------------- 6) 연료 용량
func _test_fuel_capacity() -> void:
	_fresh()
	var ship = ShipScript.new()
	root.add_child(ship)
	_gs.equipment.set_level(Equipment.TRACK_TANK, 3)
	_gs.fuel = 150.0
	ship.fuel = 150.0
	ship.sync_fuel_capacity()
	_check(is_equal_approx(ship.fuel_capacity, 180.0), "탱크 III에서 선박 연료 용량이 180이다 (%.0f)" % ship.fuel_capacity)
	_check(is_equal_approx(ship.fuel, 150.0), "용량 안의 연료는 그대로다")
	_gs.equipment.set_level(Equipment.TRACK_TANK, 1)
	ship.sync_fuel_capacity()
	_check(is_equal_approx(ship.fuel_capacity, 100.0), "탱크 I이면 용량이 100이다")
	_check(is_equal_approx(ship.fuel, 100.0), "용량을 넘는 연료는 최대치로 잘린다 (%.0f)" % ship.fuel)
	ship.queue_free()


# ------------------------------------------------------------- 7) 저장 v3 왕복
func _test_save_roundtrip() -> void:
	_fresh()
	_gs.current_scene_kind = "space"
	_gs.equipment.set_level(Equipment.TRACK_DRILL, 3)
	_gs.equipment.set_level(Equipment.TRACK_SCANNER, 2)
	_gs.equipment.set_level(Equipment.TRACK_DRIVE, 2)
	_gs.equipment.set_level(Equipment.TRACK_TANK, 3)
	_gs._sync_legacy_flags()
	_gs.fuel = 170.0
	var snapshot: Dictionary = _gs.snapshot()
	_check((snapshot["progress"] as Dictionary).has("equipment"), "스냅샷에 장비 등급이 있다")
	var saved: Dictionary = snapshot["progress"]["equipment"]
	_check(int(saved[Equipment.TRACK_DRILL]) == 3, "드릴 등급이 저장된다 (%d)" % int(saved[Equipment.TRACK_DRILL]))
	_check(int(saved[Equipment.TRACK_TANK]) == 3, "탱크 등급이 저장된다")

	_fresh()
	_check(_gs.equipment.level(Equipment.TRACK_DRILL) == 1, "새 게임은 장비 I부터다")
	_check(_gs.restore_from(snapshot), "장비 저장 복원 성공")
	_check(_gs.equipment.level(Equipment.TRACK_DRILL) == 3, "복원 후 드릴 III")
	_check(_gs.equipment.level(Equipment.TRACK_SCANNER) == 2, "복원 후 스캐너 II")
	_check(_gs.equipment.level(Equipment.TRACK_DRIVE) == 2, "복원 후 드라이브 II")
	_check(_gs.equipment.level(Equipment.TRACK_TANK) == 3, "복원 후 탱크 III")
	_check(_gs.drive_ready and _gs.drive_upgrade_1 and not _gs.drive_upgrade_2, "드라이브 플래그가 등급과 일치한다")
	_check(is_equal_approx(_gs.fuel_max(), 180.0), "복원 후 연료 최대치 180")
	_check(absf(_gs.fuel - 170.0) < 0.2, "탱크 III 저장에서 연료 170이 유지된다 (%.1f)" % _gs.fuel)
	_check(_gs.procedural.active_radius_value() == 2, "복원 후 스캐너 반경 보너스가 적용된다 (%d)" % _gs.procedural.active_radius_value())

	# 반복 저장·복원 안정성
	var second: Dictionary = _gs.snapshot()
	_gs.restore_from(second)
	var third: Dictionary = _gs.snapshot()
	_check(str(third["progress"]["equipment"]) == str(second["progress"]["equipment"]), "반복 저장·복원에서 등급이 흔들리지 않는다")
	if SaveSystemScript.has_slot(TEST_SLOT):
		SaveSystemScript.delete_slot(TEST_SLOT)


# ------------------------------------------------- 8) v1·v2(등급 없음) 마이그레이션
func _test_legacy_saves() -> void:
	_fresh()
	# v2: 등급 절이 없고 불리언만 있다 → 등급으로 승격.
	var v2: Dictionary = _gs.snapshot()
	v2["version"] = 2
	(v2["progress"] as Dictionary).erase("equipment")
	v2["progress"]["drive_ready"] = true
	v2["progress"]["drive_upgrade_1"] = true
	v2["progress"]["has_long_scanner"] = true
	v2["progress"]["has_signal_amplifier"] = false
	var migrated: Dictionary = SaveSystemScript._migrate(v2)
	_check(int(migrated.get("version", 0)) == SaveSystemScript.VERSION, "v2 저장이 최신 버전으로 올라간다 (%d)" % int(migrated.get("version", 0)))
	_check(_gs.restore_from(migrated), "v2 저장 복원")
	_check(_gs.equipment.level(Equipment.TRACK_DRIVE) == 2, "v2의 드라이브 개량 I이 등급 II로 이관된다 (%d)" % _gs.equipment.level(Equipment.TRACK_DRIVE))
	_check(_gs.equipment.level(Equipment.TRACK_SCANNER) == 2, "v2의 장거리 스캐너가 등급 II로 이관된다")
	_check(_gs.drive_ready and _gs.drive_upgrade_1, "이관 후에도 제작 진척이 남는다")
	_check(_gs.knowledge.known_count() >= 4, "이관 후 기본 지식이 유지된다")

	# v1: 등급도 일지도 없다 → 플래그에서 등급을 만든다.
	_fresh()
	var v1 := {
		"version": 1,
		"saved_at_unix": 1700000000,
		"play_seconds": 100.0,
		"world": {"seed": TEST_SEED},
		"scene": {"kind": "space", "planet_id": "", "ship_position": [0.0, 0.0], "ship_heading": 0.0},
		"stats": {"fuel": 80.0, "hull": 90.0, "oxygen": 70.0},
		"inventory": {"ice": 2},
		"knowledge": {"recipes": {}, "landmarks_investigated": []},
		"progress": {"drive_ready": true, "drive_upgrade_1": false, "has_long_scanner": false, "has_signal_amplifier": true},
		"bodies": {"claimed": {}, "nodes": {}},
		"flags": {"prologue_seen": true, "past_seen": true},
	}
	var v1_migrated: Dictionary = SaveSystemScript._migrate(v1)
	_check(_gs.restore_from(v1_migrated), "v1 저장 복원")
	_check(_gs.equipment.level(Equipment.TRACK_DRIVE) == 1, "v1의 드라이브 제작이 등급 I이 된다 (%d)" % _gs.equipment.level(Equipment.TRACK_DRIVE))
	_check(_gs.equipment.level(Equipment.TRACK_SCANNER) == 2, "v1의 신호 증폭기가 스캐너 II로 흡수된다 (%d)" % _gs.equipment.level(Equipment.TRACK_SCANNER))
	_check(_gs.signal_amplifier_ready(), "v1의 신호 증폭기 효과가 유지된다")
	_check(_gs.drive_ready, "v1의 드라이브 진척이 유지된다")


func _save_cleanup() -> void:
	_gs.equipment.reset()
	_gs._sync_legacy_flags()


# ------------------------------------------------------------------ 9) UI
func _test_panel() -> void:
	_fresh()
	_unlock_all()
	_gs.player_in_ship = true
	var panel = load("res://scripts/crafting_panel.gd").new()
	root.add_child(panel)
	await process_frame
	panel.open_panel()
	_check(panel._rows.size() == KnowledgeScript.RECIPES.size(), "카드 슬롯이 레시피 수와 같다 (%d)" % panel._rows.size())
	var categories: Dictionary = {}
	for index in KnowledgeScript.RECIPES.size():
		var entry: Dictionary = KnowledgeScript.RECIPES[index]
		var category := String(entry.get("category", ""))
		categories[category] = true
		_check(not KnowledgeScript.category_label(entry).is_empty(), "%s 레시피에 분류가 있다 (%s)" % [String(entry["id"]), category])
		if KnowledgeScript.is_equipment(String(entry["id"])):
			_check(String(entry["stat_label"]).begins_with(category), "%s 카드 표기에 분류가 붙는다 (%s)" % [String(entry["id"]), String(entry["stat_label"])])
	_check(categories.size() == 3, "제작 카테고리는 정비·탐험·추진 3종이다")
	# 등급 레시피는 등급을 게이지로 보여준다.
	var drill_index := KnowledgeScript.index_of("drill_2")
	_check(panel._rows[drill_index].visible, "드릴 II 카드가 보인다")
	_check(is_equal_approx(_gs.get_stat_max("drill"), 4.0), "드릴 게이지 최대치는 IV다")
	_gs.gain_resource("iron_ore", 10)
	panel.refresh()
	_check(bool(_gs.craft_recipe(drill_index)["success"]), "패널에서 드릴 II 제작")
	_check(_gs.get_stat_value("drill") == 2.0, "카드 게이지가 실제 등급을 따른다 (%.0f)" % _gs.get_stat_value("drill"))
	panel.queue_free()
	await process_frame
	_save_cleanup()
