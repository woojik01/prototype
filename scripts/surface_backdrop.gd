extends Control

## R14 원경·대기 레이어.
##
## 착륙한 행성의 지평선 뒤로 바이옴에 맞는 능선 세 층이 시차를 두고 흐르고,
## 그 위로 눈·재·먼지·포자·불티 같은 입자가 날린다.
## 화면 공간(CanvasLayer)에서 그리므로 카메라 회전과 무관하게 항상 수평을 유지한다.
##
## 값은 전부 행성 시드·바이옴에서 결정되므로 같은 행성은 같은 풍경을 보여 준다.

const TILE_WIDTH := 1180.0
const LAYER_PARALLAX := [0.055, 0.135, 0.26]
const LAYER_ALPHA := [0.62, 0.46, 0.34]
const LAYER_HEIGHT_SCALE := [1.0, 0.78, 0.56]

var data: PlanetData
var horizon_y := 490.0
var opacity := 1.0
var current_biome := ""

var _layers: Array = []
var _particles: Array = []
var _biome_ready := false
var _time := 0.0
var _fog_color := Color(0.4, 0.5, 0.6)
var _fog_strength := 0.3
var _scroll := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)


func setup(planet_data: PlanetData) -> void:
	data = planet_data
	_biome_ready = false
	_scroll = 0.0
	_layers.clear()
	_particles.clear()
	queue_redraw()


## 현재 서 있는 각도의 바이옴으로 배경을 다시 만든다.
## 바이옴이 바뀔 때만 만들기 때문에 매 프레임 비용은 시차 이동뿐이다.
func update_focus(angle: float, surface_radius: float, delta: float) -> void:
	_time += delta
	if data == null:
		return
	var biome_id := String(data.biome_at(angle).get("id", "regolith"))
	if not _biome_ready or biome_id != current_biome:
		current_biome = biome_id
		_biome_ready = true
		_build_layers(surface_radius)
	# 한 바퀴가 정확히 정수 타일이 되도록 각도를 정규화한다(이음매 없음).
	_scroll = fposmod(angle, TAU) / TAU
	_advance_particles(delta)
	queue_redraw()


func _build_layers(surface_radius: float) -> void:
	_layers.clear()
	var profile := SurfaceVisuals.profile(current_biome)
	var backdrop := String(profile["backdrop"])
	var layer_count := clampi(int(profile["ridge_layers"]), 2, 3)
	_fog_color = profile["fog"]
	_fog_strength = float(profile["fog_strength"])
	var seed_value: int = data.terrain_seed if data != null else 1
	var circumference := TAU * maxf(surface_radius, 1.0)
	for layer in layer_count:
		var raw := SurfaceVisuals.ridge_points(backdrop, seed_value, layer, 40)
		var parallax := float(LAYER_PARALLAX[clampi(layer, 0, LAYER_PARALLAX.size() - 1)])
		# 한 바퀴에 정확히 정수 타일만큼 흐르게 해, 각도가 0으로 돌아올 때 이음매가 없다.
		var laps := maxf(1.0, roundf(circumference * parallax / TILE_WIDTH))
		_layers.append({
			"points": _make_periodic(raw),
			"parallax": parallax,
			"lap_px": laps * TILE_WIDTH,
			"height": float(profile["ridge_height"]) * float(LAYER_HEIGHT_SCALE[clampi(layer, 0, LAYER_HEIGHT_SCALE.size() - 1)]),
			"alpha": float(LAYER_ALPHA[clampi(layer, 0, LAYER_ALPHA.size() - 1)]),
			"tint": _layer_tint(layer),
		})
	_build_particles(String(profile["ambient"]))


## 타일 이음매가 보이지 않도록 마지막 구간을 첫 점으로 되돌린다.
func _make_periodic(raw: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var count := raw.size()
	if count == 0:
		return out
	var first := raw[0]
	var last := raw[count - 1]
	var blend_start := int(float(count) * 0.82)
	for i in count:
		var value := raw[i]
		if i >= blend_start and count - blend_start > 0:
			var t := float(i - blend_start) / float(count - blend_start)
			value = lerpf(value, first, smoothstep(0.0, 1.0, t))
		out.append(value)
	# 마지막 점은 첫 점과 같게 두어 폴리곤이 끊기지 않는다.
	if out.size() > 0:
		out[out.size() - 1] = lerpf(last, first, 1.0)
	return out


func _layer_tint(layer: int) -> Color:
	var depth := 0.16 + 0.12 * float(layer)
	return _fog_color.darkened(0.34 + depth).lerp(_fog_color, 0.22)


func _build_particles(ambient: String) -> void:
	_particles.clear()
	var def := SurfaceVisuals.ambient_definition(ambient)
	var count := int(def["count"])
	var rng := RandomNumberGenerator.new()
	rng.seed = (data.terrain_seed if data != null else 1) * 491 + ambient.hash()
	var size_range: Array = def["size"]
	var fall_range: Array = def["fall"]
	var drift_range: Array = def["drift"]
	var alpha_range: Array = def["alpha"]
	for i in count:
		_particles.append({
			"x": rng.randf(),
			"y": rng.randf(),
			"size": rng.randf_range(float(size_range[0]), float(size_range[1])),
			"fall": rng.randf_range(float(fall_range[0]), float(fall_range[1])),
			"drift": rng.randf_range(float(drift_range[0]), float(drift_range[1])),
			"alpha": rng.randf_range(float(alpha_range[0]), float(alpha_range[1])),
			"phase": rng.randf() * TAU,
			"kind": ambient,
			"shape": String(def["shape"]),
		})


func _advance_particles(delta: float) -> void:
	var viewport := size
	if viewport.x <= 1.0 or viewport.y <= 1.0:
		viewport = Vector2(1280, 720)
	for particle in _particles:
		var x := float(particle["x"]) + float(particle["drift"]) * delta / viewport.x
		var y := float(particle["y"]) + float(particle["fall"]) * delta / viewport.y
		particle["x"] = fposmod(x, 1.0)
		particle["y"] = fposmod(y, 1.0)


func _draw() -> void:
	if data == null:
		return
	var viewport := size
	if viewport.x <= 1.0 or viewport.y <= 1.0:
		return
	var alpha_scale := clampf(opacity, 0.0, 1.0)
	_draw_haze(viewport, alpha_scale)
	_draw_ridges(viewport, alpha_scale)
	_draw_particles(viewport, alpha_scale)


## 지평선 근처 대기. 위로 갈수록 사라져 하늘과 이어진다.
func _draw_haze(viewport: Vector2, alpha_scale: float) -> void:
	var band := viewport.y * 0.46
	var top := clampf(horizon_y - band, 0.0, viewport.y)
	var steps := 6
	for i in steps:
		var t := float(i) / float(steps)
		var next := float(i + 1) / float(steps)
		var y0 := lerpf(top, horizon_y + 24.0, t)
		var y1 := lerpf(top, horizon_y + 24.0, next)
		var alpha := (1.0 - t) * (1.0 - t) * _fog_strength * 0.30 * alpha_scale
		if alpha <= 0.002:
			continue
		draw_rect(Rect2(0.0, y0, viewport.x, y1 - y0 + 1.0), Color(_fog_color, alpha))


func _draw_ridges(viewport: Vector2, alpha_scale: float) -> void:
	for layer in _layers:
		var points: PackedFloat32Array = layer["points"]
		if points.size() < 2:
			continue
		var lap_px: float = layer["lap_px"]
		var height_px: float = viewport.y * float(layer["height"])
		var alpha: float = float(layer["alpha"]) * alpha_scale
		var tint: Color = layer["tint"]
		var shift := -fposmod(_scroll * lap_px, TILE_WIDTH)
		var offset := shift
		while offset > 0.0:
			offset -= TILE_WIDTH
		while offset < -TILE_WIDTH:
			offset += TILE_WIDTH
		var tiles := int(ceil(viewport.x / TILE_WIDTH)) + 2
		for tile in tiles:
			var left := offset + float(tile) * TILE_WIDTH
			if left > viewport.x + 4.0:
				break
			_draw_ridge_tile(points, left, height_px, tint, alpha, viewport)
	# 지평선 아래를 대기색으로 눌러 지면과 자연스럽게 이어 붙인다.
	draw_rect(
		Rect2(0.0, horizon_y, viewport.x, maxf(viewport.y - horizon_y, 0.0)),
		Color(_fog_color.darkened(0.45), 0.18 * alpha_scale)
	)


func _draw_ridge_tile(points: PackedFloat32Array, left: float, height_px: float, tint: Color, alpha: float, viewport: Vector2) -> void:
	var count := points.size()
	var polygon := PackedVector2Array()
	polygon.resize(count + 2)
	for i in count:
		var x := left + TILE_WIDTH * float(i) / float(count - 1)
		var y := horizon_y + 10.0 - float(points[i]) * height_px
		polygon[i] = Vector2(x, y)
	polygon[count] = Vector2(left + TILE_WIDTH, horizon_y + 60.0)
	polygon[count + 1] = Vector2(left, horizon_y + 60.0)
	draw_colored_polygon(polygon, Color(tint, alpha))
	# 능선 상단 하이라이트. 바이옴 대기색이 지평선에 스며든다.
	var ridge_line := PackedVector2Array()
	ridge_line.resize(count)
	for i in count:
		var x := left + TILE_WIDTH * float(i) / float(count - 1)
		var y := horizon_y + 10.0 - float(points[i]) * height_px
		ridge_line[i] = Vector2(x, y)
	draw_polyline(ridge_line, Color(_fog_color.lightened(0.30), 0.22 * alpha), 1.4)


func _draw_particles(viewport: Vector2, alpha_scale: float) -> void:
	var vertex_color := _fog_color.lightened(0.45)
	for particle in _particles:
		var x := float(particle["x"]) * viewport.x
		var y := float(particle["y"]) * viewport.y
		if y > horizon_y + 40.0:
			continue
		var pulse := 0.6 + 0.4 * sin(_time * 1.7 + float(particle["phase"]))
		var alpha := float(particle["alpha"]) * pulse * alpha_scale
		if alpha <= 0.004:
			continue
		var size_value: float = particle["size"]
		match String(particle["shape"]):
			"spark":
				var color := Color(vertex_color.lightened(0.35), alpha)
				draw_line(Vector2(x - size_value, y), Vector2(x + size_value, y), color, 1.0)
				draw_line(Vector2(x, y - size_value), Vector2(x, y + size_value), color, 1.0)
			"veil":
				draw_circle(Vector2(x, y), size_value, Color(vertex_color, alpha * 0.5))
			_:
				draw_circle(Vector2(x, y), size_value, Color(vertex_color, alpha))
