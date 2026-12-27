extends Control

signal prologue_completed

const LINES := [
	{"speaker": "관제사", "text": "EDGEWARD, 지구 궤도를 벗어날 준비가 됐습니까?"},
	{"speaker": "파일럿", "text": "연료는 충분합니다. 하지만 목적지가 문제입니다."},
	{"speaker": "관제사", "text": "신호는 우주 끝에서 옵니다. 기존 항법 좌표로는 발신지도 계산되지 않습니다."},
	{"speaker": "파일럿", "text": "그러면 지금 인류가 아는 물질로는 그곳까지 갈 수 없겠군요."},
	{"speaker": "관제사", "text": "맞습니다. 항로 밖의 미지 물질을 찾으십시오. 그것으로 경계 드라이브를 만드십시오."},
	{"speaker": "파일럿", "text": "지구를 뒤로하고, 우주 끝이 어딘지 직접 확인하겠습니다."},
	{"speaker": "관제사", "text": "이륙을 허가합니다. EDGEWARD, 우주 끝으로."},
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
	_dialogue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialogue.custom_minimum_size = Vector2(900, 150)
	_dialogue.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_dialogue)
	_hint = Label.new()
	_hint.text = "Enter / Space / 클릭으로 계속"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.add_theme_font_override("font", system_font)
	_hint.add_theme_font_size_override("font_size", 16)
	_hint.add_theme_color_override("font_color", Color(0.42, 0.46, 0.54))
	box.add_child(_hint)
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
	_hint.text = "Enter / Space / 클릭으로 계속  %d/%d" % [line_index + 1, LINES.size()]


func _finish() -> void:
	_changing = true
	prologue_completed.emit()
	GameState.complete_prologue()
