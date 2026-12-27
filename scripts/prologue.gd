extends Control

signal prologue_completed

## M8.1 프롤로그: 설정 나열이 아니라 인물과 동기를 먼저 보여준다.
## 파일럿이 지구를 떠나는 이유(형의 아르고 호와 다시 들리기 시작한 신호),
## 관제사와의 관계, 우주 끝 신호가 왜 중요한지가 드러나도록 구성했다.
## 약 60~90초 분량이며 Esc 키 또는 화면의 "건너뛰기" 버튼으로 언제든 넘길 수 있다.
const LINES := [
	{"speaker": "관제사", "text": "모든 점검이 끝났습니다, EDGEWARD. 이륙 전에 마지막으로 묻겠습니다. 정말 우주 끝까지 가시겠습니까?"},
	{"speaker": "파일럿", "text": "네. 3년 전 제 형의 배가 그 신호를 쫓아 나갔습니다. 그런데 지금, 그 신호가 다시 들리기 시작했어요."},
	{"speaker": "관제사", "text": "아르고 호의 마지막 항적인 거군요. 그 잔해는 최근에야 지구 궤도에서 표류 중인 걸 발견했습니다. 어떻게 돌아왔는지는 아무도 모르고요."},
	{"speaker": "파일럿", "text": "그래서 가는 겁니다. 형이 남긴 항법 기록이 아르고 호 잔해에 남아 있다면서요."},
	{"speaker": "관제사", "text": "기록은 건질 수 있을 겁니다. 다만 엑시움 신호에 동조하면 지구 통신이 교란되고, 경계를 넘으면 완전히 끊깁니다."},
	{"speaker": "파일럿", "text": "알고 있습니다. 그래도 누군가는 그 너머가 어떤 곳인지 직접 확인해야 하지 않겠습니까?"},
	{"speaker": "관제사", "text": "당신의 고집은 저도 말릴 수 없네요. …무사히 다녀오세요, EDGEWARD."},
	{"speaker": "파일럿", "text": "걱정 마세요. 먼저 기본기부터 다지겠습니다. 가까운 행성부터 차례로 들러 볼게요."},
	{"speaker": "관제사", "text": "그 말이라도 들려서 다행입니다. 이륙을 허가합니다."},
	{"speaker": "파일럿", "text": "지구는 뒤로하고, 우주 끝에서 뵙겠습니다."},
]

var line_index := 0
var _speaker: Label
var _dialogue: Label
var _hint: Label
var _reveal := 0.0
var _changing := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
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
	_show_line()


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
	if line_index >= LINES.size():
		_finish()
		return
	_show_line()


func _show_line() -> void:
	var line: Dictionary = LINES[line_index]
	_speaker.text = String(line["speaker"])
	_dialogue.text = String(line["text"])
	_dialogue.visible_characters = 0
	_reveal = 0.0
	_hint.text = "Enter / Space / 클릭으로 계속 · Esc 건너뛰기  %d/%d" % [line_index + 1, LINES.size()]


func _finish() -> void:
	if _changing:
		return
	_changing = true
	# M8.2: 장면 전환 프레임에 "건너뛰기" 버튼과 마지막 대사가 잠깐 남는 잔류를
	# 막기 위해 전환 전에 화면을 즉시 숨긴다.
	hide()
	prologue_completed.emit()
	GameState.complete_prologue()
