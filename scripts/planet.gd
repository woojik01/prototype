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
var render_zoom := 1.0
var landmark_scale := 1.0

var _lod := -1
var _state_node: Node = null


func setup(planet_data: PlanetData) -> void:
	data = planet_data
	position = planet_data.space_position
	scale = Vector2.ONE
	rotation = 0.0
	# R10: 표면 데이터는 가까이 볼 때 만든다. 여기서 만들면 셀 진입이 느려진다.
	render_zoom = 1.0
	landmark_scale = 1.0
	_lod = -1
	queue_redraw()


func reset() -> void:
	landed = false
	scale = Vector2.ONE
	rotation = 0.0
	render_zoom = 1.0
	landmark_scale = 1.0
	_lod = -1
	queue_redraw()


func surface_radius_at(angle: float) -> float:
	if data == null:
		return 100.0
	var variation := data.height_at(angle) * data.radius / maxf(data.surface_radius, 1.0)
	return maxf(data.radius * 0.9, data.radius + variation)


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
	var relative_velocity := ship_velocity - (data.velocity if data != null else Vector2.ZERO)
	return relative_velocity.dot(to_planet.normalized())


func advance_comet(delta: float) -> Vector2:
	if data == null or data.body_type != "comet":
		return Vector2.ZERO
	var motion := data.advance_comet(delta)
	position = data.space_position
	return motion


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


func _process(_delta: float) -> void:
	var level := _compute_lod()
	if level != _lod:
		_lod = level
		queue_redraw()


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
	var inverse_zoom := 1.0 / maxf(render_zoom, 0.001)
	if data.body_type == "comet":
		_draw_comet_tail(r)
	draw_circle(Vector2.ZERO, r, data.surface_color)
	# 먼 거리에서는 원과 대기만 그린다. 표면 디테일은 가까이 왔을 때(LOD 1+) 만든다.
	if _lod >= 1:
		data.ensure_surface()
		_draw_biome_bands(r)
		_draw_space_surface(r)
		for landmark in data.landmarks:
			_draw_landmark(landmark)
		_draw_site_beacons(r)
		_draw_terminator(r)
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 128, Color(data.surface_color.darkened(0.42), 0.72), 4.0 * inverse_zoom)
	draw_arc(Vector2.ZERO, r - 1.5 * inverse_zoom, 0.0, TAU, 128, Color(data.surface_color2, 0.72), 1.6 * inverse_zoom)
	# M8.2: 두꺼운 대기권 링 두 개가 행성 바깥에 "겹친 원"처럼 보이던 것을
	# 얇은 단일 헤일로로 정리한다.
	draw_arc(Vector2.ZERO, r * 1.03, 0.0, TAU, 128, Color(data.atmosphere_color, 0.10), 5.0 * inverse_zoom)
	draw_arc(Vector2.ZERO, r * 1.045, 0.0, TAU, 128, Color(data.atmosphere_color, 0.30), 1.2 * inverse_zoom)


func _draw_comet_tail(r: float) -> void:
	var tail_direction := data.space_position.normalized()
	if tail_direction.length_squared() < 0.001:
		tail_direction = Vector2.RIGHT
	var side := Vector2(-tail_direction.y, tail_direction.x)
	draw_colored_polygon(PackedVector2Array([
		-tail_direction * r * 0.35 + side * r * 0.42,
		tail_direction * r * 4.2,
		-tail_direction * r * 0.35 - side * r * 0.42,
	]), Color(data.surface_color2, 0.10))
	draw_line(-tail_direction * r * 0.2, tail_direction * r * 3.4, Color(data.surface_color2, 0.20), 3.0)


## 얼음 아래 신호의 궤도 표현. 보라색은 미지 현상 예약색이라 여기에만 쓴다.
## 크기는 행성 반지름에 비례해 확대·축소에도 같은 비율로 보인다.
func _draw_ice_signal_from_space(base: Vector2, landmark_size: float) -> void:
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.0013 + float(data.terrain_seed))
	var glow := Color(0.66, 0.50, 1.0)
	var radius := data.radius
	draw_circle(base, radius * 0.20 * landmark_size, Color(glow, 0.10 + pulse * 0.06))
	draw_circle(base, radius * 0.10 * landmark_size, Color(glow.lightened(0.22), 0.20 + pulse * 0.12))
	draw_circle(base, radius * 0.035 * landmark_size, Color(0.95, 0.93, 1.0, 0.78))


func _draw_space_surface(r: float) -> void:
	for patch in data.surface_patches:
		var angle: float = patch["angle"]
		var radial: float = patch["radial"]
		var patch_size: float = patch["size"] * r / 100.0
		var at := Vector2.from_angle(angle) * r * radial
		if at.length() + patch_size > r * 0.96:
			continue
		var tone: int = patch["tone"]
		var patch_color := data.surface_color2 if tone == 0 else data.surface_color.darkened(0.28)
		draw_circle(at, patch_size, Color(patch_color, 0.12))
	for speck in data.surface_specks:
		var angle: float = speck["angle"]
		var radial: float = speck["radial"]
		var at := Vector2.from_angle(angle) * r * radial
		var speck_size := maxf(0.45, float(speck["size"]) * r / 180.0)
		if at.length() + speck_size > r * 0.96:
			continue
		var tone: int = speck["tone"]
		var speck_color := data.surface_color2 if tone == 0 else data.surface_color.darkened(0.35)
		draw_circle(at, speck_size, Color(speck_color, 0.22))


func _draw_landmark(landmark: Dictionary) -> void:
	var angle: float = landmark["angle"]
	var landmark_size: float = landmark["size"]
	var direction := Vector2.from_angle(angle)
	var base := direction * data.radius * 0.88
	# R12 대표 장면: 궤도에서도 얼음 지표 아래로 새어 나오는 빛이 보인다.
	if String(landmark["kind"]) == PlanetData.ICE_SIGNAL_KIND:
		_draw_ice_signal_from_space(base, landmark_size)
		return
	var dark := data.surface_color.darkened(0.30)
	draw_set_transform(base, angle + PI * 0.5, Vector2(landmark_scale, landmark_scale * 0.28))
	draw_arc(Vector2.ZERO, 15.0 * landmark_size, PI, TAU, 20, Color(dark, 0.28), 2.0 / maxf(render_zoom, 0.001))
	draw_arc(Vector2.ZERO, 10.0 * landmark_size, 0.0, PI, 16, Color(data.surface_color2, 0.20), 1.2 / maxf(render_zoom, 0.001))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## R14: 우주에서 보는 행성 표면은 착륙 뒤 만나는 바이옴 구성과 같다.
## 바이옴마다 다른 띠가 표면에 드러나, 착륙 전에 "무엇이 있는 행성인가"가 보인다.
func _draw_biome_bands(r: float) -> void:
	if data.biomes.is_empty():
		return
	for biome in data.biomes:
		var span := float(biome["span"])
		if span <= 0.01:
			continue
		var start := float(biome["start"])
		var biome_id := String(biome["id"])
		var definition := Biome.definition(biome_id)
		var band_color: Color = definition["surface"]
		# 표면 결: 바이옴마다 다른 두께·반지름의 띠를 겹쳐 색만 다른 원이 되지 않게 한다.
		draw_arc(Vector2.ZERO, r * 0.74, start, start + span, 48, Color(band_color, 0.20), r * 0.30)
		draw_arc(Vector2.ZERO, r * 0.90, start + span * 0.06, start + span * 0.94, 48,
			Color(definition["surface2"], 0.16), r * 0.13)
		draw_arc(Vector2.ZERO, r * 0.57, start + span * 0.12, start + span * 0.88, 40,
			Color(definition["accent"], 0.10), r * 0.16)


## 오토로드 식별자를 직접 쓰면 --script 실행에서 프리로드 체인이 컴파일되지 않는다
## (프리로드 단계에서는 오토로드가 아직 등록되지 않는다). 그래서 트리에서 찾아 쓴다.
func _game_state_node() -> Node:
	if _state_node != null and is_instance_valid(_state_node):
		return _state_node
	var loop := Engine.get_main_loop() as SceneTree
	if loop == null or loop.root == null:
		return null
	_state_node = loop.root.get_node_or_null("GameState")
	return _state_node

## R14: 조사 지점의 위치가 궤도에서도 보인다. 아직 조사하지 않은 지점은 깜박인다.
func _draw_site_beacons(r: float) -> void:
	if data.sites.is_empty():
		return
	var pulse_time := Time.get_ticks_msec() * 0.0016
	for site in data.sites:
		var state := _game_state_node()
		var investigated: bool = state != null and state.site_investigated(String(site["id"]))
		var angle := float(site["angle"])
		var at := Vector2.from_angle(angle) * r * 0.90
		var color := SiteCatalog.color(String(site["kind"]))
		if investigated:
			draw_circle(at, r * 0.014, Color(color.darkened(0.55), 0.30))
			continue
		var pulse := 0.5 + 0.5 * sin(pulse_time + float(site["index"]) * 1.7)
		draw_circle(at, r * (0.028 + 0.010 * pulse), Color(color, 0.16 + 0.06 * pulse))
		draw_circle(at, r * 0.011, Color(color.lightened(0.35), 0.80))


## R14: 한쪽이 그늘진 행성은 표면 띠도 함께 어두워져 입체감이 생긴다.
## 밝은 쪽과 어두운 쪽의 경계가 행성 종류와 무관하게 같은 방향을 유지한다.
func _draw_terminator(r: float) -> void:
	var shadow := PackedVector2Array()
	var steps := 40
	for i in steps + 1:
		var angle := PI * 0.5 + PI * float(i) / float(steps)
		shadow.append(Vector2(cos(angle), sin(angle)) * r)
	draw_colored_polygon(shadow, Color(0.02, 0.03, 0.06, 0.20))
	draw_arc(Vector2.ZERO, r * 0.997, PI * 1.5, PI * 0.5, 40, Color(0.02, 0.03, 0.06, 0.12), r * 0.06)
