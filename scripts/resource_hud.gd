class_name ResourceHUD
extends Control

const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")

var panel_offset := Vector2(16, 132)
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


func _draw() -> void:
	if _font == null:
		return
	var panel_size := Vector2(190, 122)
	draw_rect(Rect2(panel_offset, panel_size), Color(0.025, 0.04, 0.08, 0.72), true)
	draw_rect(Rect2(panel_offset, panel_size), Color(1, 1, 1, 0.18), false, 1.0)
	draw_string(_font, panel_offset + Vector2(10, 20), "자원", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.85, 0.88, 0.94))
	for i in ResourceCatalogScript.IDS.size():
		var resource_id: String = ResourceCatalogScript.IDS[i]
		var info := ResourceCatalogScript.definition(resource_id)
		var active := resource_id == active_resource_id
		var color: Color = info["color"]
		color = color.lightened(0.25) if active else color.darkened(0.12)
		var row := panel_offset + Vector2(0, 43 + i * 27)
		_draw_icon(row + Vector2(18, 8), resource_id, color)
		var count := int(GameState.resource_counts.get(resource_id, 0))
		var pulse := float(_pulse.get(resource_id, 0.0))
		var font_size := int(18.0 + pulse * 8.0)
		draw_string(_font, row + Vector2(36, 17), "%s  %d" % [info["display_name"], count], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_icon(at: Vector2, resource_id: String, color: Color) -> void:
	match resource_id:
		ResourceCatalogScript.ICE:
			draw_colored_polygon(PackedVector2Array([
				at + Vector2(0, -8), at + Vector2(7, 0),
				at + Vector2(0, 8), at + Vector2(-7, 0),
			]), color)
		ResourceCatalogScript.METHANE:
			draw_circle(at, 7.0, color)
			draw_circle(at + Vector2(5, -5), 3.0, Color(color, 0.65))
		_:
			draw_colored_polygon(PackedVector2Array([
				at + Vector2(-7, 6), at + Vector2(-5, -5),
				at + Vector2(4, -8), at + Vector2(8, 5),
			]), color)
			draw_line(at + Vector2(-3, -3), at + Vector2(4, 3), Color(1, 1, 1, 0.55), 1.5)
