class_name Ship
extends Node2D

## 우주선 물리. M2.5부터 기수 방향(heading)과 속도(velocity)를 분리 관리한다.
## 입력 벡터는 이동 방향이 아니라 "우주선이 바라볼 목표 방향 + 추진 세기"이며,
## 추진력은 항상 현재 기수가 향한 방향으로 나간다.

const MAX_FUEL := 100.0
const MAX_HULL := 100.0
const SHIP_RADIUS := 20.0

const HULL_COLOR := Color(0.78, 0.82, 0.9)
const WING_COLOR := Color(0.45, 0.52, 0.64)
const COCKPIT_COLOR := Color(0.25, 0.6, 0.85)
const GEAR_COLOR := Color(0.3, 0.34, 0.42)

var velocity := Vector2.ZERO
var heading := 0.0                 # 기수 방향 (rad). rotation과 항상 동기화됨.
var fuel := MAX_FUEL
var hull := MAX_HULL
var thrusting := false
var control_enabled := true
var braking := false               # 브레이크: 기수를 속도 반대 방향으로 돌려 감속
var stick_input := Vector2.ZERO    # 목표 방향 + 추진 세기 (데드존 적용됨)
var thrust_power := 0.0            # 실제 추진 출력 0..1 (화염/연료 소모 기준)

var _flame_time := 0.0


func reset(start_position: Vector2) -> void:
	position = start_position
	velocity = Vector2.ZERO
	heading = 0.0
	rotation = 0.0
	fuel = MAX_FUEL
	hull = MAX_HULL
	thrusting = false
	control_enabled = true
	braking = false
	stick_input = Vector2.ZERO
	thrust_power = 0.0
	_flame_time = 0.0
	queue_redraw()


## 조이스틱/WASD 입력을 목표 방향으로 변환해 저장한다 (이동 명령이 아님).
func set_stick(dir: Vector2) -> void:
	if dir.length() < Tuning.INPUT_DEADZONE:
		stick_input = Vector2.ZERO
	else:
		stick_input = dir.limit_length(1.0)


func apply_acceleration(acc: Vector2, delta: float) -> void:
	velocity += acc * delta


func advance_visual(delta: float) -> void:
	if thrusting:
		_flame_time += delta
	queue_redraw()


func integrate(delta: float) -> void:
	thrust_power = 0.0
	if control_enabled:
		_update_heading(delta)
		_apply_thrust(delta)
	position += velocity * delta
	rotation = heading
	# 소프트 최대 속도: 캡을 부드럽게 넘지 않게 감쇠.
	var speed := velocity.length()
	if speed > Tuning.SOFT_SPEED_CAP:
		var capped := lerpf(speed, Tuning.SOFT_SPEED_CAP, 1.0 - exp(-Tuning.SOFT_CAP_PULL * delta))
		velocity = velocity.normalized() * capped
	if thrusting:
		_flame_time += delta
	queue_redraw()


## 가장 짧은 각도 방향으로, 초당 최대 회전 속도 안에서만 돈다.
## 순간적으로 뒤집히는 일은 없다.
func _update_heading(delta: float) -> void:
	var target := heading
	if braking and velocity.length_squared() > 4.0:
		target = velocity.angle() + PI
	elif stick_input.length_squared() > 0.0001:
		target = stick_input.angle()
	heading = rotate_toward_angle(heading, target, Tuning.MAX_TURN_SPEED * delta)


static func rotate_toward_angle(from: float, to: float, max_step: float) -> float:
	var diff := wrapf(to - from, -PI, PI)
	if absf(diff) <= max_step:
		return from + diff
	return from + signf(diff) * max_step


## 목표 방향과 기수의 각도 차이가 클수록 추진력을 줄인다.
## 뒤로 입력하면 먼저 유턴하고, 기존 속도로 미끄러진 뒤에야 브레이크처럼 작용한다.
func _apply_thrust(delta: float) -> void:
	var dir := Vector2.ZERO
	var want := false
	if braking and velocity.length() > Tuning.BRAKE_STOP_SPEED and fuel > 0.0:
		var misalign := absf(wrapf(heading - (velocity.angle() + PI), -PI, PI))
		if cos(misalign) >= Tuning.BRAKE_ALIGN_COS:
			dir = Vector2.from_angle(heading)
			want = true
	elif stick_input.length_squared() > 0.0001 and fuel > 0.0:
		var ang_diff := absf(wrapf(stick_input.angle() - heading, -PI, PI))
		var factor := clampf(cos(ang_diff), 0.0, 1.0)
		if factor > 0.01:
			dir = Vector2.from_angle(heading) * (factor * stick_input.length())
			want = true
	if want:
		velocity += dir * Tuning.THRUST_ACCEL * delta
		thrust_power = clampf(dir.length(), 0.0, 1.0)
		fuel = maxf(fuel - Tuning.FUEL_BURN_RATE * thrust_power * delta, 0.0)
	thrusting = thrust_power > 0.01


func _draw() -> void:
	if thrusting:
		# 화염은 실제 추진 출력에 비례해 크기가 변한다.
		var mag := 0.35 + 0.65 * thrust_power
		var flicker := (20.0 + sin(_flame_time * 50.0) * 7.0 + sin(_flame_time * 23.0) * 4.0) * mag
		draw_colored_polygon(PackedVector2Array([
			Vector2(-24, -7), Vector2(-28 - flicker, 0), Vector2(-24, 7),
		]), Color(1.0, 0.5, 0.08, 0.9))
		draw_colored_polygon(PackedVector2Array([
			Vector2(-24, -3.5), Vector2(-28 - flicker * 0.55, 0), Vector2(-24, 3.5),
		]), Color(1.0, 0.95, 0.55, 0.95))
	# 착륙 장비 (착륙 자세에서 땅에 닿는 다리 두 개).
	draw_line(Vector2(-6, 7), Vector2(-24, 15), GEAR_COLOR, 3.0)
	draw_line(Vector2(-6, -7), Vector2(-24, -15), GEAR_COLOR, 3.0)
	draw_rect(Rect2(-29, 12, 8, 4), GEAR_COLOR)
	draw_rect(Rect2(-29, -16, 8, 4), GEAR_COLOR)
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
	draw_rect(Rect2(-28, -6, 5, 12), GEAR_COLOR)
	# 속도 방향 화살표: 기수 방향과 속도 방향이 다를 때 헷갈리지 않게 표시.
	if control_enabled and velocity.length() > Tuning.SPEED_ARROW_MIN:
		var va := velocity.angle()
		var misaligned := absf(wrapf(va - heading, -PI, PI)) > Tuning.SPEED_ARROW_MISALIGN
		var col := Color(1.0, 0.85, 0.25, 0.95) if misaligned else Color(1.0, 1.0, 1.0, 0.5)
		draw_set_transform(Vector2.ZERO, va, Vector2.ONE)
		draw_line(Vector2(28, 0), Vector2(38, 0), col, 2.5)
		draw_colored_polygon(PackedVector2Array([
			Vector2(46, 0), Vector2(37, -5), Vector2(37, 5),
		]), col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
