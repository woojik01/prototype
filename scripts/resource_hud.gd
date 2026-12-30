class_name ResourceHUD
extends Control

const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")
const UIStyle = preload("res://scripts/ui_style.gd")
const ResourceIcons = preload("res://scripts/resource_icons.gd")

# M8.2: 우주 씬 좌측 상태 패널(높이 206+여백) 아래로 내려 "지구 통신" 문구를
# 가리지 않게 한다. 행성 씬은 자체 offset(16,242)을 사용한다.
var panel_offset := Vector2(16, 222)
var active_resource_id := ""

var _font: Font
var _pulse: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var system_font := SystemFont.new()
	system_font.font_names = PackedStringArray([
		"Noto Sans CJK KR", "Noto Sans KR", "Malgun Gothic",
		"Apple SD Gothic Neo", "NanumGothic", "sans-serif",
	])
	system_font.allow_system_fallback = true
	_font = system_font
	for resource_id in ResourceCatalogScript.IDS:
		_pulse[resource_id] = 0.0
	if not GameState.resource_gained.is_connected(_on_resource_gained):
		GameState.resource_gained.connect(_on_resource_gained)
	if not GameState.resources_reset.is_connected(_on_resources_reset):
		GameState.resources_reset.connect(_on_resources_reset)
	if not GameState.resource_counts_changed.is_connected(_on_resource_counts_changed):
		GameState.resource_counts_changed.connect(_on_resource_counts_changed)


func set_active_planet(index: int) -> void:
	active_resource_id = ""
	if index >= 0 and index < GameState.landable_bodies.size():
		active_resource_id = GameState.landable_bodies[index].resource_id
	queue_redraw()


## R9: 바이옴마다 캘 수 있는 자원이 다르므로 표면에서는 현재 바이옴 자원을 강조한다.
func set_active_resource(resource_id: String) -> void:
	if active_resource_id == resource_id:
		return
	active_resource_id = resource_id
	queue_redraw()


func _process(delta: float) -> void:
	for resource_id in ResourceCatalogScript.IDS:
		_pulse[resource_id] = maxf(0.0, float(_pulse.get(resource_id, 0.0)) - delta * 2.8)
	queue_redraw()


func _on_resource_gained(resource_id: String, _amount: int) -> void:
	_pulse[resource_id] = 1.0


func _on_resources_reset() -> void:
	for resource_id in ResourceCatalogScript.IDS:
		_pulse[resource_id] = 0.0


func _on_resource_counts_changed() -> void:
	queue_redraw()


func _draw() -> void:
	if _font == null:
		return
	# M8.2: 엑시움은 실제로 알게 된 뒤(해독기 제작·신호 조우·획득)에만 표시해
	# 처음부터 미지 물질 이름을 노출하는 스포일러를 막는다.
	var visible_ids: Array = []
	for resource_id in ResourceCatalogScript.IDS:
		if resource_id == ResourceCatalogScript.EXIUM and not GameState.exium_revealed():
			continue
		visible_ids.append(resource_id)
	var widest_name := 0.0
	var widest_count := 0.0
	for resource_id in visible_ids:
		var info := ResourceCatalogScript.definition(resource_id)
		widest_name = maxf(widest_name, _font.get_string_size(info["display_name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x)
		var count_text := str(int(GameState.resource_counts.get(resource_id, 0)))
		widest_count = maxf(widest_count, _font.get_string_size(count_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x)
	var count_width := maxf(42.0, widest_count + 6.0)
	var panel_width := maxf(widest_name + count_width + 38.0, 164.0)
	var panel_size := Vector2(panel_width, 56 + visible_ids.size() * 23)
	UIStyle.draw_panel(self, Rect2(panel_offset, panel_size), 14)
	UIStyle.draw_text(self, _font, panel_offset + Vector2(12, 20), "자원", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UIStyle.MUTED_TEXT)
	for i in visible_ids.size():
		var resource_id: String = visible_ids[i]
		var info := ResourceCatalogScript.definition(resource_id)
		var active := resource_id == active_resource_id
		var color: Color = info["color"]
		color = color.lightened(0.18) if active else color.darkened(0.08)
		var row := panel_offset + Vector2(0, 42 + i * 23)
		_draw_icon(row + Vector2(15, 7), resource_id, color)
		var pulse := float(_pulse.get(resource_id, 0.0))
		var count_color := color.lightened(pulse * 0.38)
		UIStyle.draw_text(self, _font, row + Vector2(28, 15), info["display_name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, count_color)
		var count := int(GameState.resource_counts.get(resource_id, 0))
		UIStyle.draw_text(self, _font, row + Vector2(panel_width - count_width - 12, 15), str(count), HORIZONTAL_ALIGNMENT_RIGHT, count_width, 17, count_color)


func _draw_icon(at: Vector2, resource_id: String, color: Color) -> void:
	ResourceIcons.draw_resource(self, at, resource_id, color)
