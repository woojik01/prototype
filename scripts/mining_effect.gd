class_name MiningEffect
extends Node2D

var _particles: Array = []
var _rng := RandomNumberGenerator.new()


func burst(at: Vector2, color: Color, seed_value: int) -> void:
	_rng.seed = seed_value
	for i in 8:
		var direction := Vector2.from_angle(_rng.randf_range(0.0, TAU))
		var life := _rng.randf_range(0.28, 0.55)
		_particles.append({
			"kind": "burst",
			"position": at,
			"velocity": direction * _rng.randf_range(35.0, 95.0) + Vector2(0, -25),
			"life": life,
			"max_life": life,
			"color": color,
			"size": _rng.randf_range(2.0, 4.5),
		})


func collect(from: Vector2, to: Vector2, color: Color) -> void:
	_particles.append({
		"kind": "collect",
		"position": from,
		"start": from,
		"end": to,
		"t": 0.0,
		"color": color,
		"size": 5.0,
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
			if t >= 1.0:
				_particles.remove_at(i)
				continue
		else:
			particle["life"] = float(particle["life"]) - delta
			if float(particle["life"]) <= 0.0:
				_particles.remove_at(i)
				continue
			particle["position"] = Vector2(particle["position"]) + Vector2(particle["velocity"]) * delta
			particle["velocity"] = Vector2(particle["velocity"]) * exp(-2.5 * delta) + Vector2(0, 80.0) * delta
		_particles[i] = particle
	queue_redraw()


func _draw() -> void:
	for particle in _particles:
		var color: Color = particle["color"]
		var alpha := 1.0
		if String(particle["kind"]) == "burst":
			alpha = clampf(float(particle["life"]) / maxf(float(particle["max_life"]), 0.001), 0.0, 1.0)
		else:
			alpha = 1.0 - clampf(float(particle["t"]), 0.0, 1.0) * 0.35
		var at: Vector2 = particle["position"]
		var particle_size: float = particle["size"]
		draw_circle(at, particle_size, Color(color, alpha))
		draw_circle(at, particle_size * 0.45, Color(1, 1, 1, alpha * 0.65))
