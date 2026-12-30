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
	_check(visible == 3, "only the maintenance recipes are visible at start (%d)" % visible)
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


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
