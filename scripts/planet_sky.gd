extends Control

var sky_top := Color(0.1, 0.2, 0.3)
var sky_bottom := Color(0.4, 0.6, 0.7)
var scroll_x := 0.0

var _stars: Array = []


func setup(data: PlanetData) -> void:
	sky_top = data.sky_top_color
	sky_bottom = data.sky_bottom_color
	var rng := RandomNumberGenerator.new()
	rng.seed = data.terrain_seed + 777
	_stars.clear()
	for i in 70:
		_stars.append({
			"pos": Vector2(rng.randf() * 1600.0, rng.randf() * 420.0),
			"size": rng.randf_range(0.6, 1.8),
			"alpha": rng.randf_range(0.3, 0.9),
		})
	queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var strips := 48
	for i in strips:
		var t := (float(i) + 0.5) / strips
		var c := sky_top.lerp(sky_bottom, t)
		draw_rect(Rect2(0, h * float(i) / strips, w, h / strips + 1.0), c)
	for s in _stars:
		var sx := fposmod(s.pos.x - scroll_x * 0.03, 1600.0)
		for copy in [sx, sx - 1600.0]:
			if copy >= -4.0 and copy <= w + 4.0:
				draw_circle(Vector2(copy, s.pos.y), s.size, Color(1, 1, 1, s.alpha))
	_draw_mountain_layer(w, h, 0.25, h * 0.58, 90.0, 0.0045, sky_bottom.darkened(0.45), 1.7)
	_draw_mountain_layer(w, h, 0.45, h * 0.68, 130.0, 0.007, sky_bottom.darkened(0.65), 4.2)


func _draw_mountain_layer(w: float, h: float, parallax: float, base_y: float, amp: float, freq: float, color: Color, phase: float) -> void:
	var points := PackedVector2Array()
	points.append(Vector2(0, h))
	var x := 0.0
	while x <= w + 32.0:
		var wx := x + scroll_x * parallax
		var y := base_y - (sin(wx * freq + phase) * 0.5 + 0.5) * amp - sin(wx * freq * 2.7 + phase) * amp * 0.25
		points.append(Vector2(x, y))
		x += 32.0
	points.append(Vector2(w, h))
	draw_colored_polygon(points, color)
