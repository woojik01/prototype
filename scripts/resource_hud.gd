class_name ResourceHUD
extends Control

const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")
const UIStyle = preload("res://scripts/ui_style.gd")

var panel_offset := Vector2(16, 190)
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
	if index >= 0 and index < GameState.planets.size():
		active_resource_id = GameState.planets[index].resource_id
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
	var widest_name := 0.0
	var widest_count := 0.0
	for resource_id in ResourceCatalogScript.IDS:
		var info := ResourceCatalogScript.definition(resource_id)
		widest_name = maxf(widest_name, _font.get_string_size(info["display_name"], HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x)
		var count_text := str(int(GameState.resource_counts.get(resource_id, 0)))
		widest_count = maxf(widest_count, _font.get_string_size(count_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x)
	var count_width := maxf(42.0, widest_count + 6.0)
	var panel_width := maxf(widest_name + count_width + 38.0, 164.0)
	var panel_size := Vector2(panel_width, 112)
	UIStyle.draw_panel(self, Rect2(panel_offset, panel_size), 14)
	UIStyle.draw_text(self, _font, panel_offset + Vector2(12, 20), "자원", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UIStyle.MUTED_TEXT)
	for i in ResourceCatalogScript.IDS.size():
		var resource_id: String = ResourceCatalogScript.IDS[i]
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
	match resource_id:
		ResourceCatalogScript.ICE:
			draw_colored_polygon(PackedVector2Array([
				at + Vector2(0, -7), at + Vector2(6, 0),
				at + Vector2(0, 7), at + Vector2(-6, 0),
			]), color)
			draw_line(at + Vector2(0, -6), at + Vector2(0, 6), Color(1, 1, 1, 0.55), 1.0)
		ResourceCatalogScript.METHANE:
			draw_colored_polygon(PackedVector2Array([
				at + Vector2(-6, 5), at + Vector2(-5, -4), at + Vector2(1, -7),
				at + Vector2(7, -2), at + Vector2(5, 6),
			]), color)
			draw_circle(at + Vector2(1, -1), 2.2, color.lightened(0.45))
		_:
			draw_colored_polygon(PackedVector2Array([
				at + Vector2(-7, 6), at + Vector2(-5, -5),
				at + Vector2(4, -7), at + Vector2(8, 5),
			]), color.darkened(0.25))
			draw_line(at + Vector2(-3, -3), at + Vector2(4, 3), color.lightened(0.25), 1.5)
