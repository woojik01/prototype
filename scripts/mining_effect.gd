class_name MiningEffect
extends Node2D

var _particles: Array = []
var _rng := RandomNumberGenerator.new()


func burst(at: Vector2, color: Color, seed_value: int, gravity_direction: Vector2 = Vector2.DOWN) -> void:
	_rng.seed = seed_value
	var gravity := gravity_direction.normalized() * 90.0 if gravity_direction.length_squared() > 0.001 else Vector2(0, 90)
	for i in 8:
		var direction := Vector2.from_angle(_rng.randf_range(0.0, TAU))
		var life := _rng.randf_range(0.28, 0.55)
		_particles.append({
			"kind": "burst",
			"position": at,
			"velocity": direction * _rng.randf_range(35.0, 95.0) + Vector2(0, -25),
			"gravity": gravity,
			"life": life,
			"max_life": life,
			"color": color,
			"size": _rng.randf_range(2.0, 4.5),
			"rotation": _rng.randf_range(0.0, TAU),
			"spin": _rng.randf_range(-8.0, 8.0),
		})


func collect(from: Vector2, to: Vector2, color: Color) -> void:
	_particles.append({
		"kind": "collect",
		"position": from,
		"start": from,
		"end": to,
		"t": 0.0,
		"color": color,
		"size": 4.5,
		"rotation": 0.0,
	})


func _process(delta: float) -> void:
	for i in range(_particles.size() - 1, -1, -1):
		var particle: Dictionary = _particles[i]
		if String(particle["kind"]) == "collect":
			particle["t"] = float(particle["t"]) + delta / 0.45
			var t := clampf(float(particle["t"]), 0.0, 1.0)
			var start: Vector2 = particle["start"]
			var end: Vector2 = particle["end"]
			particle["position"] = start.lerp(end, smoothstep(0.0, 1.0, t)) + Vector2(0, -sin(PI * t) * 24.0)
			particle["rotation"] = float(particle["rotation"]) + delta * 7.0
			if t >= 1.0:
				_particles.remove_at(i)
				continue
		else:
			particle["life"] = float(particle["life"]) - delta
			if float(particle["life"]) <= 0.0:
				_particles.remove_at(i)
				continue
			particle["position"] = Vector2(particle["position"]) + Vector2(particle["velocity"]) * delta
			particle["velocity"] = Vector2(particle["velocity"]) * exp(-2.5 * delta) + Vector2(particle["gravity"]) * delta
			particle["rotation"] = float(particle["rotation"]) + float(particle["spin"]) * delta
		_particles[i] = particle
	queue_redraw()


func _draw() -> void:
	for particle in _particles:
		var color: Color = particle["color"]
		var alpha := 1.0
		var kind := String(particle["kind"])
		if kind == "burst":
			alpha = clampf(float(particle["life"]) / maxf(float(particle["max_life"]), 0.001), 0.0, 1.0)
		else:
			alpha = 1.0 - clampf(float(particle["t"]), 0.0, 1.0) * 0.35
		var at: Vector2 = particle["position"]
		var particle_size: float = particle["size"]
		draw_set_transform(at, float(particle["rotation"]), Vector2.ONE)
		if kind == "burst":
			draw_colored_polygon(PackedVector2Array([
				Vector2(-particle_size, -particle_size * 0.45),
				Vector2(particle_size * 0.75, -particle_size * 0.65),
				Vector2(particle_size, particle_size * 0.45),
				Vector2(-particle_size * 0.65, particle_size * 0.65),
			]), Color(color, alpha))
			draw_line(Vector2(-particle_size * 0.5, 0), Vector2(particle_size * 0.55, 0), Color(1, 1, 1, alpha * 0.38), 1.0)
		else:
			draw_colored_polygon(PackedVector2Array([
				Vector2(0, -particle_size), Vector2(particle_size * 0.75, 0),
				Vector2(0, particle_size), Vector2(-particle_size * 0.75, 0),
			]), Color(color, alpha))
			draw_circle(Vector2(-1, -1), particle_size * 0.28, Color(1, 1, 1, alpha * 0.48))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
