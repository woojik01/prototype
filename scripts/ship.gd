class_name Ship
extends Node2D

const MAX_FUEL := 100.0
const MAX_HULL := 100.0
const THRUST_ACCEL := 160.0
const FUEL_BURN_RATE := 2.0
const TURN_SPEED := 6.0
const SHIP_RADIUS := 14.0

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
		var flicker := 12.0 + sin(_flame_time * 50.0) * 4.0
		draw_colored_polygon(PackedVector2Array([
			Vector2(-10, -5), Vector2(-12 - flicker, 0), Vector2(-10, 5),
		]), Color(1.0, 0.55, 0.1, 0.9))
		draw_colored_polygon(PackedVector2Array([
			Vector2(-10, -2.5), Vector2(-12 - flicker * 0.55, 0), Vector2(-10, 2.5),
		]), Color(1.0, 0.95, 0.55, 0.95))
	var body := PackedVector2Array([
		Vector2(18, 0), Vector2(-10, -9), Vector2(-4, 0), Vector2(-10, 9),
	])
	draw_colored_polygon(body, Color(0.75, 0.8, 0.88))
	draw_polyline(PackedVector2Array([body[0], body[1], body[2], body[3], body[0]]), Color(0.2, 0.25, 0.35), 1.5)
	draw_circle(Vector2(4, 0), 3.5, Color(0.3, 0.6, 0.9))
