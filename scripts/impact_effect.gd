extends Node2D

var _particles: Array = []
var _t := 0.0
var _duration := 1.2
var _color := Color(0.8, 0.8, 0.7)


func setup(effect_color: Color, count: int, speed: float, seed_value: int) -> void:
	_color = effect_color
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_particles.clear()
	for i in count:
		var dir := Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
		_particles.append({
			"vel": dir * rng.randf_range(speed * 0.4, speed),
			"offset": Vector2.ZERO,
			"size": rng.randf_range(2.0, 5.0),
		})


func _process(delta: float) -> void:
	_t += delta
	for p in _particles:
		p["offset"] = p.offset + p.vel * delta
		p["vel"] = p.vel * 0.96
	queue_redraw()
	if _t >= _duration:
		queue_free()


func _draw() -> void:
	var alpha := clampf(1.0 - _t / _duration, 0.0, 1.0)
	for p in _particles:
		draw_circle(p.offset, p.size * alpha + 0.5, Color(_color, alpha * 0.8))
	draw_arc(Vector2.ZERO, _t * 120.0, 0.0, TAU, 32, Color(_color, alpha * 0.5), 3.0)
