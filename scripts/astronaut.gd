class_name Astronaut
extends Node2D

const FOOT_OFFSET := 26.0
const AIR_POSE_DELAY := 0.12
const WALK_PHASE_PER_PX := 0.075

const SUIT_COLOR := Color(0.82, 0.87, 0.93)
const SUIT_DARK := Color(0.56, 0.64, 0.74)
const PACK_COLOR := Color(0.30, 0.39, 0.51)
const VISOR_COLOR := Color(0.10, 0.27, 0.42)
const OUTLINE_COLOR := Color(0.12, 0.18, 0.27)
const GLOVE_COLOR := Color(0.25, 0.34, 0.45)
const BOOT_COLOR := Color(0.20, 0.27, 0.36)

var center := Vector2.ZERO
var surface_radius := Tuning.PLANET_SURFACE_RADIUS
var height_query: Callable
var theta := 0.0
var height := 0.0
var radial_velocity := 0.0
var gravity := Tuning.BASE_GRAVITY
var walk_speed := Tuning.WALK_SPEED
## R13 대시: 입력이 누르고 있는 동안에만 곱해진다. 기본 보행 속도 계약은 그대로다.
var sprint_scale := 1.0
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
var drill_color := Color(0.35, 0.65, 0.95)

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
	sprint_scale = 1.0
	mining_pose = false
	drill_target = Vector2.ZERO
	_walk_phase = 0.0
	_air_time = 0.0
	_update_transform()
	queue_redraw()


## 지금 적용되는 표면 이동 속도. 대시가 켜지면 기본 보행 속도의 배수가 된다.
func current_speed() -> float:
	return walk_speed * maxf(sprint_scale, 1.0)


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
		theta = fposmod(theta + move_axis * current_speed() / maxf(surface_radius, 1.0) * delta, TAU)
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
	velocity = Vector2.from_angle(theta + PI * 0.5) * move_axis * current_speed() + direction * radial_velocity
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
	var body_bob := bob * 0.3
	draw_rect(Rect2(-19, -13 + body_bob, 10, 25), PACK_COLOR)
	draw_rect(Rect2(-19, -13 + body_bob, 10, 25), OUTLINE_COLOR, false, 2.0)
	draw_line(Vector2(-16, -8 + body_bob), Vector2(-16, 7 + body_bob), Color(0.55, 0.67, 0.78, 0.65), 2.0)
	var left_foot := Vector2(-5 + leg_swing, 26)
	var right_foot := Vector2(5 - leg_swing, 26)
	_draw_limb(Vector2(-5, 10 + body_bob), left_foot, SUIT_DARK, 7.0)
	_draw_limb(Vector2(5, 10 + body_bob), right_foot, SUIT_DARK, 7.0)
	draw_line(left_foot + Vector2(-4, 0), left_foot + Vector2(5, 0), BOOT_COLOR, 7.0)
	draw_line(right_foot + Vector2(-4, 0), right_foot + Vector2(5, 0), BOOT_COLOR, 7.0)
	var body := PackedVector2Array([
		Vector2(-11, -12 + body_bob), Vector2(11, -12 + body_bob),
		Vector2(13, 10 + body_bob), Vector2(-13, 10 + body_bob),
	])
	draw_colored_polygon(body, SUIT_COLOR)
	var body_closed := body.duplicate()
	body_closed.append(body[0])
	draw_polyline(body_closed, OUTLINE_COLOR, 2.0)
	draw_rect(Rect2(-7, -5 + body_bob, 14, 8), Color(0.32, 0.43, 0.55))
	draw_line(Vector2(-11, 7 + body_bob), Vector2(11, 7 + body_bob), Color(0.35, 0.45, 0.57), 3.0)
	var left_hand := Vector2(-16 - leg_swing * 0.5, 6 + body_bob)
	_draw_limb(Vector2(-10, -6 + body_bob), left_hand, SUIT_COLOR, 6.0)
	draw_circle(left_hand, 4.0, GLOVE_COLOR)
	draw_arc(left_hand, 4.0, 0.0, TAU, 16, OUTLINE_COLOR, 1.5)
	if mining_pose:
		_draw_mining_arm_and_drill(body_bob)
	else:
		var right_hand := Vector2(16 + leg_swing * 0.5, 6 + body_bob)
		_draw_limb(Vector2(10, -6 + body_bob), right_hand, SUIT_COLOR, 6.0)
		draw_circle(right_hand, 4.0, GLOVE_COLOR)
		draw_arc(right_hand, 4.0, 0.0, TAU, 16, OUTLINE_COLOR, 1.5)
	var helmet_center := Vector2(0, -22 + body_bob)
	draw_circle(helmet_center, 12.0, SUIT_COLOR)
	draw_arc(helmet_center, 12.0, 0.0, TAU, 32, OUTLINE_COLOR, 2.0)
	draw_circle(helmet_center + Vector2(4, 0), 7.5, VISOR_COLOR)
	draw_arc(helmet_center + Vector2(4, 0), 7.5, 0.0, TAU, 24, Color(0.06, 0.13, 0.22), 1.5)
	draw_circle(helmet_center + Vector2(6, -3), 2.2, Color(0.65, 0.88, 1.0, 0.88))
	draw_line(helmet_center + Vector2(1, -6), helmet_center + Vector2(7, -6), Color(0.85, 0.96, 1.0, 0.55), 1.2)


func _draw_limb(from: Vector2, to: Vector2, color: Color, width: float) -> void:
	draw_line(from, to, OUTLINE_COLOR, width + 2.0)
	draw_line(from, to, color, width)


func _draw_mining_arm_and_drill(body_bob: float) -> void:
	var hand := Vector2(14, -3 + body_bob)
	_draw_limb(Vector2(10, -6 + body_bob), hand, SUIT_COLOR, 6.0)
	var aim := drill_target
	if aim.length_squared() < 0.001:
		aim = Vector2(40, 0)
	var aim_direction := aim.normalized()
	var vibration := Vector2(sin(_drill_phase * 2.1), cos(_drill_phase * 1.7)) * 1.4
	var tip := hand + aim_direction * 48.0 + vibration
	draw_set_transform(hand, aim_direction.angle(), Vector2.ONE)
	draw_rect(Rect2(1, -4, 15, 8), Color(0.24, 0.29, 0.36))
	draw_rect(Rect2(1, -4, 15, 8), OUTLINE_COLOR, false, 1.5)
	draw_rect(Rect2(14, -7, 20, 14), Color(0.55, 0.63, 0.72))
	draw_rect(Rect2(14, -7, 20, 14), OUTLINE_COLOR, false, 2.0)
	draw_line(Vector2(18, -4), Vector2(30, -4), Color(0.82, 0.88, 0.94, 0.65), 2.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(33, -6), Vector2(33, 6), Vector2(49, 0),
	]), Color(0.72, 0.80, 0.86))
	draw_polyline(PackedVector2Array([Vector2(33, -6), Vector2(49, 0), Vector2(33, 6)]), OUTLINE_COLOR, 1.5)
	draw_line(Vector2(36, -3), Vector2(44, 0), Color(0.95, 0.98, 1.0, 0.72), 1.2)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_circle(hand, 4.5, GLOVE_COLOR)
	draw_arc(hand, 4.5, 0.0, TAU, 16, OUTLINE_COLOR, 1.5)
	for i in 4:
		var spark_angle := _drill_phase * 0.7 + float(i) * TAU / 4.0
		var spark_direction := Vector2.from_angle(spark_angle)
		var spark_start := tip + spark_direction * 4.0
		var spark_end := tip + spark_direction * (8.0 + float(i % 2) * 3.0)
		draw_line(spark_start, spark_end, Color(drill_color.lightened(0.25), 0.82), 1.5)
	draw_circle(tip, 2.2, Color(1.0, 0.95, 0.72, 0.88))
