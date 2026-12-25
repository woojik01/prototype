extends Node2D

const STAR_COUNT := 180
const WORLD := Vector2(2560, 1440)
const PARALLAX := 0.25

var focus := Vector2.ZERO

var _stars: Array = []


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240917
	for i in STAR_COUNT:
		_stars.append({
			"pos": Vector2(rng.randf() * WORLD.x, rng.randf() * WORLD.y),
			"radius": rng.randf_range(0.6, 2.0),
			"alpha": rng.randf_range(0.25, 1.0),
		})


func _process(_delta: float) -> void:
	queue_redraw()


func _wrap(v: Vector2) -> Vector2:
	return Vector2(fposmod(v.x, WORLD.x), fposmod(v.y, WORLD.y))


func _draw() -> void:
	var vp := get_viewport_rect().size
	var offset := _wrap(-focus * PARALLAX)
	for s in _stars:
		var base: Vector2 = _wrap(s.pos + offset)
		for ox in [-WORLD.x, 0.0, WORLD.x]:
			for oy in [-WORLD.y, 0.0, WORLD.y]:
				var p: Vector2 = base + Vector2(ox, oy)
				if p.x >= -4.0 and p.y >= -4.0 and p.x <= vp.x + 4.0 and p.y <= vp.y + 4.0:
					draw_circle(p, s.radius, Color(1, 1, 1, s.alpha))
