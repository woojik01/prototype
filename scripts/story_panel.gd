extends Control

signal action_selected(action: String)

const UIStyle = preload("res://scripts/ui_style.gd")

var _title: Label
var _body: Label
var _confirm: Button
var _cancel: Button
var _confirm_action := ""
var _cancel_action := ""
var _font: Font


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()


func _build() -> void:
	var system_font := SystemFont.new()
	system_font.font_names = PackedStringArray(["Noto Sans CJK KR", "Noto Sans KR", "Malgun Gothic", "Apple SD Gothic Neo", "NanumGothic", "sans-serif"])
	system_font.allow_system_fallback = true
	_font = system_font
	var dim := ColorRect.new()
	# M8.2: 뒤쪽 HUD가 희미하게 비쳐 "이전 대사 잔상"처럼 보이던 문제를 줄인다.
	dim.color = Color(0.004, 0.008, 0.020, 0.94)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(720, 0)
	panel.add_theme_stylebox_override("panel", UIStyle.panel_style(18, Color(0.025, 0.045, 0.10, 0.98), UIStyle.PANEL_BORDER))
	center.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 20)
	margin.add_child(box)
	_title = UIStyle.make_label("", _font, 28)
	box.add_child(_title)
	_body = UIStyle.make_label("", _font, 19)
	# M8.2: 한글 단어 중간 줄바꿈 방지.
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD
	_body.custom_minimum_size = Vector2(650, 0)
	_body.add_theme_constant_override("line_spacing", 8)
	box.add_child(_body)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	box.add_child(buttons)
	_cancel = _make_button("취소")
	_cancel.pressed.connect(_on_cancel)
	buttons.add_child(_cancel)
	_confirm = _make_button("확인")
	_confirm.pressed.connect(_on_confirm)
	buttons.add_child(_confirm)


func _make_button(text_value: String) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(230, 52)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", 18)
	UIStyle.style_button(button)
	return button


func open_record(title_text: String, body_text: String, button_text: String = "확인") -> void:
	_open(title_text, body_text, button_text, "close", "", "")


func open_choice(title_text: String, body_text: String, confirm_text: String, confirm_action: String, cancel_text: String = "취소") -> void:
	_open(title_text, body_text, confirm_text, confirm_action, cancel_text, "cancel")


func _open(title_text: String, body_text: String, confirm_text: String, confirm_action: String, cancel_text: String, cancel_action: String) -> void:
	_title.text = title_text
	_body.text = body_text
	_confirm.text = confirm_text
	_confirm_action = confirm_action
	_cancel.text = cancel_text
	_cancel_action = cancel_action
	_cancel.visible = not cancel_action.is_empty()
	visible = true
	queue_redraw()


func close_panel() -> void:
	visible = false


func handle_input(event: InputEvent) -> bool:
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return false
	if event.keycode == KEY_ESCAPE:
		_emit_action(_cancel_action if not _cancel_action.is_empty() else "close")
		return true
	if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
		_emit_action(_confirm_action)
		return true
	return false


func _on_confirm() -> void:
	_emit_action(_confirm_action)


func _on_cancel() -> void:
	_emit_action(_cancel_action)


func _emit_action(action: String) -> void:
	if not visible:
		return
	visible = false
	action_selected.emit(action)
