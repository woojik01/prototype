extends Node2D

const ImpactEffect = preload("res://scripts/impact_effect.gd")
const INTERACT_RANGE := 110.0
const VISIBLE_ARC := 1.0

enum Phase {
	LANDING,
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

var _phase := Phase.LANDING
var _landing_angle := 0.0
var _focus_angle := 0.0
var _contact_screen := Vector2.ZERO
var _surface_points := PackedVector2Array()
var _surface_closed := PackedVector2Array()
var _landing_t := 0.0
var _takeoff_t := 0.0
var _takeoff_start_theta := 0.0
var _takeoff_start_position := Vector2.ZERO
var _takeoff_ship_rotation := 0.0
var _takeoff_starfield_start := Vector2.ZERO
var _ship_base_position := Vector2.ZERO
var _ship_base_rotation := 0.0
var _starfield_start := Vector2.ZERO
var _explore_blend := 0.0
var _prompt: Label
var _dust: Node2D


func _ready() -> void:
	data = GameState.planets[GameState.current_planet]
	_landing_angle = fposmod(GameState.handoff_ship_angle, TAU)
	_focus_angle = fposmod(GameState.handoff_angle, TAU)
	_contact_screen = GameState.handoff_contact_screen
	sky.setup(data)
	starfield.focus = GameState.handoff_starfield_focus
	_starfield_start = starfield.focus
	astronaut.center = Vector2.ZERO
	astronaut.surface_radius = Tuning.PLANET_SURFACE_RADIUS
	astronaut.height_query = Callable(data, "height_at")
	astronaut.gravity = Tuning.BASE_GRAVITY * data.gravity_scale
	astronaut.walk_speed = Tuning.WALK_SPEED
	astronaut.jump_speed = Tuning.JUMP_SPEED
	astronaut.physics_enabled = false
	astronaut.set_polar_state(_focus_angle)
	astronaut.flip_facing(-1)
	_build_surface()
	_place_ship()
	_build_ui()
	camera.make_current()
	_set_camera_for_focus(_focus_angle, 1.0)
	sky.atmosphere_strength = 0.85
	_spawn_landing_dust()


func _build_surface() -> void:
	_surface_points = PackedVector2Array()
	for i in Tuning.SAMPLE_COUNT:
		var angle := TAU * float(i) / float(Tuning.SAMPLE_COUNT)
		_surface_points.append(_surface_point(angle))
	_surface_closed = _surface_points.duplicate()
	_surface_closed.append(_surface_points[0])


func _surface_point(angle: float) -> Vector2:
	return Vector2.from_angle(angle) * (Tuning.PLANET_SURFACE_RADIUS + data.height_at(angle))


func _set_camera_for_focus(focus_angle: float, zoom_value: float) -> void:
	camera.rotation = focus_angle + PI * 0.5
	camera.zoom = Vector2.ONE * zoom_value
	camera.position = _surface_point(focus_angle)
	camera.force_update_scroll()
	_anchor_contact(_surface_point(focus_angle), _contact_screen)


func _anchor_contact(point: Vector2, desired_screen: Vector2) -> void:
	var canvas := get_viewport().get_canvas_transform()
	var center := get_viewport().get_visible_rect().size * 0.5
	var current_screen := canvas * point - center
	var basis := Transform2D(canvas.x, canvas.y, Vector2.ZERO)
	camera.position += basis.affine_inverse() * (current_screen - desired_screen)
	camera.force_update_scroll()


func _space_zoom() -> float:
	return Tuning.PLANET_SURFACE_RADIUS / maxf(data.radius, 1.0)


func _place_ship() -> void:
	var tilt := 0.0
	match GameState.last_landing_result:
		Planet.LandingResult.ROUGH:
			tilt = deg_to_rad(8.0)
		Planet.LandingResult.COLLISION:
			tilt = deg_to_rad(18.0)
	var direction := Vector2.from_angle(_landing_angle)
	_ship_base_position = _surface_point(_landing_angle) + direction * Tuning.SHIP_TAIL_DROP
	_ship_base_rotation = _landing_angle + tilt
	ship.position = _ship_base_position
	ship.rotation = _ship_base_rotation
	ship.heading = ship.rotation
	ship.scale = Vector2.ONE
	ship.thrusting = false
	ship.fuel = GameState.fuel
	ship.hull = GameState.hull


func _spawn_landing_dust() -> void:
	var effect := ImpactEffect.new()
	effect.position = _surface_point(_landing_angle)
	add_child(effect)
	_dust = effect
	var count := 10
	var speed := 80.0
	if GameState.last_landing_result == Planet.LandingResult.ROUGH:
		count = 24
		speed = 140.0
	elif GameState.last_landing_result == Planet.LandingResult.COLLISION:
		count = 40
		speed = 200.0
	effect.setup(data.surface_color2, count, speed, data.terrain_seed + 91)


func _process(delta: float) -> void:
	match _phase:
		Phase.LANDING:
			_update_landing(delta)
		Phase.EXPLORE:
			_update_explore(delta)
		Phase.TAKEOFF:
			_update_takeoff(delta)
	_update_sky()
	queue_redraw()


func _update_landing(delta: float) -> void:
	_landing_t += delta
	var t := clampf(_landing_t / Tuning.LANDING_BOUNCE_DURATION, 0.0, 1.0)
	var bounce := sin(PI * t) * 6.0 * (1.0 - t)
	ship.position = _ship_base_position + Vector2.from_angle(_landing_angle) * bounce
	_set_camera_for_focus(_focus_angle, 1.0)
	if t >= 1.0:
		_finish_landing()


func _finish_landing() -> void:
	if _phase != Phase.LANDING:
		return
	_phase = Phase.EXPLORE
	ship.position = _ship_base_position
	astronaut.physics_enabled = true
	_explore_blend = 0.0


func _update_explore(delta: float) -> void:
	_focus_angle = astronaut.theta
	camera.zoom = Vector2.ONE
	camera.rotation = _focus_angle + PI * 0.5
	_set_camera_for_focus(_focus_angle, 1.0)
	_explore_blend = minf(_explore_blend + delta, 1.0)
	starfield.focus = _starfield_start.lerp(camera.position, _explore_blend)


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
	_takeoff_start_theta = astronaut.theta
	_takeoff_start_position = astronaut.position
	_takeoff_ship_rotation = ship.rotation
	_takeoff_starfield_start = starfield.focus
	astronaut.physics_enabled = false
	astronaut.move_axis = 0.0
	_prompt.visible = false
	ship.thrusting = true


func _update_takeoff(delta: float) -> void:
	_takeoff_t += delta
	var t := clampf(_takeoff_t / Tuning.TAKEOFF_DURATION, 0.0, 1.0)
	var e := smoothstep(0.0, 1.0, t)
	_focus_angle = lerp_angle(_takeoff_start_theta, _landing_angle, e)
	var zoom_value := lerpf(1.0, 1.0 / _space_zoom(), e)
	_set_camera_for_focus(_focus_angle, zoom_value)
	var direction := Vector2.from_angle(_landing_angle)
	var offset := lerpf(Tuning.SHIP_TAIL_DROP, Tuning.TAKEOFF_SHIP_OFFSET * _space_zoom(), e)
	ship.position = _surface_point(_landing_angle) + direction * offset
	ship.rotation = lerp_angle(_takeoff_ship_rotation, _landing_angle, e)
	ship.heading = ship.rotation
	ship.scale = Vector2.ONE / zoom_value
	ship.advance_visual(delta)
	if t < 0.35:
		astronaut.position = _takeoff_start_position.lerp(ship.position, smoothstep(0.0, 0.35, t))
		astronaut.modulate.a = clampf(1.0 - t / 0.35, 0.0, 1.0)
	else:
		astronaut.visible = false
	sky.atmosphere_strength = lerpf(0.85, 0.0, e)
	starfield.focus = _takeoff_starfield_start.lerp(camera.position, e)
	if t >= 1.0:
		_finish_takeoff()


func _finish_takeoff() -> void:
	if _phase != Phase.TAKEOFF:
		return
	_phase = Phase.CHANGING
	GameState.returning_to_space = true
	GameState.return_planet_index = GameState.current_planet
	GameState.return_angle = _landing_angle
	GameState.handoff_angle = _landing_angle
	GameState.handoff_ship_angle = _landing_angle
	GameState.handoff_zoom = 1.0
	GameState.handoff_contact_screen = _contact_screen
	GameState.handoff_starfield_focus = starfield.focus
	GameState.request_space_scene()


func _update_sky() -> void:
	var viewport_height: float = get_viewport_rect().size.y
	sky.horizon_y = viewport_height * 0.5 + _contact_screen.y


func _draw() -> void:
	if data == null:
		return
	draw_colored_polygon(_surface_points, data.surface_color)
	draw_polyline(_surface_closed, data.surface_color2, 3.0)
	_draw_textures()
	_draw_landmarks()
	_draw_features()


func _draw_textures() -> void:
	for texture in data.textures:
		var angle: float = texture["angle"]
		if absf(data.angle_delta(angle, _focus_angle)) > VISIBLE_ARC:
			continue
		var texture_size: float = texture["size"]
		var direction := Vector2.from_angle(angle)
		var tangent := Vector2.from_angle(angle + PI * 0.5)
		var base := _surface_point(angle)
		match String(texture["kind"]):
			"ice_crack":
				draw_polyline(PackedVector2Array([
					base - tangent * 12.0 * texture_size - direction * 2.0,
					base - tangent * 3.0 * texture_size - direction * 5.0,
					base + tangent * 7.0 * texture_size - direction * 3.0,
				]), Color(data.surface_color.darkened(0.28), 0.45), 1.5)
			"ice_shard":
				draw_colored_polygon(PackedVector2Array([
					base - tangent * 4.0 * texture_size - direction,
					base + tangent * 4.0 * texture_size - direction * 2.0,
					base - direction * 7.0 * texture_size,
				]), Color(data.surface_color2, 0.5))
			"bubble":
				draw_circle(base - direction * 3.0 * texture_size, 2.0 * texture_size, Color(data.surface_color2, 0.35))
				draw_circle(base + tangent * 5.0 * texture_size - direction * 5.0 * texture_size, 1.3 * texture_size, Color(data.atmosphere_color, 0.3))
			"vent_pattern":
				draw_line(base - direction * 2.0, base + tangent * 8.0 * texture_size - direction * 5.0, Color(data.atmosphere_color, 0.3), 1.5)
				draw_circle(base - tangent * 5.0 * texture_size - direction * 4.0, 1.5 * texture_size, Color(data.surface_color2, 0.35))
			"rock":
				draw_colored_polygon(PackedVector2Array([
					base - tangent * 4.0 * texture_size - direction,
					base + tangent * 3.0 * texture_size - direction * 2.0,
					base + tangent * 2.0 * texture_size - direction * 5.0 * texture_size,
				]), Color(data.surface_color.darkened(0.35), 0.5))
			"dust":
				draw_circle(base - direction * 2.0, 1.2 * texture_size, Color(data.accent_color, 0.3))


func _draw_landmarks() -> void:
	for landmark in data.landmarks:
		var angle: float = landmark["angle"]
		if absf(data.angle_delta(angle, _focus_angle)) > VISIBLE_ARC:
			continue
		var landmark_size: float = landmark["size"]
		draw_set_transform(_surface_point(angle), angle + PI * 0.5, Vector2(landmark_size, landmark_size))
		_draw_landmark_shapes(landmark)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_landmark_shapes(landmark: Dictionary) -> void:
	var landmark_kind: String = landmark["kind"]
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
			draw_circle(Vector2(-7, 3), 2.5, Color(data.surface_color2, 0.5))
			draw_circle(Vector2(0, 5), 1.8, Color(data.atmosphere_color, 0.35))
			draw_circle(Vector2(7, 3), 1.5, Color(data.surface_color2, 0.45))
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


func _draw_features() -> void:
	for feature in data.features:
		var angle: float = feature["angle"]
		if absf(data.angle_delta(angle, _focus_angle)) > VISIBLE_ARC:
			continue
		var feature_size: float = feature["size"]
		draw_set_transform(_surface_point(angle), angle + PI * 0.5, Vector2(feature_size, feature_size))
		_draw_feature_shapes(feature)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_feature_shapes(feature: Dictionary) -> void:
	var accent := data.accent_color
	var dark := data.surface_color.darkened(0.45)
	match String(feature["kind"]):
		PlanetData.FEATURE_CRYSTAL:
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
