class_name Astronaut
extends Node2D

const FOOT_OFFSET := 26.0
const AIR_POSE_DELAY := 0.12
const WALK_PHASE_PER_PX := 0.075

const SUIT_COLOR := Color(0.93, 0.95, 0.98)
const SUIT_DARK := Color(0.75, 0.78, 0.85)
const PACK_COLOR := Color(0.55, 0.58, 0.65)
const VISOR_COLOR := Color(0.15, 0.35, 0.5)

var center := Vector2.ZERO
var surface_radius := Tuning.PLANET_SURFACE_RADIUS
var height_query: Callable
var theta := 0.0
var height := 0.0
var radial_velocity := 0.0
var gravity := Tuning.BASE_GRAVITY
var walk_speed := Tuning.WALK_SPEED
var jump_speed := Tuning.JUMP_SPEED
var move_axis := 0.0
var jump_requested := false
var on_floor := true
var physics_enabled := true
var velocity := Vector2.ZERO
var mining_pose := false
var mining_angle := 0.0
var mining_target_position := Vector2.ZERO
var drill_target := Vector2.ZERO

var _walk_phase := 0.0
var _air_time := 0.0
var _facing := 1
var _drill_phase := 0.0


func set_polar_state(angle: float) -> void:
	theta = fposmod(angle, TAU)
	height = 0.0
	radial_velocity = 0.0
	on_floor = true
	move_axis = 0.0
	jump_requested = false
	velocity = Vector2.ZERO
	mining_pose = false
	drill_target = Vector2.ZERO
	_walk_phase = 0.0
	_air_time = 0.0
	_update_transform()
	queue_redraw()


func request_jump() -> void:
	jump_requested = true


func flip_facing(direction: int) -> void:
	_facing = direction
	scale.x = _facing


func set_mining_pose(active: bool, target_angle: float, target_position: Vector2) -> void:
	mining_pose = active
	mining_angle = target_angle
	mining_target_position = target_position
	if active:
		move_axis = 0.0
		jump_requested = false
		var difference := wrapf(target_angle - theta, -PI, PI)
		if absf(difference) > 0.001:
			_facing = -1 if difference < 0.0 else 1
			scale.x = _facing
	else:
		drill_target = Vector2.ZERO
	queue_redraw()


func is_airborne_pose() -> bool:
	return not on_floor and _air_time > AIR_POSE_DELAY


func _physics_process(delta: float) -> void:
	if not physics_enabled:
		return
	if mining_pose:
		move_axis = 0.0
		jump_requested = false
		_drill_phase += delta * 48.0
	var previous_theta := theta
	if absf(move_axis) > 0.001:
		theta = fposmod(theta + move_axis * walk_speed / maxf(surface_radius, 1.0) * delta, TAU)
		_facing = -1 if move_axis < 0.0 else 1
	if jump_requested:
		jump_requested = false
		if on_floor:
			radial_velocity = jump_speed
			on_floor = false
			_air_time = 0.0
	if on_floor:
		height = 0.0
		radial_velocity = 0.0
	else:
		radial_velocity -= gravity * delta
		height += radial_velocity * delta
		_air_time += delta
		if height <= 0.0 and radial_velocity <= 0.0:
			height = 0.0
			radial_velocity = 0.0
			on_floor = true
			_air_time = 0.0
	var arc_distance := absf(wrapf(theta - previous_theta, -PI, PI)) * surface_radius
	if on_floor and arc_distance > 0.0001 and absf(move_axis) > 0.001:
		_walk_phase += arc_distance * WALK_PHASE_PER_PX
	elif on_floor and absf(move_axis) <= 0.001:
		_walk_phase = 0.0
	var direction := Vector2.from_angle(theta)
	velocity = Vector2.from_angle(theta + PI * 0.5) * move_axis * walk_speed + direction * radial_velocity
	_update_transform()
	queue_redraw()


func _update_transform() -> void:
	var direction := Vector2.from_angle(theta)
	var ground_height := 0.0
	if height_query.is_valid():
		ground_height = float(height_query.call(theta))
	position = center + direction * (surface_radius + ground_height + height + FOOT_OFFSET)
	rotation = theta + PI * 0.5
	scale = Vector2(_facing, 1.0)
	if mining_pose:
		drill_target = (mining_target_position - position).rotated(-rotation)
		drill_target.x *= _facing


func _draw() -> void:
	var moving := on_floor and absf(move_axis) > 0.01
	var leg_swing := 0.0
	var bob := 0.0
	if moving:
		leg_swing = sin(_walk_phase) * 6.0
		bob = -absf(sin(_walk_phase)) * 2.0
	elif is_airborne_pose():
		leg_swing = 3.0
	draw_rect(Rect2(-17, -14 + bob * 0.3, 10, 24), PACK_COLOR)
	draw_line(Vector2(-5, 12), Vector2(-5 + leg_swing, 26), SUIT_DARK, 6.0)
	draw_line(Vector2(5, 12), Vector2(5 - leg_swing, 26), SUIT_DARK, 6.0)
	draw_rect(Rect2(-11, -12 + bob * 0.3, 22, 26), SUIT_COLOR)
	draw_line(Vector2(-11, -6 + bob * 0.3), Vector2(-16 - leg_swing * 0.5, 6), SUIT_COLOR, 5.0)
	draw_line(Vector2(11, -6 + bob * 0.3), Vector2(16 + leg_swing * 0.5, 6), SUIT_COLOR, 5.0)
	draw_circle(Vector2(0, -22 + bob * 0.3), 11.0, SUIT_COLOR)
	draw_circle(Vector2(4, -22 + bob * 0.3), 7.0, VISOR_COLOR)
	draw_circle(Vector2(6, -24 + bob * 0.3), 2.5, Color(0.6, 0.85, 1.0))
	if mining_pose:
		var hand := Vector2(13, -4)
		var aim := drill_target
		if aim.length_squared() < 0.001:
			aim = Vector2(40, 0)
		var aim_direction := aim.normalized()
		var tip := hand + aim_direction * 44.0
		tip += Vector2(sin(_drill_phase * 2.1), cos(_drill_phase * 1.7)) * 1.5
		draw_line(hand, tip, Color(0.25, 0.29, 0.36), 8.0)
		draw_line(hand, tip, Color(0.75, 0.82, 0.9), 4.0)
		var bit_direction := aim_direction.rotated(_drill_phase * 0.22)
		draw_line(tip - bit_direction * 6.0, tip + bit_direction * 6.0, Color(0.95, 0.97, 1.0), 3.0)
		draw_circle(tip, 4.0, Color(0.35, 0.65, 0.9))
