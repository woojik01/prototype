class_name Astronaut
extends Node2D

## 우주비행사. M2.5에서 내리막 경사 버그를 수정했다.
## - floor snap으로 경사에서 잠깐 뜨는 공중 판정을 막는다.
## - 걷기 애니메이션 위상은 이동 거리 기반이라 내리막/오르막/평지 모두 다리가 움직인다.
## - 공중 자세는 실제 점프/낙하가 0.12초 이상 이어질 때만 쓴다.

const SPEED := 150.0
const JUMP_VELOCITY := -340.0
const FOOT_OFFSET := 26.0
const EDGE_MARGIN := 20.0
const FLOOR_SNAP_LENGTH := 48.0     # 경사에 붙어 내려가는 스냅 거리
const AIR_POSE_DELAY := 0.12        # 공중 자세로 전환되기까지의 낙하 시간
const WALK_PHASE_PER_PX := 0.075    # 이동 거리당 걷기 위상 진행

const SUIT_COLOR := Color(0.93, 0.95, 0.98)
const SUIT_DARK := Color(0.75, 0.78, 0.85)
const PACK_COLOR := Color(0.55, 0.58, 0.65)
const VISOR_COLOR := Color(0.15, 0.35, 0.5)

var velocity := Vector2.ZERO
var gravity := 900.0
var move_axis := 0.0
var jump_requested := false
var on_floor := false
var ground_query: Callable
var min_x := 0.0
var max_x := 3000.0

var _walk_phase := 0.0
var _air_time := 0.0
var _facing := 1


func request_jump() -> void:
	jump_requested = true


func flip_facing(direction: int) -> void:
	_facing = direction
	scale.x = _facing


func is_airborne_pose() -> bool:
	return not on_floor and _air_time > AIR_POSE_DELAY


func _physics_process(delta: float) -> void:
	var previous_position := position
	var was_on_floor := on_floor
	velocity.x = move_axis * SPEED
	if not on_floor:
		velocity.y += gravity * delta
	elif velocity.y > 0.0:
		velocity.y = 0.0
	if jump_requested:
		jump_requested = false
		if on_floor:
			velocity.y = JUMP_VELOCITY
			on_floor = false
			_air_time = 0.0
	position += velocity * delta
	position.x = clampf(position.x, min_x + EDGE_MARGIN, max_x - EDGE_MARGIN)
	var ground_y := 520.0
	if ground_query.is_valid():
		ground_y = ground_query.call(position.x)
	# 지면에 붙어 있던 상태에서 아래로 떨어질 때는 스냅 구간 안이면 착지로 본다.
	# 내리막을 걸을 때 공중 판정이 되어 다리가 멈추는 버그를 막는다.
	var snap := FLOOR_SNAP_LENGTH if (was_on_floor and velocity.y >= 0.0) else 0.0
	if position.y + FOOT_OFFSET >= ground_y - snap:
		position.y = ground_y - FOOT_OFFSET
		velocity.y = 0.0
		on_floor = true
	else:
		on_floor = false
	if on_floor:
		_air_time = 0.0
	else:
		_air_time += delta
	if absf(move_axis) > 0.01:
		_facing = -1 if move_axis < 0.0 else 1
	# 걷기 위상은 실제 이동 거리 기반: 경사에서도 속도가 유지되면 다리가 계속 움직인다.
	var travelled := previous_position.distance_to(position)
	if on_floor and travelled > 0.001 and absf(move_axis) > 0.01:
		_walk_phase += travelled * WALK_PHASE_PER_PX
	elif on_floor:
		_walk_phase = 0.0
	scale.x = _facing
	queue_redraw()


func _draw() -> void:
	var moving := on_floor and absf(velocity.x) > 1.0
	var leg_swing := 0.0
	var bob := 0.0
	if moving:
		leg_swing = sin(_walk_phase) * 6.0
		bob = -absf(sin(_walk_phase)) * 2.0   # 몸통 bob, 다리와 같은 위상
	elif is_airborne_pose():
		leg_swing = 3.0   # 낙하 자세
	draw_rect(Rect2(-17, -14 + bob * 0.3, 10, 24), PACK_COLOR)
	draw_line(Vector2(-5, 12), Vector2(-5 + leg_swing, 26), SUIT_DARK, 6.0)
	draw_line(Vector2(5, 12), Vector2(5 - leg_swing, 26), SUIT_DARK, 6.0)
	draw_rect(Rect2(-11, -12 + bob * 0.3, 22, 26), SUIT_COLOR)
	draw_line(Vector2(-11, -6 + bob * 0.3), Vector2(-16 - leg_swing * 0.5, 6), SUIT_COLOR, 5.0)
	draw_line(Vector2(11, -6 + bob * 0.3), Vector2(16 + leg_swing * 0.5, 6), SUIT_COLOR, 5.0)
	draw_circle(Vector2(0, -22 + bob * 0.3), 11.0, SUIT_COLOR)
	draw_circle(Vector2(4, -22 + bob * 0.3), 7.0, VISOR_COLOR)
	draw_circle(Vector2(6, -24 + bob * 0.3), 2.5, Color(0.6, 0.85, 1.0))
