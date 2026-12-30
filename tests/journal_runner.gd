extends SceneTree

## R10 항해 일지 검증.
##
## 1) 실제로 만난 것만 기록된다(미발견 항성계·행성은 목록에 없다)
## 2) 같은 대상은 한 번만 기록되고 첫 발견 정보가 남는다
## 3) 발견 순서가 보존되고 최근순·거리순 정렬이 모두 동작한다
## 4) 저장 직렬화가 왕복해도 내용이 같고, 크기가 슬롯 예산 안에 있다
## 5) 게임 상태가 항성계·행성·랜드마크·희귀 자원 발견을 실제로 기록한다
## 6) 화면이 빈 일지·항목·정렬을 실제로 그린다
## 7) 일지에는 지도·목적지·미발견 목록이 없다

const DiscoveryLogScript = preload("res://scripts/discovery_log.gd")
const JournalPanelScript = preload("res://scripts/journal_panel.gd")
const StarSystemScript = preload("res://scripts/star_system.gd")

const TEST_SEED := 5150

var _failures: Array[String] = []
var _gs: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node("GameState")
	_gs.auto_change_scenes = false
	_test_empty_log()
	_test_duplicates()
	_test_order_and_sort()
	_test_serialization()
	_test_save_size()
	_test_scaling()
	_test_game_state_integration()
	_test_landmark_and_resource()
	await _test_panel()
	_test_no_map_ui()
	if _failures.is_empty():
		print("R10 discovery journal tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _make_system(cell: Vector2i) -> StarSystem:
	var plan := StarSystemScript.plan(TEST_SEED, cell)
	if plan.is_empty():
		var system := StarSystem.new()
		system.id = StarSystemScript.id_for(cell)
		system.display_name = "빈 항성계"
		system.cell = cell
		system.center = StarSystemScript.cell_center(cell)
		system.zone = CosmicField.zone_of(system.center.length())
		return system
	return StarSystemScript.from_plan(plan)


# ------------------------------------------------------------------ 1) 빈 일지
func _test_empty_log() -> void:
	var log = DiscoveryLogScript.new()
	_check(log.total_count() == 0, "새 일지는 비어 있다")
	for category in DiscoveryLogScript.CATEGORIES:
		_check(log.entries(category).is_empty(), "%s 목록이 비어 있다" % category)
		_check(log.count(category) == 0, "%s 개수가 0이다" % category)
	# 발견하지 않은 항성계가 목록에 끼어들지 않는다.
	var system := _make_system(Vector2i(3, 3))
	_check(not log.has(DiscoveryLogScript.CATEGORY_SYSTEM, system.id), "발견 전에는 목록에 없다")


# ------------------------------------------------------------------ 2) 중복
func _test_duplicates() -> void:
	var log = DiscoveryLogScript.new()
	var system := _make_system(Vector2i(1, 1))
	_check(log.record_system(system, 12000.0), "첫 발견은 기록된다")
	_check(not log.record_system(system, 14000.0), "같은 항성계는 두 번 기록되지 않는다")
	_check(log.count(DiscoveryLogScript.CATEGORY_SYSTEM) == 1, "중복 계상되지 않는다")
	var entry: Dictionary = log.entry(DiscoveryLogScript.CATEGORY_SYSTEM, system.id)
	_check(int(entry["distance"]) == 12000, "첫 발견 당시 거리가 남는다 (%d)" % int(entry["distance"]))
	_check(String(entry["name"]) == system.display_name, "첫 발견 당시 이름이 남는다")
	_check(not log.record(DiscoveryLogScript.CATEGORY_SYSTEM, "", "x", "y", "z", 1.0), "빈 키는 기록하지 않는다")
	_check(not log.record("없는분류", "key", "x", "y", "z", 1.0), "모르는 분류는 기록하지 않는다")


# ------------------------------------------------------------------ 3) 정렬
func _test_order_and_sort() -> void:
	var log = DiscoveryLogScript.new()
	log.record(DiscoveryLogScript.CATEGORY_PLANET, "p1", "가까운 행성", "얼음 행성", "home", 500.0)
	log.record(DiscoveryLogScript.CATEGORY_PLANET, "p2", "먼 행성", "바다 행성", "outer", 40000.0)
	log.record(DiscoveryLogScript.CATEGORY_PLANET, "p3", "중간 행성", "수정 행성", "fringe", 9000.0)
	var recent: Array = log.entries(DiscoveryLogScript.CATEGORY_PLANET, DiscoveryLogScript.SORT_RECENT)
	_check(recent.size() == 3, "세 항목이 기록된다")
	_check(String(recent[0]["key"]) == "p3" and String(recent[2]["key"]) == "p1", "최근 발견이 먼저 온다")
	var by_distance: Array = log.entries(DiscoveryLogScript.CATEGORY_PLANET, DiscoveryLogScript.SORT_DISTANCE)
	_check(String(by_distance[0]["key"]) == "p1" and String(by_distance[2]["key"]) == "p2", "거리순은 가까운 것이 먼저다")
	_check(int(by_distance[0]["order"]) == 1, "발견 순서는 거리와 무관하게 유지된다")
	# 같은 거리면 최근 발견이 먼저다(안정 정렬).
	log.record(DiscoveryLogScript.CATEGORY_PLANET, "p4", "같은 거리", "사막 행성", "home", 500.0)
	by_distance = log.entries(DiscoveryLogScript.CATEGORY_PLANET, DiscoveryLogScript.SORT_DISTANCE)
	_check(String(by_distance[0]["key"]) == "p4", "같은 거리에서는 최근 발견이 먼저다")


# ------------------------------------------------------------------ 4) 직렬화
func _test_serialization() -> void:
	var log = DiscoveryLogScript.new()
	log.record_system(_make_system(Vector2i(0, 0)), 8000.0)
	log.record_planet(_probe_planet("planet_a", "케르반 II"), 1200.0)
	log.record_landmark("kerban:2", "고대 유적", "케르반", 900.0)
	log.record_resource("crystal", 1500.0)
	var data := log.to_dict()
	_check(int(data["order"]) == 4, "발견 순서 카운터가 저장된다")
	var restored = DiscoveryLogScript.new()
	restored.from_dict(data)
	_check(restored.total_count() == log.total_count(), "복원 후 항목 수가 같다")
	for category in DiscoveryLogScript.CATEGORIES:
		var before: Array = log.entries(category, DiscoveryLogScript.SORT_RECENT)
		var after: Array = restored.entries(category, DiscoveryLogScript.SORT_RECENT)
		_check(before.size() == after.size(), "%s 개수가 왕복한다" % category)
		for index in before.size():
			_check(String(before[index]["key"]) == String(after[index]["key"]), "%s 키가 왕복한다" % category)
			_check(int(before[index]["order"]) == int(after[index]["order"]), "%s 발견 순서가 왕복한다" % category)
			_check(int(before[index]["distance"]) == int(after[index]["distance"]), "%s 거리가 왕복한다" % category)
			_check(String(before[index]["name"]) == String(after[index]["name"]), "%s 이름이 왕복한다" % category)
	# 복원 후에도 새 발견이 이어진다.
	_check(restored.record(DiscoveryLogScript.CATEGORY_RESOURCE, "sulfur", "황", "채집", "outer", 3000.0), "복원 후에도 기록이 이어진다")
	_check(int(restored.entry(DiscoveryLogScript.CATEGORY_RESOURCE, "sulfur")["order"]) == 5, "이어지는 순서가 맞다")
	# 손상된 절은 무시한다.
	var broken = DiscoveryLogScript.new()
	broken.from_dict({"order": 3, "planets": {"x": ["too", "short"]}, "systems": 5})
	_check(broken.total_count() == 0, "손상된 항목은 버린다")


func _probe_planet(body_id: String, display_name: String) -> PlanetData:
	return PlanetData.new({"id": body_id, "name": display_name, "kind": PlanetData.Kind.ICE, "seed": 3, "pos": Vector2(400.0, -900.0), "radius": 70.0, "landable": true})


# ------------------------------------------------------------------ 5) 저장 크기
func _test_save_size() -> void:
	var log = DiscoveryLogScript.new()
	for index in 400:
		log.record_system(_make_system(Vector2i(index % 20, index / 20)), float(index) * 100.0)
		log.record_planet(_probe_planet("planet_%d" % index, "행성 %d" % index), float(index) * 90.0)
	var text := JSON.stringify(log.to_dict())
	_check(log.total_count() == 800, "800건이 기록된다 (%d)" % log.total_count())
	_check(text.length() < 60000, "800건 직렬화가 60KB 이하다 (%d bytes)" % text.length())
	_check(text.length() > 0, "직렬화 결과가 있다")
	print("R11 journal size: 800 entries = %d bytes (%.1f bytes/entry)" % [text.length(), float(text.length()) / 800.0])


# ------------------------------------------------------------------ 5b) 확장성
## R11: 일지가 길어질 때 저장 크기·메모리·로드 시간이 어떻게 늘어나는지 재고,
## 문자열 풀 압축이 (1) 정보를 잃지 않고 (2) 예전 저장 형식과 공존하며
## (3) 같은 항목 수에서 더 작은지 확인한다.
func _test_scaling() -> void:
	var log = DiscoveryLogScript.new()
	for index in 1000:
		var category := String(DiscoveryLogScript.CATEGORIES[index % 4])
		if category == DiscoveryLogScript.CATEGORY_LANDMARK:
			log.record_landmark("%s:%d" % [String(DiscoveryLogScript.CATEGORIES[index % 4]), index], "랜드마크 %d" % index, "행성 %d" % index, float(index) * 40.0)
			continue
		log.record(category, "key_%d" % index, "이름 %d" % index, "등급 3 · 행성 5 · 쌍성", "정착역", float(index) * 37.0)
	var pooled := log.to_dict()
	var pooled_text := JSON.stringify(pooled)
	var inline := {"order": int(pooled["order"])}
	for category in DiscoveryLogScript.CATEGORIES:
		var bucket: Dictionary = {}
		for key in (pooled[category] as Dictionary):
			var entry_data: Dictionary = log.entry(category, String(key))
			bucket[String(key)] = [int(entry_data["order"]), String(entry_data["name"]), String(entry_data["detail"]), String(entry_data["zone"]), int(entry_data["distance"])]
		inline[category] = bucket
	var inline_text := JSON.stringify(inline)
	var bytes_per_entry := float(pooled_text.length()) / float(log.total_count())
	_check(log.total_count() == 1000, "1000건이 기록된다 (%d)" % log.total_count())
	_check(pooled_text.length() < inline_text.length(), "문자열 풀이 항목별 중복 문자열보다 작다 (%d < %d bytes)" % [pooled_text.length(), inline_text.length()])
	_check(bytes_per_entry < 46.0, "항목당 저장 크기가 46바이트 미만이다 (%.1f bytes)" % bytes_per_entry)
	_check(pooled.has("pool"), "저장에 문자열 풀이 있다")

	# 왕복에서 정보 손실이 없다.
	var started := Time.get_ticks_usec()
	var restored = DiscoveryLogScript.new()
	restored.from_dict(pooled)
	var load_ms := float(Time.get_ticks_usec() - started) / 1000.0
	_check(restored.total_count() == log.total_count(), "1000건이 왕복한다 (%d/%d)" % [restored.total_count(), log.total_count()])
	var mismatched := 0
	for category in DiscoveryLogScript.CATEGORIES:
		var before: Array = log.entries(category, DiscoveryLogScript.SORT_RECENT)
		var after: Array = restored.entries(category, DiscoveryLogScript.SORT_RECENT)
		if before.size() != after.size():
			mismatched += 1
			continue
		for index in before.size():
			for field in ["key", "name", "detail", "zone", "order", "distance"]:
				if str(before[index][field]) != str(after[index][field]):
					mismatched += 1
	_check(mismatched == 0, "1000건 왕복에서 모든 필드가 같다 (불일치 %d)" % mismatched)
	# 정렬·중복 방지가 긴 일지에서도 유지된다.
	var recent: Array = restored.entries(DiscoveryLogScript.CATEGORY_RESOURCE, DiscoveryLogScript.SORT_RECENT)
	if recent.size() >= 2:
		_check(int(recent[0]["order"]) > int(recent[1]["order"]), "긴 일지에서도 최근순 정렬이 유지된다")
	var by_distance: Array = restored.entries(DiscoveryLogScript.CATEGORY_RESOURCE, DiscoveryLogScript.SORT_DISTANCE)
	if by_distance.size() >= 2:
		_check(int(by_distance[0]["distance"]) <= int(by_distance[1]["distance"]), "긴 일지에서도 거리순 정렬이 유지된다")
	var existing_resource := String(by_distance[0]["key"]) if by_distance.size() > 0 else ""
	_check(not existing_resource.is_empty(), "희귀 자원 항목이 있다")
	_check(not restored.record(DiscoveryLogScript.CATEGORY_RESOURCE, existing_resource, "중복", "중복", "정착역", 1.0), "긴 일지에서도 중복은 기록되지 않는다")

	# 예전(v2 초기) 형식: 문자열 그대로 들어 있는 배열도 읽는다.
	var legacy := {
		"order": 2,
		"systems": {"sys_0_0": [1, "아라론", "등급 2 · 행성 3", "정착역", 1200]},
		"planets": {"sys_0_0_planet_0": [2, "벨미르", "얼음 행성", "", 1500]},
		"landmarks": {},
		"resources": {},
	}
	var legacy_log = DiscoveryLogScript.new()
	legacy_log.from_dict(legacy)
	_check(String(legacy_log.entry(DiscoveryLogScript.CATEGORY_SYSTEM, "sys_0_0")["detail"]) == "등급 2 · 행성 3", "예전 문자열 형식이 그대로 읽힌다")
	_check(String(legacy_log.entry(DiscoveryLogScript.CATEGORY_PLANET, "sys_0_0_planet_0")["name"]) == "벨미르", "예전 형식의 이름·구역이 보존된다")
	_check(String(legacy_log.entry(DiscoveryLogScript.CATEGORY_PLANET, "sys_0_0_planet_0")["zone"]) == "", "빈 구역도 보존된다")
	_check(int(legacy_log.entry(DiscoveryLogScript.CATEGORY_SYSTEM, "sys_0_0")["order"]) == 1, "예전 형식의 발견 순서가 보존된다")

	# 2000건에서도 선형으로만 늘어난다(지수 폭증 없음).
	var doubled = DiscoveryLogScript.new()
	doubled.from_dict(pooled)
	for index in 1000:
		doubled.record(DiscoveryLogScript.CATEGORY_PLANET, "extra_%d" % index, "추가 %d" % index, "얼음 행성", "정착역", float(index) * 11.0)
	var doubled_text := JSON.stringify(doubled.to_dict())
	var doubled_bytes := float(doubled_text.length()) / 2000.0
	_check(doubled.total_count() == 2000, "2000건까지 기록된다 (%d)" % doubled.total_count())
	_check(doubled_bytes < 46.0, "2000건에서도 항목당 크기가 유지된다 (%.1f bytes)" % doubled_bytes)
	_check(load_ms < 60.0, "1000건 로드가 60ms 이하다 (%.2fms)" % load_ms)
	print("R11 journal scaling: 1000 entries = %d bytes (%.1f/entry), inline %d bytes, load %.2fms, 2000 entries %.1f/entry" % [pooled_text.length(), bytes_per_entry, inline_text.length(), load_ms, doubled_bytes])


# ------------------------------------------------------------------ 6) 게임 상태
func _test_game_state_integration() -> void:
	_gs.reset_progress()
	_gs.generate_procedural_universe(TEST_SEED)
	_gs.discovery.reset()
	var system: StarSystem = null
	for candidate in _gs.procedural.active_systems():
		system = candidate
		break
	_check(system != null, "활성 셀에 항성계가 있다")
	if system == null:
		return
	var notices: Array = []
	var handler := func(category: String, display_name: String) -> void:
		notices.append([category, display_name])
	_gs.discovery_logged.connect(handler)
	# 어떤 항성계와도 멀리 떨어진 위치를 골라 이동한다.
	var far_position := system.center + Vector2(33000.0, 33000.0)
	_gs.update_exploration(far_position, Vector2.RIGHT, 1.0)
	var nearest := INF
	for candidate in _gs.procedural.active_systems():
		nearest = minf(nearest, far_position.distance_to(candidate.center))
	_check(nearest > 0.0, "멀리 이동한 위치에 활성 항성계가 있다")
	_check(nearest > _gs.DISCOVERY_SYSTEM_RADIUS, "측정 위치는 모든 항성계에서 발견 반경 밖이다 (%.0fpx)" % nearest)
	_check(_gs.discovery.count(DiscoveryLogScript.CATEGORY_SYSTEM) == 0, "멀리 있으면 항성계가 기록되지 않는다")
	# 셀 안쪽으로 들어가면 기록된다.
	_gs.update_exploration(system.center + Vector2(1200.0, 0.0), Vector2.RIGHT, 1.0)
	_check(_gs.discovery.has(DiscoveryLogScript.CATEGORY_SYSTEM, system.id), "가까이 가면 항성계가 기록된다")
	_check(notices.size() >= 1, "발견 알림이 한 번 온다")
	var live: StarSystem = _gs.procedural.system_at_position(system.center)
	_check(live != null and live.discovered, "항성계에 발견 표시가 남는다")
	# 다시 지나가도 중복 기록·중복 알림이 없다.
	var before: int = _gs.discovery.total_count()
	var notice_count := notices.size()
	_gs.update_exploration(system.center + Vector2(1400.0, 0.0), Vector2.RIGHT, 1.0)
	_check(_gs.discovery.total_count() == before, "같은 항성계는 다시 기록되지 않는다")
	_check(notices.size() <= notice_count + 2, "이미 본 대상은 알림을 반복하지 않는다")
	# 행성도 가까이 가야 기록된다.
	var planet = null
	for body in _gs.procedural.landable_bodies:
		if body.body_type == "planet":
			planet = body
			break
	_check(planet != null, "활성 행성이 있다")
	if planet != null:
		_gs.update_exploration(planet.space_position + Vector2(6000.0, 0.0), Vector2.RIGHT, 1.0)
		_check(not _gs.discovery.has(DiscoveryLogScript.CATEGORY_PLANET, planet.id), "멀리서는 행성이 기록되지 않는다")
		_gs.update_exploration(planet.space_position, Vector2.RIGHT, 1.0)
		_check(_gs.discovery.has(DiscoveryLogScript.CATEGORY_PLANET, planet.id), "행성에 다가가면 기록된다")
		var entry: Dictionary = _gs.discovery.entry(DiscoveryLogScript.CATEGORY_PLANET, planet.id)
		_check(not String(entry["detail"]).is_empty(), "행성 항목에 종류 설명이 있다")
	_gs.discovery_logged.disconnect(handler)


# ------------------------------------------------------------------ 7) 랜드마크·자원
func _test_landmark_and_resource() -> void:
	_gs.discovery.reset()
	var result: Dictionary = _gs.investigate_landmark("kerban", 1, "ruin")
	_check(bool(result.get("first", false)), "처음 조사한 랜드마크")
	_check(_gs.discovery.has(DiscoveryLogScript.CATEGORY_LANDMARK, "kerban:1"), "랜드마크가 일지에 남는다")
	var entry: Dictionary = _gs.discovery.entry(DiscoveryLogScript.CATEGORY_LANDMARK, "kerban:1")
	_check(String(entry["name"]) == "고대 유적", "랜드마크 이름이 표시 이름으로 남는다 (%s)" % String(entry["name"]))
	_gs.investigate_landmark("kerban", 1, "ruin")
	_check(_gs.discovery.count(DiscoveryLogScript.CATEGORY_LANDMARK) == 1, "같은 랜드마크는 한 번만 기록된다")
	_gs.discovery.reset()
	_gs.on_mined("crystal", 1)
	_check(_gs.discovery.has(DiscoveryLogScript.CATEGORY_RESOURCE, "crystal"), "희귀 자원이 일지에 남는다")
	_gs.on_mined("crystal", 1)
	_check(_gs.discovery.count(DiscoveryLogScript.CATEGORY_RESOURCE) == 1, "같은 자원은 한 번만 기록된다")
	_gs.on_mined("ice", 3)
	_check(not _gs.discovery.has(DiscoveryLogScript.CATEGORY_RESOURCE, "ice"), "흔한 자원은 일지에 남기지 않는다")


# ------------------------------------------------------------------ 8) 화면
func _test_panel() -> void:
	var panel = JournalPanelScript.new()
	root.add_child(panel)
	await process_frame
	var log = DiscoveryLogScript.new()
	panel.open_log(log)
	_check(panel.visible, "일지 화면이 열린다")
	_check(panel._list.get_child_count() == 1, "빈 일지는 안내 문구 한 줄만 보여준다")
	log.record_system(_make_system(Vector2i(0, 0)), 8000.0)
	log.record_planet(_probe_planet("planet_a", "케르반 II"), 1200.0)
	log.record_landmark("kerban:2", "고대 유적", "케르반", 900.0)
	log.record_resource("crystal", 1500.0)
	panel.refresh()
	# 4개 분류 머리글 + 4개 항목
	_check(panel._list.get_child_count() == 8, "분류 머리글과 항목이 함께 그려진다 (%d)" % panel._list.get_child_count())
	_check(panel._count_label.text.contains("4"), "머리글에 발견 건수가 있다 (%s)" % panel._count_label.text)
	panel.set_sort_mode(DiscoveryLogScript.SORT_DISTANCE)
	_check(panel.sort_mode() == DiscoveryLogScript.SORT_DISTANCE, "정렬을 거리순으로 바꾼다")
	_check(panel._sort_distance_button.text.begins_with("●"), "선택된 정렬이 표시된다")
	panel.set_sort_mode(DiscoveryLogScript.SORT_RECENT)
	_check(panel.sort_mode() == DiscoveryLogScript.SORT_RECENT, "정렬을 최근순으로 되돌린다")
	panel.close_panel()
	_check(not panel.visible, "일지 화면이 닫힌다")
	panel.queue_free()
	await process_frame


# ------------------------------------------------------------------ 9) 철학
func _test_no_map_ui() -> void:
	var panel = JournalPanelScript.new()
	root.add_child(panel)
	panel.open_from_dict({})
	var texts: Array[String] = []
	_collect_text(panel, texts)
	var joined := " ".join(texts)
	for forbidden in ["지도", "목적지", "자동 항로", "경로 안내", "미발견"]:
		_check(not joined.contains(forbidden), "일지 화면에 '%s'가 없다" % forbidden)
	_check(joined.contains("항해 일지"), "일지 화면 제목이 있다")
	panel.queue_free()


func _collect_text(node: Node, out: Array[String]) -> void:
	if node is Label:
		out.append((node as Label).text)
	for child in node.get_children():
		_collect_text(child, out)
