extends SceneTree

## R4 "자동 저장·이어하기" 헤드리스 테스트.
##
## 검증:
##  1) 슬롯 3개, 임시 파일 → 본 파일 교체 순서로 쓴다(중간에 끊겨도 반쪽 JSON이 남지 않는다)
##  2) 다시 쓰면 이전 본 파일이 `.bak`이 되고, 본 파일이 깨지면 `.bak`으로 읽는다
##  3) 버전이 낮은 저장은 기본값을 채워 올리고, 미래 버전은 읽지 않는다
##  4) 스냅샷 → 상태 오염 → 복원이 시드·인벤토리·지식·천체 상태를 되돌린다
##  5) 표면 저장은 행성·각도를 복원하고 착륙 연출을 건너뛰게 한다
##  6) 자동 저장은 디바운스 동안 한 번만 쓴다
##  7) 타이틀이 슬롯 3개를 읽어 이어하기·덮어쓰기를 구분한다

const SaveSystemScript = preload("res://scripts/save_system.gd")
const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")

const TEST_SLOT := 3
const TEST_SEED := 777

var _failures: Array[String] = []
var _gs: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node("GameState")
	_gs.auto_change_scenes = false
	SaveSystemScript.delete_slot(TEST_SLOT)

	_test_slot_paths()
	_test_atomic_write_and_backup()
	_test_corrupt_main_uses_backup()
	_test_version_migration()
	_test_v1_to_v2_migration()
	_test_empty_slot()
	_test_snapshot_restore_roundtrip()
	_test_orbit_state_roundtrip()
	_test_planet_restore()
	await _test_scene_restore()
	_test_autosave_debounce()
	await _test_title_slots()

	SaveSystemScript.delete_slot(TEST_SLOT)
	_gs.game_started = false
	if _failures.is_empty():
		print("Save and load (R4) tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _write_raw(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


# ------------------------------------------------------------------ 1) 경로
func _test_slot_paths() -> void:
	_check(SaveSystemScript.SLOT_COUNT == 3, "슬롯은 3개다")
	_check(SaveSystemScript.slot_path(2).ends_with("edgeward_slot2.json"), "슬롯 경로 규칙")
	_check(SaveSystemScript.is_valid_slot(1) and SaveSystemScript.is_valid_slot(3), "1~3은 유효한 슬롯")
	_check(not SaveSystemScript.is_valid_slot(0) and not SaveSystemScript.is_valid_slot(4), "0과 4는 유효하지 않다")


# -------------------------------------------------- 2) 원자적 쓰기와 백업
func _test_atomic_write_and_backup() -> void:
	SaveSystemScript.delete_slot(TEST_SLOT)
	_check(not SaveSystemScript.has_slot(TEST_SLOT), "지운 슬롯은 비어 있다")
	_check(SaveSystemScript.write_slot(TEST_SLOT, {"inventory": {"ice": 3}}), "첫 쓰기 성공")
	_check(FileAccess.file_exists(SaveSystemScript.slot_path(TEST_SLOT)), "본 파일이 생긴다")
	_check(not FileAccess.file_exists(SaveSystemScript.temp_path(TEST_SLOT)), "임시 파일은 남지 않는다")
	var first := SaveSystemScript.read_slot(TEST_SLOT)
	_check(int(first.get("version", -1)) == SaveSystemScript.VERSION, "버전이 기록된다")
	_check(int(first["inventory"]["ice"]) == 3, "첫 저장 내용이 읽힌다")

	_check(SaveSystemScript.write_slot(TEST_SLOT, {"inventory": {"ice": 5}}), "두 번째 쓰기 성공")
	_check(FileAccess.file_exists(SaveSystemScript.backup_path(TEST_SLOT)), "두 번째 쓰기에서 백업이 생긴다")
	var backup = JSON.parse_string(FileAccess.get_file_as_string(SaveSystemScript.backup_path(TEST_SLOT)))
	_check(typeof(backup) == TYPE_DICTIONARY and int(backup["inventory"]["ice"]) == 3, "백업은 직전 저장본이다")
	_check(int(SaveSystemScript.read_slot(TEST_SLOT)["inventory"]["ice"]) == 5, "본 파일은 최신 저장본이다")


# --------------------------------------------------- 3) 깨진 본 파일 → 백업
func _test_corrupt_main_uses_backup() -> void:
	SaveSystemScript.delete_slot(TEST_SLOT)
	SaveSystemScript.write_slot(TEST_SLOT, {"inventory": {"ice": 1}})
	SaveSystemScript.write_slot(TEST_SLOT, {"inventory": {"ice": 2}})
	_write_raw(SaveSystemScript.slot_path(TEST_SLOT), "{ 이건 JSON 이 아니다")
	var recovered := SaveSystemScript.read_slot(TEST_SLOT)
	_check(not recovered.is_empty(), "깨진 본 파일이면 백업을 읽는다")
	_check(int(recovered.get("inventory", {}).get("ice", -1)) == 1, "복구된 값은 백업 시점이다")
	_write_raw(SaveSystemScript.slot_path(TEST_SLOT), "")
	_check(int(SaveSystemScript.read_slot(TEST_SLOT).get("inventory", {}).get("ice", -1)) == 1, "빈 파일도 백업으로 복구한다")
	_write_raw(SaveSystemScript.backup_path(TEST_SLOT), "쓰레기")
	_check(SaveSystemScript.read_slot(TEST_SLOT).is_empty(), "본 파일과 백업이 모두 깨지면 빈 사전")


# ------------------------------------------------------------ 4) 버전 마이그레이션
func _test_version_migration() -> void:
	SaveSystemScript.delete_slot(TEST_SLOT)
	_write_raw(SaveSystemScript.slot_path(TEST_SLOT), JSON.stringify({"version": 0, "inventory": {"ice": 9}}))
	var old := SaveSystemScript.read_slot(TEST_SLOT)
	_check(int(old.get("version", -1)) == SaveSystemScript.VERSION, "낮은 버전은 현재 버전으로 올린다")
	_check(old.has("scene") and old.has("progress") and old.has("bodies"), "빠진 절은 기본값으로 채운다")
	_check(int(old["inventory"]["ice"]) == 9, "기존 값은 유지된다")

	_write_raw(SaveSystemScript.slot_path(TEST_SLOT), JSON.stringify({"version": SaveSystemScript.VERSION + 1}))
	_check(SaveSystemScript.read_slot(TEST_SLOT).is_empty(), "미래 버전은 읽지 않는다")


# ------------------------------------------- 4b) v1 → v2 마이그레이션 왕복
## R10의 첫 검증 작업. v1 파일이 v2로 올라가도 진행(자원·지식·천체 상태·위치)이
## 그대로 남아야 하고, 항성계·일지 절이 새로 붙어 저장·로드가 반복돼도 안정적이어야 한다.
func _test_v1_to_v2_migration() -> void:
	SaveSystemScript.delete_slot(TEST_SLOT)
	var v1 := {
		"version": 1,
		"saved_at_unix": 1700000000,
		"play_seconds": 431.5,
		"world": {"seed": TEST_SEED, "mode": "procedural"},
		"scene": {
			"kind": "space",
			"planet_id": "",
			"ship_position": [2200.0, -1750.0],
			"ship_heading": 1.25,
			"ship_velocity": [12.0, -9.5],
			"surface_angle": 0.0,
		},
		"stats": {"fuel": 63.5, "hull": 81.0, "oxygen": 74.5},
		"inventory": {"ice": 7, "methane": 3, "iron_ore": 2, "exium": 5},
		"knowledge": {
			"recipes": {"drive_mk1": ["drive:kerban:1", "drive:metia:2", "drive:roca:3"]},
			"landmarks_investigated": ["kerban:2", "metia:0"],
		},
		"progress": {
			"drive_ready": true,
			"drive_upgrade_1": false,
			"has_long_scanner": true,
			"has_signal_amplifier": false,
			"distance_from_earth": 2400,
			"max_distance_from_earth": 3100,
			"landing_count": 4,
			"mining_count": 9,
			"craft_count": 3,
		},
		"bodies": {
			"claimed": {"starting_derelict": true},
			"nodes": {"kerban:0": 1, "kerban:3": 2},
		},
		"flags": {"prologue_seen": true, "past_seen": true, "ending_seen": false},
	}
	_write_raw(SaveSystemScript.slot_path(TEST_SLOT), JSON.stringify(v1))

	var migrated := SaveSystemScript.read_slot(TEST_SLOT)
	_check(not migrated.is_empty(), "v1 저장을 읽는다")
	_check(int(migrated.get("version", 0)) == SaveSystemScript.VERSION, "v1은 최신 버전으로 올라간다 (%d)" % int(migrated.get("version", 0)))
	_check(int(migrated["world"]["seed"]) == TEST_SEED, "월드 시드가 유지된다")
	_check(int(migrated["inventory"]["ice"]) == 7, "자원이 유지된다")
	_check(int(migrated["inventory"]["exium"]) == 5, "엑시움도 유지된다")
	_check(absf(float(migrated["stats"]["hull"]) - 81.0) < 0.001, "선체 수치가 유지된다")
	_check(bool(migrated["progress"]["drive_ready"]), "제작 진척이 유지된다")
	_check((migrated["knowledge"]["recipes"] as Dictionary).has("drive_mk1"), "제작 지식이 유지된다")
	_check((migrated["bodies"]["nodes"] as Dictionary).has("kerban:0"), "채굴 상태가 유지된다")
	_check(bool((migrated["bodies"]["claimed"] as Dictionary).get("starting_derelict", false)), "보상 수령 상태가 유지된다")
	_check(typeof(migrated.get("systems")) == TYPE_DICTIONARY, "v2 systems 절이 생긴다")
	_check(typeof(migrated.get("discovery")) == TYPE_DICTIONARY, "v2 discovery 절이 생긴다")
	var landmarks: Dictionary = migrated["discovery"].get("landmarks", {})
	_check(landmarks.has("kerban:2") and landmarks.has("metia:0"), "조사한 랜드마크가 일지로 이관된다")
	_check(int(migrated["discovery"].get("order", 0)) == 2, "이관된 항목의 발견 순서가 매겨진다")

	# 복원해도 진행이 남아 있는가.
	var ok: bool = _gs.restore_from(migrated)
	_check(ok, "마이그레이션된 v1 저장을 복원한다")
	_check(_gs.universe_seed == TEST_SEED, "복원 후 시드")
	_check(_gs.get_resource_count(ResourceCatalogScript.ICE) == 7, "복원 후 얼음 개수")
	_check(_gs.get_resource_count(ResourceCatalogScript.EXIUM) == 5, "복원 후 엑시움 개수")
	_check(_gs.drive_ready and _gs.has_long_scanner, "복원 후 진척")
	_check(_gs.knowledge.known(Knowledge.DRIVE_ID), "복원 후 드라이브 지식")
	_check(_gs.player_position.distance_to(Vector2(2200.0, -1750.0)) < 0.01, "복원 후 위치")
	_check(_gs.discovery.count("landmarks") >= 2, "복원 후 일지 랜드마크")
	_check(int(_gs.resource_node_states.get(_gs.resource_node_key("kerban", 0), {}).get("remaining", -1)) == 1, "복원 후 채굴 잔량")

	# v2로 다시 저장 → 다시 읽기 → 반복 저장 안정성.
	_gs.current_scene_kind = "space"
	var first: Dictionary = _gs.snapshot()
	_check(int(first["discovery"].get("order", 0)) >= 2, "v2 스냅샷에 일지가 들어간다")
	_check(first["systems"] is Dictionary, "v2 스냅샷에 항성계 절이 들어간다")
	_check(SaveSystemScript.write_slot(TEST_SLOT, first), "v2 쓰기")
	var reread := SaveSystemScript.read_slot(TEST_SLOT)
	_check(int(reread.get("version", 0)) == SaveSystemScript.VERSION, "다시 읽어도 최신 버전이다")
	_check(int(reread["inventory"]["ice"]) == 7, "v2 왕복에서도 자원 유지")
	var discovery_before: Dictionary = first["discovery"]
	var discovery_after: Dictionary = reread["discovery"]
	# JSON은 숫자를 실수로 돌려주므로, 같은 정규화를 거친 뒤 비교한다.
	var normalized_before := JSON.stringify(JSON.parse_string(JSON.stringify(discovery_before)))
	var normalized_after := JSON.stringify(JSON.parse_string(JSON.stringify(discovery_after)))
	_check(normalized_before == normalized_after, "일지가 손실 없이 왕복한다")
	var stable := true
	var previous := ""
	for round_index in 3:
		_gs.restore_from(reread)
		_gs.current_scene_kind = "space"
		var again: Dictionary = _gs.snapshot()
		var text := JSON.stringify(again)
		if not previous.is_empty() and text != previous:
			stable = false
		previous = text
		SaveSystemScript.write_slot(TEST_SLOT, again)
	_check(stable, "반복 저장·복원해도 스냅샷이 흔들리지 않는다")


# --------------------------------------------------------------- 5) 빈 슬롯
func _test_empty_slot() -> void:
	SaveSystemScript.delete_slot(TEST_SLOT)
	var summary := SaveSystemScript.slot_summary(TEST_SLOT)
	_check(not bool(summary.get("exists", true)), "빈 슬롯 요약은 exists=false")
	_check(not SaveSystemScript.has_slot(TEST_SLOT), "지운 슬롯은 has_slot=false")
	_check(SaveSystemScript.read_slot(TEST_SLOT).is_empty(), "빈 슬롯을 읽으면 빈 사전")


# ---------------------------------------------------- 6) 스냅샷 → 복원 왕복
func _test_snapshot_restore_roundtrip() -> void:
	_gs.generate_procedural_universe(TEST_SEED)
	_gs.reset_progress()
	_gs.current_scene_kind = "space"
	_gs.player_position = Vector2(1234, -560)
	_gs.player_heading = 0.75
	_gs.player_velocity = Vector2(20, -14)
	_gs.run_elapsed = 123.5
	_gs.gain_resource(ResourceCatalogScript.ICE, 4)
	_gs.gain_resource(ResourceCatalogScript.EXIUM, 2)
	_gs.knowledge.add_fragment_for(Knowledge.DRIVE_ID, "save:drive:0")
	# R11: 제작 진척의 출처는 장비 등급이다(불리언은 파생 사본).
	_gs.equipment.set_level(Equipment.TRACK_DRIVE, 2)
	_gs.equipment.set_level(Equipment.TRACK_SCANNER, 2)
	_gs._sync_legacy_flags()
	var body = _gs.bodies[0]
	body.reward_claimed = true
	body.node_states[0] = {"remaining": 1}
	_gs.resource_node_states[_gs.resource_node_key(body.id, 0)] = body.node_states[0]

	var snapshot: Dictionary = _gs.snapshot()
	_check(int(snapshot["world"]["seed"]) == TEST_SEED, "스냅샷에 시드가 있다")
	_check(String(snapshot["scene"]["kind"]) == "space", "스냅샷에 장면 종류가 있다")

	_gs.generate_procedural_universe(999)
	_gs.reset_progress()
	_gs.current_scene_kind = "space"
	_gs.gain_resource(ResourceCatalogScript.ICE, 40)

	_check(_gs.restore_from(snapshot), "복원 성공")
	_check(_gs.universe_seed == TEST_SEED, "시드가 되돌아온다 (%d)" % _gs.universe_seed)
	_check(_gs.get_resource_count(ResourceCatalogScript.ICE) == 4, "인벤토리가 되돌아온다")
	_check(_gs.get_resource_count(ResourceCatalogScript.EXIUM) == 2, "엑시움 개수가 되돌아온다")
	_check(_gs.drive_ready and _gs.drive_upgrade_1 and _gs.has_long_scanner, "제작 진척이 되돌아온다")
	_check(not _gs.drive_active, "드라이브는 꺼진 상태로 복원된다")
	_check(_gs.knowledge.fragments_of(Knowledge.DRIVE_ID).size() == 1, "지식 조각이 되돌아온다")
	_check(absf(_gs.run_elapsed - 123.5) < 0.01, "플레이 시간이 되돌아온다")
	_check(_gs.player_position.distance_to(Vector2(1234, -560)) < 0.01, "우주 위치가 되돌아온다")
	_check(_gs.restore_pending, "씬이 복원 요청을 볼 수 있다")
	_check(absf(_gs.restore_heading - 0.75) < 0.001, "기수 방향이 되돌아온다")
	_check(_gs.restore_velocity.distance_to(Vector2(20, -14)) < 0.01, "속도가 되돌아온다")

	var restored_body = null
	for candidate in _gs.bodies:
		if String(candidate.id) == String(body.id):
			restored_body = candidate
			break
	_check(restored_body != null and restored_body.reward_claimed, "보상 수령 상태가 되돌아온다")
	var node_key: String = _gs.resource_node_key(body.id, 0)
	_check(int(_gs.resource_node_states.get(node_key, {}).get("remaining", -1)) == 1, "채굴 잔량이 되돌아온다")


# ------------------------------------------------------ 6b) 공전 시각 복원
## R11: 천체 위치는 공전 시각의 함수이므로 시각 하나만 저장하면 같은 우주가 돌아온다.
func _test_orbit_state_roundtrip() -> void:
	_gs.generate_procedural_universe(TEST_SEED)
	_gs.reset_progress()
	_gs.current_scene_kind = "space"
	_gs.orbit_time = 137.25
	_gs.procedural.set_orbit_time(_gs.orbit_time)
	var before: Dictionary = {}
	for body in _gs.bodies:
		before[body.id] = body.space_position
	var snapshot: Dictionary = _gs.snapshot()
	_check(snapshot["world"].has("orbit_time"), "스냅샷에 공전 시각이 있다")
	_check(absf(float(snapshot["world"]["orbit_time"]) - 137.25) < 0.02, "공전 시각이 저장된다 (%.2f)" % float(snapshot["world"]["orbit_time"]))
	var stored_positions: Dictionary = before.duplicate()

	_gs.generate_procedural_universe(999)
	_check(absf(_gs.orbit_time) < 0.001, "새 우주는 공전 시각 0에서 시작한다")
	_check(_gs.restore_from(snapshot), "공전 시각 복원 성공")
	_check(absf(_gs.orbit_time - 137.25) < 0.02, "공전 시각이 되돌아온다 (%.2f)" % _gs.orbit_time)
	var worst := 0.0
	var missing := 0
	for body in _gs.bodies:
		if not stored_positions.has(body.id):
			missing += 1
			continue
		worst = maxf(worst, body.space_position.distance_to(stored_positions[body.id]))
	_check(missing == 0, "복원 후 천체가 모두 있다 (누락 %d개)" % missing)
	_check(worst < 0.6, "복원 후 천체가 같은 자리에 있다 (최대 오차 %.3fpx)" % worst)

	# 공전 시각이 없던 예전 저장(v1·초기 v2)은 0으로 시작한다.
	var legacy_snapshot: Dictionary = snapshot.duplicate(true)
	legacy_snapshot["world"] = {"seed": TEST_SEED}
	_check(_gs.restore_from(legacy_snapshot), "공전 시각 없는 저장도 복원된다")
	_check(absf(_gs.orbit_time) < 0.001, "공전 시각이 없는 저장은 0에서 시작한다 (%.3f)" % _gs.orbit_time)

	# 반복 저장·복원에서도 값이 흔들리지 않는다.
	var stable := true
	for round_index in 3:
		var again: Dictionary = _gs.snapshot()
		if absf(float(again["world"]["orbit_time"]) - _gs.orbit_time) > 0.02:
			stable = false
		_gs.restore_from(again)
	_check(stable, "반복 저장·복원에서도 공전 시각이 유지된다")


# ------------------------------------------------------ 7) 표면(행성) 복원
func _test_planet_restore() -> void:
	_gs.generate_procedural_universe(TEST_SEED)
	_gs.reset_progress()
	var planet_id := String(_gs.landable_bodies[1].id)
	_gs.current_scene_kind = "planet"
	_gs.current_planet = 1
	_gs.surface_angle = 2.2
	var snapshot: Dictionary = _gs.snapshot()
	_check(String(snapshot["scene"]["planet_id"]) == planet_id, "표면 저장에 행성 ID가 있다")

	_gs.generate_procedural_universe(1234)
	_gs.reset_progress()
	_gs.current_scene_kind = "space"
	_check(_gs.restore_from(snapshot), "표면 저장 복원 성공")
	_check(_gs.current_scene_kind == "planet", "장면 종류가 표면이다")
	_check(_gs.current_planet == 1, "행성 인덱스가 되돌아온다")
	_check(absf(_gs.restore_surface_angle - 2.2) < 0.001, "표면 각도가 되돌아온다")
	_check(not _gs.player_in_ship, "표면에서는 우주선 밖에 있다")
	_check(_gs.returning_to_space, "표면 복원은 착륙 연출을 건너뛴다")
	_check(String(_gs.landable_bodies[_gs.current_planet].id) == planet_id, "같은 행성이 선택된다")


# ------------------------------------------------ 8) 씬이 복원 요청을 소비한다
func _test_scene_restore() -> void:
	_gs.generate_procedural_universe(TEST_SEED)
	_gs.reset_progress()
	_gs.current_scene_kind = "space"
	_gs.player_position = Vector2(900, -400)
	_gs.player_heading = 1.1
	_gs.player_velocity = Vector2(30, 5)
	var space_snapshot: Dictionary = _gs.snapshot()
	_gs.generate_procedural_universe(999)
	_gs.restore_from(space_snapshot)

	var space = load("res://scenes/space_scene.tscn").instantiate()
	root.add_child(space)
	await process_frame
	space.set_process(false)
	# 프레임 한 번이 지나면 속도만큼 움직이므로 위치 허용 오차를 4px 둔다.
	_check(space.ship.position.distance_to(Vector2(900, -400)) < 4.0, "우주 이어하기: 저장된 위치에서 시작한다")
	_check(absf(space.ship.heading - 1.1) < 0.01, "우주 이어하기: 기수가 복원된다")
	_check(space.ship.velocity.distance_to(Vector2(30, 5)) < 0.5, "우주 이어하기: 속도가 복원된다")
	_check(not _gs.restore_pending, "우주 씬이 복원 요청을 소비한다")
	space.queue_free()
	await process_frame

	_gs.generate_procedural_universe(TEST_SEED)
	_gs.reset_progress()
	_gs.current_scene_kind = "planet"
	_gs.current_planet = 0
	_gs.surface_angle = 1.9
	var planet_snapshot: Dictionary = _gs.snapshot()
	_gs.generate_procedural_universe(4321)
	_gs.restore_from(planet_snapshot)

	var planet = load("res://scenes/planet_scene.tscn").instantiate()
	root.add_child(planet)
	await process_frame
	planet.set_process(false)
	_check(planet._phase == planet.Phase.EXPLORE, "표면 이어하기: 착륙 연출 없이 걷기 상태로 시작한다")
	_check(absf(planet.astronaut.theta - 1.9) < 0.05, "표면 이어하기: 저장된 각도에서 시작한다")
	_check(not _gs.restore_pending, "표면 씬이 복원 요청을 소비한다")
	planet.queue_free()
	await process_frame


# ------------------------------------------------------- 9) 자동 저장 디바운스
func _test_autosave_debounce() -> void:
	SaveSystemScript.delete_slot(TEST_SLOT)
	_gs.current_slot = TEST_SLOT
	_gs.game_started = true
	_gs.save_enabled = true
	_gs.generate_procedural_universe(TEST_SEED)
	_gs.reset_progress()
	_gs.current_scene_kind = "space"
	_gs.request_autosave("test")
	_gs._tick_autosave(0.5)
	_check(not FileAccess.file_exists(SaveSystemScript.slot_path(TEST_SLOT)), "디바운스 중에는 쓰지 않는다")
	_gs._tick_autosave(2.0)
	_check(FileAccess.file_exists(SaveSystemScript.slot_path(TEST_SLOT)), "디바운스가 끝나면 한 번 쓴다")
	var summary := SaveSystemScript.slot_summary(TEST_SLOT)
	_check(bool(summary.get("exists", false)), "저장 뒤 슬롯 요약이 채워진다")
	_check(String(summary.get("kind", "")) == "space", "요약에 장면 종류가 담긴다")

	SaveSystemScript.delete_slot(TEST_SLOT)
	_gs.save_enabled = false
	_gs.request_autosave("muted")
	_gs._tick_autosave(3.0)
	_check(not FileAccess.file_exists(SaveSystemScript.slot_path(TEST_SLOT)), "저장 금지 상태에서는 쓰지 않는다")
	_gs.save_enabled = true


# ------------------------------------------------------------ 10) 타이틀 화면
func _test_title_slots() -> void:
	SaveSystemScript.write_slot(TEST_SLOT, {
		"saved_at_unix": 1700000000,
		"play_seconds": 3661.0,
		"world": {"seed": TEST_SEED},
		"scene": {"kind": "planet", "planet_id": "kerban", "surface_angle": 1.0},
		"progress": {"distance_from_earth": 1234, "knowledge_known": 3, "knowledge_total": 8, "drive_ready": true},
	})
	var title = load("res://scenes/title.tscn").instantiate()
	root.add_child(title)
	await process_frame
	title.set_process(false)

	_check(title.current_panel() == "main", "타이틀은 메인 메뉴에서 시작한다")
	title.show_play()
	_check(title.current_panel() == "play", "플레이 화면으로 전환된다")
	_check(title.has_continue_rows(), "저장이 있으면 이어하기 목록이 나온다")
	_check(title.continue_slots().has(TEST_SLOT), "저장된 슬롯이 이어하기 목록에 있다")
	var filled_row: Dictionary = {}
	for candidate in title._continue_rows:
		if int(candidate["slot"]) == TEST_SLOT:
			filled_row = candidate
			break
	_check(not filled_row.is_empty(), "테스트 슬롯의 이어하기 줄이 있다")
	if not filled_row.is_empty():
		_check(String(filled_row["summary"].text).contains("지식 3/8"), "요약에 지식 진척이 보인다")
		_check(String(filled_row["summary"].text).contains("표면"), "요약에 장면 종류가 보인다")
		_check(String(filled_row["summary"].text).contains("1,234"), "요약에 거리 표기")

	title.show_slot_picker()
	_check(title.current_panel() == "slots", "새로하기는 슬롯 선택 화면을 연다")
	_check(title._slot_rows.size() == 3, "새 게임은 슬롯 3개를 보여준다")
	var slot_row: Dictionary = title._slot_rows[TEST_SLOT - 1]
	_check(slot_row["start"].text == "덮어쓰기", "기록이 있는 슬롯은 덮어쓰기다")
	title._new_game_slot(TEST_SLOT)
	_check(title.is_confirm_open(), "기록이 있는 슬롯은 덮어쓰기 확인을 띄운다")
	title._close_confirm()

	title.show_play()
	title._continue_slot(TEST_SLOT)
	_check(_gs.game_started, "이어하기는 게임을 시작 상태로 만든다")
	_check(_gs.current_scene_kind == "planet", "이어하기는 저장된 장면 종류를 따른다")
	_check(_gs.current_slot == TEST_SLOT, "이어하기는 저장된 슬롯을 쓴다")

	SaveSystemScript.delete_slot(TEST_SLOT)
	title.refresh_slots()
	title.show_play()
	_check(not title.has_continue_rows(), "모든 기록을 지우면 이어하기 목록이 빈다")
	_check(slot_row["start"].text == "시작", "기록이 없으면 시작 버튼으로 돌아간다")

	title.queue_free()
	await process_frame
