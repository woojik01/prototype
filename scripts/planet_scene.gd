extends Node2D

const INTERACT_RANGE := 110.0
const TERRAIN_STEP := 14.0
const POLY_BOTTOM := 1500.0

enum Phase {
	SETTLE,
	EXPLORE,
	TAKEOFF,
	CHANGING,
}

@onready var starfield: Control = $StarfieldLayer/Starfield
@onready var sky: Control = $SkyLayer/Sky
@onready var ship: Ship = $Ship
@onready var astronaut: Astronaut = $Astronaut
@onready var camera: Camera2D = $Camera
@onready var joystick: Control = $JoystickLayer/VirtualJoystick

var data: PlanetData
var map_width := 1000.0
var landing_x := 0.0
var curve_amount := 1.0

var _phase := Phase.SETTLE
var _settle_t := 0.0
var _takeoff_t := 0.0
var _landing_angle := 0.0
var _terrain_points := PackedVector2Array()
var _terrain_curve_points := PackedVector2Array()
var _terrain_poly := PackedVector2Array()
var _terrain_curve_poly := PackedVector2Array()
var _morph_ground_points: Array = []
var _morph_polys: Array = []
var _flat_bottom := POLY_BOTTOM
var _curve_bottom := POLY_BOTTOM
var _settle_camera_start := Vector2.ZERO
var _starfield_start := Vector2.ZERO
var _takeoff_camera_start := Vector2.ZERO
var _takeoff_ship_start := Vector2.ZERO
var _takeoff_ship_rot := 0.0

var _prompt: Label


func _ready() -> void:
	data = GameState.planets[GameState.current_planet]
	_landing_angle = fposmod(GameState.handoff_angle, TAU)
	map_width = data.map_width()
	landing_x = data.feature_x(_landing_angle)
	curve_amount = 1.0
	sky.setup(data)
	starfield.focus = GameState.handoff_starfield_focus
	astronaut.ground_query = Callable(self, "terrain_height_at")
	astronaut.gravity = Tuning.BASE_GRAVITY * data.gravity_scale
	astronaut.min_x = 0.0
	astronaut.max_x = map_width
	_build_terrain_points()
	_place_actors()
	_build_ui()
	camera.make_current()
	camera.limit_left = -1000000
	camera.limit_right = 1000000
	camera.limit_top = -2000
	camera.limit_bottom = 800
	camera.position = Vector2(landing_x, terrain_draw_y(landing_x)) + GameState.handoff_camera_offset
	camera.zoom = Vector2.ONE * GameState.handoff_zoom
	camera.rotation = 0.0
	_settle_camera_start = camera.position
	_starfield_start = starfield.focus
	_update_sky()
	queue_redraw()


func _build_terrain_points() -> void:
	_terrain_points = PackedVector2Array()
	_terrain_curve_points = PackedVector2Array()
	var max_flat := -INF
	var max_curve := -INF
	var x: float = -Tuning.DRAW_MARGIN
	while x <= map_width + Tuning.DRAW_MARGIN:
		var y: float = flat_height_at(x)
		var curved_y: float = natural_height_at(x) + arc_drop(x)
		_terrain_points.append(Vector2(x, y))
		_terrain_curve_points.append(Vector2(x, curved_y))
		max_flat = maxf(max_flat, y)
		max_curve = maxf(max_curve, curved_y)
		x += TERRAIN_STEP
	_flat_bottom = maxf(POLY_BOTTOM, max_flat + TERRAIN_STEP)
	_curve_bottom = maxf(POLY_BOTTOM, max_curve + TERRAIN_STEP)
	_terrain_poly = _terrain_points.duplicate()
	_terrain_poly.append(Vector2(map_width + Tuning.DRAW_MARGIN, _flat_bottom))
	_terrain_poly.append(Vector2(-Tuning.DRAW_MARGIN, _flat_bottom))
	_terrain_curve_poly = _terrain_curve_points.duplicate()
	_terrain_curve_poly.append(Vector2(map_width + Tuning.DRAW_MARGIN, _curve_bottom))
	_terrain_curve_poly.append(Vector2(-Tuning.DRAW_MARGIN, _curve_bottom))
	_build_morph_cache()


func _build_morph_cache() -> void:
	_morph_ground_points.clear()
	_morph_polys.clear()
	for step in Tuning.MORPH_STEPS + 1:
		var amount := float(step) / float(Tuning.MORPH_STEPS)
		var points := PackedVector2Array()
		for i in _terrain_points.size():
			points.append(_terrain_points[i].lerp(_terrain_curve_points[i], amount))
		var bottom := lerpf(_flat_bottom, _curve_bottom, amount)
		var polygon := points.duplicate()
		polygon.append(Vector2(map_width + Tuning.DRAW_MARGIN, bottom))
		polygon.append(Vector2(-Tuning.DRAW_MARGIN, bottom))
		_morph_ground_points.append(points)
		_morph_polys.append(polygon)


func natural_height_at(x: float) -> float:
	var wx := fposmod(x, map_width)
	var sample := data.sample_height_at(wx / map_width * TAU)
	var landing_sample := data.sample_height_at(_landing_angle)
	return Tuning.BASE_GROUND_Y + (landing_sample - sample) * 2.0 * Tuning.HEIGHT_AMPLITUDE


func flat_height_at(x: float) -> float:
	var natural := natural_height_at(x)
	var d := absf(wrapped_delta(x, landing_x))
	if d < Tuning.LANDING_PAD_HALF:
		return Tuning.BASE_GROUND_Y
	if d < Tuning.LANDING_PAD_HALF + Tuning.LANDING_PAD_BLEND:
		var t := (d - Tuning.LANDING_PAD_HALF) / Tuning.LANDING_PAD_BLEND
		return lerpf(Tuning.BASE_GROUND_Y, natural, smoothstep(0.0, 1.0, t))
	return natural


func wrapped_delta(x: float, center: float) -> float:
	var half := map_width * 0.5
	return fposmod(x - center + half, map_width) - half


func arc_drop(x: float) -> float:
	var dx := wrapped_delta(x, landing_x)
	var radius := maxf(data.radius * Tuning.DETAIL_SCALE, 1.0)
	return dx * dx / (2.0 * radius)


func terrain_draw_y(x: float) -> float:
	var base_height := lerpf(flat_height_at(x), natural_height_at(x), curve_amount)
	return base_height + arc_drop(x) * curve_amount


func terrain_height_at(x: float) -> float:
	return flat_height_at(x)


func _place_actors() -> void:
	var ground := terrain_draw_y(landing_x)
	var tilt := 0.0
	match GameState.last_landing_result:
		Planet.LandingResult.ROUGH:
			tilt = deg_to_rad(8.0)
		Planet.LandingResult.COLLISION:
			tilt = deg_to_rad(18.0)
	ship.position = Vector2(landing_x, ground - Tuning.SHIP_TAIL_DROP)
	ship.rotation = -PI * 0.5 + tilt
	ship.heading = ship.rotation
	ship.thrusting = false
	ship.fuel = GameState.fuel
	ship.hull = GameState.hull
	var astro_x := landing_x + 60.0
	astronaut.position = Vector2(astro_x, terrain_draw_y(astro_x) - Astronaut.FOOT_OFFSET)
	astronaut.velocity = Vector2.ZERO
	astronaut.on_floor = true
	astronaut.flip_facing(-1)


func _process(delta: float) -> void:
	match _phase:
		Phase.SETTLE:
			_update_settle(delta)
		Phase.EXPLORE:
			camera.position = camera.position.lerp(_explore_camera_target(), 1.0 - exp(-5.0 * delta))
		Phase.TAKEOFF:
			_update_takeoff(delta)
	_update_sky()
	queue_redraw()


func _explore_camera_target() -> Vector2:
	return astronaut.position + Vector2(0, -40)


func _update_settle(delta: float) -> void:
	_settle_t += delta
	var t := clampf(_settle_t / Tuning.SETTLE_DURATION, 0.0, 1.0)
	var e := smoothstep(0.0, 1.0, t)
	curve_amount = 1.0 - e
	camera.zoom = Vector2.ONE * lerpf(GameState.handoff_zoom, 1.0, e)
	camera.position = _settle_camera_start.lerp(_explore_camera_target(), e)
	starfield.focus = _starfield_start.lerp(camera.position, e)
	sky.atmosphere_strength = lerpf(0.12, 0.85, e)
	sky.silhouette_strength = lerpf(0.0, 0.6, e)
	_ground_actors_during_morph()
	if t >= 1.0:
		_finish_settle()


func _ground_actors_during_morph() -> void:
	ship.position.y = terrain_draw_y(ship.position.x) - Tuning.SHIP_TAIL_DROP
	astronaut.position.y = terrain_draw_y(astronaut.position.x) - Astronaut.FOOT_OFFSET
	astronaut.on_floor = true


func _finish_settle() -> void:
	if _phase != Phase.SETTLE:
		return
	_phase = Phase.EXPLORE
	curve_amount = 0.0
	camera.zoom = Vector2.ONE
	camera.position = _explore_camera_target()
	sky.atmosphere_strength = 0.85
	sky.silhouette_strength = 0.6
	starfield.focus = camera.position
	_ground_actors_during_morph()


func _physics_process(_delta: float) -> void:
	if _phase != Phase.EXPLORE:
		return
	astronaut.move_axis = _read_move_axis()
	if Input.is_action_just_pressed("jump"):
		astronaut.request_jump()
	if Input.is_action_just_pressed("interact"):
		try_takeoff()
	_update_prompt()


func _read_move_axis() -> float:
	var axis := Input.get_axis("move_left", "move_right")
	if absf(joystick.direction.x) > 0.01:
		axis = joystick.direction.x
	return axis


func _update_prompt() -> void:
	_prompt.visible = astronaut.position.distance_to(ship.position) <= INTERACT_RANGE


func try_takeoff() -> void:
	if _phase != Phase.EXPLORE:
		return
	if astronaut.position.distance_to(ship.position) > INTERACT_RANGE:
		return
	_phase = Phase.TAKEOFF
	_takeoff_t = 0.0
	_takeoff_camera_start = camera.position
	_takeoff_ship_start = ship.position
	_takeoff_ship_rot = ship.rotation
	_prompt.visible = false
	ship.thrusting = true


func _update_takeoff(delta: float) -> void:
	_takeoff_t += delta
	var t := clampf(_takeoff_t / Tuning.TAKEOFF_DURATION, 0.0, 1.0)
	var e := smoothstep(0.0, 1.0, t)
	curve_amount = e
	var end_ground := flat_height_at(landing_x)
	var end_contact := Vector2(landing_x, end_ground)
	var end_camera := end_contact + GameState.handoff_camera_offset
	var end_ship := Vector2(landing_x, end_ground - Tuning.TAKEOFF_SHIP_OFFSET)
	camera.position = _takeoff_camera_start.lerp(end_camera, e)
	camera.zoom = Vector2.ONE * lerpf(1.0, GameState.handoff_zoom, e)
	ship.position = _takeoff_ship_start.lerp(end_ship, e)
	ship.rotation = lerp_angle(_takeoff_ship_rot, -PI * 0.5, e)
	ship.heading = ship.rotation
	ship.advance_visual(delta)
	astronaut.modulate.a = clampf(1.0 - _takeoff_t / 0.4, 0.0, 1.0)
	sky.atmosphere_strength = lerpf(0.85, 0.12, e)
	sky.silhouette_strength = lerpf(0.6, 0.0, e)
	starfield.focus = camera.position
	if t >= 1.0:
		_finish_takeoff()


func _finish_takeoff() -> void:
	if _phase != Phase.TAKEOFF:
		return
	_phase = Phase.CHANGING
	curve_amount = 1.0
	GameState.returning_to_space = true
	GameState.return_planet_index = GameState.current_planet
	GameState.return_angle = _landing_angle
	GameState.handoff_camera_offset = camera.position - Vector2(landing_x, flat_height_at(landing_x))
	GameState.handoff_starfield_focus = starfield.focus
	GameState.handoff_zoom = camera.zoom.x
	GameState.request_space_scene()


func _update_sky() -> void:
	sky.scroll_x = camera.position.x
	var viewport_height: float = get_viewport_rect().size.y
	var ground_screen := (terrain_draw_y(camera.position.x) - camera.position.y) * camera.zoom.y + viewport_height * 0.5
	sky.horizon_y = clampf(ground_screen, -viewport_height, viewport_height * 2.0)
	if _phase == Phase.EXPLORE:
		starfield.focus = camera.position


func _unhandled_input(event: InputEvent) -> void:
	if _phase == Phase.SETTLE and _settle_t > 0.5 and _is_skip_event(event):
		_finish_settle()
		get_viewport().set_input_as_handled()


func _is_skip_event(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ENTER:
		return true
	if event is InputEventScreenTouch and event.pressed:
		return true
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		return true
	return false


func _draw() -> void:
	if data == null:
		return
	var ground_points := PackedVector2Array()
	var poly := PackedVector2Array()
	if curve_amount <= 0.001:
		ground_points = _terrain_points
		poly = _terrain_poly
	elif curve_amount >= 0.999:
		ground_points = _terrain_curve_points
		poly = _terrain_curve_poly
	else:
		var morph_index := clampi(roundi(curve_amount * Tuning.MORPH_STEPS), 0, Tuning.MORPH_STEPS)
		ground_points = _morph_ground_points[morph_index]
		poly = _morph_polys[morph_index]
	draw_colored_polygon(poly, data.ground_color())
	draw_polyline(ground_points, data.surface_color2, 4.0)
	_draw_blots()
	_draw_landmarks()
	_draw_features()


func _draw_blots() -> void:
	for blot in data.blots:
		var fx: float = data.feature_x(float(blot["angle"]))
		var blot_size: float = float(blot["size"]) * data.radius * Tuning.DETAIL_SCALE
		var aspect: float = float(blot.get("aspect", 1.8))
		var radius_x: float = blot_size * aspect
		var radius_y: float = maxf(4.0, blot_size * 0.12)
		var blot_color: Color = blot.get("color", data.surface_spot_color)
		var alpha: float = float(blot.get("alpha", 0.6)) * lerpf(0.65, 1.0, curve_amount)
		for off in [-map_width, 0.0, map_width]:
			var x: float = fx + off
			if x < -Tuning.DRAW_MARGIN or x > map_width + Tuning.DRAW_MARGIN:
				continue
			draw_set_transform(Vector2(x, terrain_draw_y(x) + radius_y), 0.0, Vector2(radius_x, radius_y))
			draw_circle(Vector2.ZERO, 1.0, Color(blot_color, alpha))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_landmarks() -> void:
	for landmark in data.landmarks:
		var fx: float = data.feature_x(float(landmark["angle"]))
		for off in [-map_width, 0.0, map_width]:
			var x: float = fx + off
			if x < -Tuning.DRAW_MARGIN or x > map_width + Tuning.DRAW_MARGIN:
				continue
			_draw_landmark_detail(landmark, x)


func _draw_features() -> void:
	for feature in data.features:
		var fx: float = data.feature_x(float(feature["angle"]))
		for off in [-map_width, 0.0, map_width]:
			var x: float = fx + off
			if x < -Tuning.DRAW_MARGIN or x > map_width + Tuning.DRAW_MARGIN:
				continue
			_draw_feature_detail(feature, x)


func _draw_feature_detail(feature: Dictionary, x: float) -> void:
	var feature_size: float = feature["size"]
	var base := Vector2(x, terrain_draw_y(x))
	draw_set_transform(base, 0.0, Vector2(feature_size, feature_size))
	var accent := data.accent_color
	var dark := data.surface_color.darkened(0.45)
	match String(feature["kind"]):
		PlanetData.FEATURE_CRYSTAL:
			draw_circle(Vector2(3, 0), 10.0, Color(accent, 0.12))
			draw_colored_polygon(PackedVector2Array([
				Vector2(-7, 0), Vector2(-3, -12), Vector2(0, 0),
			]), accent.darkened(0.15))
			draw_colored_polygon(PackedVector2Array([
				Vector2(-1, 0), Vector2(3, -18), Vector2(7, 0),
			]), accent)
		PlanetData.FEATURE_ROCK:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-10, 0), Vector2(-6, -7), Vector2(1, -10),
				Vector2(9, -5), Vector2(11, 0),
			]), dark)
		PlanetData.FEATURE_VENT:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-8, 0), Vector2(-3, -5), Vector2(3, -5), Vector2(8, 0),
			]), dark)
			draw_circle(Vector2(0, -5), 2.5, Color(data.atmosphere_color, 0.7))
		PlanetData.FEATURE_CRATER:
			draw_arc(Vector2(0, 2), 12.0, PI, TAU, 20, Color(data.surface_color2, 0.65), 2.0)
			draw_arc(Vector2(0, 5), 7.0, 0.0, PI, 16, Color(dark, 0.35), 1.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_landmark_detail(landmark: Dictionary, x: float) -> void:
	var landmark_size: float = landmark["size"]
	var landmark_kind: String = landmark["kind"]
	var base := Vector2(x, terrain_draw_y(x))
	draw_set_transform(base, 0.0, Vector2(landmark_size, landmark_size))
	var dark := data.surface_color.darkened(0.38)
	var light := data.surface_color2
	match landmark_kind:
		"ice_cliff":
			draw_colored_polygon(PackedVector2Array([
				Vector2(-20, 0), Vector2(-14, -38), Vector2(-2, -58),
				Vector2(15, -34), Vector2(22, 0),
			]), data.surface_color.darkened(0.14))
			draw_polyline(PackedVector2Array([
				Vector2(-13, -37), Vector2(-2, -56), Vector2(14, -33),
			]), light, 2.0)
		"ice_cluster":
			for offset in [-15.0, 0.0, 15.0]:
				var height: float = 38.0 + (15.0 - absf(offset)) * 0.8
				draw_colored_polygon(PackedVector2Array([
					Vector2(offset - 6, 0), Vector2(offset, -height), Vector2(offset + 6, 0),
				]), data.accent_color)
		"frozen_crater", "crater_rim":
			draw_arc(Vector2(0, 3), 29.0, PI, TAU, 28, Color(light, 0.8), 3.0)
			draw_arc(Vector2(0, 7), 19.0, 0.0, PI, 24, Color(dark, 0.35), 2.0)
		"vent":
			draw_colored_polygon(PackedVector2Array([
				Vector2(-13, 0), Vector2(-6, -9), Vector2(6, -9), Vector2(13, 0),
			]), dark)
			draw_circle(Vector2(0, -17), 7.0, Color(data.atmosphere_color, 0.28))
			draw_circle(Vector2(3, -31), 5.0, Color(data.atmosphere_color, 0.2))
			draw_circle(Vector2(0, -8), 3.0, Color(light, 0.8))
		"crystal_forest":
			for offset in [-16.0, 0.0, 16.0]:
				var height: float = 28.0 + (16.0 - absf(offset)) * 0.7
				draw_colored_polygon(PackedVector2Array([
					Vector2(offset - 5, 0), Vector2(offset, -height), Vector2(offset + 5, 0),
				]), data.accent_color)
		"gas_pool":
			draw_set_transform(base + Vector2(0, 5 * landmark_size), 0.0, Vector2(1.8 * landmark_size, 0.35 * landmark_size))
			draw_circle(Vector2.ZERO, 19.0, Color(data.surface_spot_color, 0.6))
			draw_arc(Vector2.ZERO, 19.0, PI, TAU, 24, Color(light, 0.65), 2.0)
		"rock_spire":
			draw_colored_polygon(PackedVector2Array([
				Vector2(-17, 0), Vector2(-10, -25), Vector2(-2, -52),
				Vector2(8, -30), Vector2(18, 0),
			]), dark)
			draw_polyline(PackedVector2Array([
				Vector2(-9, -24), Vector2(-2, -50), Vector2(7, -29),
			]), data.surface_color.lightened(0.18), 2.0)
		"lava_fissure":
			draw_polyline(PackedVector2Array([
				Vector2(-30, 2), Vector2(-18, -3), Vector2(-6, 3),
				Vector2(7, -4), Vector2(20, 2), Vector2(30, -2),
			]), Color(data.accent_color, 0.9), 3.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _build_ui() -> void:
	var font := _make_korean_font()
	var ui_layer := CanvasLayer.new()
	add_child(ui_layer)
	var name_label := Label.new()
	name_label.text = "%s · %s" % [data.display_name, _kind_text()]
	name_label.position = Vector2(16, 12)
	name_label.add_theme_font_override("font", font)
	name_label.add_theme_font_size_override("font_size", 22)
	ui_layer.add_child(name_label)
	_prompt = Label.new()
	_prompt.text = "이륙하기 (E)"
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_override("font", font)
	_prompt.add_theme_font_size_override("font_size", 24)
	ui_layer.add_child(_prompt)
	_prompt.anchor_left = 0.5
	_prompt.anchor_right = 0.5
	_prompt.anchor_top = 1.0
	_prompt.anchor_bottom = 1.0
	_prompt.offset_left = -150.0
	_prompt.offset_right = 150.0
	_prompt.offset_top = -180.0
	_prompt.offset_bottom = -140.0
	_prompt.visible = false
	var jump_button := Button.new()
	jump_button.text = "점프"
	jump_button.add_theme_font_override("font", font)
	jump_button.add_theme_font_size_override("font_size", 20)
	ui_layer.add_child(jump_button)
	jump_button.anchor_left = 1.0
	jump_button.anchor_right = 1.0
	jump_button.anchor_top = 1.0
	jump_button.anchor_bottom = 1.0
	jump_button.offset_left = -150.0
	jump_button.offset_right = -20.0
	jump_button.offset_top = -100.0
	jump_button.offset_bottom = -40.0
	jump_button.pressed.connect(_on_jump_pressed)
	var interact_button := Button.new()
	interact_button.text = "이륙 (E)"
	interact_button.add_theme_font_override("font", font)
	interact_button.add_theme_font_size_override("font_size", 20)
	ui_layer.add_child(interact_button)
	interact_button.anchor_left = 1.0
	interact_button.anchor_right = 1.0
	interact_button.anchor_top = 1.0
	interact_button.anchor_bottom = 1.0
	interact_button.offset_left = -150.0
	interact_button.offset_right = -20.0
	interact_button.offset_top = -170.0
	interact_button.offset_bottom = -110.0
	interact_button.pressed.connect(try_takeoff)


func _on_jump_pressed() -> void:
	if _phase == Phase.EXPLORE:
		astronaut.request_jump()


func _kind_text() -> String:
	match data.kind:
		PlanetData.Kind.ICE:
			return "얼음 행성"
		PlanetData.Kind.METHANE:
			return "메탄 행성"
		_:
			return "암석 행성"


func _make_korean_font() -> Font:
	var system_font := SystemFont.new()
	system_font.font_names = PackedStringArray([
		"Noto Sans CJK KR", "Noto Sans KR", "Malgun Gothic",
		"Apple SD Gothic Neo", "NanumGothic", "sans-serif",
	])
	system_font.allow_system_fallback = true
	return system_font
