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
## R11: 탱크 등급에 따른 현재 최대 연료. HUD 게이지가 이 값을 쓴다.
var fuel_capacity := MAX_FUEL
var thrusting := false
var control_enabled := true
var braking := false               # 브레이크: 기수를 속도 반대 방향으로 돌려 감속
var stick_input := Vector2.ZERO    # 목표 방향 + 추진 세기 (데드존 적용됨)
var thrust_power := 0.0            # 실제 추진 출력 0..1 (화염/연료 소모 기준)
var speed_cap := Tuning.SOFT_SPEED_CAP
var thrust_acceleration := Tuning.THRUST_ACCEL
var fuel_burn_rate := Tuning.FUEL_BURN_RATE
# M8.1: 소프트 캡 감쇠율. 고속 드라이브 OFF 전환 구간에서만 완만한 값으로 바뀐다.
var cap_pull_rate := Tuning.SOFT_CAP_PULL
## R2: 경계 지역 조향 관성 이상 계수(1.0 = 평범). 우주 씬이 거리에 따라 갱신한다.
var turn_rate_scale := 1.0
## 경계 드라이브의 조종 응답 배율. 추진력과 관성에는 곱하지 않는다.
var drive_turn_scale := 1.0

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
	speed_cap = Tuning.SOFT_SPEED_CAP
	thrust_acceleration = Tuning.THRUST_ACCEL
	fuel_burn_rate = Tuning.FUEL_BURN_RATE
	cap_pull_rate = Tuning.SOFT_CAP_PULL
	turn_rate_scale = 1.0
	drive_turn_scale = 1.0
	_flame_time = 0.0
	sync_fuel_capacity()
	queue_redraw()


## R11: 탱크 등급에 맞춰 최대 연료를 갱신한다. 넘치는 연료는 최대치로 자른다.
## 게임 상태(오토로드)가 없으면 기본값을 유지한다.
func sync_fuel_capacity() -> void:
	var state = Engine.get_main_loop().root.get_node_or_null("GameState") if Engine.get_main_loop() != null else null
	if state == null:
		return
	fuel_capacity = maxf(float(state.fuel_max()), 1.0)
	fuel = clampf(fuel, 0.0, fuel_capacity)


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
	if speed > speed_cap:
		var capped := lerpf(speed, speed_cap, 1.0 - exp(-cap_pull_rate * delta))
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
	heading = rotate_toward_angle(heading, target, Tuning.MAX_TURN_SPEED * clampf(turn_rate_scale, 0.1, 1.0) * maxf(drive_turn_scale, 0.1) * delta)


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
	# M8: 연료가 완전히 바닥나도 잔여 전력으로 아주 느리게는 움직일 수 있다.
	# (연료 고갈이 곧 진행 불가 상태가 되지 않도록)
	var output := 1.0
	if fuel <= 0.0:
		output = Tuning.EMPTY_TANK_THRUST_RATIO
	if braking and velocity.length() > Tuning.BRAKE_STOP_SPEED and fuel > 0.0:
		var misalign := absf(wrapf(heading - (velocity.angle() + PI), -PI, PI))
		if cos(misalign) >= Tuning.BRAKE_ALIGN_COS:
			dir = Vector2.from_angle(heading)
			want = true
	elif stick_input.length_squared() > 0.0001:
		var ang_diff := absf(wrapf(stick_input.angle() - heading, -PI, PI))
		var factor := clampf(cos(ang_diff), 0.0, 1.0)
		if factor > 0.01:
			dir = Vector2.from_angle(heading) * (factor * stick_input.length())
			want = true
	if want:
		velocity += dir * thrust_acceleration * output * delta
		thrust_power = clampf(dir.length() * output, 0.0, 1.0)
		if fuel > 0.0:
			fuel = maxf(fuel - fuel_burn_rate * thrust_power * delta, 0.0)
	thrusting = thrust_power > 0.01


func _draw() -> void:
	if thrusting:
		var mag := 0.35 + 0.65 * thrust_power
		var flicker := (20.0 + sin(_flame_time * 50.0) * 7.0 + sin(_flame_time * 23.0) * 4.0) * mag
		draw_colored_polygon(PackedVector2Array([
			Vector2(-24, -7), Vector2(-28 - flicker, 0), Vector2(-24, 7),
		]), Color(1.0, 0.46, 0.16, 0.82))
		draw_colored_polygon(PackedVector2Array([
			Vector2(-24, -3.5), Vector2(-28 - flicker * 0.55, 0), Vector2(-24, 3.5),
		]), Color(1.0, 0.91, 0.58, 0.94))
	var outline := Color(0.16, 0.22, 0.32)
	draw_line(Vector2(-6, 7), Vector2(-24, 15), outline, 5.0)
	draw_line(Vector2(-6, -7), Vector2(-24, -15), outline, 5.0)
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
	for wing in [top_wing, bottom_wing]:
		draw_colored_polygon(wing, WING_COLOR)
		var closed: PackedVector2Array = wing.duplicate()
		closed.append(wing[0])
		draw_polyline(closed, outline, 2.0)
	var body := PackedVector2Array([
		Vector2(32, 0), Vector2(12, -9), Vector2(-18, -9), Vector2(-26, 0),
		Vector2(-18, 9), Vector2(12, 9),
	])
	draw_colored_polygon(body, HULL_COLOR)
	draw_polyline(PackedVector2Array([body[0], body[1], body[2], body[3], body[4], body[5], body[0]]), outline, 2.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(28, 0), Vector2(12, -6), Vector2(-14, -6), Vector2(-20, 0),
	]), Color(0.88, 0.91, 0.95, 0.52))
	draw_line(Vector2(-16, -9), Vector2(-16, 9), Color(0.72, 0.30, 0.28), 3.0)
	draw_circle(Vector2(14, 0), 6.5, COCKPIT_COLOR)
	draw_arc(Vector2(14, 0), 6.5, 0.0, TAU, 24, outline, 1.5)
	draw_circle(Vector2(16, -2), 2.2, Color(0.75, 0.9, 1.0))
	draw_rect(Rect2(-28, -6, 5, 12), GEAR_COLOR)
