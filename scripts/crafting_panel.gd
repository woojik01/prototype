class_name CraftingPanel
extends Control

signal craft_requested(recipe_index: int)
signal close_requested

const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")
const UIStyle = preload("res://scripts/ui_style.gd")
const CraftingCardScript = preload("res://scripts/crafting_card.gd")

const MAX_SHORTCUTS := 10

var _font: Font
var _rows: Array[Button] = []
var _shortcuts: Array = []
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
	# R3: 목표를 지시하지 않는다. 지금까지 모은 지식의 개수만 보여준다.
	_objective_label = UIStyle.make_label("", _font, 15)
	_objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objective_label.custom_minimum_size = Vector2(760, 0)
	box.add_child(_objective_label)
	# 레시피가 11종으로 늘어 카드 11장이 화면보다 길다. 목록만 스크롤한다.
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(790, 460)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	list.custom_minimum_size = Vector2(768, 0)
	scroll.add_child(list)
	for i in Knowledge.RECIPES.size():
		var row := CraftingCardScript.new()
		list.add_child(row)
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


## 지금 보이는 카드 순서대로 1..10 단축 번호를 매긴다. 숨은 카드는 번호를 받지 않는다.
func recipe_for_shortcut(number: int) -> int:
	if number < 1 or number > _shortcuts.size():
		return -1
	return int(_shortcuts[number - 1])


func refresh() -> void:
	if not _built or _font == null:
		return
	_shortcuts.clear()
	if _objective_label != null:
		_objective_label.text = _objective_text()
		_objective_label.add_theme_color_override("font_color", UIStyle.MUTED_TEXT)
	for i in _rows.size():
		var recipe: Dictionary = Knowledge.RECIPES[i]
		# 미발견 레시피는 목록에 그리지 않는다(잠긴 카드로 존재를 노출하지 않는다).
		_rows[i].visible = GameState.knowledge.known(String(recipe["id"]))
		_rows[i].shortcut_number = 0
		if not _rows[i].visible:
			continue
		if _shortcuts.size() < MAX_SHORTCUTS:
			_shortcuts.append(i)
			_rows[i].shortcut_number = _shortcuts.size()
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
			"shortcut": _rows[i].shortcut_number,
		})


## 제작 패널 상단에는 목표를 지시하지 않는다. 지식 개수와 드라이브 상태만 사실대로 보여준다.
func _objective_text() -> String:
	var summary := GameState.knowledge_summary_text()
	if GameState.drive_ready:
		return "%s · 드라이브 %s" % [summary, GameState.drive_status_text()]
	return summary


func _stat_color(stat_id: String) -> Color:
	match stat_id:
		"oxygen":
			return Color(0.35, 0.75, 0.88)
		"fuel":
			return Color(0.35, 0.62, 0.88)
		"hull":
			return Color(0.42, 0.76, 0.55)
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
