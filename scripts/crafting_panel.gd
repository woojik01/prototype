class_name CraftingPanel
extends Control

signal craft_requested(recipe_index: int)
signal close_requested

const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")
const UIStyle = preload("res://scripts/ui_style.gd")

var _font: Font
var _rows: Array[Button] = []
var _feedback_label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	visible = false


func _build() -> void:
	var system_font := SystemFont.new()
	system_font.font_names = PackedStringArray([
		"Noto Sans CJK KR", "Noto Sans KR", "Malgun Gothic",
		"Apple SD Gothic Neo", "NanumGothic", "sans-serif",
	])
	system_font.allow_system_fallback = true
	_font = system_font
	var dim := ColorRect.new()
	dim.color = Color(0.005, 0.012, 0.035, 0.58)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.panel_style(18, Color(0.025, 0.045, 0.10, 0.96)))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var title := UIStyle.make_label("제작  [C / Esc 닫기]", _font, 24)
	box.add_child(title)
	for i in Tuning.CRAFTING_RECIPES.size():
		var row := Button.new()
		row.custom_minimum_size = Vector2(520, 76)
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.focus_mode = Control.FOCUS_NONE
		row.add_theme_font_override("font", _font)
		row.add_theme_font_size_override("font_size", 18)
		UIStyle.style_button(row)
		row.pressed.connect(_on_recipe_pressed.bind(i))
		box.add_child(row)
		_rows.append(row)
	_feedback_label = UIStyle.make_label("", _font, 18)
	_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_feedback_label)
	var close_button := Button.new()
	close_button.text = "닫기"
	close_button.custom_minimum_size = Vector2(160, 44)
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.add_theme_font_override("font", _font)
	close_button.add_theme_font_size_override("font_size", 18)
	UIStyle.style_button(close_button)
	close_button.pressed.connect(func() -> void: close_requested.emit())
	box.add_child(close_button)


func open_panel() -> void:
	visible = true
	refresh()


func close_panel() -> void:
	visible = false


func show_feedback(message: String) -> void:
	_feedback_label.text = message
	_feedback_label.visible = not message.is_empty()


func refresh() -> void:
	if _font == null:
		return
	for i in _rows.size():
		var recipe: Dictionary = Tuning.CRAFTING_RECIPES[i]
		var resource_id := String(recipe["resource_id"])
		var resource_name := ResourceCatalogScript.display_name(resource_id)
		var stat_id := String(recipe["stat"])
		var stat_label := String(recipe["stat_label"])
		var current := GameState.get_stat_value(stat_id)
		var maximum := GameState.get_stat_max(stat_id)
		var reason := GameState.crafting_unavailable_reason(i)
		var status := "" if reason.is_empty() else " · " + reason
		_rows[i].text = "%d  %s %d개 → %s +%d\n보유 %d · 현재 %s %d/%d%s" % [
			i + 1,
			resource_name,
			int(recipe["resource_amount"]),
			stat_label,
			int(recipe["restore"]),
			GameState.get_resource_count(resource_id),
			stat_label,
			int(current),
			int(maximum),
			status,
		]


func _on_recipe_pressed(recipe_index: int) -> void:
	craft_requested.emit(recipe_index)
