extends SceneTree

## R5 "프롤로그 여백·엔딩" 헤드리스 테스트.
##
## 검증:
##  1) 프롤로그 대사가 비어 있다(요청자 작성 예정) — 내용을 지어내지 않는다
##  2) 문구가 비면 장면을 붙잡지 않고 바로 이륙 준비로 넘어간다(prologue_seen·past_seen)
##  3) 연출 골격은 살아 있다: 검은 배경, 건너뛰기 버튼, 타자기, Enter 진행, Esc 건너뛰기
##  4) 작성자가 LINES/PAST_LINES 자리에 문구를 넣으면 순서대로 재생된다(프롤로그 → Past)
##  5) past_seen이 저장·복원된다(옛 저장은 프롤로그 시청 여부로 채운다)
##  6) 엔딩은 관문 요약 없이 흰 화면·엔진 정지·확장판 떡밥을 보여준다

const SaveSystemScript = preload("res://scripts/save_system.gd")
const TEST_SLOT := 3

var _failures: Array[String] = []
var _gs: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node("GameState")
	_gs.auto_change_scenes = false
	SaveSystemScript.delete_slot(TEST_SLOT)

	await _test_prologue_is_blank()
	await _test_skeleton_plays_authored_lines()
	_test_past_flag_roundtrip()
	await _test_ending_stops_engine()

	if _failures.is_empty():
		print("Prologue placeholder and ending (R5) tests passed")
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
	event.pressed = true
	return event


# ------------------------------------------------- 1)·2) 빈 프롤로그
func _test_prologue_is_blank() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_check(load("res://scripts/prologue.gd").LINES.is_empty(), "프롤로그 대사는 비어 있다(요청자 작성 예정)")
	_check(load("res://scripts/prologue.gd").PAST_LINES.is_empty(), "Past 회상 대사도 비어 있다(요청자 지정 여백)")

	var prologue = load("res://scenes/prologue.tscn").instantiate()
	root.add_child(prologue)
	await process_frame
	prologue.set_process(false)
	_check(prologue.get_child(0) is ColorRect and prologue.get_child(0).color == Color.BLACK, "검은 배경 연출은 유지된다")
	_check(prologue.find_child("SkipButton", true, false) != null, "건너뛰기 버튼이 있다")
	_check(_gs.prologue_seen, "문구가 없으면 프롤로그는 즉시 끝난다")
	_check(_gs.past_seen, "Past 회상도 함께 지나간 것으로 기록된다")
	_check(_gs.earth_launch_pending, "이륙 준비 상태가 된다")
	_check(not prologue.visible, "빈 프롤로그는 화면을 붙잡지 않는다")
	prologue.queue_free()
	await process_frame
	_gs.reset_progress()


# ------------------------------------- 3)·4) 작성자가 채웠을 때의 연출 골격
func _test_skeleton_plays_authored_lines() -> void:
	_gs.reset_progress()
	var prologue = load("res://scenes/prologue.tscn").instantiate()
	root.add_child(prologue)
	await process_frame
	prologue.set_process(false)

	# 빈 프롤로그는 _ready에서 이미 끝나 있으므로, 작성자가 문구를 채운 상태를 흉내 낸다.
	_gs.reset_progress()
	prologue._changing = false
	prologue.show()
	prologue._sequence = [
		{"speaker": "화자 A", "text": "첫 문장입니다."},
		{"speaker": "화자 A", "text": "둘째 문장입니다."},
		{"speaker": "화자 B", "text": "Past 회상 문장입니다."},
	]
	prologue.line_index = 0
	prologue._show_line()
	_check(prologue._speaker.text == "화자 A", "화자 표시가 재생된다")
	_check(prologue._dialogue.text == "첫 문장입니다.", "대사가 재생된다")
	_check(prologue._dialogue.visible_characters == 0, "타자기 연출은 0글자에서 시작한다")
	_check(String(prologue._hint.text).contains("1/3"), "진행 표시가 전체 행 수를 센다")

	prologue._input(_key(KEY_ENTER))
	_check(prologue._dialogue.visible_characters == prologue._dialogue.text.length(), "첫 입력은 문장을 모두 보여준다")
	prologue._input(_key(KEY_ENTER))
	_check(prologue.line_index == 1 and prologue._dialogue.text == "둘째 문장입니다.", "둘째 입력은 다음 행으로 넘어간다")
	prologue._input(_key(KEY_ENTER))
	prologue._input(_key(KEY_ENTER))
	_check(prologue.line_index == 2 and prologue._speaker.text == "화자 B", "셋째 행(회상 블록)까지 이어진다")
	_check(not _gs.prologue_seen, "마지막 행 전에는 아직 끝나지 않는다")
	prologue._input(_key(KEY_ENTER))
	prologue._input(_key(KEY_ENTER))
	_check(_gs.prologue_seen and _gs.past_seen, "마지막 행 뒤에 프롤로그가 끝난다")

	prologue.queue_free()
	await process_frame

	_gs.reset_progress()
	var skipped = load("res://scenes/prologue.tscn").instantiate()
	root.add_child(skipped)
	await process_frame
	skipped.set_process(false)
	_gs.reset_progress()
	skipped._changing = false
	skipped.show()
	skipped._sequence = [{"speaker": "화자 A", "text": "건너뛸 문장입니다."}]
	skipped._show_line()
	skipped._input(_key(KEY_ESCAPE))
	_check(_gs.prologue_seen and _gs.earth_launch_pending, "Esc 건너뛰기로 바로 이륙 준비가 된다")
	skipped.queue_free()
	await process_frame
	_gs.reset_progress()


# ------------------------------------------------------- 5) 플래그 저장/복원
func _test_past_flag_roundtrip() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_check(not _gs.prologue_seen and not _gs.past_seen, "새 진행은 프롤로그·Past 모두 미시청")
	_gs.complete_prologue()
	_check(_gs.prologue_seen and _gs.past_seen, "프롤로그 완료는 두 플래그를 함께 세운다")
	var snapshot: Dictionary = _gs.snapshot()
	_check(bool(snapshot["flags"]["past_seen"]), "스냅샷에 past_seen이 있다")

	_gs.reset_progress()
	_check(not _gs.past_seen, "초기화하면 다시 미시청")
	_gs.restore_from(snapshot)
	_check(_gs.past_seen and _gs.prologue_seen, "복원하면 두 플래그가 함께 돌아온다")

	# 옛 저장(플래그 없음)은 프롤로그 시청 여부로 채운다.
	var migrated := SaveSystemScript._migrate({"version": 1, "flags": {"prologue_seen": true}})
	_check(bool(migrated["flags"]["past_seen"]), "past_seen이 없던 저장은 프롤로그 시청 여부를 따른다")
	var migrated_unseen := SaveSystemScript._migrate({"version": 1, "flags": {"prologue_seen": false}})
	_check(not bool(migrated_unseen["flags"]["past_seen"]), "프롤로그를 안 본 저장은 Past도 미시청")
	_gs.reset_progress()


# --------------------------------------------------------- 6) 엔딩
func _test_ending_stops_engine() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_gs.drive_ready = true
	_gs.drive_active = true
	_gs.ending_seen = false
	var scene = load("res://scenes/space_scene.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	scene.set_physics_process(false)
	scene._ending_screen.set_process(false)
	scene.ship.velocity = Vector2(420, -180)

	scene._begin_ending()
	_check(scene._phase == scene.Phase.ENDING, "엔딩 단계로 들어간다")
	_check(not _gs.drive_active, "엔진(드라이브)이 정지한다")
	_check(scene.ship.velocity.length() < 0.001, "속도가 0이 된다")
	_check(not scene.ship.control_enabled, "조작이 잠긴다")
	_check(_gs.ending_seen, "엔딩 시청이 기록된다")
	_check(scene._ending_screen.visible, "흰 화면 연출이 시작된다")

	scene._on_ending_whiteout()
	_check(not scene.ship.visible and not scene.hud.visible, "엔진 정지 뒤 계기가 꺼진다")
	_check(not scene.starfield.visible and not scene.planet_root.visible, "배경과 천체가 사라진다")

	var screen = load("res://scripts/ending_screen.gd").new()
	root.add_child(screen)
	await process_frame
	screen.set_process(false)
	screen.summary_text = ""
	var texts: Array[String] = []
	for entry in screen.lines():
		texts.append(String(entry["text"]))
	var joined := " | ".join(texts)
	_check(texts.size() >= 6, "엔딩 문구가 여섯 줄 이상이다 (%d줄)" % texts.size())
	_check(joined.contains("우주 끝: 도달"), "도달 문구가 있다")
	_check(joined.contains("엔진: 정지"), "엔진 정지가 계기로 표시된다")
	_check(joined.contains("확장판에서 계속"), "다음 확장판 떡밥이 남아 있다")
	_check(not joined.contains("관문"), "관문 요약은 엔딩에서 사라졌다")
	_check(not joined.contains("미충족") and not joined.contains("다음 목표"), "목표 지시 문구는 없다")
	_check(texts[texts.size() - 1] == "확장판에서 계속", "떡밥이 요약 앞 마지막 문구다")

	screen._finished = true
	var finished_texts: Array[String] = []
	for entry in screen.lines():
		finished_texts.append(String(entry["text"]))
	_check(" | ".join(finished_texts).contains("재시작"), "끝나면 재시작 안내가 더해진다")
	screen.queue_free()
	scene.queue_free()
	await process_frame
	_gs.reset_progress()
