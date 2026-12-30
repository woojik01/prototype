extends CanvasLayer

## R7 일시정지 메뉴. 우주 씬과 표면 씬이 같은 것을 쓴다.
##
## process_mode를 ALWAYS로 두어 트리가 멈춘 동안에도 버튼과 Esc가 동작한다.
## 저장은 "타이틀로"에서만 한다(그 순간까지의 진행을 잃지 않도록).

signal resumed
signal title_requested

const UIStyleScript = preload("res://scripts/ui_style.gd")
const SettingsPanelScript = preload("res://scripts/settings_panel.gd")
const JournalPanelScript = preload("res://scripts/journal_panel.gd")

var _font: Font
var _overlay: Control
var _settings_panel: Control
var _journal_panel: Control
var _pause_button: Button
var _continue_button: Button


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = _make_korean_font()
	_build_pause_button()
	_build_overlay()
	_build_settings_panel()
	_build_journal_panel()
	_overlay.visible = false
	_settings_panel.visible = false
	_journal_panel.visible = false
	_pause_button.visible = false


func _exit_tree() -> void:
	if get_tree() != null:
		get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode != KEY_ESCAPE:
		return
	if _journal_panel != null and _journal_panel.visible:
		_journal_panel.close_panel()
		get_viewport().set_input_as_handled()
	elif _settings_panel != null and _settings_panel.visible:
		_settings_panel.close()
		get_viewport().set_input_as_handled()
	elif is_open():
		close()
		get_viewport().set_input_as_handled()


func is_open() -> bool:
	return _overlay != null and _overlay.visible


func open() -> void:
	if is_open() or _overlay == null:
		return
	_overlay.visible = true
	_settings_panel.visible = false
	_pause_button.visible = false
	get_tree().paused = true
	if _continue_button != null:
		_continue_button.grab_focus()


func close() -> void:
	if _overlay == null:
		return
	_overlay.visible = false
	_settings_panel.visible = false
	get_tree().paused = false
	resumed.emit()


## 터치 기기에서만 일시정지 버튼을 노출한다(씬이 매 프레임 갱신).
func set_pause_button_visible(value: bool) -> void:
	if _pause_button == null:
		return
	_pause_button.visible = value and not is_open()


func settings_panel() -> Control:
	return _settings_panel


func journal_panel() -> Control:
	return _journal_panel


## R10 항해 일지. 일시정지 메뉴에서 현재 실행의 기록을 연다.
func open_journal() -> void:
	if _journal_panel == null:
		return
	_journal_panel.open_log(GameState.discovery)


func _build_journal_panel() -> void:
	_journal_panel = JournalPanelScript.new()
	add_child(_journal_panel)
	_journal_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_journal_panel.close_requested.connect(_on_journal_closed)


func _on_journal_closed() -> void:
	_journal_panel.close_panel()


func _on_continue_pressed() -> void:
	close()


func _on_settings_pressed() -> void:
	_settings_panel.open()


func _on_title_pressed() -> void:
	get_tree().paused = false
	title_requested.emit()
	GameState.return_to_title()


func _on_quit_pressed() -> void:
	get_tree().paused = false
	GameState.save_now("quit")
	get_tree().quit()


func _build_pause_button() -> void:
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# HUD 오른쪽 계기 블록(우주 y≈14~142, 표면 y≈128~194) 아래에 둔다.
	_pause_button = _make_button("일시정지 Ⅱ", 148)
	_pause_button.anchor_left = 1.0
	_pause_button.anchor_right = 1.0
	_pause_button.offset_left = -164.0
	_pause_button.offset_right = -16.0
	_pause_button.offset_top = 204.0
	_pause_button.offset_bottom = 250.0
	_pause_button.pressed.connect(open)
	holder.add_child(_pause_button)


func _build_overlay() -> void:
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_overlay)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var shade := ColorRect.new()
	shade.color = Color(0.004, 0.010, 0.030, 0.82)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyleScript.panel_style(UIStyleScript.PANEL_RADIUS))
	panel.custom_minimum_size = Vector2(380, 0)
	center.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)

	var title := UIStyleScript.make_label("일시정지", _font, UIStyleScript.FONT_TITLE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)

	_continue_button = _make_button("계속하기", 260)
	_continue_button.pressed.connect(_on_continue_pressed)
	column.add_child(_continue_button)

	var journal_button := _make_button("항해 일지", 260)
	journal_button.pressed.connect(open_journal)
	column.add_child(journal_button)

	var settings_button := _make_button("설정", 260)
	settings_button.pressed.connect(_on_settings_pressed)
	column.add_child(settings_button)

	var title_button := _make_button("타이틀로", 260)
	title_button.pressed.connect(_on_title_pressed)
	column.add_child(title_button)

	var quit_button := _make_button("게임 종료", 260)
	quit_button.pressed.connect(_on_quit_pressed)
	column.add_child(quit_button)

	var hint := UIStyleScript.make_label("Esc 로 계속하기", _font, UIStyleScript.FONT_CAPTION)
	hint.add_theme_color_override("font_color", UIStyleScript.MUTED_TEXT)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(hint)


func _build_settings_panel() -> void:
	_settings_panel = SettingsPanelScript.new()
	add_child(_settings_panel)
	_settings_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _make_button(text_value: String, width: float) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(width, 46)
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
