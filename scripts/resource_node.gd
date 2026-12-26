class_name ResourceNode
extends Node2D

const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")

const NODE_COUNT := 9
const RESOURCES_PER_NODE := 3
const MIN_ANGLE_GAP := TAU / 9.0 * 0.55

var planet_id := ""
var node_index := 0
var node_id := ""
var resource_id := ""
var resource_display_name := ""
var resource_color := Color.WHITE
var angle := 0.0
var remaining := RESOURCES_PER_NODE
var highlighted := false
var mining := false
var state: Dictionary = {}

var _height_query: Callable
var _pulse := 0.0
var _shake := 0.0


static func generate_angles(terrain_seed: int, count: int = NODE_COUNT) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain_seed * 31 + 7
	var offset := rng.randf() * TAU
	var slot := TAU / float(count)
	var angles: Array = []
	for i in count:
		var jitter := rng.randf_range(-0.15, 0.15) * slot
		angles.append(fposmod(offset + (float(i) + 0.5) * slot + jitter, TAU))
	return angles


func setup(planet_data: PlanetData, index_value: int, angle_value: float, node_state: Dictionary) -> void:
	planet_id = planet_data.id
	node_index = index_value
	node_id = "%s:%d" % [planet_id, node_index]
	resource_id = planet_data.resource_id
	resource_display_name = planet_data.resource_display_name
	resource_color = planet_data.resource_color
	angle = fposmod(angle_value, TAU)
	state = node_state
	remaining = clampi(int(state.get("remaining", RESOURCES_PER_NODE)), 0, RESOURCES_PER_NODE)
	_height_query = Callable(planet_data, "height_at")
	position = _surface_position()
	rotation = angle + PI * 0.5
	highlighted = false
	mining = false
	queue_redraw()


func set_remaining(value: int) -> void:
	remaining = clampi(value, 0, RESOURCES_PER_NODE)
	state["remaining"] = remaining
	if remaining <= 0:
		mining = false
		highlighted = false
	queue_redraw()


func set_highlighted(value: bool) -> void:
	highlighted = value and remaining > 0
	queue_redraw()


func set_mining(value: bool) -> void:
	mining = value and remaining > 0
	if not mining:
		_shake = 0.0
	queue_redraw()


func is_depleted() -> bool:
	return remaining <= 0


func get_visual_scale() -> float:
	match clampi(RESOURCES_PER_NODE - remaining, 0, 2):
		0:
			return 1.0
		1:
			return 0.75
		_:
			return 0.5


func get_top_position() -> Vector2:
	var height := 58.0 * get_visual_scale() if not is_depleted() else 8.0
	return position + Vector2.from_angle(angle) * height


func _surface_position() -> Vector2:
	var ground_height := 0.0
	if _height_query.is_valid():
		ground_height = float(_height_query.call(angle))
	return Vector2.from_angle(angle) * (Tuning.PLANET_SURFACE_RADIUS + ground_height)


func _process(delta: float) -> void:
	_pulse += delta
	if mining:
		_shake += delta
	else:
		_shake = 0.0
	queue_redraw()


func _draw() -> void:
	if remaining <= 0:
		draw_circle(Vector2(0, -2), 5.0, Color(0.12, 0.15, 0.18))
		draw_line(Vector2(-5, 0), Vector2(5, -4), Color(0.3, 0.34, 0.38), 2.0)
		return
	var mined := RESOURCES_PER_NODE - remaining
	var visual_scale := get_visual_scale()
	var shake_offset := Vector2.ZERO
	var tilt := 0.0
	if mining:
		shake_offset = Vector2(sin(_shake * 55.0) * 1.8, cos(_shake * 47.0) * 1.2)
		tilt = sin(_shake * 43.0) * 0.035
	draw_set_transform(shake_offset, tilt, Vector2(visual_scale, visual_scale))
	var pulse := 0.5 + 0.5 * sin(_pulse * 3.2)
	var outline := resource_color.lightened(0.45)
	if resource_id == ResourceCatalogScript.ICE:
		outline = Color(0.95, 0.98, 1.0)
	draw_circle(Vector2(0, -28), 31.0 + pulse * 3.0, Color(resource_color, 0.10 + pulse * 0.06))
	var body := PackedVector2Array([
		Vector2(-13, 0), Vector2(-17, -20), Vector2(-8, -48),
		Vector2(0, -58), Vector2(10, -45), Vector2(16, -18), Vector2(12, 0),
	])
	draw_colored_polygon(body, resource_color.darkened(0.28))
	var closed := body.duplicate()
	closed.append(body[0])
	draw_polyline(closed, outline, 2.5)
	var center_color := resource_color.lightened(0.38)
	if resource_id == ResourceCatalogScript.ICE:
		center_color = Color(0.025, 0.18, 0.62)
	draw_circle(Vector2(0, -28), 9.0 + pulse * 1.5, center_color)
	draw_arc(Vector2(0, -28), 13.0, 0.0, TAU, 24, Color(outline, 0.85), 1.5)
	if mined >= 1:
		draw_polyline(PackedVector2Array([
			Vector2(-4, -47), Vector2(2, -36), Vector2(-3, -25), Vector2(4, -15),
		]), Color(0.04, 0.07, 0.12, 0.8), 1.5)
	if mined >= 2:
		draw_polyline(PackedVector2Array([
			Vector2(9, -39), Vector2(2, -32), Vector2(8, -22),
		]), Color(0.04, 0.07, 0.12, 0.75), 1.5)
	if highlighted:
		draw_arc(Vector2(0, -28), 37.0, 0.0, TAU, 32, Color(1, 1, 1, 0.85), 2.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
