class_name Planet
extends Node2D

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
var _blots: Array = []
var _lod := -1


func setup(planet_data: PlanetData) -> void:
	data = planet_data
	position = planet_data.space_position
	scale = Vector2.ONE
	rotation = 0.0
	_build_outline()
	_build_blots()
	_lod = -1
	queue_redraw()


func reset() -> void:
	landed = false
	scale = Vector2.ONE
	rotation = 0.0
	if data != null:
		_build_outline()
		_build_blots()
	_lod = -1
	queue_redraw()


func surface_radius_at(angle: float) -> float:
	if data == null:
		return 100.0
	var variation := (data.sample_height_at(angle) - 0.5) * 2.0 * Tuning.SPACE_HEIGHT_AMPLITUDE
	return maxf(data.radius * 0.55, data.radius + variation)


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


func judge(approach: float) -> LandingResult:
	if approach > Tuning.COLLISION_MAX:
		return LandingResult.GAME_OVER
	if approach > Tuning.ROUGH_MAX:
		return LandingResult.COLLISION
	if approach > Tuning.SAFE_MAX:
		return LandingResult.ROUGH
	return LandingResult.SAFE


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
	if data == null:
		return
	data.add_crater(local_pos.angle())
	_build_outline()
	_build_blots()
	_lod = -1
	queue_redraw()


func crater_count() -> int:
	if data == null:
		return 0
	return data.craters.size()


func _build_outline() -> void:
	_outline = PackedVector2Array()
	var segments := 128
	for i in segments:
		var angle := TAU * float(i) / float(segments)
		_outline.append(Vector2.from_angle(angle) * surface_radius_at(angle))
	_outline_closed = _outline.duplicate()
	_outline_closed.append(_outline[0])


func _build_blots() -> void:
	_blots.clear()
	if data == null:
		return
	for blot in data.blots:
		var angle: float = blot["angle"]
		var blot_size: float = blot["size"]
		var aspect: float = blot.get("aspect", 1.8)
		var direction := Vector2.from_angle(angle)
		var tangent := Vector2.from_angle(angle + PI * 0.5)
		var tangent_radius := maxf(3.0, data.radius * blot_size * aspect)
		var radial_radius := maxf(2.0, data.radius * blot_size * 0.45)
		var center := direction * maxf(surface_radius_at(angle) - radial_radius - 1.0, data.radius * 0.25)
		var polygon := PackedVector2Array()
		for i in 24:
			var a := TAU * float(i) / 24.0
			polygon.append(center + tangent * cos(a) * tangent_radius + direction * sin(a) * radial_radius)
		var clipped: Array = Geometry2D.clip_polygons(polygon, _outline)
		if clipped.is_empty():
			continue
		_blots.append({
			"polygons": clipped,
			"color": blot.get("color", data.surface_spot_color),
			"alpha": float(blot.get("alpha", 0.6)),
		})


func _process(_delta: float) -> void:
	var level := _compute_lod()
	if level != _lod:
		_lod = level
		queue_redraw()


func _compute_lod() -> int:
	var cam := get_viewport().get_camera_2d()
	if cam == null or data == null:
		return 0
	var effective_radius := data.radius * maxf(scale.x, 1.0)
	var rel := cam.position.distance_to(global_position) / maxf(effective_radius, 1.0)
	if rel > 8.0:
		return 0
	if rel > 3.5:
		return 1
	return 2


func _draw() -> void:
	if data == null:
		return
	var r := data.radius
	draw_circle(Vector2.ZERO, r * 1.35, Color(data.atmosphere_color, 0.08))
	draw_circle(Vector2.ZERO, r * 1.18, Color(data.atmosphere_color, 0.18))
	draw_colored_polygon(_outline, data.surface_color)
	if _lod >= 1:
		for blot in _blots:
			for polygon in blot["polygons"]:
				draw_colored_polygon(polygon, Color(blot["color"], blot["alpha"]))
		for landmark in data.landmarks:
			_draw_landmark(landmark)
	if _lod >= 2:
		for feature in data.features:
			_draw_feature(feature)
	draw_polyline(_outline_closed, data.atmosphere_color.lightened(0.2), 2.0)


func _draw_landmark(landmark: Dictionary) -> void:
	var angle: float = landmark["angle"]
	var landmark_size: float = landmark["size"]
	var landmark_kind: String = landmark["kind"]
	var direction := Vector2.from_angle(angle)
	var base := direction * surface_radius_at(angle)
	draw_set_transform(base, angle, Vector2.ONE)
	var dark := data.surface_color.darkened(0.38)
	var light := data.surface_color2
	match landmark_kind:
		"ice_cliff":
			draw_colored_polygon(PackedVector2Array([
				Vector2(-5, -13 * landmark_size), Vector2(12 * landmark_size, -9 * landmark_size),
				Vector2(21 * landmark_size, 0), Vector2(12 * landmark_size, 9 * landmark_size),
				Vector2(-5, 13 * landmark_size),
			]), data.surface_color.darkened(0.16))
			draw_polyline(PackedVector2Array([
				Vector2(-4, -12 * landmark_size), Vector2(12 * landmark_size, -8 * landmark_size),
				Vector2(20 * landmark_size, 0),
			]), light, 1.5)
		"ice_cluster":
			for offset in [-9.0, 0.0, 9.0]:
				var tangent: float = offset * landmark_size
				var height: float = (18.0 + absf(offset) * 0.8) * landmark_size
				draw_colored_polygon(PackedVector2Array([
					Vector2(-2, tangent - 4), Vector2(height, tangent), Vector2(-2, tangent + 4),
				]), data.accent_color)
		"frozen_crater", "crater_rim":
			draw_set_transform(base - direction * 3.0, angle + PI * 0.5, Vector2(1.0, 0.45))
			draw_circle(Vector2.ZERO, 10.0 * landmark_size, Color(dark, 0.42))
			draw_arc(Vector2.ZERO, 10.0 * landmark_size, PI, TAU, 20, Color(light, 0.75), 1.5)
		"vent":
			draw_circle(Vector2(2, 0), 3.5 * landmark_size, dark)
			draw_line(Vector2(4, 0), Vector2(15 * landmark_size, 0), Color(data.atmosphere_color, 0.8), 2.0)
			draw_circle(Vector2(15 * landmark_size, 0), 2.0 * landmark_size, Color(light, 0.8))
		"crystal_forest":
			for offset in [-7.0, 0.0, 7.0]:
				var tangent: float = offset * landmark_size
				draw_colored_polygon(PackedVector2Array([
					Vector2(-2, tangent - 3), Vector2(13 * landmark_size, tangent), Vector2(-2, tangent + 3),
				]), data.accent_color)
		"gas_pool":
			draw_set_transform(base - direction * 4.0, angle + PI * 0.5, Vector2(1.0, 0.4))
			draw_circle(Vector2.ZERO, 11.0 * landmark_size, Color(data.surface_spot_color, 0.55))
			draw_arc(Vector2.ZERO, 11.0 * landmark_size, PI, TAU, 20, Color(light, 0.65), 1.5)
		"rock_spire":
			draw_colored_polygon(PackedVector2Array([
				Vector2(-5, -9 * landmark_size), Vector2(8 * landmark_size, -5 * landmark_size),
				Vector2(22 * landmark_size, 0), Vector2(8 * landmark_size, 6 * landmark_size),
				Vector2(-5, 9 * landmark_size),
			]), dark)
		"lava_fissure":
			draw_polyline(PackedVector2Array([
				Vector2(-3, -10 * landmark_size), Vector2(3, -4 * landmark_size),
				Vector2(-1, 2 * landmark_size), Vector2(4, 10 * landmark_size),
			]), Color(data.accent_color, 0.9), 2.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_feature(feature: Dictionary) -> void:
	var angle: float = feature["angle"]
	var feature_size: float = feature["size"]
	var feature_kind: String = feature["kind"]
	var direction := Vector2.from_angle(angle)
	var base := direction * surface_radius_at(angle)
	draw_set_transform(base, angle, Vector2.ONE)
	var dark := data.surface_color.darkened(0.42)
	match feature_kind:
		PlanetData.FEATURE_CRYSTAL:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-1, -3 * feature_size), Vector2(8 * feature_size, 0), Vector2(-1, 3 * feature_size),
			]), Color(data.accent_color, 0.75))
		PlanetData.FEATURE_ROCK:
			draw_circle(Vector2(1, 0), 3.0 * feature_size, Color(dark, 0.75))
		PlanetData.FEATURE_VENT:
			draw_circle(Vector2.ZERO, 2.5 * feature_size, Color(dark, 0.8))
			draw_circle(Vector2(3 * feature_size, 0), 1.3 * feature_size, Color(data.atmosphere_color, 0.75))
		PlanetData.FEATURE_CRATER:
			draw_arc(Vector2.ZERO, 5.0 * feature_size, PI, TAU, 12, Color(data.surface_color2, 0.55), 1.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
