extends SceneTree

## R13 "첫 10분" 헤드리스 테스트.
##
## 검증:
##  1) 표면 대시: 기본 보행 속도 계약은 그대로 두고, 누르고 있는 동안만 빨라진다
##  2) 채집 타격감: 수집 순간 카메라가 흔들리고, 곧 원위치로 돌아온다
##  3) 타이틀: 검은 화면 대신 움직이는 장면을 그리고, 숫자 하나로 바로 시작한다
##  4) 제작 패널: 지식 조각을 어디서 얻는지 한 줄로 알려준다

const TitleBackdropScript = preload("res://scripts/title_backdrop.gd")
const FlightHintsScript = preload("res://scripts/flight_hints.gd")
const KnowledgeScript = preload("res://scripts/knowledge.gd")
const GameSettingsScript = preload("res://scripts/game_settings.gd")
const SaveSystemScript = preload("res://scripts/save_system.gd")
const PlanetDataScript = preload("res://scripts/planet_data.gd")

const TEST_SLOT := 2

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

	_test_sprint_tuning()
	_test_mining_impact()
	await _test_title_backdrop()
	await _test_title_quick_start()
	await _test_fragment_source_hint()

	SaveSystemScript.delete_slot(TEST_SLOT)
	_gs.game_started = false
	paused = false
	if _settings_existed:
		GameSettingsScript.write_file(_original_settings)
	else:
		GameSettingsScript.delete_file()
	_gs.apply_settings(_original_settings)

	if _failures.is_empty():
		print("First ten minutes (R13) tests passed")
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


# ------------------------------------------------------------- 1) 표면 대시
func _test_sprint_tuning() -> void:
	# 한 바퀴 시간 계약(biomes_runner)은 기본 보행 속도에 걸려 있다. 그 값은 건드리지 않는다.
	_check(is_equal_approx(Tuning.WALK_SPEED, 150.0), "기본 보행 속도는 그대로다 (%.0f)" % Tuning.WALK_SPEED)
	_check(Tuning.SURFACE_SPRINT_SCALE > 1.3 and Tuning.SURFACE_SPRINT_SCALE < 2.0, "대시 배율은 1.3~2.0이다 (%.2f)" % Tuning.SURFACE_SPRINT_SCALE)

	_check(InputMap.has_action("sprint"), "대시 입력 액션이 등록되어 있다")
	var has_shift := false
	for event in InputMap.action_get_events("sprint"):
		if event is InputEventKey and int(event.physical_keycode) == KEY_SHIFT:
			has_shift = true
	_check(has_shift, "대시는 Shift 키에 묶여 있다")

	var data := PlanetDataScript.new(PlanetDataScript.DEFAULTS[0])
	var astronaut := Astronaut.new()
	astronaut.center = Vector2.ZERO
	astronaut.surface_radius = Tuning.PLANET_SURFACE_RADIUS
	astronaut.height_query = Callable(data, "height_at")
	astronaut.gravity = Tuning.BASE_GRAVITY * data.gravity_scale
	astronaut.walk_speed = Tuning.WALK_SPEED
	astronaut.jump_speed = Tuning.JUMP_SPEED
	astronaut.set_polar_state(0.0)
	_check(is_equal_approx(astronaut.current_speed(), Tuning.WALK_SPEED), "가만히 있으면 기본 속도다")

	astronaut.move_axis = 1.0
	astronaut._physics_process(0.1)
	var walk_arc: float = absf(data.angle_delta(astronaut.theta, 0.0)) * Tuning.PLANET_SURFACE_RADIUS
	_check(absf(walk_arc - Tuning.WALK_SPEED * 0.1) < 0.5, "대시 없이 0.1초에 걷는 거리는 기본 속도다 (%.2f)" % walk_arc)

	astronaut.set_polar_state(0.0)
	astronaut.move_axis = 1.0
	astronaut.sprint_scale = Tuning.SURFACE_SPRINT_SCALE
	var sprint_speed := Tuning.WALK_SPEED * Tuning.SURFACE_SPRINT_SCALE
	_check(is_equal_approx(astronaut.current_speed(), sprint_speed), "대시 중 속도는 기본 속도의 배수다")
	astronaut._physics_process(0.1)
	var sprint_arc: float = absf(data.angle_delta(astronaut.theta, 0.0)) * Tuning.PLANET_SURFACE_RADIUS
	_check(absf(sprint_arc - sprint_speed * 0.1) < 0.5, "대시 중 0.1초에 걷는 거리가 배수만큼 늘어난다 (%.2f)" % sprint_arc)
	_check(sprint_arc > walk_arc * 1.3, "대시가 실제로 더 멀리 간다")

	astronaut.set_polar_state(0.0)
	_check(is_equal_approx(astronaut.sprint_scale, 1.0), "상태를 새로 세우면 대시가 풀린다")

	_check(FlightHintsScript.text_for(FlightHintsScript.LANDING_CONTROLS).find("Shift") >= 0, "착륙 안내가 대시 키를 알려준다")
	astronaut.free()


# --------------------------------------------------- 2) 채집 타격감(카메라 흔들림)
func _test_mining_impact() -> void:
	_check(Tuning.MINING_SHAKE_STRENGTH > 0.0, "채집 흔들림 세기가 0보다 크다")
	_check(Tuning.MINING_SHAKE_DURATION > 0.0 and Tuning.MINING_SHAKE_DURATION < 0.6, "흔들림은 짧게 끝난다")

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
	planet.set_physics_process(false)
	planet._phase = planet.Phase.EXPLORE

	_check(planet._shake_offset() == Vector2.ZERO, "가만히 있을 때는 화면이 흔들리지 않는다")
	planet._add_camera_shake(Tuning.MINING_SHAKE_STRENGTH)
	var offset: Vector2 = planet._shake_offset()
	_check(offset.length() > 0.0, "채집하면 카메라가 흔들린다")
	_check(offset.length() <= Tuning.MINING_SHAKE_STRENGTH + 0.001, "흔들림은 정한 세기를 넘지 않는다 (%.2f)" % offset.length())
	planet._set_camera_for_focus(planet._focus_angle, 1.0)
	_check(planet.camera.offset.length() > 0.0, "흔들림이 실제 카메라 offset에 실린다")

	planet._process(Tuning.MINING_SHAKE_DURATION + 0.05)
	_check(planet._shake_offset() == Vector2.ZERO, "흔들림은 곧 멈춘다")
	planet._set_camera_for_focus(planet._focus_angle, 1.0)
	_check(planet.camera.offset == Vector2.ZERO, "멈춘 뒤 카메라가 원위치로 돌아온다")

	planet.queue_free()
	await process_frame


# ------------------------------------------------------------- 3) 타이틀 장면
func _test_title_backdrop() -> void:
	var backdrop := TitleBackdropScript.new()
	root.add_child(backdrop)
	await process_frame
	_check(backdrop.star_count() >= 180, "타이틀 배경에 별이 충분히 있다 (%d)" % backdrop.star_count())
	_check(backdrop.mouse_filter == Control.MOUSE_FILTER_IGNORE, "배경은 입력을 가로채지 않는다")
	backdrop.advance(0.5)
	_check(backdrop.elapsed > 0.49, "배경 장면은 시간에 따라 움직인다 (%.2f)" % backdrop.elapsed)
	var first := backdrop.elapsed
	backdrop.advance(0.25)
	_check(backdrop.elapsed > first, "배경 장면은 계속 진행된다")
	backdrop.queue_free()
	await process_frame

	_gs.apply_settings(GameSettingsScript.defaults())
	SaveSystemScript.delete_slot(TEST_SLOT)
	var title = load("res://scenes/title.tscn").instantiate()
	root.add_child(title)
	await process_frame
	title.set_process(false)
	_check(title.backdrop() != null, "타이틀이 움직이는 배경 장면을 갖는다")
	_check(title.backdrop().star_count() >= 180, "타이틀 배경이 같은 장면을 그린다")
	title.queue_free()
	await process_frame


# --------------------------------------------------------- 4) 숫자 하나로 시작
func _test_title_quick_start() -> void:
	_gs.apply_settings(GameSettingsScript.defaults())
	SaveSystemScript.delete_slot(TEST_SLOT)
	var title = load("res://scenes/title.tscn").instantiate()
	root.add_child(title)
	await process_frame
	title.set_process(false)

	_check(title.current_panel() == "main", "타이틀은 메인 메뉴에서 시작한다")
	_check(String(title._hint_text("main")).find("1~3") >= 0, "메인 화면이 숫자 바로 시작을 알려준다")

	title.quick_start_slot(TEST_SLOT)
	_check(_gs.game_started, "빈 슬롯에서 숫자를 누르면 새 게임이 시작된다")
	_check(_gs.current_slot == TEST_SLOT, "고른 슬롯으로 시작한다 (%d)" % _gs.current_slot)
	_check(not title.is_confirm_open(), "빈 슬롯은 덮어쓰기 확인을 띄우지 않는다")

	_gs.game_started = false
	SaveSystemScript.write_slot(TEST_SLOT, {
		"world": {"seed": 4242},
		"scene": {"kind": "space"},
		"progress": {"distance_from_earth": 900, "knowledge_known": 2, "knowledge_total": 19},
	})
	title.refresh_slots()
	title.quick_start_slot(TEST_SLOT)
	_check(_gs.game_started, "기록이 있는 슬롯에서 숫자를 누르면 이어하기가 시작된다")
	_check(_gs.current_slot == TEST_SLOT, "이어하기도 같은 슬롯으로 들어간다")

	# 기록이 있는 슬롯의 '새로하기'는 여전히 확인을 거친다(실수로 덮어쓰지 않는다).
	title._new_game_slot(TEST_SLOT)
	_check(title.is_confirm_open(), "기록이 있는 슬롯의 새로하기는 확인을 띄운다")
	title._close_confirm()

	SaveSystemScript.delete_slot(TEST_SLOT)
	title.queue_free()
	await process_frame
	_gs.game_started = false


# ------------------------------------------------- 5) 지식 조각 획득 경로 안내
func _test_fragment_source_hint() -> void:
	# GameState 오토로드가 준비된 뒤에 읽는다(스크립트 최상단 preload는 오토로드보다 먼저 컴파일된다).
	var panel = load("res://scripts/crafting_panel.gd").new()
	root.add_child(panel)
	await process_frame
	panel.open_panel()
	_check(panel._fragment_hint != null, "제작 패널에 조각 획득 경로 줄이 있다")
	_check(panel._fragment_hint.text == KnowledgeScript.FRAGMENT_SOURCES_TEXT, "획득 경로 문구가 고정되어 있다")
	_check(panel._fragment_hint.text.find("폐우주선") >= 0, "획득 경로에 폐우주선이 있다")
	_check(panel._fragment_hint.text.find("랜드마크") >= 0, "획득 경로에 랜드마크가 있다")
	_check(panel._fragment_hint.visible, "아직 모르는 레시피가 있으면 경로를 보여준다")
	_check(panel._fragment_hint.visible == (_gs.knowledge.known_count() < KnowledgeScript.RECIPES.size()), "획득 경로 표시는 남은 지식 수와 맞물린다")
	panel.queue_free()
	await process_frame
