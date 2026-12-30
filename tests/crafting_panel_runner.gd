extends SceneTree

var _failures: Array[String] = []
var _game_state: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_game_state = root.get_node("GameState")
	_game_state.auto_change_scenes = false
	var panel = load("res://scripts/crafting_panel.gd").new()
	root.add_child(panel)
	await process_frame
	panel.open_panel()
	# 5개 레시피가 720p 화면에 잘리지 않고 들어가야 한다.
	_check(panel.get_combined_minimum_size().y <= 720.0, "제작 패널이 720p 화면에 들어간다 (높이 %.0f)" % panel.get_combined_minimum_size().y)
	_test_cards(panel)
	_test_states(panel)
	await _test_mouse_and_feedback(panel)
	_test_shortcut_pages(panel)
	panel.queue_free()
	await process_frame
	if _failures.is_empty():
		print("M4 crafting card UI tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _test_cards(panel: Control) -> void:
	_game_state.reset_progress()
	_game_state.player_in_ship = true
	_game_state.gain_resource("ice", 3)
	_game_state.gain_resource("methane", 3)
	_game_state.gain_resource("iron_ore", 3)
	_game_state.set_oxygen(92.0)
	_game_state.fuel = 89.0
	_game_state.hull = 83.0
	panel.refresh()
	_check(panel._rows.size() == Knowledge.RECIPES.size(), "recipe slots match the recipe table")
	for i in panel._rows.size():
		_check(panel._rows[i].recipe_index == i, "card key badge index %d" % i)
	for i in 3:
		var data: Dictionary = panel._rows[i]._data
		_check(bool(data["available"]), "available card %d" % i)
		_check(not bool(data["material_missing"]), "material available card %d" % i)
		_check(not bool(data["gauge_full"]), "gauge not full card %d" % i)
	_check(absf(float(panel._rows[0]._data["actual"]) - 8.0) < 0.001, "oxygen overflow actual recovery")
	_check(absf(float(panel._rows[0]._data["after"]) - 100.0) < 0.001, "oxygen capped after value")
	_check(absf(float(panel._rows[1]._data["actual"]) - 11.0) < 0.001, "fuel overflow actual recovery")
	_check(absf(float(panel._rows[2]._data["after"]) - 95.0) < 0.001, "hull after value")
	# 개방형 + 발견형: 미발견 레시피는 카드 자체가 없다.
	var visible := 0
	for row in panel._rows:
		if row.visible:
			visible += 1
	_check(visible == 4, "정비 3종 + 드릴 II만 처음에 보인다 (%d)" % visible)
	var drive_index := Knowledge.drive_index()
	_check(not panel._rows[drive_index].visible, "undiscovered drive card is not drawn")
	_check(panel._objective_label.text.contains("지식"), "panel header shows the knowledge counter")
	_check(not panel._objective_label.text.contains("다음 목표"), "panel header does not show a next objective")
	_check(not panel._objective_label.text.contains("미충족"), "panel header does not show unmet prerequisites")
	# 지식을 얻으면 카드가 나타나고, 재료만 있으면 바로 만들 수 있다.
	for index in 3:
		_game_state.knowledge.add_fragment_for(Knowledge.DRIVE_ID, "panel:%d" % index)
	_game_state.gain_resource("exium", 2)
	panel.refresh()
	_check(panel._rows[drive_index].visible, "drive card appears after discovery")
	_check(bool(panel._rows[drive_index]._data["available"]), "discovered drive becomes craftable")
	_check(bool(_game_state.craft_recipe(drive_index)["success"]), "drive crafts after discovery")
	panel.refresh()
	_check(String(panel._rows[drive_index]._data["reason"]) == "이미 제작됨", "drive cannot be built twice")
	_check(panel._objective_label.text.contains("드라이브"), "panel header shows the drive state")


func _test_states(panel: Control) -> void:
	_game_state.resource_counts["ice"] = 0
	panel.refresh()
	_check(bool(panel._rows[0]._data["material_missing"]), "missing material flag")
	_check(not bool(panel._rows[0]._data["available"]), "missing material disables card")
	_check(String(panel._rows[0]._data["reason"]) == "재료 부족", "missing material badge reason")
	_game_state.resource_counts["ice"] = 1
	_game_state.set_oxygen(100.0)
	panel.refresh()
	_check(bool(panel._rows[0]._data["gauge_full"]), "full gauge flag")
	_check(String(panel._rows[0]._data["reason"]) == "게이지 가득 참", "full gauge badge reason")
	_check(is_equal_approx(float(panel._rows[0]._data["actual"]), 0.0), "full gauge has no recovery segment")
	panel._rows[0]._on_mouse_entered()
	_check(panel._rows[0]._hovered, "card hover state")
	panel._rows[0]._on_mouse_exited()
	_check(not panel._rows[0]._hovered, "card hover exit")


func _test_mouse_and_feedback(panel: Control) -> void:
	_game_state.reset_progress()
	_game_state.player_in_ship = true
	_game_state.gain_resource("ice", 1)
	_game_state.set_oxygen(50.0)
	panel.open_panel()
	panel.craft_requested.connect(func(index: int) -> void:
		_game_state.craft_recipe(index)
		panel.refresh()
	)
	panel._rows[0].pressed.emit()
	_check(_game_state.get_resource_count("ice") == 0, "mouse click consumes material")
	_check(absf(_game_state.oxygen - 90.0) < 0.001, "mouse click restores oxygen")
	_check(int(panel._rows[0]._data["resource_count"]) == 0, "card material count refreshes immediately")
	_check(absf(float(panel._rows[0]._data["current"]) - 90.0) < 0.001, "card current gauge refreshes immediately")
	_check(absf(float(panel._rows[0]._data["after"]) - 100.0) < 0.001, "card preview refreshes immediately")
	_check(panel._feedback_label.text == "산소 +40", "fixed feedback text")
	_check(panel._rows[0]._feedback_time > 0.0, "success card pulse")
	await process_frame
	var last_card: Control = panel._rows[panel._rows.size() - 1]
	_check(panel._feedback_label.global_position.y >= last_card.global_position.y + last_card.size.y, "feedback does not overlap cards")
	panel._rows[0]._process(1.0)
	_check(is_zero_approx(panel._rows[0]._feedback_time), "success pulse is brief")


## R9/R11 단축키: 레시피가 19종이라 한 페이지(10키)로는 부족하다.
## 페이지를 넘겨 19종 전부를 키보드로 제작할 수 있어야 하고,
## 카드에 보이는 글자는 실제로 눌러야 하는 키여야 한다.
func _test_shortcut_pages(panel: Control) -> void:
	_game_state.reset_progress()
	_game_state.player_in_ship = true
	panel.set_page(0)
	panel.refresh()
	_check(panel.page_count() == 1, "레시피 3종일 때 페이지는 1개다")
	_check(panel.visible_recipe_count() == 4, "기본 지식 4종만 보인다")
	# 숨은(미발견) 레시피는 단축키도 받지 않는다.
	var hidden_shortcut := 0
	for row in panel._rows:
		if not row.visible:
			hidden_shortcut += row.shortcut_number
	_check(hidden_shortcut == 0, "미발견 카드는 단축키 번호를 받지 않는다")
	for index in Knowledge.RECIPES.size():
		var entry: Dictionary = Knowledge.RECIPES[index]
		if bool(entry["base_known"]):
			continue
		for fragment in int(entry["fragments"]):
			_game_state.knowledge.add_fragment_for(String(entry["id"]), "shortcut:%s:%d" % [entry["id"], fragment])
	panel.refresh()
	_check(_game_state.knowledge.known_count() == Knowledge.RECIPES.size(), "레시피 19종 전체 발견(%d)" % _game_state.knowledge.known_count())
	_check(panel.visible_recipe_count() == Knowledge.RECIPES.size(), "발견한 19종이 모두 목록에 있다")
	_check(panel.page_count() == 2, "19종이면 단축키 페이지는 2개다")
	_check(panel.page_index() == 0, "패널을 열면 첫 페이지다")

	# 1페이지: 1~9는 1~9번째, 0은 10번째.
	for number in range(1, panel.MAX_SHORTCUTS + 1):
		var recipe_index: int = panel.recipe_for_shortcut(number)
		_check(recipe_index == number - 1, "1페이지 %d번 키 → %d번 레시피" % [number, number - 1])
	var expected_label := "0" if panel.MAX_SHORTCUTS == 10 else str(panel.MAX_SHORTCUTS)
	_check(panel.shortcut_label_for(panel.MAX_SHORTCUTS - 1) == expected_label, "10번째 카드는 0 키로 표시된다")
	_check(panel._rows[panel.MAX_SHORTCUTS - 1].shortcut_label() == expected_label, "카드 배지도 0으로 그린다")
	_check(panel.shortcut_label_for(panel.MAX_SHORTCUTS) == "", "2페이지 카드는 1페이지에서 번호가 없다")
	_check(panel.recipe_for_shortcut(panel.MAX_SHORTCUTS + 1) == -1, "없는 단축키 번호는 -1")

	# 2페이지: 11번째 레시피가 1번 키.
	panel.turn_page()
	_check(panel.page_index() == 1, "Tab으로 2페이지로 넘어간다")
	_check(panel.recipe_for_shortcut(1) == panel.MAX_SHORTCUTS, "2페이지 1번 키 → 11번째 레시피")
	_check(panel.shortcut_label_for(panel.MAX_SHORTCUTS) == "1", "11번째 카드는 1 키로 표시된다")
	_check(panel.shortcut_label_for(0) == "", "1페이지 카드는 2페이지에서 번호가 없다")
	_check(panel.recipe_for_shortcut(2) == panel.MAX_SHORTCUTS + 1, "2페이지 2번 키 → 12번째 레시피")
	_check(panel.recipe_for_shortcut(9) == panel.MAX_SHORTCUTS + 8, "2페이지 9번 키 → 19번째 레시피")
	_check(panel.recipe_for_shortcut(panel.MAX_SHORTCUTS) == -1, "2페이지 마지막 키(0)는 빈 자리다")
	panel.turn_page()
	_check(panel.page_index() == 0, "마지막 페이지 다음은 첫 페이지로 돌아온다")
	panel.turn_page(-1)
	_check(panel.page_index() == 1, "Shift+Tab은 이전 페이지로 간다")

	# 페이지가 달라져도 11종 모두 키보드로 도달한다.
	var reached := {}
	for page_value in panel.page_count():
		panel.set_page(page_value)
		for number in range(1, panel.MAX_SHORTCUTS + 1):
			var recipe_index: int = panel.recipe_for_shortcut(number)
			if recipe_index >= 0:
				reached[recipe_index] = true
	_check(reached.size() == Knowledge.RECIPES.size(), "단축키로 19종 전부에 도달한다 (%d)" % reached.size())

	# 실제 입력으로 마지막 레시피를 제작한다(2페이지 1번 키).
	panel.set_page(1)
	var last_index: int = panel.recipe_for_shortcut(1)
	var last_recipe: Dictionary = Knowledge.RECIPES[last_index]
	var resource_id := String(last_recipe["resource_id"])
	_game_state.resource_counts[resource_id] = int(last_recipe["resource_amount"]) + 2
	_game_state.set_oxygen(10.0)
	_game_state.fuel = 10.0
	_game_state.hull = 10.0
	panel.refresh()
	var before: int = _game_state.get_resource_count(resource_id)
	_check(bool(_game_state.craft_recipe(last_index)["success"]), "2페이지 카드도 제작된다")
	_check(_game_state.get_resource_count(resource_id) == before - int(last_recipe["resource_amount"]), "2페이지 제작도 재료를 소모한다")
	panel.set_page(0)

	# 미발견으로 되돌리면 카드도 단축키도 사라진다.
	_game_state.reset_progress()
	panel.set_page(0)
	panel.refresh()
	_check(panel.visible_recipe_count() == 4, "리셋하면 기본 지식 4종만 보인다")
	_check(panel.page_count() == 1, "리셋하면 페이지가 1개다")
	_check(panel.recipe_for_shortcut(1) == 0, "리셋 후 1번 키는 첫 카드다")


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
