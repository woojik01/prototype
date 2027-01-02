extends Control

signal whiteout_reached

var elapsed := 0.0
## M8: 엔딩에서 보여주는 런 요약(로컬 계산, 전송 없음).
var summary_text := ""
## 우주 끝에서 기존 항해 일지에 남긴 짧은 발견. 일반 엔딩 테스트는 빈 값으로 유지한다.
var discovery_text := ""
var _active := false
var _whiteout_emitted := false
var _finished := false
var _font: Font


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var system_font := SystemFont.new()
	system_font.font_names = PackedStringArray(["Noto Sans CJK KR", "Noto Sans KR", "Malgun Gothic", "Apple SD Gothic Neo", "NanumGothic", "sans-serif"])
	system_font.allow_system_fallback = true
	_font = system_font
	set_process(false)


func start() -> void:
	elapsed = 0.0
	_active = true
	_whiteout_emitted = false
	_finished = false
	visible = true
	set_process(true)
	queue_redraw()


func reset() -> void:
	summary_text = ""
	discovery_text = ""
	_active = false
	elapsed = 0.0
	_whiteout_emitted = false
	_finished = false
	visible = false
	set_process(false)


func can_restart() -> bool:
	return _finished


func _process(delta: float) -> void:
	if not _active:
		return
	elapsed += delta
	if not _whiteout_emitted and elapsed >= Tuning.STORY_ENDING_WHITEOUT_TIME:
		_whiteout_emitted = true
		whiteout_reached.emit()
	if elapsed >= Tuning.STORY_ENDING_RESTART_TIME:
		_finished = true
	queue_redraw()


## 엔딩 문구 목록. 관문·목표 요약은 넣지 않고, 도달·정지·떡밥만 남긴다.
func lines() -> Array[Dictionary]:
	var line_color := Color(0.16, 0.20, 0.26)
	var first := Tuning.STORY_ENDING_FIRST_LINE_TIME
	var interval := Tuning.STORY_ENDING_LINE_INTERVAL
	var navigation_text := "항법 좌표: 잔상 기록" if not discovery_text.is_empty() else "항법 좌표: 없음"
	var entries: Array[Dictionary] = [
		{"text": "지구 응답: 없음", "y": 0.40, "size": 20, "time": first, "color": line_color},
		{"text": navigation_text, "y": 0.455, "size": 20, "time": first + interval, "color": line_color},
		{"text": "우주 끝: 도달", "y": 0.51, "size": 20, "time": first + interval * 2.0, "color": line_color},
		{"text": "엔진: 정지", "y": 0.565, "size": 20, "time": first + interval * 3.0, "color": line_color},
		{"text": "EDGEWARD", "y": 0.64, "size": 36, "time": Tuning.STORY_ENDING_TITLE_TIME, "color": Color(0.08, 0.11, 0.16)},
		{"text": "확장판에서 계속", "y": 0.705, "size": 18, "time": Tuning.STORY_ENDING_TITLE_TIME + 0.5, "color": Color(0.30, 0.35, 0.42)},
	]
	if not discovery_text.is_empty():
		entries.append({"text": discovery_text, "y": 0.745, "size": 15, "time": Tuning.STORY_ENDING_TITLE_TIME + 0.3, "color": Color(0.10, 0.35, 0.38)})
	if not summary_text.is_empty():
		entries.append({"text": summary_text, "y": 0.80, "size": 14, "time": Tuning.STORY_ENDING_TITLE_TIME + 0.4, "color": Color(0.34, 0.38, 0.45)})
	if _finished:
		entries.append({"text": "R: 프로토타입 재시작", "y": 0.94, "size": 13, "time": Tuning.STORY_ENDING_RESTART_TIME, "color": Color(0.42, 0.46, 0.52)})
	return entries


func _draw() -> void:
	if not _active:
		return
	var viewport_size := size if size.x > 0.0 and size.y > 0.0 else get_viewport_rect().size
	var fade := clampf(elapsed / Tuning.STORY_ENDING_FADE_DURATION, 0.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, viewport_size), Color(1.0, 1.0, 1.0, fade), true)
	for entry in lines():
		_draw_centered(String(entry["text"]), viewport_size, float(entry["y"]), int(entry["size"]), float(entry["time"]), entry["color"])


func _draw_centered(text_value: String, viewport_size: Vector2, y_ratio: float, font_size: int, start_time: float, color: Color) -> void:
	var alpha := clampf((elapsed - start_time) / 0.35, 0.0, 1.0)
	if alpha <= 0.0 or _font == null:
		return
	draw_string(_font, Vector2(0.0, viewport_size.y * y_ratio), text_value, HORIZONTAL_ALIGNMENT_CENTER, viewport_size.x, font_size, Color(color, alpha))
