class_name Planet
extends Node2D

enum LandingResult {
	SAFE,
	ROUGH,
	COLLISION,
	GAME_OVER,
}

# 착륙 판정 기준: 행성 표면을 향해 다가오는 접근 속도(px/s) 구간.
# 속도 튜닝은 이 상수들만 수정하면 된다.
const SAFE_MAX := 90.0
const ROUGH_MAX := 170.0
const COLLISION_MAX := 280.0

const RADIUS := 90.0
const GRAVITY_RADIUS := 420.0
const GRAVITY_STRENGTH := 60.0

const ROUGH_DAMAGE := 15.0
const COLLISION_DAMAGE := 45.0

var landed := false


func reset() -> void:
	landed = false
	queue_redraw()


func gravity_at(ship_position: Vector2) -> Vector2:
	var to_planet := position - ship_position
	var dist := to_planet.length()
	if dist > GRAVITY_RADIUS or dist <= 0.001:
		return Vector2.ZERO
	return to_planet.normalized() * GRAVITY_STRENGTH * (1.0 - dist / GRAVITY_RADIUS)


func approach_speed(ship_velocity: Vector2, ship_position: Vector2) -> float:
	var to_planet := position - ship_position
	if to_planet.length_squared() <= 0.0001:
		return 0.0
	return ship_velocity.dot(to_planet.normalized())


func judge(approach: float) -> LandingResult:
	if approach > COLLISION_MAX:
		return LandingResult.GAME_OVER
	if approach > ROUGH_MAX:
		return LandingResult.COLLISION
	if approach > SAFE_MAX:
		return LandingResult.ROUGH
	return LandingResult.SAFE


func _draw() -> void:
	draw_circle(Vector2.ZERO, RADIUS, Color(0.25, 0.45, 0.6))
	draw_circle(Vector2(-20, -15), RADIUS * 0.82, Color(0.3, 0.55, 0.45))
	var craters := [
		{"offset": Vector2(30, 20), "radius": 14.0},
		{"offset": Vector2(-35, 30), "radius": 9.0},
		{"offset": Vector2(10, -40), "radius": 11.0},
		{"offset": Vector2(45, -15), "radius": 7.0},
	]
	for c in craters:
		draw_circle(c.offset, c.radius, Color(0.22, 0.38, 0.32))
	draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 64, Color(0.5, 0.7, 0.85), 2.0)
