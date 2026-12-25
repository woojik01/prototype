extends Control

var data: PlanetData
var scroll_x := 0.0
var horizon_y := 360.0
var atmosphere_strength := 0.0
var silhouette_strength := 0.0

var _far_samples := PackedFloat32Array()
var _near_samples := PackedFloat32Array()


func setup(planet_data: PlanetData) -> void:
	data = planet_data
	_far_samples.clear()
	_near_samples.clear()
	for i in Tuning.SAMPLE_COUNT:
		var angle := TAU * float(i) / float(Tuning.SAMPLE_COUNT)
		_far_samples.append(data.sample_height_at(angle + PI))
		_near_samples.append(data.sample_height_at(angle + PI * 0.65))
	queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if data == null:
		return
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return
	if atmosphere_strength > 0.001:
		var strips := 48
		for i in strips:
			var y := h * float(i) / float(strips)
			var distance := clampf((horizon_y - y) / maxf(h * 0.8, 1.0), 0.0, 1.0)
			var alpha := atmosphere_strength * pow(1.0 - distance, 2.0) * 0.42
			if alpha > 0.001:
				draw_rect(Rect2(0, y, w, h / strips + 1.0), Color(data.atmosphere_color, alpha))
	if silhouette_strength > 0.001:
		_draw_silhouette(w, h, _far_samples, 0.18, 24.0, 72.0, data.silhouette_color, silhouette_strength * 0.34)
		_draw_silhouette(w, h, _near_samples, 0.34, 52.0, 108.0, data.silhouette_color.darkened(0.12), silhouette_strength * 0.42)


func _draw_silhouette(w: float, h: float, samples: PackedFloat32Array, parallax: float, base_offset: float, amplitude: float, color: Color, alpha: float) -> void:
	if samples.is_empty() or alpha <= 0.001:
		return
	var points := PackedVector2Array()
	points.append(Vector2(0, h))
	var x := 0.0
	while x <= w + 32.0:
		var sample := _sample_cached(samples, (x + scroll_x * parallax) / maxf(data.map_width(), 1.0))
		var y := horizon_y + base_offset - (sample - 0.5) * amplitude
		points.append(Vector2(x, y))
		x += 32.0
	points.append(Vector2(w, h))
	draw_colored_polygon(points, Color(color, alpha))


func _sample_cached(samples: PackedFloat32Array, position: float) -> float:
	var count := samples.size()
	var t := fposmod(position, 1.0) * float(count)
	var i := int(t) % count
	var j := (i + 1) % count
	return lerpf(samples[i], samples[j], t - floor(t))
