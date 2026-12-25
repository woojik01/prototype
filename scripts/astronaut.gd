class_name Astronaut
extends Node2D

const SPEED := 150.0
const JUMP_VELOCITY := -340.0
const FOOT_OFFSET := 26.0
const EDGE_MARGIN := 20.0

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

var _walk_time := 0.0
var _facing := 1


func request_jump() -> void:
	jump_requested = true


func flip_facing(direction: int) -> void:
	_facing = direction
	scale.x = _facing


func _physics_process(delta: float) -> void:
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
	position += velocity * delta
	position.x = clampf(position.x, min_x + EDGE_MARGIN, max_x - EDGE_MARGIN)
	var ground_y := 520.0
	if ground_query.is_valid():
		ground_y = ground_query.call(position.x)
	if position.y + FOOT_OFFSET >= ground_y:
		position.y = ground_y - FOOT_OFFSET
		velocity.y = 0.0
		on_floor = true
	else:
		on_floor = false
	if absf(move_axis) > 0.01:
		if move_axis < 0.0:
			_facing = -1
		elif move_axis > 0.0:
			_facing = 1
	var walking := on_floor and absf(move_axis) > 0.01
	if walking:
		_walk_time += delta * absf(move_axis)
	else:
		_walk_time = 0.0
	scale.x = _facing
	queue_redraw()


func _draw() -> void:
	var walking := on_floor and absf(move_axis) > 0.01
	var sway := sin(_walk_time * 12.0) * 2.0 if walking else 0.0
	var leg_swing := sin(_walk_time * 12.0) * 6.0 if walking else 0.0
	draw_rect(Rect2(-17, -14 + sway * 0.3, 10, 24), PACK_COLOR)
	draw_line(Vector2(-5, 12), Vector2(-5 + leg_swing, 26), SUIT_DARK, 6.0)
	draw_line(Vector2(5, 12), Vector2(5 - leg_swing, 26), SUIT_DARK, 6.0)
	draw_rect(Rect2(-11, -12 + sway * 0.3, 22, 26), SUIT_COLOR)
	draw_line(Vector2(-11, -6 + sway * 0.3), Vector2(-16 - leg_swing * 0.5, 6), SUIT_COLOR, 5.0)
	draw_line(Vector2(11, -6 + sway * 0.3), Vector2(16 + leg_swing * 0.5, 6), SUIT_COLOR, 5.0)
	draw_circle(Vector2(0, -22 + sway * 0.3), 11.0, SUIT_COLOR)
	draw_circle(Vector2(4, -22 + sway * 0.3), 7.0, VISOR_COLOR)
	draw_circle(Vector2(6, -24 + sway * 0.3), 2.5, Color(0.6, 0.85, 1.0))
