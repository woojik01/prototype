extends Control

## R7 타이틀: 플레이(새로하기·이어하기) / 설정 / 종료.
##
## 자동 저장이 켜진 게임이라 "새로하기"와 "이어하기"의 차이는 슬롯 하나뿐이다.
## 그래서 플레이를 누르면 저장된 슬롯만 이어하기로 늘어놓고, 새로하기를 고르면
## 슬롯을 한 번 더 고르게 한다(기록이 있으면 덮어쓰기 확인).

const SaveSystemScript = preload("res://scripts/save_system.gd")
const UIStyleScript = preload("res://scripts/ui_style.gd")
const SettingsPanelScript = preload("res://scripts/settings_panel.gd")
const JournalPanelScript = preload("res://scripts/journal_panel.gd")
const TitleBackdropScript = preload("res://scripts/title_backdrop.gd")

const PROLOGUE_SCENE_PATH := "res://scenes/prologue.tscn"
const SPACE_SCENE_PATH := "res://scenes/space_scene.tscn"
const PLANET_SCENE_PATH := "res://scenes/planet_scene.tscn"

const PANEL_MAIN := "main"
const PANEL_PLAY := "play"
const PANEL_SLOTS := "slots"
const PANEL_SETTINGS := "settings"

var _font: Font
var _panels: Dictionary = {}
var _current_panel := PANEL_MAIN
var _hints: Dictionary = {}
var _play_list: VBoxContainer
var _continue_rows: Array[Dictionary] = []
var _slot_rows: Array[Dictionary] = []
var _settings_panel: Control
var _journal_panel: Control
var _confirm_root: Control
var _confirm_label: Label
var _confirm_slot := 0
var _backdrop: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = _make_korean_font()
	_build_background()
	_build_main_panel()
	_build_play_panel()
	_build_slot_panel()
	_build_settings_panel()
	_build_journal_panel()
	_build_confirm()
	refresh_slots()
	show_panel(PANEL_MAIN)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if _journal_panel != null and _journal_panel.visible:
		return
	if _settings_panel != null and _settings_panel.visible:
		return
	if _confirm_root != null and _confirm_root.visible:
		return
	if event.keycode == KEY_ESCAPE and _current_panel != PANEL_MAIN:
		show_panel(PANEL_MAIN)
		get_viewport().set_input_as_handled()
		return
	if event.keycode < KEY_1 or event.keycode > KEY_3:
		return
	var slot := int(event.keycode) - KEY_0
	if _current_panel == PANEL_MAIN:
		# R13: 메인에서 숫자 하나로 바로 들어간다(플레이 → 새로하기 → 슬롯 3단계를 건너뛴다).
		quick_start_slot(slot)
		get_viewport().set_input_as_handled()
	elif _current_panel == PANEL_PLAY and SaveSystemScript.has_slot(slot):
		_continue_slot(slot)
		get_viewport().set_input_as_handled()
	elif _current_panel == PANEL_SLOTS:
		_new_game_slot(slot)
		get_viewport().set_input_as_handled()


func current_panel() -> String:
	return _current_panel


func show_panel(name: String) -> void:
	if not _panels.has(name):
		return
	_current_panel = name
	for key in _panels:
		var panel: Control = _panels[key]
		panel.visible = key == name
	if name == PANEL_SETTINGS:
		_settings_panel.refresh()
	elif name == PANEL_PLAY:
		refresh_slots()
	for key in _hints:
		var label: Label = _hints[key]
		label.text = _hint_text(key)


func show_main() -> void:
	show_panel(PANEL_MAIN)


func show_play() -> void:
	show_panel(PANEL_PLAY)


func show_slot_picker() -> void:
	show_panel(PANEL_SLOTS)


func show_settings() -> void:
	show_panel(PANEL_SETTINGS)


## 메인 화면에서 숫자 하나로 시작한다. 기록이 있는 슬롯은 이어하기, 빈 슬롯은 새 게임이다.
## 덮어쓰기 확인은 그대로 둔다(기록이 있는 슬롯을 새로 시작할 때만 뜬다).
func quick_start_slot(slot: int) -> void:
	if SaveSystemScript.has_slot(slot):
		_continue_slot(slot)
		return
	_start_new_game(slot)


## 저장 상태를 다시 읽어 플레이 목록(이어하기)과 슬롯 목록(새로하기)을 갱신한다.
func refresh_slots() -> void:
	_rebuild_continue_rows()
	for row in _slot_rows:
		var slot := int(row["slot"])
		var summary := SaveSystemScript.slot_summary(slot)
		var filled := bool(summary.get("exists", false))
		var summary_label: Label = row["summary"]
		summary_label.text = "슬롯 %d   %s" % [slot, _summary_text(summary)]
		summary_label.add_theme_color_override("font_color", UIStyleScript.TEXT_COLOR if filled else UIStyleScript.MUTED_TEXT)
		var journal_button: Button = row.get("journal")
		if journal_button != null:
			journal_button.visible = filled
		var start_button: Button = row["start"]
		start_button.text = "덮어쓰기" if filled else "시작"
		start_button.tooltip_text = "기존 기록을 덮어씁니다" if filled else "이 슬롯으로 새로 시작합니다"


func has_continue_rows() -> bool:
	return not _continue_rows.is_empty()


func continue_slots() -> Array:
	var slots: Array = []
	for row in _continue_rows:
		slots.append(int(row["slot"]))
	return slots


func _hint_text(panel: String) -> String:
	match panel:
		PANEL_MAIN:
			return "숫자 1~3 으로 바로 시작 · 기록이 있으면 이어하기"
		PANEL_PLAY:
			return "숫자 1~3 으로 이어하기 · Esc 뒤로"
		PANEL_SLOTS:
			return "숫자 1~3 으로 슬롯 선택 · Esc 뒤로"
		PANEL_SETTINGS:
			return "Esc 로 닫기"
		_:
			return ""


func _rebuild_continue_rows() -> void:
	for child in _play_list.get_children():
		child.queue_free()
	_continue_rows.clear()
	for slot in range(1, SaveSystemScript.SLOT_COUNT + 1):
		var summary := SaveSystemScript.slot_summary(slot)
		if not bool(summary.get("exists", false)):
			continue
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", UIStyleScript.panel_style(10, Color(0.03, 0.05, 0.11, 0.72)))
		_play_list.add_child(panel)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		panel.add_child(row)
		var summary_label := UIStyleScript.make_label("슬롯 %d   %s" % [slot, _summary_text(summary)], _font, UIStyleScript.FONT_BODY)
		summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(summary_label)
		var journal_button := _make_button("일지", 88)
		journal_button.pressed.connect(open_slot_journal.bind(slot))
		row.add_child(journal_button)
		var button := _make_button("이어하기", 140)
		button.pressed.connect(_continue_slot.bind(slot))
		row.add_child(button)
		_continue_rows.append({
			"slot": slot,
			"summary": summary_label,
			"button": button,
			"panel": panel,
		})


func _summary_text(summary: Dictionary) -> String:
	if not bool(summary.get("exists", false)):
		return "빈 슬롯"
	var parts := [
		_format_saved_at(int(summary.get("saved_at", 0))),
		"플레이 %s" % _format_duration(float(summary.get("play_seconds", 0.0))),
		"거리 %s" % _format_number(int(summary.get("distance", 0))),
		"지식 %s" % String(summary.get("knowledge", "0/11")),
		"드라이브 있음" if bool(summary.get("drive", false)) else "드라이브 없음",
		"표면" if String(summary.get("kind", "space")) == "planet" else "우주",
	]
	if int(summary.get("discoveries", 0)) > 0:
		parts.append("일지 %d건" % int(summary.get("discoveries", 0)))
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
	# R13: 검은 화면 대신 움직이는 우주 장면을 깐다. 글자가 읽히도록 어두운 막을 한 겹 덮는다.
	_backdrop = TitleBackdropScript.new()
	add_child(_backdrop)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scrim := ColorRect.new()
	scrim.color = Color(0.008, 0.016, 0.040, 0.45)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## 테스트·연출 확인용. 타이틀 배경 장면은 이 노드가 그린다.
func backdrop() -> Control:
	return _backdrop


func _new_panel() -> Control:
	var panel := Control.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return panel


func _panel_column(panel: Control, title_text: String = "") -> VBoxContainer:
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 96)
	margin.add_theme_constant_override("margin_right", 96)
	margin.add_theme_constant_override("margin_top", 64)
	margin.add_theme_constant_override("margin_bottom", 56)
	panel.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)

	var title := UIStyleScript.make_label("EDGEWARD", _font, 34)
	column.add_child(title)
	if not title_text.is_empty():
		var subtitle := UIStyleScript.make_label(title_text, _font, UIStyleScript.FONT_SMALL)
		subtitle.add_theme_color_override("font_color", UIStyleScript.MUTED_TEXT)
		column.add_child(subtitle)
	return column


func _add_footer(column: VBoxContainer, panel_name: String) -> HBoxContainer:
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	column.add_child(footer)
	var hint := UIStyleScript.make_label("", _font, UIStyleScript.FONT_CAPTION)
	hint.add_theme_color_override("font_color", UIStyleScript.MUTED_TEXT)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(hint)
	_hints[panel_name] = hint
	return footer


func _build_main_panel() -> void:
	var panel := _new_panel()
	_panels[PANEL_MAIN] = panel
	var column := _panel_column(panel, "우주 끝 너머로 · 개방형 탐험 프로토타입")

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 18)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(spacer)

	var play_button := _make_button("플레이", 300)
	play_button.pressed.connect(_on_play_pressed)
	column.add_child(play_button)

	var settings_button := _make_button("설정", 300)
	settings_button.pressed.connect(_on_settings_pressed)
	column.add_child(settings_button)

	var quit_button := _make_button("종료", 300)
	quit_button.pressed.connect(_on_quit_pressed)
	column.add_child(quit_button)

	_add_footer(column, PANEL_MAIN)


func _build_play_panel() -> void:
	var panel := _new_panel()
	_panels[PANEL_PLAY] = panel
	var column := _panel_column(panel, "플레이")

	var new_button := _make_button("새로하기", 300)
	new_button.pressed.connect(show_slot_picker)
	new_button.tooltip_text = "새 게임을 시작할 슬롯을 고릅니다"
	column.add_child(new_button)

	var list_label := UIStyleScript.make_label("이어할 기록", _font, UIStyleScript.FONT_SMALL)
	list_label.add_theme_color_override("font_color", UIStyleScript.MUTED_TEXT)
	column.add_child(list_label)

	_play_list = VBoxContainer.new()
	_play_list.add_theme_constant_override("separation", 8)
	column.add_child(_play_list)

	var footer := _add_footer(column, PANEL_PLAY)
	var back_button := _make_button("뒤로", 110)
	back_button.pressed.connect(show_main)
	footer.add_child(back_button)


func _build_slot_panel() -> void:
	var panel := _new_panel()
	_panels[PANEL_SLOTS] = panel
	var column := _panel_column(panel, "새 게임 · 슬롯 선택")

	for slot in range(1, SaveSystemScript.SLOT_COUNT + 1):
		var row_panel := PanelContainer.new()
		row_panel.add_theme_stylebox_override("panel", UIStyleScript.panel_style(UIStyleScript.PANEL_RADIUS))
		column.add_child(row_panel)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row_panel.add_child(row)
		var summary := UIStyleScript.make_label("", _font, UIStyleScript.FONT_BODY)
		summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(summary)
		var journal_button := _make_button("일지", 88)
		journal_button.pressed.connect(open_slot_journal.bind(slot))
		journal_button.visible = false
		row.add_child(journal_button)
		var start_button := _make_button("시작", 128)
		start_button.pressed.connect(_new_game_slot.bind(slot))
		row.add_child(start_button)
		_slot_rows.append({
			"slot": slot,
			"summary": summary,
			"start": start_button,
			"journal": journal_button,
		})

	var footer := _add_footer(column, PANEL_SLOTS)
	var back_button := _make_button("뒤로", 110)
	back_button.pressed.connect(show_play)
	footer.add_child(back_button)


func _build_journal_panel() -> void:
	_journal_panel = JournalPanelScript.new()
	add_child(_journal_panel)
	_journal_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_journal_panel.visible = false
	_journal_panel.close_requested.connect(_close_journal)


func journal_panel() -> Control:
	return _journal_panel


## R10 타이틀에서도 일지를 읽는다. 저장 파일의 발견 기록만 보여준다.
func open_slot_journal(slot: int) -> bool:
	if _journal_panel == null or not SaveSystemScript.has_slot(slot):
		return false
	var data := SaveSystemScript.read_slot(slot)
	if data.is_empty():
		return false
	_journal_panel.open_from_dict(data.get("discovery", {}))
	return true


func _close_journal() -> void:
	_journal_panel.close_panel()


func _build_settings_panel() -> void:
	_settings_panel = SettingsPanelScript.new()
	add_child(_settings_panel)
	_settings_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_panel.visible = false
	_settings_panel.closed.connect(show_main)
	_panels[PANEL_SETTINGS] = _settings_panel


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


func _on_play_pressed() -> void:
	show_play()


func _on_settings_pressed() -> void:
	show_settings()


func _on_quit_pressed() -> void:
	get_tree().quit()


func is_confirm_open() -> bool:
	return _confirm_root != null and _confirm_root.visible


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


func _make_korean_font() -> Font:
	var system_font := SystemFont.new()
	system_font.font_names = PackedStringArray([
		"Noto Sans CJK KR", "Noto Sans KR", "Malgun Gothic",
		"Apple SD Gothic Neo", "NanumGothic", "sans-serif",
	])
	system_font.allow_system_fallback = true
	return system_font
