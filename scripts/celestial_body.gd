class_name CelestialBody
extends Node2D

var data: PlanetData
var _signal_time := 0.0


func setup(body_data: PlanetData) -> void:
	data = body_data
	position = data.space_position
	rotation = 0.0
	queue_redraw()


func approach_speed(ship_velocity: Vector2, ship_position: Vector2) -> float:
	var to_body := position - ship_position
	if to_body.length_squared() <= 0.0001:
		return 0.0
	return ship_velocity.dot(to_body.normalized())


func gravity_radius() -> float:
	return data.radius * 4.0 if data != null else 0.0


func _process(delta: float) -> void:
	if data == null:
		return
	# M8.2: 아르고도 식별 비컨을 깜빡이도록 신호 타이머에 포함한다.
	if (data.story_role in ["material_source", "argo"] or data.body_type in ["exotic_matter", "cache"]) and not data.reward_claimed:
		_signal_time += delta
		queue_redraw()
	if data.body_type in ["asteroid", "meteor"]:
		rotation += data.angular_speed * delta
	_update_culling()


func _update_culling() -> void:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		visible = true
		return
	var screen_pos: Vector2 = get_viewport().get_canvas_transform() * global_position
	var viewport_size := get_viewport_rect().size
	var radius := data.radius * absf(cam.zoom.x) + 70.0
	visible = screen_pos.x >= -radius and screen_pos.x <= viewport_size.x + radius and screen_pos.y >= -radius and screen_pos.y <= viewport_size.y + radius


func _draw() -> void:
	if data == null:
		return
	match data.body_type:
		"star":
			_draw_star()
		"earth":
			_draw_earth()
		"cluster":
			_draw_cluster()
		"exotic_matter":
			_draw_exotic_matter()
		"cache":
			_draw_cache()
		"asteroid", "meteor":
			_draw_asteroid()
			if data.body_type == "meteor":
				draw_arc(Vector2.ZERO, data.radius + 8.0, 0.0, TAU, 32, Color(data.resource_color, 0.55), 2.0)
		"derelict":
			_draw_derelict()
		"nebula":
			_draw_nebula()


func _draw_earth() -> void:
	var r := data.radius
	draw_circle(Vector2.ZERO, r * 1.12, Color(0.30, 0.62, 1.0, 0.08))
	draw_circle(Vector2.ZERO, r, data.surface_color)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-r * 0.72, -r * 0.18), Vector2(-r * 0.30, -r * 0.65),
		Vector2(r * 0.05, -r * 0.42), Vector2(r * 0.42, -r * 0.58),
		Vector2(r * 0.70, -r * 0.10), Vector2(r * 0.30, r * 0.10),
		Vector2(r * 0.48, r * 0.52), Vector2(-r * 0.10, r * 0.68),
		Vector2(-r * 0.42, r * 0.30),
	]), data.surface_color2)
	draw_arc(Vector2.ZERO, r * 1.04, 0.0, TAU, 96, Color(0.42, 0.72, 1.0, 0.65), 3.0)


func _draw_cluster() -> void:
	var r := data.radius
	draw_circle(Vector2.ZERO, r, Color(data.star_color, 0.025))
	for index in 9:
		var angle := TAU * float(index) / 9.0
		var distance := r * (0.20 + 0.055 * float(index % 4))
		var at := Vector2.from_angle(angle) * distance
		var star_radius := 5.0 + float(index % 3) * 3.0
		draw_circle(at, star_radius * 2.2, Color(data.star_color, 0.08))
		draw_circle(at, star_radius, Color(data.star_color.lightened(0.20), 0.85))


func _draw_exotic_matter() -> void:
	var pulse := 0.5 + 0.5 * sin(_signal_time * 2.8)
	var r := data.radius
	if data.reward_claimed:
		draw_arc(Vector2.ZERO, r * 0.65, 0.0, TAU, 32, Color(0.34, 0.30, 0.42, 0.45), 2.0)
		return
	draw_circle(Vector2.ZERO, r * (1.25 + pulse * 0.15), Color(0.62, 0.36, 1.0, 0.06 + pulse * 0.04))
	draw_arc(Vector2.ZERO, r * (0.90 + pulse * 0.12), _signal_time, _signal_time + PI * 1.45, 40, Color(0.72, 0.48, 1.0, 0.65), 2.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(0, -r * 0.72), Vector2(r * 0.46, -r * 0.05),
		Vector2(r * 0.20, r * 0.65), Vector2(-r * 0.42, r * 0.40),
		Vector2(-r * 0.50, -r * 0.20),
	]), Color(0.62, 0.38, 0.95, 0.82))
	draw_circle(Vector2(-r * 0.10, -r * 0.18), r * 0.16, Color(0.92, 0.82, 1.0, 0.85))


func _draw_cache() -> void:
	var color := data.resource_color if not data.reward_claimed else Color(0.34, 0.36, 0.42)
	draw_rect(Rect2(-24, -18, 48, 36), Color(0.12, 0.16, 0.24, 0.95))
	draw_rect(Rect2(-24, -18, 48, 36), color, false, 2.0)
	draw_line(Vector2(-24, 0), Vector2(24, 0), Color(color, 0.65), 2.0)
	draw_circle(Vector2.ZERO, 7.0, Color(color, 0.85))
	if data.emergency and not data.reward_claimed:
		draw_arc(Vector2.ZERO, 36.0 + sin(_signal_time * 3.0) * 4.0, 0.0, TAU, 40, Color(color, 0.35), 2.0)


func _draw_star() -> void:
	var r := data.radius
	draw_circle(Vector2.ZERO, r * 1.42, Color(data.star_color, 0.035))
	draw_circle(Vector2.ZERO, r * 1.16, Color(data.star_color, 0.10))
	draw_circle(Vector2.ZERO, r, Color(data.star_color, 0.94))
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 96, Color(data.star_color.lightened(0.28), 0.78), 3.0)


func _draw_asteroid() -> void:
	var points := data.shape_points
	if points.is_empty():
		points = PackedVector2Array([
			Vector2(-12, -5), Vector2(-5, -15), Vector2(9, -12),
			Vector2(15, 2), Vector2(6, 14), Vector2(-10, 10),
		])
	draw_colored_polygon(points, Color(0.34, 0.35, 0.38))
	var closed := points.duplicate()
	if not closed.is_empty():
		closed.append(closed[0])
		draw_polyline(closed, Color(0.62, 0.62, 0.64, 0.72), 1.5)
	draw_circle(Vector2(-3, -4), maxf(2.0, data.radius * 0.18), Color(0.20, 0.21, 0.24, 0.65))


func _draw_derelict() -> void:
	var body_color := Color(0.30, 0.32, 0.36) if data.reward_claimed else Color(0.58, 0.62, 0.68)
	var edge := Color(0.40, 0.43, 0.48) if data.reward_claimed else Color(0.82, 0.86, 0.90)
	draw_set_transform(Vector2.ZERO, -0.25, Vector2.ONE)
	draw_rect(Rect2(-24, -10, 48, 20), body_color)
	draw_rect(Rect2(-24, -10, 48, 20), edge, false, 2.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(24, -10), Vector2(36, 0), Vector2(24, 10),
	]), body_color)
	draw_line(Vector2(-12, -10), Vector2(-12, 10), edge, 2.0)
	draw_circle(Vector2(8, 0), 4.0, Color(edge, 0.65))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if data.story_role == "material_source" and not data.reward_claimed:
		var pulse := 0.5 + 0.5 * sin(_signal_time * 2.4)
		draw_arc(Vector2.ZERO, 40.0 + pulse * 5.0, 0.0, TAU, 48, Color(0.62, 0.84, 1.0, 0.18 + pulse * 0.28), 1.5)
		draw_circle(Vector2(8, 0), 6.0 + pulse * 2.0, Color(0.72, 0.90, 1.0, 0.35 + pulse * 0.35))
	# M8.2: 이야기상 유일한 잔해인 아르고에 금색 식별 비컨을 달아
	# 고속 항해 중 나타나는 똑같은 폐우주선들과 구분되게 한다.
	if data.story_role == "argo" and not data.reward_claimed:
		var argo_pulse := 0.5 + 0.5 * sin(_signal_time * 2.0)
		draw_arc(Vector2.ZERO, 34.0 + argo_pulse * 4.0, 0.0, TAU, 40, Color(1.0, 0.84, 0.45, 0.25 + argo_pulse * 0.30), 2.0)
		draw_circle(Vector2(8, 0), 5.0 + argo_pulse * 2.0, Color(1.0, 0.90, 0.60, 0.40 + argo_pulse * 0.40))


func _draw_nebula() -> void:
	var r := data.radius
	draw_circle(Vector2.ZERO, r, Color(0.32, 0.42, 0.68, 0.045))
	draw_circle(Vector2(-r * 0.28, r * 0.12), r * 0.72, Color(0.48, 0.36, 0.68, 0.035))
	draw_circle(Vector2(r * 0.30, -r * 0.18), r * 0.62, Color(0.30, 0.62, 0.66, 0.035))
	draw_circle(Vector2(r * 0.08, r * 0.30), r * 0.48, Color(0.68, 0.42, 0.62, 0.025))
