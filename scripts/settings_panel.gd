extends Control

## R7 설정 패널. 타이틀과 일시정지 메뉴가 같은 것을 쓴다.
##
## 값을 바꾸면 즉시 적용하고 파일에도 쓴다. 확인 버튼을 따로 두지 않는 이유는,
## 설정 항목이 셋뿐이고 모두 화면에서 바로 결과가 보이기 때문이다.

signal closed

const UIStyleScript = preload("res://scripts/ui_style.gd")
const GameSettingsScript = preload("res://scripts/game_settings.gd")

const ROWS := [
	{"key": "assisted_mode", "label": "도움 모드", "hint": "산소·연료·선체 패널티를 완화합니다"},
	{"key": "touch_mode", "label": "터치 조작", "hint": "가상 조이스틱 표시 방식(자동/항상/숨김)"},
	{"key": "autosave", "label": "자동 저장", "hint": "항해 중 30초마다와 주요 행동 뒤에 저장합니다"},
	{"key": "nav_guide", "label": "항로 안내", "hint": "가장 가까운 행성·회수 대상의 방향과 거리를 표시합니다"},
	{"key": "hints", "label": "조작 안내", "hint": "처음 필요한 순간에만 짧게 표시합니다"},
]

var _font: Font
var _rows: Array[Dictionary] = []
var _hint: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = _make_korean_font()
	_build()
	refresh()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	visible = true
	refresh()


func close() -> void:
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible


func refresh() -> void:
	var settings: Dictionary = GameState.settings_snapshot()
	for row in _rows:
		var key := String(row["key"])
		var value_button: Button = row["value"]
		value_button.text = _value_text(key, settings)
		var note: Label = row["note"]
		note.text = String(row["hint"])


func _value_text(key: String, settings: Dictionary) -> String:
	match key:
		"assisted_mode":
			return "켜짐" if bool(settings.get("assisted_mode", false)) else "꺼짐"
		"touch_mode":
			match String(settings.get("touch_mode", GameSettingsScript.TOUCH_AUTO)):
				GameSettingsScript.TOUCH_ON:
					return "항상"
				GameSettingsScript.TOUCH_OFF:
					return "숨김"
				_:
					return "자동"
		"autosave":
			return "켜짐" if bool(settings.get("autosave", true)) else "꺼짐"
		"nav_guide":
			return "켜짐" if bool(settings.get("nav_guide", true)) else "꺼짐"
		"hints":
			return "켜짐" if bool(settings.get("hints", true)) else "꺼짐"
		_:
			return "-"


func _on_value_pressed(key: String) -> void:
	var settings: Dictionary = GameState.settings_snapshot()
	match key:
		"assisted_mode":
			settings["assisted_mode"] = not bool(settings.get("assisted_mode", false))
		"touch_mode":
			settings["touch_mode"] = GameSettingsScript.next_touch_mode(String(settings.get("touch_mode", GameSettingsScript.TOUCH_AUTO)))
		"autosave":
			settings["autosave"] = not bool(settings.get("autosave", true))
		"nav_guide":
			settings["nav_guide"] = not bool(settings.get("nav_guide", true))
		"hints":
			settings["hints"] = not bool(settings.get("hints", true))
	GameState.apply_settings(settings)
	GameState.save_settings()
	refresh()


func _on_reset_pressed() -> void:
	GameState.reset_settings()
	refresh()


func _build() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.004, 0.010, 0.030, 0.86)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyleScript.panel_style(UIStyleScript.PANEL_RADIUS))
	panel.custom_minimum_size = Vector2(560, 0)
	center.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)

	var title := UIStyleScript.make_label("설정", _font, UIStyleScript.FONT_TITLE)
	column.add_child(title)

	for definition in ROWS:
		column.add_child(_build_row(definition))

	_hint = UIStyleScript.make_label("바꾼 설정은 즉시 적용되고 다음 실행에도 유지됩니다.", _font, UIStyleScript.FONT_CAPTION)
	_hint.add_theme_color_override("font_color", UIStyleScript.MUTED_TEXT)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_hint)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 10)
	column.add_child(footer)
	var reset_button := _make_button("기본값", 110)
	reset_button.pressed.connect(_on_reset_pressed)
	footer.add_child(reset_button)
	var close_button := _make_button("닫기", 110)
	close_button.pressed.connect(close)
	footer.add_child(close_button)


func _build_row(definition: Dictionary) -> Control:
	var key := String(definition["key"])
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyleScript.panel_style(10, Color(0.03, 0.05, 0.11, 0.72)))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)

	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 2)
	row.add_child(texts)
	var label := UIStyleScript.make_label(String(definition["label"]), _font, UIStyleScript.FONT_BODY)
	texts.add_child(label)
	var note := UIStyleScript.make_label(String(definition["hint"]), _font, UIStyleScript.FONT_CAPTION)
	note.add_theme_color_override("font_color", UIStyleScript.MUTED_TEXT)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texts.add_child(note)

	var value_button := _make_button("", 120)
	value_button.pressed.connect(_on_value_pressed.bind(key))
	row.add_child(value_button)

	_rows.append({
		"key": key,
		"label": label,
		"note": note,
		"hint": String(definition["hint"]),
		"value": value_button,
	})
	return panel


func _make_button(text_value: String, width: float) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(width, 44)
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", UIStyleScript.FONT_BODY)
	UIStyleScript.style_button(button)
	return button


func _make_korean_font() -> Font:
	var system_font := SystemFont.new()
	system_font.font_names = PackedStringArray([
		"Noto Sans CJK KR", "Noto Sans KR", "Malgun Gothic",
		"Apple SD Gothic Neo", "NanumGothic", "sans-serif",
	])
	system_font.allow_system_fallback = true
	return system_font
