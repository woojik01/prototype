extends Control

signal prologue_completed

## 프롤로그: 요청자 작성 예정.
##
## 이 장면은 타이틀 다음, 지구 이륙 앞에 놓이는 **맨 처음** 삽입 지점이다.
## 오프닝의 흐름은 정해져 있다: (1) 우주 내부가 아닌 곳에서 오는 신호를 받는다
## (2) 그것이 우주 내 신호가 아님을 확인한다 (3) Past를 회상한다
## (4) 우주 끝까지 가겠다는 결심으로 이륙한다.
##
## 대사·연출 문구는 스토리가 미정이라 **비워 둔다**(요청자 지정 여백).
## 아래 두 배열에 같은 형식으로 채우면 연출 골격이 그대로 재생된다.
##   {"speaker": "화자", "text": "대사"}
## 타자기 연출, 단어 단위 줄바꿈, Enter/Space/클릭 진행, Esc·버튼 건너뛰기는
## 이미 동작하므로 문구를 넣기만 하면 된다.
const LINES: Array[Dictionary] = []

## Past(회상) 블록: LINES가 끝난 뒤 이어진다. 내용은 미정(요청자 작성 예정).
const PAST_LINES: Array[Dictionary] = []

var line_index := 0
var _sequence: Array = []
var _speaker: Label
var _dialogue: Label
var _hint: Label
var _reveal := 0.0
var _changing := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_sequence = build_sequence()
	var background := ColorRect.new()
	background.color = Color.BLACK
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var system_font := SystemFont.new()
	system_font.font_names = PackedStringArray([
		"Noto Sans CJK KR", "Noto Sans KR", "Malgun Gothic",
		"Apple SD Gothic Neo", "NanumGothic", "sans-serif",
	])
	system_font.allow_system_fallback = true
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 120)
	margin.add_theme_constant_override("margin_right", 120)
	margin.add_theme_constant_override("margin_top", 80)
	margin.add_theme_constant_override("margin_bottom", 64)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 24)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(box)
	_speaker = Label.new()
	_speaker.add_theme_font_override("font", system_font)
	_speaker.add_theme_font_size_override("font_size", 24)
	_speaker.add_theme_color_override("font_color", Color(0.55, 0.78, 1.0))
	box.add_child(_speaker)
	_dialogue = Label.new()
	_dialogue.add_theme_font_override("font", system_font)
	_dialogue.add_theme_font_size_override("font_size", 30)
	_dialogue.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98))
	_dialogue.add_theme_constant_override("line_spacing", 12)
	# M8.2: 한글 단어 중간 줄바꿈("가시겠/습니까?")을 막기 위해 단어 단위로만 줄바꿈한다.
	_dialogue.autowrap_mode = TextServer.AUTOWRAP_WORD
	# M8.2: 타자기 연출 중 텍스트가 다시 배열되며 잔상처럼 겹쳐 보이던 문제를
	# 막기 위해 전체 문장을 먼저 모양 잡은 뒤 글자만 가리도록 한다.
	_dialogue.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_dialogue.custom_minimum_size = Vector2(900, 150)
	_dialogue.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_dialogue)
	_hint = Label.new()
	_hint.text = "Enter / Space / 클릭으로 계속 · Esc 건너뛰기"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.add_theme_font_override("font", system_font)
	_hint.add_theme_font_size_override("font_size", 16)
	_hint.add_theme_color_override("font_color", Color(0.42, 0.46, 0.54))
	box.add_child(_hint)
	# M8.1: 터치·마우스용 건너뛰기 버튼(우상단). 배경 ColorRect가 child 0으로 유지된다.
	var skip_button := Button.new()
	skip_button.name = "SkipButton"
	skip_button.text = "건너뛰기 »"
	skip_button.focus_mode = Control.FOCUS_NONE
	skip_button.add_theme_font_override("font", system_font)
	skip_button.add_theme_font_size_override("font_size", 16)
	skip_button.add_theme_color_override("font_color", Color(0.62, 0.68, 0.78))
	skip_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	skip_button.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	skip_button.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	skip_button.anchor_left = 1.0
	skip_button.anchor_right = 1.0
	skip_button.offset_left = -160.0
	skip_button.offset_right = -32.0
	skip_button.offset_top = 28.0
	skip_button.offset_bottom = 64.0
	skip_button.pressed.connect(_finish)
	add_child(skip_button)
	if _sequence.is_empty():
		# 요청자 작성 여백: 문구가 없으면 장면을 붙잡지 않고 바로 이륙으로 넘긴다.
		call_deferred("_finish")
		return
	_show_line()


## 프롤로그 → Past 회상 순서를 하나로 합친다. 삽입 지점은 past_start_index로 읽을 수 있다.
func build_sequence() -> Array:
	var sequence: Array = []
	sequence.append_array(LINES)
	sequence.append_array(PAST_LINES)
	return sequence


func past_start_index() -> int:
	return LINES.size()


func _process(delta: float) -> void:
	if _changing or _dialogue == null:
		return
	var length := _dialogue.text.length()
	if _dialogue.visible_characters >= length:
		return
	_reveal += delta * 42.0
	_dialogue.visible_characters = mini(int(_reveal), length)


func _input(event: InputEvent) -> void:
	if _changing:
		return
	# M8.1: Esc로 언제든 프롤로그를 건너뛸 수 있다.
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_finish()
		return
	var advance := false
	if event is InputEventKey and event.pressed and not event.echo:
		advance = event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER or event.keycode == KEY_SPACE
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		advance = true
	elif event is InputEventScreenTouch and event.pressed:
		advance = true
	if not advance:
		return
	get_viewport().set_input_as_handled()
	if _dialogue.visible_characters < _dialogue.text.length():
		_dialogue.visible_characters = _dialogue.text.length()
		return
	line_index += 1
	if line_index >= _sequence.size():
		_finish()
		return
	_show_line()


func _show_line() -> void:
	if line_index < 0 or line_index >= _sequence.size():
		return
	var line: Dictionary = _sequence[line_index]
	_speaker.text = String(line.get("speaker", ""))
	_dialogue.text = String(line.get("text", ""))
	_dialogue.visible_characters = 0
	_reveal = 0.0
	_hint.text = "Enter / Space / 클릭으로 계속 · Esc 건너뛰기  %d/%d" % [line_index + 1, _sequence.size()]


func _finish() -> void:
	if _changing:
		return
	_changing = true
	# M8.2: 장면 전환 프레임에 "건너뛰기" 버튼과 마지막 대사가 잠깐 남는 잔류를
	# 막기 위해 전환 전에 화면을 즉시 숨긴다.
	hide()
	prologue_completed.emit()
	GameState.complete_prologue()
