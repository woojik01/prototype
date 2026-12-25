class_name Ship
extends Node2D

const MAX_FUEL := 100.0
const MAX_HULL := 100.0
const THRUST_ACCEL := 160.0
const FUEL_BURN_RATE := 1.2
const TURN_SPEED := 6.0
const SHIP_RADIUS := 20.0

const HULL_COLOR := Color(0.78, 0.82, 0.9)
const WING_COLOR := Color(0.45, 0.52, 0.64)
const COCKPIT_COLOR := Color(0.25, 0.6, 0.85)

var velocity := Vector2.ZERO
var fuel := MAX_FUEL
var hull := MAX_HULL
var thrusting := false
var control_enabled := true

var _thrust_dir := Vector2.RIGHT
var _flame_time := 0.0


func reset(start_position: Vector2) -> void:
	position = start_position
	velocity = Vector2.ZERO
	fuel = MAX_FUEL
	hull = MAX_HULL
	thrusting = false
	control_enabled = true
	rotation = 0.0
	_thrust_dir = Vector2.RIGHT
	_flame_time = 0.0
	queue_redraw()


func apply_thrust(dir: Vector2, delta: float) -> void:
	thrusting = false
	if not control_enabled or fuel <= 0.0 or dir.length_squared() < 0.0001:
		return
	_thrust_dir = dir.normalized()
	velocity += _thrust_dir * THRUST_ACCEL * delta
	fuel = maxf(fuel - FUEL_BURN_RATE * delta, 0.0)
	thrusting = true


func apply_acceleration(acc: Vector2, delta: float) -> void:
	if control_enabled:
		velocity += acc * delta


func advance_visual(delta: float) -> void:
	if thrusting:
		_flame_time += delta
	queue_redraw()


func integrate(delta: float) -> void:
	position += velocity * delta
	var target_angle := rotation
	if velocity.length_squared() > 100.0:
		target_angle = velocity.angle()
	elif thrusting:
		target_angle = _thrust_dir.angle()
	rotation = lerp_angle(rotation, target_angle, clampf(TURN_SPEED * delta, 0.0, 1.0))
	if thrusting:
		_flame_time += delta
	elif _flame_time > 0.0:
		_flame_time = 0.0
	queue_redraw()


func _draw() -> void:
	if thrusting:
		var flicker := 20.0 + sin(_flame_time * 50.0) * 7.0 + sin(_flame_time * 23.0) * 4.0
		draw_colored_polygon(PackedVector2Array([
			Vector2(-24, -7), Vector2(-28 - flicker, 0), Vector2(-24, 7),
		]), Color(1.0, 0.5, 0.08, 0.9))
		draw_colored_polygon(PackedVector2Array([
			Vector2(-24, -3.5), Vector2(-28 - flicker * 0.55, 0), Vector2(-24, 3.5),
		]), Color(1.0, 0.95, 0.55, 0.95))
	var top_wing := PackedVector2Array([
		Vector2(6, -6), Vector2(-14, -26), Vector2(-24, -24), Vector2(-14, -5),
	])
	var bottom_wing := PackedVector2Array([
		Vector2(6, 6), Vector2(-14, 26), Vector2(-24, 24), Vector2(-14, 5),
	])
	draw_colored_polygon(top_wing, WING_COLOR)
	draw_colored_polygon(bottom_wing, WING_COLOR)
	var body := PackedVector2Array([
		Vector2(32, 0), Vector2(12, -9), Vector2(-18, -9), Vector2(-26, 0),
		Vector2(-18, 9), Vector2(12, 9),
	])
	draw_colored_polygon(body, HULL_COLOR)
	draw_polyline(PackedVector2Array([body[0], body[1], body[2], body[3], body[4], body[5], body[0]]), Color(0.25, 0.3, 0.4), 1.5)
	draw_line(Vector2(-16, -9), Vector2(-16, 9), Color(0.85, 0.35, 0.3), 3.0)
	draw_circle(Vector2(14, 0), 6.5, COCKPIT_COLOR)
	draw_circle(Vector2(16, -2), 2.2, Color(0.75, 0.9, 1.0))
	draw_rect(Rect2(-28, -6, 5, 12), Color(0.3, 0.34, 0.42))
