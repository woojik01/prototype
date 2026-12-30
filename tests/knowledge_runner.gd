extends SceneTree

## R3 "발견형 제작" 헤드리스 테스트.
##
## 검증:
##  1) 레시피 19종 중 정비 3종 + 드릴 II만 처음부터 알고, 나머지는 발견 대상이다
##  2) 조각 배정이 결정론적이고, 같은 대상은 같은 조각을 주며 중복 계상되지 않는다
##  3) 지식이 없으면 제작할 수 없고 재료도 소모되지 않는다("지식 부족")
##  4) 조각을 모으면 해금되고, 해금된 레시피만 제작 목록에 그려진다
##  5) 표면 랜드마크 조사는 처음 한 번만 조각을 준다
##  6) 개량·스캐너·증폭기 효과가 실제 수치에 반영된다
##  7) 지식 상태가 직렬화/복원으로 그대로 유지된다

var _failures: Array[String] = []
var _gs: Node
var _measured: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node("GameState")
	_gs.auto_change_scenes = false
	_test_recipe_table()
	_test_fragment_determinism()
	_test_unknown_recipe_is_blocked()
	_test_unlock_and_craft()
	_test_landmark_investigation()
	_test_upgrade_effects()
	await _test_panel_visibility()
	_test_serialization()
	print("R3 measured: %s" % JSON.stringify(_measured))
	if _failures.is_empty():
		print("Discovery crafting (R3) tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _unlock_drive() -> void:
	for index in 3:
		_gs.knowledge.add_fragment_for(Knowledge.DRIVE_ID, "test:drive:%d" % index)


# ------------------------------------------------------------------ 1) 레시피 표
func _test_recipe_table() -> void:
	_check(Knowledge.RECIPES.size() == 19, "레시피는 19종이다 (정비 6 · 탐험 7 · 추진 6)")
	var base_known := 0
	for entry in Knowledge.RECIPES:
		if bool(entry["base_known"]):
			base_known += 1
	_check(base_known == 4, "기본 지식은 정비 3종 + 드릴 II다")
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_check(_gs.knowledge.known_count() == 4, "시작 지식은 4/19")
	_check(not _gs.knowledge.known(Knowledge.DRIVE_ID), "경계 드라이브는 처음엔 모른다")
	_check(Knowledge.drive_index() >= 0, "드라이브 레시피 인덱스를 찾을 수 있다")
	_check(String(Knowledge.recipe("oxygen")["stat"]) == "oxygen", "기본 정비 레시피 정의가 유지된다")


# --------------------------------------------------------- 2) 조각 결정론·중복
func _test_fragment_determinism() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var first: Dictionary = _gs.acquire_fragment(Knowledge.SOURCE_DERELICT, "chunk_derelict_1")
	var again: Dictionary = _gs.acquire_fragment(Knowledge.SOURCE_DERELICT, "chunk_derelict_1")
	_check(not first.is_empty(), "폐우주선은 조각을 준다")
	_check(bool(first["added"]), "첫 획득은 새 조각이다")
	_check(not bool(again["added"]), "같은 대상 재획득은 중복 계상되지 않는다")
	_check(String(first["fragment_id"]) == String(again["fragment_id"]), "같은 대상은 같은 조각을 준다")

	var repeated: Dictionary = _gs.acquire_fragment(Knowledge.SOURCE_DERELICT, "chunk_derelict_1")
	_check(String(repeated["recipe_id"]) == String(first["recipe_id"]), "조각 배정이 결정론적이다")

	var distinct := {}
	for index in 12:
		var result: Dictionary = _gs.acquire_fragment(Knowledge.SOURCE_DERELICT, "bulk_derelict_%d" % index)
		if not result.is_empty():
			distinct[String(result["fragment_id"])] = true
	_check(distinct.size() == 12, "서로 다른 대상은 서로 다른 조각을 준다 (%d개)" % distinct.size())

	var known_recipes := {}
	for recipe_id in ["signal_amplifier", "drive_mk1"]:
		if _gs.knowledge.fragments_of(recipe_id).size() > 0:
			known_recipes[recipe_id] = true
	_check(known_recipes.size() >= 1, "폐우주선 조각은 지정된 레시피 풀에서 나온다")


# -------------------------------------------------- 3) 미발견 레시피는 막힌다
func _test_unknown_recipe_is_blocked() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_gs.gain_resource("exium", 4)
	var index := Knowledge.drive_index()
	var reason: String = _gs.crafting_unavailable_reason(index)
	_check(reason == "지식 부족", "미발견 레시피는 지식 부족으로 막힌다 (사유: %s)" % reason)
	var result: Dictionary = _gs.craft_recipe(index)
	_check(not bool(result["success"]), "지식 없이는 제작되지 않는다")
	_check(_gs.get_resource_count("exium") == 4, "실패한 제작은 재료를 소모하지 않는다")
	_check(not _gs.drive_ready, "실패한 제작은 상태를 바꾸지 않는다")


# ------------------------------------------------------- 4) 해금과 제작
func _test_unlock_and_craft() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_gs.gain_resource("exium", 4)
	var index := Knowledge.drive_index()
	_gs.knowledge.add_fragment_for(Knowledge.DRIVE_ID, "probe:1")
	_gs.knowledge.add_fragment_for(Knowledge.DRIVE_ID, "probe:2")
	_check(not _gs.knowledge.known(Knowledge.DRIVE_ID), "조각 2/3으로는 해금되지 않는다")
	_check(_gs.crafting_unavailable_reason(index) == "지식 부족", "조각이 모자라면 여전히 지식 부족")
	_gs.knowledge.add_fragment_for(Knowledge.DRIVE_ID, "probe:3")
	_check(_gs.knowledge.known(Knowledge.DRIVE_ID), "조각 3/3에서 해금된다")
	_check(_gs.knowledge_summary_text() == "지식 · 5/19", "지식 카운터가 5/19로 갱신된다")
	_check(_gs.crafting_unavailable_reason(index) == "", "해금되면 재료만 확인한다")
	var crafted: Dictionary = _gs.craft_recipe(index)
	_check(bool(crafted["success"]), "해금 후 제작에 성공한다")
	_check(_gs.drive_ready, "드라이브가 준비 상태가 된다")
	_check(_gs.get_resource_count("exium") == 2, "엑시움 2개를 소모한다")
	var known: bool = _gs.knowledge.add_fragment_for(Knowledge.DRIVE_ID, "probe:3")
	_check(not known, "이미 가진 조각은 다시 계상되지 않는다")


# ------------------------------------------------- 5) 랜드마크 조사
func _test_landmark_investigation() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var first: Dictionary = _gs.investigate_landmark("kerban", 1)
	_check(bool(first["first"]), "처음 조사한 랜드마크는 새 기록이다")
	_check(bool(first["fragment"].get("added", false)), "처음 조사는 조각을 준다")
	var before: int = _count_fragments()
	var again: Dictionary = _gs.investigate_landmark("kerban", 1)
	_check(not bool(again["first"]), "같은 랜드마크 재조사는 새 기록이 아니다")
	_check(_count_fragments() == before, "재조사로 조각이 늘지 않는다")
	var other: Dictionary = _gs.investigate_landmark("kerban", 2)
	_check(bool(other["first"]), "다른 랜드마크는 별개다")
	_check(_gs.landmark_investigated("kerban:1"), "조사 기록이 남는다")


func _count_fragments() -> int:
	var total := 0
	for entry in Knowledge.RECIPES:
		total += _gs.knowledge.fragments_of(String(entry["id"])).size()
	return total


# ------------------------------------------------- 6) 개량·스캐너·증폭기 효과
func _test_upgrade_effects() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_check(is_equal_approx(_gs.drive_speed_cap(), Tuning.DRIVE_SPEED_CAP), "개량 전 최고 속도는 기본값")
	_check(is_equal_approx(_gs.drive_fuel_burn(), Tuning.DRIVE_FUEL_BURN_RATE), "개량 전 연료 소모는 기본값")
	_check(is_zero_approx(_gs.turn_anomaly_relief()), "개량 전에는 조향 이상 상쇄가 없다")

	for index in 2:
		_gs.knowledge.add_fragment_for("drive_mk2", "up:mk2:%d" % index)
	_gs.gain_resource("exium", 6)
	var mk2_index := Knowledge.index_of("drive_mk2")
	_check(bool(_gs.craft_recipe(mk2_index)["success"]), "드라이브 개량 I 제작")
	_check(is_equal_approx(_gs.drive_speed_cap(), Tuning.DRIVE_SPEED_CAP + Tuning.DRIVE_MK2_SPEED_BONUS), "개량 I은 최고 속도를 올린다")
	_check(is_equal_approx(_gs.drive_fuel_burn(), Tuning.DRIVE_FUEL_BURN_RATE * Tuning.DRIVE_MK2_FUEL_SCALE), "개량 I은 연료 소모를 줄인다")

	for index in 3:
		_gs.knowledge.add_fragment_for("drive_mk3", "up:mk3:%d" % index)
	_gs.gain_resource("exium", 6)
	var mk3_index := Knowledge.index_of("drive_mk3")
	_check(bool(_gs.craft_recipe(mk3_index)["success"]), "드라이브 개량 II 제작")
	_check(is_equal_approx(_gs.drive_speed_cap(), Tuning.DRIVE_SPEED_CAP + Tuning.DRIVE_MK2_SPEED_BONUS + Tuning.DRIVE_MK3_SPEED_BONUS), "개량 II는 최고 속도를 더 올린다")
	_check(is_equal_approx(_gs.turn_anomaly_relief(), Tuning.DRIVE_MK3_TURN_RELIEF), "개량 II는 조향 이상을 절반 상쇄한다")
	_measured["drive_cap_mk3"] = _gs.drive_speed_cap()

	_gs.reset_progress()
	_check(_gs.procedural.active_radius_value() == 1, "스캐너 없이는 활성 반경 1")
	for index in 2:
		_gs.knowledge.add_fragment_for("long_scanner", "scan:%d" % index)
	_gs.gain_resource("iron_ore", 3)
	var scanner_index := Knowledge.index_of("long_scanner")
	_check(bool(_gs.craft_recipe(scanner_index)["success"]), "장거리 스캐너 제작")
	_check(_gs.procedural.active_radius_value() == 1 + Equipment.SCANNER_RADIUS_BONUS[2], "스캐너 II는 활성 반경을 한 겹 늘린다 (%d)" % _gs.procedural.active_radius_value())
	_check(_gs.long_scanner_ready(), "스캐너 보유 상태가 반영된다")

	_gs.reset_progress()
	_check(not _gs.signal_amplifier_ready(), "증폭기 없이는 신호 반경 보너스가 없다")
	for index in 2:
		_gs.knowledge.add_fragment_for("signal_amplifier", "amp:%d" % index)
	_gs.gain_resource("iron_ore", 2)
	var amplifier_index := Knowledge.index_of("signal_amplifier")
	_check(bool(_gs.craft_recipe(amplifier_index)["success"]), "신호 증폭기 제작")
	_check(_gs.signal_amplifier_ready(), "증폭기 보유 상태가 반영된다")


# ------------------------------------------------- 7) 제작 목록 노출 규칙
func _test_panel_visibility() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_gs.player_in_ship = true
	var panel = load("res://scripts/crafting_panel.gd").new()
	root.add_child(panel)
	await process_frame
	panel.open_panel()
	_check(panel._rows.size() == Knowledge.RECIPES.size(), "카드 슬롯은 레시피 수만큼 준비된다")
	var visible := 0
	for row in panel._rows:
		if row.visible:
			visible += 1
	_check(visible == 4, "처음에는 정비 3종 + 드릴 II만 보인다 (보임 %d)" % visible)
	_check(not panel._rows[Knowledge.drive_index()].visible, "미발견 드라이브 카드는 그려지지 않는다")
	_check(panel._objective_label.text.contains("지식"), "패널 상단에 지식 카운터가 있다")
	_check(not panel._objective_label.text.contains("다음 목표"), "패널 상단에 목표 지시가 없다")

	_unlock_drive()
	panel.refresh()
	var visible_after := 0
	for row in panel._rows:
		if row.visible:
			visible_after += 1
	_check(visible_after == 5, "해금하면 드라이브 카드가 나타난다 (보임 %d)" % visible_after)
	_check(panel._rows[Knowledge.drive_index()].visible, "해금된 드라이브 카드가 보인다")
	panel.queue_free()
	await process_frame


# ------------------------------------------------------- 8) 직렬화
func _test_serialization() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_gs.knowledge.add_fragment_for(Knowledge.DRIVE_ID, "save:a")
	_gs.knowledge.add_fragment_for("drive_mk3", "save:b")
	var data: Dictionary = _gs.knowledge.to_dict()

	var restored = load("res://scripts/knowledge.gd").new()
	restored.from_dict(data)
	_check(restored.fragments_of(Knowledge.DRIVE_ID).size() == 1, "조각 목록이 복원된다")
	_check(restored.fragments_of(Knowledge.DRIVE_ID)[0] == "save:a", "조각 ID가 그대로 복원된다")
	_check(restored.known("drive_mk3") == false, "조각이 모자라면 미해금 상태가 유지된다")
	_check(restored.known_count() == 4, "기본 지식 4종은 복원 후에도 유지된다")

	for index in 3:
		restored.add_fragment_for(Knowledge.DRIVE_ID, "save:extra:%d" % index)
	_check(restored.known(Knowledge.DRIVE_ID), "복원 후 조각을 더하면 해금된다")
	var broken = load("res://scripts/knowledge.gd").new()
	broken.from_dict({"recipes": {"unknown_recipe": ["x"]}})
	_check(broken.known_count() == 4, "알 수 없는 레시피 항목은 무시한다")
