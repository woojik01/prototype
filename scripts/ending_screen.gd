extends Control

signal whiteout_reached

var elapsed := 0.0
## M8: 엔딩에서 보여주는 런 요약(로컬 계산, 전송 없음).
var summary_text := ""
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


func _draw() -> void:
	if not _active:
		return
	var viewport_size := size if size.x > 0.0 and size.y > 0.0 else get_viewport_rect().size
	var fade := clampf(elapsed / Tuning.STORY_ENDING_FADE_DURATION, 0.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, viewport_size), Color(1.0, 1.0, 1.0, fade), true)
	var line_color := Color(0.16, 0.20, 0.26)
	_draw_centered("지구 응답: 없음", viewport_size, 0.40, 20, Tuning.STORY_ENDING_FIRST_LINE_TIME, line_color)
	_draw_centered("항법 좌표: 없음", viewport_size, 0.40 + 0.055, 20, Tuning.STORY_ENDING_FIRST_LINE_TIME + Tuning.STORY_ENDING_LINE_INTERVAL, line_color)
	_draw_centered("우주 끝: 도달", viewport_size, 0.40 + 0.110, 20, Tuning.STORY_ENDING_FIRST_LINE_TIME + Tuning.STORY_ENDING_LINE_INTERVAL * 2.0, line_color)
	_draw_centered("EDGEWARD", viewport_size, 0.64, 36, Tuning.STORY_ENDING_TITLE_TIME, Color(0.08, 0.11, 0.16))
	_draw_centered("확장판에서 계속", viewport_size, 0.64 + 0.065, 18, Tuning.STORY_ENDING_TITLE_TIME + 0.5, Color(0.30, 0.35, 0.42))
	if not summary_text.is_empty():
		_draw_centered(summary_text, viewport_size, 0.80, 14, Tuning.STORY_ENDING_TITLE_TIME + 0.4, Color(0.34, 0.38, 0.45))
	if _finished:
		_draw_centered("R: 프로토타입 재시작", viewport_size, 0.94, 13, Tuning.STORY_ENDING_RESTART_TIME, Color(0.42, 0.46, 0.52))


func _draw_centered(text_value: String, viewport_size: Vector2, y_ratio: float, font_size: int, start_time: float, color: Color) -> void:
	var alpha := clampf((elapsed - start_time) / 0.35, 0.0, 1.0)
	if alpha <= 0.0 or _font == null:
		return
	draw_string(_font, Vector2(0.0, viewport_size.y * y_ratio), text_value, HORIZONTAL_ALIGNMENT_CENTER, viewport_size.x, font_size, Color(color, alpha))
