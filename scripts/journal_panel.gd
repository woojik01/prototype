class_name JournalPanel
extends Control

## R10 항해 일지 화면. 지도도, 목적지도, 자동 항로도 없다.
## 플레이어가 실제로 만난 것만 목록에 남고, 정렬만 바꿀 수 있다.

signal close_requested

const DiscoveryLogScript = preload("res://scripts/discovery_log.gd")
const UIStyle = preload("res://scripts/ui_style.gd")

const TEXT_WIDTH := 760.0

var _font: Font
var _log = null
var _sort_mode := DiscoveryLogScript.SORT_RECENT
var _built := false
var _list: VBoxContainer
var _count_label: Label
var _sort_recent_button: Button
var _sort_distance_button: Button
var _scroll: ScrollContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func open_log(log) -> void:
	_ensure_built()
	_log = log
	visible = true
	refresh()


func open_from_dict(data: Dictionary) -> void:
	var log = DiscoveryLogScript.new()
	log.from_dict(data)
	open_log(log)


func close_panel() -> void:
	visible = false


func sort_mode() -> String:
	return _sort_mode


func set_sort_mode(mode: String) -> void:
	_sort_mode = DiscoveryLogScript.SORT_DISTANCE if mode == DiscoveryLogScript.SORT_DISTANCE else DiscoveryLogScript.SORT_RECENT
	refresh()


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
	dim.color = Color(0.004, 0.010, 0.030, 0.82)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.panel_style(UIStyle.PANEL_RADIUS, Color(0.025, 0.045, 0.10, 0.97)))
	panel.custom_minimum_size = Vector2(TEXT_WIDTH + 60.0, 0)
	center.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	column.add_child(header)
	var title := UIStyle.make_label("항해 일지", _font, UIStyle.FONT_TITLE)
	header.add_child(title)
	_count_label = UIStyle.make_label("", _font, UIStyle.FONT_SMALL)
	_count_label.add_theme_color_override("font_color", UIStyle.MUTED_TEXT)
	header.add_child(_count_label)

	var sort_row := HBoxContainer.new()
	sort_row.add_theme_constant_override("separation", 8)
	column.add_child(sort_row)
	_sort_recent_button = _make_button("최근 발견", 130)
	_sort_recent_button.pressed.connect(func() -> void: set_sort_mode(DiscoveryLogScript.SORT_RECENT))
	sort_row.add_child(_sort_recent_button)
	_sort_distance_button = _make_button("거리순", 130)
	_sort_distance_button.pressed.connect(func() -> void: set_sort_mode(DiscoveryLogScript.SORT_DISTANCE))
	sort_row.add_child(_sort_distance_button)

	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(TEXT_WIDTH + 24.0, 420.0)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	column.add_child(_scroll)

	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	_list.custom_minimum_size = Vector2(TEXT_WIDTH, 0)
	_scroll.add_child(_list)

	var close_button := _make_button("닫기  [Esc]", 200)
	close_button.pressed.connect(func() -> void: close_requested.emit())
	column.add_child(close_button)


func _make_button(text_value: String, width: float) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(width, 40)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", UIStyle.FONT_BODY)
	UIStyle.style_button(button)
	return button


func refresh() -> void:
	if not _built:
		return
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	if _log == null:
		_count_label.text = ""
		return
	_count_label.text = "발견 %d건" % _log.total_count()
	_sort_recent_button.text = "● 최근 발견" if _sort_mode == DiscoveryLogScript.SORT_RECENT else "최근 발견"
	_sort_distance_button.text = "● 거리순" if _sort_mode == DiscoveryLogScript.SORT_DISTANCE else "거리순"
	if _log.total_count() == 0:
		var empty := UIStyle.make_label("아직 기록이 없습니다. 발견한 것만 이곳에 남습니다.", _font, UIStyle.FONT_BODY)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.custom_minimum_size = Vector2(TEXT_WIDTH, 0)
		empty.add_theme_color_override("font_color", UIStyle.MUTED_TEXT)
		_list.add_child(empty)
		return
	for category in DiscoveryLogScript.CATEGORIES:
		var entries: Array = _log.entries(category, _sort_mode)
		if entries.is_empty():
			continue
		var heading := UIStyle.make_label("%s · %d" % [_log.category_label(category), entries.size()], _font, UIStyle.FONT_SMALL)
		heading.add_theme_color_override("font_color", UIStyle.MUTED_TEXT)
		_list.add_child(heading)
		for entry in entries:
			_list.add_child(_make_entry_row(category, entry))


func _make_entry_row(category: String, entry: Dictionary) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.panel_style(10, Color(0.05, 0.08, 0.15, 0.92), Color(0.72, 0.82, 0.95, 0.18)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	var accent := _category_color(category)
	var name_label := UIStyle.make_label(String(entry["name"]), _font, UIStyle.FONT_BODY)
	name_label.add_theme_color_override("font_color", accent)
	name_label.custom_minimum_size = Vector2(240, 0)
	row.add_child(name_label)
	var detail := String(entry["detail"])
	if not String(entry["zone"]).is_empty():
		detail = "%s · %s" % [detail, _zone_label(String(entry["zone"]))]
	var detail_label := UIStyle.make_label(detail, _font, UIStyle.FONT_SMALL)
	detail_label.add_theme_color_override("font_color", UIStyle.MUTED_TEXT)
	detail_label.custom_minimum_size = Vector2(330, 0)
	row.add_child(detail_label)
	var distance_label := UIStyle.make_label("지구에서 %dpx" % int(entry["distance"]), _font, UIStyle.FONT_SMALL)
	distance_label.add_theme_color_override("font_color", UIStyle.MUTED_TEXT)
	distance_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	distance_label.custom_minimum_size = Vector2(170, 0)
	row.add_child(distance_label)
	return panel


func _zone_label(zone: String) -> String:
	match zone:
		CosmicField.ZONE_HOME:
			return "정착권"
		CosmicField.ZONE_OUTER:
			return "외곽"
		CosmicField.ZONE_FRINGE:
			return "변두리"
		CosmicField.ZONE_ABYSS:
			return "심연"
		CosmicField.ZONE_EDGE:
			return "경계"
		_:
			return zone


func _category_color(category: String) -> Color:
	match category:
		DiscoveryLogScript.CATEGORY_SYSTEM:
			return Color(0.94, 0.84, 0.58)
		DiscoveryLogScript.CATEGORY_PLANET:
			return Color(0.62, 0.84, 0.98)
		DiscoveryLogScript.CATEGORY_LANDMARK:
			return Color(0.76, 0.88, 0.74)
		_:
			return Color(0.72, 0.90, 0.86)
