class_name CraftingPanel
extends Control

signal craft_requested(recipe_index: int)
signal close_requested

const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")
const UIStyle = preload("res://scripts/ui_style.gd")
const CraftingCardScript = preload("res://scripts/crafting_card.gd")

var _font: Font
var _rows: Array[Button] = []
var _feedback_label: Label
var _objective_label: Label
var _built := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if not GameState.craft_completed.is_connected(_on_craft_completed):
		GameState.craft_completed.connect(_on_craft_completed)
	visible = false


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_build()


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
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var title := UIStyle.make_label("제작", _font, 22)
	box.add_child(title)
	# M8: 지금 무엇이 막고 있는지 패널 안에서 바로 보여준다.
	_objective_label = UIStyle.make_label("", _font, 15)
	_objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objective_label.custom_minimum_size = Vector2(760, 0)
	box.add_child(_objective_label)
	for i in Tuning.CRAFTING_RECIPES.size():
		var row := CraftingCardScript.new()
		box.add_child(row)
		row.configure(i, _font)
		row.pressed.connect(_on_recipe_pressed.bind(i))
		_rows.append(row)
	_feedback_label = UIStyle.make_label("", _font, 18)
	_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_label.custom_minimum_size = Vector2(0, 30)
	_feedback_label.visible = false
	box.add_child(_feedback_label)
	var close_button := Button.new()
	close_button.text = "닫기  [C / Esc]"
	close_button.custom_minimum_size = Vector2(200, 44)
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.add_theme_font_override("font", _font)
	close_button.add_theme_font_size_override("font_size", 18)
	UIStyle.style_button(close_button)
	close_button.pressed.connect(func() -> void: close_requested.emit())
	box.add_child(close_button)


func open_panel() -> void:
	_ensure_built()
	visible = true
	_feedback_label.text = ""
	_feedback_label.visible = false
	refresh()


func close_panel() -> void:
	visible = false


func show_feedback(message: String) -> void:
	if not _built:
		return
	_feedback_label.text = message
	_feedback_label.visible = not message.is_empty()


func refresh() -> void:
	if not _built or _font == null:
		return
	if _objective_label != null:
		_objective_label.text = _objective_text()
		_objective_label.add_theme_color_override("font_color", UIStyle.MUTED_TEXT if GameState.drive_ready else Color(0.92, 0.82, 0.55))
	for i in _rows.size():
		var recipe: Dictionary = Tuning.CRAFTING_RECIPES[i]
		var resource_id := String(recipe["resource_id"])
		var resource_amount := int(recipe["resource_amount"])
		var resource_count := GameState.get_resource_count(resource_id)
		var stat_id := String(recipe["stat"])
		var current := GameState.get_stat_value(stat_id)
		var maximum := GameState.get_stat_max(stat_id)
		var requested := float(recipe["restore"])
		var actual := minf(requested, maxf(maximum - current, 0.0))
		var after := clampf(current + actual, 0.0, maximum)
		var material_missing := resource_count < resource_amount
		var gauge_full := current >= maximum - 0.001
		var reason := GameState.crafting_unavailable_reason(i)
		_rows[i].update_data({
			"resource_id": resource_id,
			"resource_name": ResourceCatalogScript.display_name(resource_id),
			"resource_amount": resource_amount,
			"resource_count": resource_count,
			"resource_color": ResourceCatalogScript.color(resource_id),
			"stat_id": stat_id,
			"stat_label": String(recipe["stat_label"]),
			"result_color": _stat_color(stat_id),
			"current": current,
			"maximum": maximum,
			"requested": requested,
			"actual": actual,
			"after": after,
			"material_missing": material_missing,
			"gauge_full": gauge_full,
			"available": reason.is_empty(),
			"reason": reason,
		})


## 제작 패널 상단의 다음 목표 / 미충족 조건 안내.
## M8.1: 드라이브는 "제작됨"과 "현재 가동 중"을 혼동하지 않게 상태 문구를 함께 보여준다.
func _objective_text() -> String:
	if GameState.drive_ready:
		return "드라이브 상태 · %s
다음 목표 · %s" % [GameState.drive_status_text(), GameState.next_objective()]
	var blocked := GameState.unmet_requirement_text()
	if blocked.is_empty():
		return "다음 목표 · %s" % GameState.next_objective()
	return "다음 목표 · %s
미충족 · %s" % [GameState.next_objective(), blocked]


func _stat_color(stat_id: String) -> Color:
	match stat_id:
		"oxygen":
			return Color(0.35, 0.75, 0.88)
		"fuel":
			return Color(0.35, 0.62, 0.88)
		"hull":
			return Color(0.42, 0.76, 0.55)
		"decoder":
			return Color(0.55, 0.82, 1.0)
		"drive":
			return Color(0.72, 0.42, 1.0)
		_:
			return UIStyle.TEXT_COLOR


func _on_craft_completed(recipe_index: int, feedback: String) -> void:
	if not _built:
		return
	show_feedback(feedback)
	if recipe_index >= 0 and recipe_index < _rows.size():
		_rows[recipe_index].pulse()


func _on_recipe_pressed(recipe_index: int) -> void:
	craft_requested.emit(recipe_index)
