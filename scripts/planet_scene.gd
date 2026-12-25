extends Node2D

const TERRAIN_WIDTH := 3000.0
const BASE_GROUND_Y := 520.0
const BASE_GRAVITY := 900.0
const FLAT_HALF_WIDTH := 120.0
const FLAT_BLEND := 100.0
const SETTLE_DURATION := 0.9
const TAKEOFF_DURATION := 1.6
const INTERACT_RANGE := 110.0
const START_ZOOM := 5.0

enum Phase {
	SETTLE,
	EXPLORE,
	TAKEOFF,
	CHANGING,
}

@onready var sky: Control = $SkyLayer/Sky
@onready var ship: Ship = $Ship
@onready var astronaut: Astronaut = $Astronaut
@onready var camera: Camera2D = $Camera
@onready var joystick: Control = $JoystickLayer/VirtualJoystick

var data: PlanetData
var landing_x := TERRAIN_WIDTH * 0.5

var _phase := Phase.SETTLE
var _settle_t := 0.0
var _takeoff_t := 0.0
var _seed_phase := 0.0

var _prompt: Label
var _fade: ColorRect


func _ready() -> void:
	data = GameState.planets[GameState.current_planet]
	_seed_phase = float(data.terrain_seed) * 0.37
	sky.setup(data)
	astronaut.ground_query = Callable(self, "terrain_height_at")
	astronaut.gravity = BASE_GRAVITY * data.gravity_scale
	astronaut.min_x = 0.0
	astronaut.max_x = TERRAIN_WIDTH
	_place_actors()
	_build_ui()
	camera.make_current()
	camera.limit_left = 0
	camera.limit_right = int(TERRAIN_WIDTH)
	camera.limit_top = 0
	camera.limit_bottom = 720
	camera.position = Vector2(landing_x, BASE_GROUND_Y - 120.0)
	camera.zoom = Vector2.ONE * START_ZOOM
	sky.scroll_x = camera.position.x
	queue_redraw()


func _place_actors() -> void:
	var ground := terrain_height_at(landing_x)
	var tilt := 0.0
	match GameState.last_landing_result:
		Planet.LandingResult.ROUGH:
			tilt = deg_to_rad(8.0)
		Planet.LandingResult.COLLISION:
			tilt = deg_to_rad(18.0)
	ship.position = Vector2(landing_x - 70.0, ground - 30.0)
	ship.rotation = -PI * 0.5 + tilt
	ship.thrusting = false
	ship.fuel = GameState.fuel
	ship.hull = GameState.hull
	astronaut.position = Vector2(landing_x + 50.0, ground - Astronaut.FOOT_OFFSET)
	astronaut.velocity = Vector2.ZERO
	astronaut.on_floor = true
	astronaut.flip_facing(-1)


func terrain_height_at(x: float) -> float:
	var natural := BASE_GROUND_Y
	natural += sin(x * 0.004 + _seed_phase) * 42.0
	natural += sin(x * 0.011 + _seed_phase * 2.3) * 16.0
	natural += sin(x * 0.02 + _seed_phase * 4.1) * 6.0
	var d := absf(x - landing_x)
	if d < FLAT_HALF_WIDTH:
		return BASE_GROUND_Y
	if d < FLAT_HALF_WIDTH + FLAT_BLEND:
		var t := (d - FLAT_HALF_WIDTH) / FLAT_BLEND
		return lerpf(BASE_GROUND_Y, natural, smoothstep(0.0, 1.0, t))
	return natural


func _process(delta: float) -> void:
	match _phase:
		Phase.SETTLE:
			_settle_t += delta
			var t := clampf(_settle_t / SETTLE_DURATION, 0.0, 1.0)
			camera.zoom = Vector2.ONE * lerpf(START_ZOOM, 1.0, smoothstep(0.0, 1.0, t))
			_fade.color.a = 1.0 - smoothstep(0.0, 0.7, t)
			if t >= 1.0:
				_finish_settle()
		Phase.EXPLORE:
			camera.position = camera.position.lerp(astronaut.position + Vector2(0, -40), 1.0 - exp(-5.0 * delta))
		Phase.TAKEOFF:
			_update_takeoff(delta)
	sky.scroll_x = camera.position.x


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


func _finish_settle() -> void:
	if _phase != Phase.SETTLE:
		return
	_phase = Phase.EXPLORE
	_fade.visible = false
	camera.zoom = Vector2.ONE


func try_takeoff() -> void:
	if _phase != Phase.EXPLORE:
		return
	if astronaut.position.distance_to(ship.position) > INTERACT_RANGE:
		return
	_phase = Phase.TAKEOFF
	_takeoff_t = 0.0
	_prompt.visible = false
	ship.thrusting = true


func _update_takeoff(delta: float) -> void:
	_takeoff_t += delta
	astronaut.modulate.a = clampf(1.0 - _takeoff_t / 0.4, 0.0, 1.0)
	ship.position.y -= (60.0 + _takeoff_t * 120.0) * delta
	ship.advance_visual(delta)
	camera.position = camera.position.lerp(ship.position, 1.0 - exp(-4.0 * delta))
	if _takeoff_t >= TAKEOFF_DURATION:
		_phase = Phase.CHANGING
		GameState.returning_to_space = true
		GameState.return_planet_index = GameState.current_planet
		GameState.request_space_scene()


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
	var points := PackedVector2Array()
	var x := 0.0
	while x <= TERRAIN_WIDTH:
		points.append(Vector2(x, terrain_height_at(x)))
		x += 20.0
	points.append(Vector2(TERRAIN_WIDTH, terrain_height_at(TERRAIN_WIDTH)))
	var poly := points.duplicate()
	poly.append(Vector2(TERRAIN_WIDTH, 760))
	poly.append(Vector2(0, 760))
	draw_colored_polygon(poly, data.surface_color.darkened(0.35))
	draw_polyline(points, data.surface_color2, 4.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = data.terrain_seed
	for i in 16:
		var cx := rng.randf_range(60.0, TERRAIN_WIDTH - 60.0)
		if absf(cx - landing_x) < 150.0:
			continue
		var cy := terrain_height_at(cx)
		var ch := rng.randf_range(14.0, 30.0)
		var cw := ch * 0.35
		var crystal := PackedVector2Array([
			Vector2(cx, cy - ch), Vector2(cx + cw, cy - ch * 0.4),
			Vector2(cx, cy), Vector2(cx - cw, cy - ch * 0.4),
		])
		draw_colored_polygon(crystal, data.atmosphere_color.lightened(0.2))
	if GameState.last_landing_result == Planet.LandingResult.COLLISION:
		var crater_x := landing_x + 130.0
		draw_set_transform(Vector2(crater_x, terrain_height_at(crater_x)), 0.0, Vector2(1.0, 0.35))
		draw_circle(Vector2.ZERO, 46.0, Color(0.05, 0.04, 0.03, 0.8))
		draw_arc(Vector2.ZERO, 46.0, PI, TAU, 24, data.surface_color2, 3.0)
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
	var fade_layer := CanvasLayer.new()
	fade_layer.layer = 100
	add_child(fade_layer)
	_fade = ColorRect.new()
	_fade.color = Color(data.surface_color, 1.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_layer.add_child(_fade)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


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
