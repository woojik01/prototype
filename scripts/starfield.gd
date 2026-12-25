extends Control

const TILE := Vector2(1600, 900)
const LAYER_SPECS := [
	{"count": 150, "parallax": 0.08, "min_size": 0.5, "max_size": 1.1, "alpha": 0.45},
	{"count": 70, "parallax": 0.2, "min_size": 0.8, "max_size": 1.6, "alpha": 0.7},
	{"count": 35, "parallax": 0.45, "min_size": 1.2, "max_size": 2.4, "alpha": 1.0},
]

var focus := Vector2.ZERO

var _layers: Array = []
var _nebulae: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240917
	_layers.clear()
	for spec in LAYER_SPECS:
		var stars: Array = []
		for i in spec.count:
			stars.append({
				"pos": Vector2(rng.randf() * TILE.x, rng.randf() * TILE.y),
				"radius": rng.randf_range(spec.min_size, spec.max_size),
				"alpha": rng.randf_range(spec.alpha * 0.5, spec.alpha),
			})
		_layers.append({"parallax": spec.parallax, "stars": stars})
	var nebula_colors := [
		Color(0.35, 0.25, 0.6), Color(0.2, 0.35, 0.6), Color(0.5, 0.25, 0.45),
		Color(0.25, 0.45, 0.55), Color(0.4, 0.3, 0.65),
	]
	_nebulae.clear()
	for i in 5:
		_nebulae.append({
			"pos": Vector2(rng.randf() * TILE.x, rng.randf() * TILE.y),
			"radius": rng.randf_range(220.0, 420.0),
			"color": nebula_colors[i],
		})


func _process(_delta: float) -> void:
	queue_redraw()


func _wrap(v: Vector2) -> Vector2:
	return Vector2(fposmod(v.x, TILE.x), fposmod(v.y, TILE.y))


func _draw() -> void:
	var vp := size
	for n in _nebulae:
		var np := _wrap(n.pos - focus * 0.04)
		for ox in [-TILE.x, 0.0, TILE.x]:
			for oy in [-TILE.y, 0.0, TILE.y]:
				var p: Vector2 = np + Vector2(ox, oy)
				if p.x < -n.radius or p.y < -n.radius or p.x > vp.x + n.radius or p.y > vp.y + n.radius:
					continue
				for ring in 8:
					var rr: float = n.radius * (1.0 - ring * 0.11)
					draw_circle(p, rr, Color(n.color, 0.022))
	for layer in _layers:
		var parallax: float = layer.parallax
		for s in layer.stars:
			var sp := _wrap(s.pos - focus * parallax)
			for ox in [-TILE.x, 0.0, TILE.x]:
				for oy in [-TILE.y, 0.0, TILE.y]:
					var p: Vector2 = sp + Vector2(ox, oy)
					if p.x >= -4.0 and p.y >= -4.0 and p.x <= vp.x + 4.0 and p.y <= vp.y + 4.0:
						draw_circle(p, s.radius, Color(1, 1, 1, s.alpha))
