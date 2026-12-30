class_name ResourceNode
extends Node2D

const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")

const NODE_COUNT := 9
const RESOURCES_PER_NODE := 3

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
var mining_progress := 0.0
var state: Dictionary = {}

var _height_query: Callable
var _surface_radius := Tuning.PLANET_SURFACE_RADIUS
var _pulse := 0.0
var _shake := 0.0


## R9부터 노드 각도와 자원은 행성이 소유한다(바이옴별 자원). 이 함수는 하위 호환용이다.
static func generate_angles(terrain_seed: int, count: int = NODE_COUNT) -> Array:
	return PlanetData.build_node_angles(terrain_seed, count)


func setup(planet_data: PlanetData, index_value: int, angle_value: float, node_state: Dictionary) -> void:
	planet_id = planet_data.id
	node_index = index_value
	node_id = "%s:%d" % [planet_id, node_index]
	resource_id = planet_data.node_resource(index_value)
	resource_display_name = ResourceCatalogScript.display_name(resource_id)
	resource_color = ResourceCatalogScript.color(resource_id)
	_surface_radius = planet_data.surface_radius
	angle = fposmod(angle_value, TAU)
	state = node_state
	remaining = clampi(int(state.get("remaining", RESOURCES_PER_NODE)), 0, RESOURCES_PER_NODE)
	_height_query = Callable(planet_data, "height_at")
	position = _surface_position()
	rotation = angle + PI * 0.5
	highlighted = false
	mining = false
	mining_progress = 0.0
	queue_redraw()


func set_remaining(value: int) -> void:
	remaining = clampi(value, 0, RESOURCES_PER_NODE)
	state["remaining"] = remaining
	if remaining <= 0:
		mining = false
		highlighted = false
		mining_progress = 0.0
	queue_redraw()


func set_highlighted(value: bool) -> void:
	highlighted = value and remaining > 0
	queue_redraw()


func set_mining(value: bool) -> void:
	mining = value and remaining > 0
	if not mining:
		_shake = 0.0
	queue_redraw()


func set_progress(value: float) -> void:
	mining_progress = clampf(value, 0.0, 1.0)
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
	return Vector2.from_angle(angle) * (_surface_radius + ground_height)


func _process(delta: float) -> void:
	_pulse += delta
	if mining:
		_shake += delta
	else:
		_shake = 0.0
	queue_redraw()


func _draw() -> void:
	if remaining <= 0:
		_draw_depleted()
		return
	var mined := RESOURCES_PER_NODE - remaining
	var visual_scale := get_visual_scale()
	var shake_offset := Vector2.ZERO
	var tilt := 0.0
	if mining:
		shake_offset = Vector2(sin(_shake * 55.0) * 1.8, cos(_shake * 47.0) * 1.2)
		tilt = sin(_shake * 43.0) * 0.035
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.26))
	draw_circle(Vector2.ZERO, 20.0, Color(0.015, 0.035, 0.065, 0.28))
	draw_set_transform(shake_offset, tilt, Vector2(visual_scale, visual_scale))
	var pulse := 0.5 + 0.5 * sin(_pulse * 3.2)
	draw_circle(Vector2(0, -28), 34.0 + pulse * 2.0, Color(resource_color, 0.035 + pulse * 0.025))
	if highlighted:
		draw_arc(Vector2(0, -28), 35.0, 0.0, TAU, 40, Color(resource_color.lightened(0.35), 0.72), 1.5)
	match resource_id:
		ResourceCatalogScript.ICE:
			_draw_ice(mined)
		ResourceCatalogScript.METHANE:
			_draw_methane(mined)
		ResourceCatalogScript.SILICATE:
			_draw_silicate(mined)
		ResourceCatalogScript.SULFUR:
			_draw_sulfur(mined)
		ResourceCatalogScript.CRYSTAL:
			_draw_crystal(mined)
		_:
			_draw_iron(mined)
	if mining_progress > 0.001:
		draw_arc(Vector2(0, -28), 39.0, -PI * 0.5, -PI * 0.5 + TAU * mining_progress, 40, resource_color.lightened(0.42), 2.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_depleted() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.26))
	draw_circle(Vector2.ZERO, 14.0, Color(0.08, 0.12, 0.15, 0.32))
	draw_arc(Vector2.ZERO, 10.0, PI, TAU, 18, Color(0.42, 0.48, 0.50, 0.38), 1.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_ice(mined: int) -> void:
	var crystals := [
		[-12.0, 38.0, 8.0, -0.10],
		[0.0, 58.0, 10.0, 0.0],
		[12.0, 43.0, 8.0, 0.12],
	]
	for spec in crystals:
		var x: float = spec[0]
		var height: float = spec[1]
		var width: float = spec[2]
		var lean: float = spec[3]
		var tip := Vector2(x + lean * height, -height)
		var body := PackedVector2Array([
			Vector2(x - width, -3), Vector2(x - width * 0.75, -height * 0.52),
			tip, Vector2(x + width * 0.82, -height * 0.42), Vector2(x + width, -3),
		])
		draw_colored_polygon(body, resource_color.darkened(0.20))
		draw_colored_polygon(PackedVector2Array([
			tip, Vector2(x + width * 0.82, -height * 0.42),
			Vector2(x + width, -3), Vector2(x + 1, -3),
		]), resource_color.lightened(0.30))
		var closed := body.duplicate()
		closed.append(body[0])
		draw_polyline(closed, Color(0.80, 0.92, 1.0, 0.88), 2.0)
		draw_line(tip, Vector2(x + 1, -3), Color(1, 1, 1, 0.62), 1.2)
	if mined >= 1:
		draw_polyline(PackedVector2Array([Vector2(-5, -34), Vector2(1, -25), Vector2(-3, -15)]), Color(0.08, 0.20, 0.34, 0.48), 1.4)
	if mined >= 2:
		draw_polyline(PackedVector2Array([Vector2(10, -28), Vector2(4, -20), Vector2(9, -11)]), Color(0.08, 0.20, 0.34, 0.42), 1.4)


func _draw_methane(mined: int) -> void:
	var lumps := [
		[-11.0, 34.0, 10.0],
		[0.0, 52.0, 12.0],
		[12.0, 38.0, 9.0],
	]
	for spec in lumps:
		var x: float = spec[0]
		var height: float = spec[1]
		var width: float = spec[2]
		var body := PackedVector2Array([
			Vector2(x - width, -2), Vector2(x - width * 0.85, -height * 0.62),
			Vector2(x - width * 0.20, -height), Vector2(x + width * 0.72, -height * 0.72),
			Vector2(x + width, -2),
		])
		draw_colored_polygon(body, resource_color.darkened(0.30))
		var closed := body.duplicate()
		closed.append(body[0])
		draw_polyline(closed, Color(0.56, 0.88, 0.62, 0.82), 2.0)
		draw_line(Vector2(x - width * 0.2, -height + 5), Vector2(x + width * 0.45, -height * 0.55), Color(0.72, 1.0, 0.76, 0.48), 1.5)
	var core := PackedVector2Array()
	for i in 6:
		core.append(Vector2.from_angle(TAU * float(i) / 6.0) * 8.0 + Vector2(0, -25))
	draw_colored_polygon(core, Color(0.68, 1.0, 0.76, 0.88))
	draw_polyline(PackedVector2Array([core[0], core[1], core[2], core[3], core[4], core[5], core[0]]), Color(0.86, 1.0, 0.88, 0.72), 1.2)
	if mined >= 1:
		draw_line(Vector2(-8, -30), Vector2(4, -18), Color(0.08, 0.25, 0.16, 0.42), 1.5)
	if mined >= 2:
		draw_line(Vector2(11, -24), Vector2(3, -13), Color(0.08, 0.25, 0.16, 0.38), 1.5)


func _draw_iron(mined: int) -> void:
	var body := PackedVector2Array([
		Vector2(-18, -2), Vector2(-21, -20), Vector2(-12, -40),
		Vector2(4, -49), Vector2(18, -35), Vector2(21, -14), Vector2(15, -2),
	])
	draw_colored_polygon(body, Color(0.34, 0.32, 0.30))
	var closed := body.duplicate()
	closed.append(body[0])
	draw_polyline(closed, Color(0.64, 0.58, 0.50, 0.88), 2.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-12, -39), Vector2(3, -47), Vector2(14, -34), Vector2(2, -28),
	]), Color(0.46, 0.42, 0.38))
	draw_polyline(PackedVector2Array([
		Vector2(-13, -29), Vector2(-3, -24), Vector2(3, -31), Vector2(14, -25),
	]), resource_color.lightened(0.10), 3.0)
	draw_polyline(PackedVector2Array([Vector2(-4, -42), Vector2(1, -34), Vector2(10, -37)]), Color(1.0, 0.68, 0.32, 0.85), 2.0)
	for grain in [Vector2(-10, -15), Vector2(7, -12), Vector2(12, -31), Vector2(-2, -39)]:
		draw_circle(grain, 2.0, Color(0.82, 0.72, 0.58, 0.82))
	if mined >= 1:
		draw_line(Vector2(-8, -25), Vector2(5, -17), Color(0.12, 0.12, 0.13, 0.42), 1.5)
	if mined >= 2:
		draw_line(Vector2(12, -20), Vector2(2, -10), Color(0.12, 0.12, 0.13, 0.38), 1.5)


func _draw_silicate(mined: int) -> void:
	for offset in [-13.0, 0.0, 13.0]:
		var height: float = 26.0 + (13.0 - absf(offset)) * 1.1
		var body := PackedVector2Array([
			Vector2(offset - 9, -2), Vector2(offset - 6, -height * 0.55),
			Vector2(offset, -height), Vector2(offset + 6, -height * 0.5),
			Vector2(offset + 9, -2),
		])
		draw_colored_polygon(body, resource_color.darkened(0.28))
		var closed := body.duplicate()
		closed.append(body[0])
		draw_polyline(closed, Color(1.0, 0.96, 0.86, 0.82), 2.0)
	for grain in [Vector2(-6, -12), Vector2(6, -18), Vector2(2, -8)]:
		draw_circle(grain, 1.8, Color(1.0, 0.98, 0.90, 0.72))
	if mined >= 1:
		draw_line(Vector2(-9, -18), Vector2(3, -10), Color(0.28, 0.22, 0.14, 0.42), 1.5)
	if mined >= 2:
		draw_line(Vector2(12, -14), Vector2(2, -6), Color(0.28, 0.22, 0.14, 0.38), 1.5)


func _draw_sulfur(mined: int) -> void:
	for offset in [-14.0, 0.0, 14.0]:
		var height: float = 22.0 + (14.0 - absf(offset)) * 0.9
		draw_colored_polygon(PackedVector2Array([
			Vector2(offset - 10, -2), Vector2(offset - 5, -height * 0.6),
			Vector2(offset + 2, -height), Vector2(offset + 9, -height * 0.45),
			Vector2(offset + 11, -2),
		]), resource_color.darkened(0.34))
		draw_circle(Vector2(offset, -height * 0.72), 3.2, Color(1.0, 1.0, 0.72, 0.80))
	draw_circle(Vector2(0, -30), 6.0, Color(resource_color, 0.35))
	if mined >= 1:
		draw_line(Vector2(-8, -22), Vector2(4, -12), Color(0.34, 0.30, 0.06, 0.42), 1.5)
	if mined >= 2:
		draw_line(Vector2(11, -18), Vector2(1, -8), Color(0.34, 0.30, 0.06, 0.38), 1.5)


func _draw_crystal(mined: int) -> void:
	var shards := [
		[-12.0, 34.0, 7.0, -0.12],
		[0.0, 52.0, 9.0, 0.0],
		[13.0, 38.0, 7.0, 0.14],
	]
	for spec in shards:
		var x: float = spec[0]
		var height: float = spec[1]
		var width: float = spec[2]
		var lean: float = spec[3]
		var tip := Vector2(x + lean * height, -height)
		var body := PackedVector2Array([
			Vector2(x - width, -2), Vector2(x - width * 0.6, -height * 0.55),
			tip, Vector2(x + width * 0.6, -height * 0.5), Vector2(x + width, -2),
		])
		draw_colored_polygon(body, resource_color.darkened(0.18))
		draw_colored_polygon(PackedVector2Array([
			tip, Vector2(x + width * 0.6, -height * 0.5), Vector2(x + width, -2), Vector2(x + 1, -2),
		]), resource_color.lightened(0.42))
		var closed := body.duplicate()
		closed.append(body[0])
		draw_polyline(closed, Color(0.90, 1.0, 0.98, 0.88), 2.0)
	if mined >= 1:
		draw_polyline(PackedVector2Array([Vector2(-4, -30), Vector2(2, -22), Vector2(-2, -12)]), Color(0.10, 0.28, 0.26, 0.46), 1.4)
	if mined >= 2:
		draw_polyline(PackedVector2Array([Vector2(11, -26), Vector2(5, -18), Vector2(10, -10)]), Color(0.10, 0.28, 0.26, 0.40), 1.4)
