extends SceneTree

## R7 메뉴 테스트: 타이틀 플레이/설정 흐름, 설정 저장, 일시정지.
##
## 검증:
##  1) 설정 파일은 항상 정규화되어 읽히고, 깨져도 기본값으로 돌아간다
##  2) 설정을 바꾸면 즉시 적용되고 파일에도 남는다(터치 조작·도움 모드·자동 저장)
##  3) 타이틀은 플레이/설정/종료 메인 메뉴를 갖고, 플레이는 새로하기와 이어하기를 나눈다
##  4) 자동 저장을 끄면 요청해도 쓰지 않는다
##  5) 일시정지는 트리를 멈추고, Esc로 닫히며, 설정·타이틀 복귀가 동작한다
##  6) 두 씬 모두 Esc로 일시정지가 열리고, 제작 패널이 열려 있으면 먼저 닫는다

const SaveSystemScript = preload("res://scripts/save_system.gd")
const GameSettingsScript = preload("res://scripts/game_settings.gd")

const TEST_SLOT := 3

var _failures: Array[String] = []
var _gs: Node
var _original_settings: Dictionary = {}
var _settings_existed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node("GameState")
	_gs.auto_change_scenes = false
	_settings_existed = FileAccess.file_exists(GameSettingsScript.PATH)
	_original_settings = GameSettingsScript.read_file()
	SaveSystemScript.delete_slot(TEST_SLOT)

	_test_settings_file()
	_test_settings_apply()
	_test_autosave_gate()
	await _test_title_menu()
	await _test_pause_menu()
	await _test_scene_pause()

	SaveSystemScript.delete_slot(TEST_SLOT)
	_gs.game_started = false
	paused = false
	if _settings_existed:
		GameSettingsScript.write_file(_original_settings)
	else:
		GameSettingsScript.delete_file()
	_gs.apply_settings(_original_settings)

	if _failures.is_empty():
		print("Menu and pause (R7) tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _key(keycode: int) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	return event


func _find_button(node: Node, text_value: String) -> Button:
	if node is Button and String((node as Button).text) == text_value:
		return node as Button
	for child in node.get_children():
		var found := _find_button(child, text_value)
		if found != null:
			return found
	return null


# --------------------------------------------------------- 1) 설정 파일
func _test_settings_file() -> void:
	var defaults := GameSettingsScript.defaults()
	_check(int(defaults["version"]) == GameSettingsScript.VERSION, "설정 기본값에 버전이 있다")
	_check(defaults["touch_mode"] == GameSettingsScript.TOUCH_AUTO, "터치 조작 기본값은 자동이다")
	_check(bool(defaults["autosave"]), "자동 저장은 기본으로 켜져 있다")
	_check(not bool(defaults["assisted_mode"]), "도움 모드는 기본으로 꺼져 있다")

	GameSettingsScript.delete_file()
	_check(GameSettingsScript.read_file()["touch_mode"] == GameSettingsScript.TOUCH_AUTO, "파일이 없으면 기본값을 쓴다")
	_check(GameSettingsScript.write_file({"assisted_mode": true, "touch_mode": GameSettingsScript.TOUCH_ON, "autosave": false}), "설정 쓰기 성공")
	var loaded := GameSettingsScript.read_file()
	_check(bool(loaded["assisted_mode"]), "도움 모드가 저장된다")
	_check(String(loaded["touch_mode"]) == GameSettingsScript.TOUCH_ON, "터치 조작이 저장된다")
	_check(not bool(loaded["autosave"]), "자동 저장이 저장된다")

	var normalized := GameSettingsScript.normalize({"touch_mode": "이상한 값"})
	_check(String(normalized["touch_mode"]) == GameSettingsScript.TOUCH_AUTO, "모르는 터치 모드는 자동으로 되돌린다")

	var file := FileAccess.open(GameSettingsScript.PATH, FileAccess.WRITE)
	file.store_string("{ 깨진 설정")
	file.close()
	_check(String(GameSettingsScript.read_file()["touch_mode"]) == GameSettingsScript.TOUCH_AUTO, "깨진 설정 파일은 기본값으로 읽는다")

	_check(GameSettingsScript.next_touch_mode(GameSettingsScript.TOUCH_AUTO) == GameSettingsScript.TOUCH_ON, "터치 모드 순환 auto→on")
	_check(GameSettingsScript.next_touch_mode(GameSettingsScript.TOUCH_ON) == GameSettingsScript.TOUCH_OFF, "터치 모드 순환 on→off")
	_check(GameSettingsScript.next_touch_mode(GameSettingsScript.TOUCH_OFF) == GameSettingsScript.TOUCH_AUTO, "터치 모드 순환 off→auto")


# --------------------------------------------------------- 2) 설정 적용
func _test_settings_apply() -> void:
	_gs.apply_settings(GameSettingsScript.defaults())
	_check(not _gs.assisted_mode and _gs.autosave_enabled, "기본값이 적용된다")
	_check(not _gs.assisted_mode or _gs.procedural.assisted_mode, "도움 모드는 절차 생성에도 전달된다")

	_gs.apply_settings({"assisted_mode": true, "touch_mode": GameSettingsScript.TOUCH_ON, "autosave": false})
	_check(_gs.assisted_mode, "도움 모드가 켜진다")
	_check(_gs.procedural.assisted_mode, "도움 모드가 절차 생성에 반영된다")
	_check(_gs.touch_mode == GameSettingsScript.TOUCH_ON, "터치 모드가 적용된다")
	_check(not _gs.autosave_enabled, "자동 저장이 꺼진다")
	_check(_gs.touch_input_enabled(), "터치 모드 '항상'은 헤드리스에서도 켜진다")

	_check(_gs.save_settings(), "설정 저장 성공")
	var saved := GameSettingsScript.read_file()
	_check(bool(saved["assisted_mode"]) and not bool(saved["autosave"]), "런타임 값이 파일에 남는다")

	_gs.load_settings()
	_check(_gs.touch_mode == GameSettingsScript.TOUCH_ON, "load_settings가 파일 값을 되살린다")

	_gs.reset_settings()
	_check(not _gs.touch_input_enabled(), "기본값(자동)은 헤드리스에서 터치를 끈다")
	_check(_gs.autosave_enabled, "기본값으로 되돌리면 자동 저장이 켜진다")
	_gs.apply_settings(GameSettingsScript.defaults())


# ---------------------------------------------------- 3) 자동 저장 스위치
func _test_autosave_gate() -> void:
	SaveSystemScript.delete_slot(TEST_SLOT)
	_gs.current_slot = TEST_SLOT
	_gs.game_started = true
	_gs.save_enabled = true
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_gs.current_scene_kind = "space"

	_gs.apply_settings({"autosave": false})
	_gs.request_autosave("test")
	_gs._tick_autosave(5.0)
	_check(not FileAccess.file_exists(SaveSystemScript.slot_path(TEST_SLOT)), "자동 저장이 꺼져 있으면 쓰지 않는다")
	_check(_gs.save_now("manual"), "스위치와 무관한 즉시 저장은 동작한다")
	_check(FileAccess.file_exists(SaveSystemScript.slot_path(TEST_SLOT)), "즉시 저장 파일이 생긴다")

	_gs.apply_settings({"autosave": true})
	SaveSystemScript.delete_slot(TEST_SLOT)
	_gs.request_autosave("test")
	_gs._tick_autosave(5.0)
	_check(FileAccess.file_exists(SaveSystemScript.slot_path(TEST_SLOT)), "자동 저장이 켜지면 다시 쓴다")
	SaveSystemScript.delete_slot(TEST_SLOT)
	_gs.game_started = false


# ------------------------------------------------------------- 4) 타이틀
func _test_title_menu() -> void:
	_gs.apply_settings(GameSettingsScript.defaults())
	SaveSystemScript.delete_slot(TEST_SLOT)
	var title = load("res://scenes/title.tscn").instantiate()
	root.add_child(title)
	await process_frame
	title.set_process(false)

	_check(title.current_panel() == "main", "타이틀은 메인 메뉴에서 시작한다")
	var main_panel: Control = title._panels["main"]
	_check(_find_button(main_panel, "플레이") != null, "메인 메뉴에 플레이 버튼이 있다")
	_check(_find_button(main_panel, "설정") != null, "메인 메뉴에 설정 버튼이 있다")
	_check(_find_button(main_panel, "종료") != null, "메인 메뉴에 종료 버튼이 있다")

	title.show_play()
	_check(title.current_panel() == "play", "플레이 버튼은 플레이 화면을 연다")
	var play_panel: Control = title._panels["play"]
	_check(_find_button(play_panel, "새로하기") != null, "플레이 화면에 새로하기가 있다")
	_check(not title.has_continue_rows(), "저장이 없으면 이어하기 목록이 비어 있다")

	title.show_slot_picker()
	_check(title.current_panel() == "slots", "새로하기는 슬롯 선택을 연다")
	_check(title._slot_rows.size() == 3, "슬롯 3개를 보여준다")
	_check(_find_button(title._panels["slots"], "시작") != null, "빈 슬롯은 시작 버튼을 쓴다")

	SaveSystemScript.write_slot(TEST_SLOT, {
		"world": {"seed": 4242},
		"scene": {"kind": "space"},
		"progress": {"distance_from_earth": 900, "knowledge_known": 2, "knowledge_total": 8},
	})
	title.refresh_slots()
	title.show_play()
	_check(title.has_continue_rows(), "저장이 생기면 이어하기가 나타난다")
	_check(title.continue_slots().has(TEST_SLOT), "저장된 슬롯이 이어하기 목록에 있다")
	var continue_row: Dictionary = {}
	for row in title._continue_rows:
		if int(row["slot"]) == TEST_SLOT:
			continue_row = row
			break
	_check(not continue_row.is_empty() and _find_button(title._panels["play"], "이어하기") != null, "이어하기 버튼이 있다")

	# R10 항해 일지: 저장된 슬롯의 발견 기록만 연다.
	SaveSystemScript.write_slot(TEST_SLOT, {
		"world": {"seed": 4242},
		"scene": {"kind": "space"},
		"progress": {"distance_from_earth": 900, "knowledge_known": 2, "knowledge_total": 11},
		"discovery": {
			"order": 2,
			"systems": {"sys_0_0": [1, "아라론", "정착권", "등급 3 · 행성 4", 8000]},
			"planets": {"kerban": [2, "케르반", "얼음 행성", "home", 1000]},
			"landmarks": {},
			"resources": {},
		},
	})
	title.refresh_slots()
	title.show_play()
	_check(_find_button(title._panels["play"], "일지") != null, "이어하기 줄에 일지 진입점이 있다")
	_check(title.open_slot_journal(TEST_SLOT), "저장된 슬롯의 일지를 연다")
	_check(title.journal_panel().visible, "타이틀 일지 화면이 보인다")
	_check(title.journal_panel()._count_label.text.contains("2"), "타이틀 일지에 발견 건수가 나온다 (%s)" % title.journal_panel()._count_label.text)
	title._close_journal()
	_check(not title.journal_panel().visible, "타이틀 일지를 닫는다")
	_check(not title.open_slot_journal(2), "빈 슬롯의 일지는 열지 않는다")

	title.show_settings()
	_check(title.current_panel() == "settings", "설정 버튼은 설정 화면을 연다")
	_check(title._settings_panel.visible, "설정 패널이 보인다")
	var assisted_row: Dictionary = title._settings_panel._rows[0]
	_check(String(assisted_row["key"]) == "assisted_mode", "첫 설정 항목은 도움 모드다")
	var before := bool(_gs.assisted_mode)
	title._settings_panel._on_value_pressed("assisted_mode")
	_check(bool(_gs.assisted_mode) != before, "설정 값을 바꾸면 즉시 적용된다")
	_check(bool(GameSettingsScript.read_file()["assisted_mode"]) == bool(_gs.assisted_mode), "바꾼 값이 파일에 남는다")
	title._settings_panel._on_value_pressed("assisted_mode")
	title._settings_panel.close()
	_check(title.current_panel() == "main", "설정을 닫으면 메인 메뉴로 돌아온다")

	title.queue_free()
	await process_frame
	SaveSystemScript.delete_slot(TEST_SLOT)
	_gs.apply_settings(GameSettingsScript.defaults())


# --------------------------------------------------------- 5) 일시정지 메뉴
func _test_pause_menu() -> void:
	var pause = load("res://scripts/pause_menu.gd").new()
	root.add_child(pause)
	await process_frame
	pause.set_process(false)

	_check(not pause.is_open(), "일시정지는 닫힌 상태로 시작한다")
	pause.open()
	_check(pause.is_open(), "open()으로 열린다")
	_check(paused, "열면 트리가 멈춘다")
	_check(not pause._pause_button.visible, "일시정지 중에는 일시정지 버튼을 숨긴다")

	pause._on_settings_pressed()
	_check(pause.settings_panel().visible, "일시정지에서 설정을 열 수 있다")
	pause.settings_panel().close()
	_check(not pause.settings_panel().visible, "설정을 닫으면 일시정지로 돌아온다")

	# R10 항해 일지: 일시정지 메뉴에서 현재 실행의 발견 기록을 연다.
	_gs.discovery.reset()
	_gs.discovery.record("systems", "sys_0_0", "아라론", "정착권 · 등급 3", "home", 8000.0)
	pause.open_journal()
	_check(pause.journal_panel().visible, "일시정지에서 항해 일지를 연다")
	_check(pause.journal_panel()._count_label.text.contains("1"), "일지에 기록된 건수가 보인다")
	pause._unhandled_input(_key(KEY_ESCAPE))
	_check(not pause.journal_panel().visible, "Esc 로 일지가 먼저 닫힌다")
	_check(pause.is_open(), "일지를 닫아도 일시정지는 유지된다")
	pause._unhandled_input(_key(KEY_ESCAPE))
	_check(not pause.is_open(), "Esc 로 일시정지가 닫힌다")
	_check(not paused, "닫으면 트리가 다시 흐른다")

	pause.set_pause_button_visible(true)
	_check(pause._pause_button.visible, "터치용 일시정지 버튼을 켤 수 있다")

	# 타이틀 복귀: 진행을 저장하고 시작 화면으로 넘긴다.
	SaveSystemScript.delete_slot(TEST_SLOT)
	_gs.current_slot = TEST_SLOT
	_gs.game_started = true
	_gs.current_scene_kind = "space"
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var title_requests := {"count": 0}
	pause.title_requested.connect(func() -> void: title_requests["count"] += 1)
	pause.open()
	pause._on_title_pressed()
	_check(FileAccess.file_exists(SaveSystemScript.slot_path(TEST_SLOT)), "타이틀로 갈 때 진행을 저장한다")
	_check(int(title_requests["count"]) == 1, "타이틀 복귀 신호를 보낸다")
	_check(not _gs.game_started, "타이틀로 가면 게임 진행 상태를 내려놓는다")
	_check(not paused, "타이틀로 가면 일시정지가 풀린다")

	pause.queue_free()
	await process_frame
	SaveSystemScript.delete_slot(TEST_SLOT)
	_gs.game_started = false


# ------------------------------------------------- 6) 씬에서의 일시정지
func _test_scene_pause() -> void:
	_gs.apply_settings(GameSettingsScript.defaults())
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_gs.current_scene_kind = "space"
	_gs.earth_launch_pending = false
	_gs.returning_to_space = false

	var space = load("res://scenes/space_scene.tscn").instantiate()
	root.add_child(space)
	await process_frame
	space.set_process(false)
	space.set_physics_process(false)
	space._phase = space.Phase.PLAYING
	_check(not space._pause_menu.is_open(), "우주 씬은 일시정지 없이 시작한다")
	space._input(_key(KEY_ESCAPE))
	_check(space._pause_menu.is_open(), "우주 씬에서 Esc로 일시정지가 열린다")
	_check(paused, "우주 씬 일시정지는 트리를 멈춘다")
	space._pause_menu.close()

	space._open_crafting()
	space._input(_key(KEY_ESCAPE))
	_check(not space._is_crafting_open() and not space._pause_menu.is_open(), "제작 패널이 열려 있으면 Esc는 제작을 먼저 닫는다")

	space._phase = space.Phase.ENDING
	space._input(_key(KEY_ESCAPE))
	_check(not space._pause_menu.is_open(), "엔딩 중에는 일시정지가 열리지 않는다")
	space._phase = space.Phase.PLAYING

	_gs.apply_settings({"touch_mode": GameSettingsScript.TOUCH_OFF})
	_check(not space._touch_input_active, "터치 조작을 숨기면 조이스틱이 꺼진다")
	_gs.apply_settings({"touch_mode": GameSettingsScript.TOUCH_ON})
	space._touch_input_active = _gs.touch_input_enabled()
	space._apply_input_mode()
	_check(space._pause_menu._pause_button.visible, "터치 조작이 켜지면 일시정지 버튼이 보인다")

	space.queue_free()
	await process_frame
	_gs.apply_settings(GameSettingsScript.defaults())

	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_gs.current_scene_kind = "planet"
	_gs.current_planet = 0
	_gs.surface_angle = 1.2
	_gs.restore_pending = false
	var planet = load("res://scenes/planet_scene.tscn").instantiate()
	root.add_child(planet)
	await process_frame
	planet.set_process(false)
	planet._phase = planet.Phase.EXPLORE
	planet._input(_key(KEY_ESCAPE))
	_check(planet._pause_menu.is_open(), "표면 씬에서 Esc로 일시정지가 열린다")
	planet._pause_menu.close()
	planet._phase = planet.Phase.CHANGING
	_check(not planet._can_pause(), "화면 전환 중에는 일시정지할 수 없다")

	planet.queue_free()
	await process_frame
	paused = false
