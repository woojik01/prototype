extends Control

## R4 타이틀: 저장 슬롯 3개와 새 게임·이어하기·덮어쓰기·종료.
##
## 자동 저장이 켜진 게임이라 "새 게임"과 "이어하기"의 차이는 슬롯 하나뿐이다.
## 그래서 타이틀은 슬롯 목록 그 자체를 화면으로 쓰고, 별도 메뉴를 두지 않는다.

const SaveSystemScript = preload("res://scripts/save_system.gd")
const UIStyleScript = preload("res://scripts/ui_style.gd")

const PROLOGUE_SCENE_PATH := "res://scenes/prologue.tscn"
const SPACE_SCENE_PATH := "res://scenes/space_scene.tscn"
const PLANET_SCENE_PATH := "res://scenes/planet_scene.tscn"

var _font: Font
var _slot_rows: Array[Dictionary] = []
var _hint: Label
var _confirm_root: Control
var _confirm_label: Label
var _confirm_slot := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = _make_korean_font()
	_build_background()
	_build_layout()
	_build_confirm()
	refresh_slots()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if _confirm_root != null and _confirm_root.visible:
		return
	if event.keycode < KEY_1 or event.keycode > KEY_3:
		return
	var slot := int(event.keycode) - KEY_0
	if SaveSystemScript.has_slot(slot):
		_continue_slot(slot)
	else:
		_new_game_slot(slot)
	get_viewport().set_input_as_handled()


## 슬롯 요약을 다시 읽어 화면에 반영한다. 저장·삭제 뒤에 호출한다.
func refresh_slots() -> void:
	for row in _slot_rows:
		var slot := int(row["slot"])
		var summary := SaveSystemScript.slot_summary(slot)
		var filled := bool(summary.get("exists", false))
		var summary_label: Label = row["summary"]
		summary_label.text = "슬롯 %d   %s" % [slot, _summary_text(summary)]
		summary_label.add_theme_color_override("font_color", UIStyleScript.TEXT_COLOR if filled else UIStyleScript.MUTED_TEXT)
		var continue_button: Button = row["continue"]
		continue_button.disabled = not filled
		continue_button.tooltip_text = "저장된 항해를 이어서 시작합니다" if filled else "저장된 기록이 없습니다"
		var new_button: Button = row["new"]
		new_button.text = "덮어쓰기" if filled else "새 게임"
	if _hint != null:
		_hint.text = "숫자 1~3 으로 바로 시작 · 클릭해서 선택"


func _summary_text(summary: Dictionary) -> String:
	if not bool(summary.get("exists", false)):
		return "빈 슬롯"
	var parts := [
		_format_saved_at(int(summary.get("saved_at", 0))),
		"플레이 %s" % _format_duration(float(summary.get("play_seconds", 0.0))),
		"거리 %s" % _format_number(int(summary.get("distance", 0))),
		"지식 %s" % String(summary.get("knowledge", "0/8")),
		"드라이브 있음" if bool(summary.get("drive", false)) else "드라이브 없음",
		"표면" if String(summary.get("kind", "space")) == "planet" else "우주",
	]
	return " · ".join(parts)


func _format_saved_at(unix_time: int) -> String:
	if unix_time <= 0:
		return "시각 미상"
	var parts := Time.get_datetime_dict_from_unix_time(unix_time)
	return "%04d-%02d-%02d %02d:%02d" % [int(parts.year), int(parts.month), int(parts.day), int(parts.hour), int(parts.minute)]


func _format_duration(seconds: float) -> String:
	var total := int(maxf(seconds, 0.0))
	return "%02d:%02d:%02d" % [total / 3600, (total / 60) % 60, total % 60]


func _format_number(value: int) -> String:
	var text := str(absi(value))
	var grouped := ""
	while text.length() > 3:
		grouped = "," + text.substr(text.length() - 3) + grouped
		text = text.substr(0, text.length() - 3)
	return ("-" if value < 0 else "") + text + grouped


func _build_background() -> void:
	var background := ColorRect.new()
	background.color = Color(0.0196, 0.0353, 0.0784)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_layout() -> void:
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 96)
	margin.add_theme_constant_override("margin_right", 96)
	margin.add_theme_constant_override("margin_top", 64)
	margin.add_theme_constant_override("margin_bottom", 56)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)

	var title := UIStyleScript.make_label("EDGEWARD", _font, 38)
	column.add_child(title)
	var subtitle := UIStyleScript.make_label("우주 끝 너머로 · 개방형 탐험 프로토타입", _font, UIStyleScript.FONT_SMALL)
	subtitle.add_theme_color_override("font_color", UIStyleScript.MUTED_TEXT)
	column.add_child(subtitle)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 18)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(gap)

	for slot in range(1, SaveSystemScript.SLOT_COUNT + 1):
		_build_slot_row(slot, column)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	column.add_child(footer)
	_hint = UIStyleScript.make_label("", _font, UIStyleScript.FONT_CAPTION)
	_hint.add_theme_color_override("font_color", UIStyleScript.MUTED_TEXT)
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(_hint)
	var quit_button := _make_button("종료", 96)
	quit_button.pressed.connect(_on_quit_pressed)
	footer.add_child(quit_button)


func _build_slot_row(slot: int, parent: Node) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyleScript.panel_style(UIStyleScript.PANEL_RADIUS))
	parent.add_child(panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)

	var summary := UIStyleScript.make_label("", _font, UIStyleScript.FONT_BODY)
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(summary)

	var continue_button := _make_button("이어하기", 128)
	continue_button.pressed.connect(_continue_slot.bind(slot))
	row.add_child(continue_button)

	var new_button := _make_button("새 게임", 128)
	new_button.pressed.connect(_new_game_slot.bind(slot))
	row.add_child(new_button)

	_slot_rows.append({
		"slot": slot,
		"summary": summary,
		"continue": continue_button,
		"new": new_button,
	})


func _make_button(text_value: String, width: float) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(width, 46)
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", UIStyleScript.FONT_BODY)
	UIStyleScript.style_button(button)
	return button


func _build_confirm() -> void:
	_confirm_root = Control.new()
	_confirm_root.visible = false
	_confirm_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_confirm_root)
	_confirm_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var shade := ColorRect.new()
	shade.color = Color(0.004, 0.010, 0.030, 0.82)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm_root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyleScript.panel_style(UIStyleScript.PANEL_RADIUS))
	center.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	panel.add_child(column)

	_confirm_label = UIStyleScript.make_label("", _font, UIStyleScript.FONT_BODY)
	_confirm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_confirm_label)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	column.add_child(buttons)
	var overwrite := _make_button("덮어쓰기", 128)
	overwrite.pressed.connect(_on_confirm_overwrite)
	buttons.add_child(overwrite)
	var cancel := _make_button("취소", 96)
	cancel.pressed.connect(_close_confirm)
	buttons.add_child(cancel)


func _continue_slot(slot: int) -> void:
	if not GameState.continue_from_slot(slot):
		refresh_slots()
		return
	change_to_play_scene()


func _new_game_slot(slot: int) -> void:
	if SaveSystemScript.has_slot(slot):
		_confirm_slot = slot
		_confirm_label.text = "슬롯 %d 의 기록을 덮어쓰고 새로 시작합니다." % slot
		_confirm_root.visible = true
		return
	_start_new_game(slot)


func _on_confirm_overwrite() -> void:
	var slot := _confirm_slot
	_close_confirm()
	_start_new_game(slot)


func _close_confirm() -> void:
	if _confirm_root != null:
		_confirm_root.visible = false


func _start_new_game(slot: int) -> void:
	GameState.start_new_game(slot)
	change_to_scene(PROLOGUE_SCENE_PATH)


func change_to_play_scene() -> void:
	var path := SPACE_SCENE_PATH
	if GameState.current_scene_kind == "planet":
		path = PLANET_SCENE_PATH
	change_to_scene(path)


## 씬 전환은 GameState.auto_change_scenes 로 한 곳에서 끌 수 있게 둔다(헤드리스 테스트용).
func change_to_scene(path: String) -> void:
	if not GameState.auto_change_scenes:
		return
	get_tree().change_scene_to_file(path)


func _on_quit_pressed() -> void:
	get_tree().quit()


func _make_korean_font() -> Font:
	var system_font := SystemFont.new()
	system_font.font_names = PackedStringArray([
		"Noto Sans CJK KR", "Noto Sans KR", "Malgun Gothic",
		"Apple SD Gothic Neo", "NanumGothic", "sans-serif",
	])
	system_font.allow_system_fallback = true
	return system_font
