class_name CraftingPanel
extends Control

signal craft_requested(recipe_index: int)
signal close_requested

const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")
const UIStyle = preload("res://scripts/ui_style.gd")
const CraftingCardScript = preload("res://scripts/crafting_card.gd")

## 한 페이지에 배정하는 단축키 수. 1~9는 그대로, 10번째는 키보드의 `0`이다.
const MAX_SHORTCUTS := 10

var _font: Font
var _rows: Array[Button] = []
var _visible_recipes: Array = []
var _page := 0
var _feedback_label: Label
var _objective_label: Label
var _fragment_hint: Label
var _page_label: Label
var _scroll: ScrollContainer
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
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	box.add_child(header)
	var title := UIStyle.make_label("제작", _font, 22)
	header.add_child(title)
	# 레시피가 10개를 넘으면 단축키 한 페이지로는 모자란다. 페이지를 명시한다.
	_page_label = UIStyle.make_label("", _font, 14)
	_page_label.add_theme_color_override("font_color", UIStyle.MUTED_TEXT)
	header.add_child(_page_label)
	# R3: 목표를 지시하지 않는다. 지금까지 모은 지식의 개수만 보여준다.
	_objective_label = UIStyle.make_label("", _font, 15)
	_objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_objective_label.custom_minimum_size = Vector2(760, 0)
	box.add_child(_objective_label)
	# R13: 지식 4/19 같은 숫자만 있으면 나머지를 어디서 얻는지 알 수 없다. 획득 경로를 적는다.
	_fragment_hint = UIStyle.make_label(Knowledge.FRAGMENT_SOURCES_TEXT, _font, UIStyle.FONT_SMALL)
	_fragment_hint.add_theme_color_override("font_color", UIStyle.MUTED_TEXT)
	_fragment_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fragment_hint.custom_minimum_size = Vector2(760, 0)
	box.add_child(_fragment_hint)
	# 카드가 화면보다 길어지므로 목록만 스크롤한다.
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(790, 460)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	box.add_child(_scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	list.custom_minimum_size = Vector2(768, 0)
	_scroll.add_child(list)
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


## 현재 페이지의 카드에 1~10(10 = 키 `0`)을 배정한다. 숨은 카드는 번호를 받지 않는다.
## 11번째 레시피는 다음 페이지의 1번이 된다.
func recipe_for_shortcut(number: int) -> int:
	if number < 1 or number > MAX_SHORTCUTS:
		return -1
	var index: int = _page * MAX_SHORTCUTS + (number - 1)
	if index < 0 or index >= _visible_recipes.size():
		return -1
	return int(_visible_recipes[index])


func page_count() -> int:
	return maxi(1, ceili(float(_visible_recipes.size()) / float(MAX_SHORTCUTS)))


func page_index() -> int:
	return _page


## 페이지를 넘긴다. 마지막 페이지 다음은 첫 페이지로 돌아온다.
func turn_page(step: int = 1) -> int:
	var count := page_count()
	_page = posmod(_page + step, count)
	refresh()
	_scroll_to_page()
	return _page


func set_page(value: int) -> void:
	_page = clampi(value, 0, page_count() - 1)
	refresh()
	_scroll_to_page()


## 페이지를 넘기면 그 페이지의 첫 카드가 보이도록 목록을 옮긴다.
func _scroll_to_page() -> void:
	if _scroll == null:
		return
	var first: int = _page * MAX_SHORTCUTS
	if first >= _visible_recipes.size():
		return
	var row: Button = _rows[int(_visible_recipes[first])]
	if row != null and row.is_inside_tree():
		_scroll.ensure_control_visible.call_deferred(row)


## 카드에 실제로 그릴 입력 키. 현재 페이지 밖의 카드는 빈 문자열이다.
func shortcut_label_for(recipe_index: int) -> String:
	var position_index := _visible_recipes.find(recipe_index)
	if position_index < 0:
		return ""
	if position_index < _page * MAX_SHORTCUTS or position_index >= (_page + 1) * MAX_SHORTCUTS:
		return ""
	var number := position_index - _page * MAX_SHORTCUTS + 1
	return "0" if number == MAX_SHORTCUTS else str(number)


func visible_recipe_count() -> int:
	return _visible_recipes.size()


func refresh() -> void:
	if not _built or _font == null:
		return
	_visible_recipes.clear()
	for i in _rows.size():
		var recipe: Dictionary = Knowledge.RECIPES[i]
		# 미발견 레시피는 목록에 그리지 않는다(잠긴 카드로 존재를 노출하지 않는다).
		_rows[i].visible = GameState.knowledge.known(String(recipe["id"]))
		if _rows[i].visible:
			_visible_recipes.append(i)
	_page = clampi(_page, 0, page_count() - 1)
	if _page_label != null:
		if page_count() > 1:
			_page_label.text = "단축키 %d/%d · Tab 전환" % [_page + 1, page_count()]
			_page_label.visible = true
		else:
			_page_label.text = ""
			_page_label.visible = false
	if _objective_label != null:
		_objective_label.text = _objective_text()
		_objective_label.add_theme_color_override("font_color", UIStyle.MUTED_TEXT)
	if _fragment_hint != null:
		_fragment_hint.visible = GameState.knowledge.known_count() < Knowledge.RECIPES.size()
	var first_visible := _page * MAX_SHORTCUTS
	var last_visible := first_visible + MAX_SHORTCUTS
	for i in _rows.size():
		var recipe: Dictionary = Knowledge.RECIPES[i]
		if not _rows[i].visible:
			_rows[i].shortcut_number = 0
			continue
		var position_index: int = _visible_recipes.find(i)
		var on_page := position_index >= first_visible and position_index < last_visible
		_rows[i].shortcut_number = (position_index - first_visible + 1) if on_page else 0
		var resource_id := String(recipe["resource_id"])
		var resource_amount := int(recipe["resource_amount"])
		var resource_count := GameState.get_resource_count(resource_id)
		var stat_id := String(recipe["stat"])
		var current := GameState.get_stat_value(stat_id)
		var maximum := GameState.get_stat_max(stat_id)
		var requested := float(recipe["restore"])
		var actual := minf(requested, maxf(maximum - current, 0.0))
		var after := clampf(current + actual, 0.0, maximum)
		# R12: 등급 장비는 "+1"이 아니라 실제로 바뀌는 수치를 적는다.
		var effect_text := ""
		if recipe.has("track"):
			var track := String(recipe["track"])
			effect_text = Equipment.delta_text(track, GameState.equipment.level(track), int(recipe.get("level", 0)))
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
			"effect_text": effect_text,
			"source_hint": ResourceCatalogScript.source_hint(resource_id),
			"gauge_prefix": "등급 " if recipe.has("track") else "",
			"shortcut": _rows[i].shortcut_number,
			"shortcut_label": shortcut_label_for(i),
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
