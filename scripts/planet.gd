class_name Planet
extends Node2D

## 우주에서 보이는 행성 축소판.
## 행성 데이터(높이 샘플, 특징)로 외곽선이 울퉁불퉁한 폴리곤을 미리 계산해 두고,
## 카메라 거리에 따라 LOD로 표면 디테일을 단계적으로 보여준다.

enum LandingResult {
	SAFE,
	ROUGH,
	COLLISION,
	GAME_OVER,
}

var data: PlanetData
var landed := false

var _outline := PackedVector2Array()
var _outline_closed := PackedVector2Array()
var _inner := PackedVector2Array()
var _blots: Array = []
var _craters: Array = []
var _lod := -1


func setup(planet_data: PlanetData) -> void:
	data = planet_data
	position = planet_data.space_position
	_build_outline()
	_build_blots()
	_craters.clear()
	_lod = -1
	queue_redraw()


func reset() -> void:
	landed = false
	_craters.clear()
	_lod = -1
	queue_redraw()


## 착륙 판정과 렌더링이 모두 쓰는 실제 표면 반지름 (높이 샘플 반영).
func surface_radius_at(angle: float) -> float:
	if data == null:
		return 100.0
	return data.radius * (1.0 + (data.sample_height_at(angle) - 0.5) * 0.14)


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
	var strength := Tuning.GRAVITY_STRENGTH * data.gravity_scale
	return to_planet.normalized() * strength * (1.0 - dist / gravity_radius())


## 대기권(반지름 1.8배 안쪽)에서 가까울수록 강해지는 약한 저항.
## velocity *= exp(-k * delta) 형태라 추진으로 충분히 이길 수 있다.
func apply_atmosphere_drag(ship: Ship, delta: float) -> void:
	if data == null or ship == null:
		return
	var dist := position.distance_to(ship.position)
	var edge := data.radius * Tuning.ATMOSPHERE_HEIGHT_FACTOR
	if dist >= edge or dist <= data.radius * 0.5:
		return
	var t := clampf(1.0 - (dist - data.radius) / (edge - data.radius), 0.0, 1.0)
	var k := Tuning.MAX_DRAG_K * t
	ship.velocity *= exp(-k * delta)


func approach_speed(ship_velocity: Vector2, ship_position: Vector2) -> float:
	var to_planet := position - ship_position
	if to_planet.length_squared() <= 0.0001:
		return 0.0
	return ship_velocity.dot(to_planet.normalized())


## 접선 속도는 판정에 넣지 않는다. radial closing speed만 본다.
func judge(approach: float) -> LandingResult:
	if approach > Tuning.COLLISION_MAX:
		return LandingResult.GAME_OVER
	if approach > Tuning.ROUGH_MAX:
		return LandingResult.COLLISION
	if approach > Tuning.SAFE_MAX:
		return LandingResult.ROUGH
	return LandingResult.SAFE


## 구간 안에서 선형 보간한 손상 (반올림). 안전 착륙은 0.
func landing_damage(approach: float) -> float:
	var dmg := 0.0
	if approach > Tuning.SAFE_MAX and approach <= Tuning.ROUGH_MAX:
		var t := (approach - Tuning.SAFE_MAX) / (Tuning.ROUGH_MAX - Tuning.SAFE_MAX)
		dmg = lerpf(Tuning.ROUGH_DAMAGE_MIN, Tuning.ROUGH_DAMAGE_MAX, t)
	elif approach > Tuning.ROUGH_MAX and approach <= Tuning.COLLISION_MAX:
		var t := (approach - Tuning.ROUGH_MAX) / (Tuning.COLLISION_MAX - Tuning.ROUGH_MAX)
		dmg = lerpf(Tuning.COLLISION_DAMAGE_MIN, Tuning.COLLISION_DAMAGE_MAX, t)
	return roundf(dmg)


func add_crater(local_pos: Vector2) -> void:
	_craters.append(local_pos)
	_lod = -1  # LOD 재계산해 다시 그린다
	queue_redraw()


func crater_count() -> int:
	return _craters.size()


func _build_outline() -> void:
	_outline = PackedVector2Array()
	var seg := 96
	for i in seg:
		var a := TAU * float(i) / float(seg)
		_outline.append(Vector2.from_angle(a) * surface_radius_at(a))
	_outline_closed = _outline.duplicate()
	_outline_closed.append(_outline[0])
	_inner = PackedVector2Array()
	for p in _outline:
		_inner.append(p * 0.82)


func _build_blots() -> void:
	_blots.clear()
	if data == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = data.terrain_seed + 5
	for i in 10:
		var a := rng.randf() * TAU
		var depth := rng.randf() * data.radius * 0.62
		_blots.append({
			"pos": Vector2.from_angle(a) * depth,
			"radius": rng.randf_range(data.radius * 0.12, data.radius * 0.3),
			"alpha": rng.randf_range(0.35, 0.7),
		})


func _process(_delta: float) -> void:
	var level := _compute_lod()
	if level != _lod:
		_lod = level
		queue_redraw()


## 0: 멀리(외곽선+기본색+글로우), 1: 중간(얼룩+큰 크레이터), 2: 가까이(지형 굴곡+특징+결정).
func _compute_lod() -> int:
	var cam := get_viewport().get_camera_2d()
	if cam == null or data == null:
		return 0
	var rel := cam.position.distance_to(global_position) / maxf(data.radius, 1.0)
	if rel > 8.0:
		return 0
	if rel > 3.5:
		return 1
	return 2


func _draw() -> void:
	if data == null:
		return
	var r := data.radius
	# 대기 글로우와 기본색은 항상 표시.
	draw_circle(Vector2.ZERO, r * 1.35, Color(data.atmosphere_color, 0.08))
	draw_circle(Vector2.ZERO, r * 1.18, Color(data.atmosphere_color, 0.18))
	draw_colored_polygon(_outline, data.surface_color)
	if _lod >= 1:
		for b in _blots:
			draw_circle(b["pos"], b["radius"], Color(data.surface_color2, b["alpha"]))
		for f in data.features:
			if f["kind"] == PlanetData.FEATURE_CRATER and f["size"] >= 1.5:
				_draw_feature(f, 0.8)
		for c in _craters:
			draw_circle(c, maxf(r * 0.12, 6.0), Color(0.1, 0.08, 0.06, 0.55))
	if _lod >= 2:
		draw_colored_polygon(_inner, data.surface_color.darkened(0.12))
		for f in data.features:
			_draw_feature(f, 1.0)
	draw_polyline(_outline_closed, data.atmosphere_color.lightened(0.2), 2.0)


## 축소판 위 특징 실루엣. 각도 위치는 상세 맵과 동일한 데이터에서 온다.
func _draw_feature(f: Dictionary, intensity: float) -> void:
	var a: float = f["angle"]
	var s: float = f["size"]
	var dir := Vector2.from_angle(a)
	var base := dir * surface_radius_at(a)
	draw_set_transform(base, a, Vector2.ONE)
	var accent := Color(data.accent_color, intensity)
	var dark := Color(data.surface_color.darkened(0.55), intensity)
	match f["kind"]:
		PlanetData.FEATURE_CRATER:
			var cr := 3.0 + s * 3.0
			draw_circle(Vector2.ZERO, cr, Color(0.08, 0.06, 0.05, 0.5 * intensity))
			draw_arc(Vector2.ZERO, cr, -PI * 0.2, PI * 1.2, 12, Color(data.surface_color2, intensity), 1.5)
		PlanetData.FEATURE_CRYSTAL:
			draw_colored_polygon(PackedVector2Array([
				Vector2(0, -2.0 * s), Vector2(7.0 * s, 0), Vector2(0, 2.0 * s),
			]), accent)
			draw_colored_polygon(PackedVector2Array([
				Vector2(0, -1.0 * s), Vector2(4.5 * s, 0), Vector2(0, 1.0 * s),
			]), Color(1.0, 1.0, 1.0, 0.7 * intensity))
		PlanetData.FEATURE_ICE_SPIRE:
			draw_colored_polygon(PackedVector2Array([
				Vector2(0, -2.5 * s), Vector2(9.0 * s, 0), Vector2(0, 2.5 * s),
			]), accent)
			draw_colored_polygon(PackedVector2Array([
				Vector2(0, -1.2 * s), Vector2(5.5 * s, 0), Vector2(0, 1.2 * s),
			]), Color(1.0, 1.0, 1.0, 0.6 * intensity))
		PlanetData.FEATURE_ROCK:
			draw_circle(Vector2(2.0 * s, 0), 3.5 * s, dark)
		PlanetData.FEATURE_VENT:
			draw_circle(Vector2.ZERO, 3.0 * s, dark)
			draw_circle(Vector2.ZERO, 1.4 * s, Color(0.9, 0.4, 0.2, 0.8 * intensity))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
