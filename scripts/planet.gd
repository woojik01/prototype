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

const GRAVITY_STRENGTH := 60.0

const ROUGH_DAMAGE := 15.0
const COLLISION_DAMAGE := 45.0

var data: PlanetData
var landed := false

var _patterns: Array = []
var _craters: Array = []


func setup(planet_data: PlanetData) -> void:
	data = planet_data
	position = planet_data.space_position
	var rng := RandomNumberGenerator.new()
	rng.seed = planet_data.terrain_seed
	_patterns.clear()
	for i in 9:
		var angle := rng.randf() * TAU
		var dist := rng.randf() * data.radius * 0.62
		_patterns.append({
			"pos": Vector2(cos(angle), sin(angle)) * dist,
			"radius": rng.randf_range(data.radius * 0.12, data.radius * 0.3),
			"alpha": rng.randf_range(0.35, 0.7),
		})
	queue_redraw()


func reset() -> void:
	landed = false
	_craters.clear()
	queue_redraw()


func gravity_radius() -> float:
	if data == null:
		return 300.0
	return data.radius * 4.0


func gravity_at(ship_position: Vector2) -> Vector2:
	if data == null:
		return Vector2.ZERO
	var to_planet := position - ship_position
	var dist := to_planet.length()
	if dist > gravity_radius() or dist <= 0.001:
		return Vector2.ZERO
	var strength := GRAVITY_STRENGTH * data.gravity_scale
	return to_planet.normalized() * strength * (1.0 - dist / gravity_radius())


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


func add_crater(local_pos: Vector2) -> void:
	_craters.append(local_pos)
	queue_redraw()


func crater_count() -> int:
	return _craters.size()


func _draw() -> void:
	if data == null:
		return
	var r := data.radius
	draw_circle(Vector2.ZERO, r * 1.35, Color(data.atmosphere_color, 0.08))
	draw_circle(Vector2.ZERO, r * 1.18, Color(data.atmosphere_color, 0.18))
	draw_circle(Vector2.ZERO, r, data.surface_color)
	for p in _patterns:
		draw_circle(p.pos, p.radius, Color(data.surface_color2, p.alpha))
	for c in _craters:
		draw_circle(c, maxf(r * 0.12, 6.0), Color(0.1, 0.08, 0.06, 0.55))
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 64, data.atmosphere_color.lightened(0.2), 2.0)
