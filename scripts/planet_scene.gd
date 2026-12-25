extends Node2D

## 횡스크롤 상세 행성 맵.
## 행성 둘레를 펼친 맵이며, 지형 높이와 특징 배치는 우주의 축소판과 같은
## PlanetData(높이 샘플 256개, 특징 각도)에서 온다.
## 착륙: 원호(축소판 곡선) -> 평지로 모프하며 갈라 끼운다. 단색 페이드 없음.
## 이륙: 그 역재생. 평지가 다시 곡선으로 휘며 우주 화면으로 복귀한다.

const INTERACT_RANGE := 110.0
const TERRAIN_STEP := 14.0
const POLY_BOTTOM := 1500.0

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
var map_width := 1000.0
var landing_x := 0.0
var curve_amount := 1.0   # 1 = 행성 원호(착륙 직후), 0 = 평평한 상세 맵

var _phase := Phase.SETTLE
var _settle_t := 0.0
var _takeoff_t := 0.0
var _terrain_points := PackedVector2Array()
var _terrain_poly := PackedVector2Array()

var _prompt: Label


func _ready() -> void:
	data = GameState.planets[GameState.current_planet]
	map_width = data.map_width()
	# 착륙한 각도가 상세 맵의 시작 x좌표가 된다.
	landing_x = fposmod(GameState.handoff_angle, TAU) / TAU * map_width
	curve_amount = 1.0
	sky.setup(data)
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
	camera.position = Vector2(landing_x, Tuning.BASE_GROUND_Y)
	camera.zoom = Vector2.ONE * GameState.handoff_zoom
	camera.rotation = 0.0
	sky.scroll_x = camera.position.x
	queue_redraw()


## 지형 폴리곤은 미리 계산해 둔다. 매 프레임 다시 생성하지 않는다.
func _build_terrain_points() -> void:
	_terrain_points = PackedVector2Array()
	_terrain_poly = PackedVector2Array()
	var x := -Tuning.DRAW_MARGIN
	while x <= map_width + Tuning.DRAW_MARGIN:
		var y := flat_height_at(x)
		_terrain_points.append(Vector2(x, y))
		_terrain_poly.append(Vector2(x, y))
		x += TERRAIN_STEP
	_terrain_poly.append(Vector2(map_width + Tuning.DRAW_MARGIN, POLY_BOTTOM))
	_terrain_poly.append(Vector2(-Tuning.DRAW_MARGIN, POLY_BOTTOM))


## 둘레 방향으로 이어지는 지형: x를 행성 각도로 되돌려 샘플링하므로
## 왼쪽 끝과 오른쪽 끝 높이가 정확히 같다.
func flat_height_at(x: float) -> float:
	var wx := fposmod(x, map_width)
	var s := data.sample_height_at(wx / map_width * TAU)
	var natural := Tuning.BASE_GROUND_Y - (s - 0.5) * 2.0 * Tuning.HEIGHT_AMPLITUDE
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


## 원호 -> 평지 모프에 쓰는 처짐. 접촉 지점 근처에서는 축소판 곡선과 같은 휨.
func arc_drop(x: float) -> float:
	var dx := x - landing_x
	return dx * dx / (2.0 * maxf(data.radius, 1.0))


func terrain_draw_y(x: float) -> float:
	return flat_height_at(x) + arc_drop(x) * curve_amount


## 우주비행사가 쓰는 지형 높이 (탐험 중에는 항상 평지 모프가 끝난 상태).
func terrain_height_at(x: float) -> float:
	return flat_height_at(x)


func _place_actors() -> void:
	var ground := terrain_height_at(landing_x)
	var tilt := 0.0
	match GameState.last_landing_result:
		Planet.LandingResult.ROUGH:
			tilt = deg_to_rad(8.0)
		Planet.LandingResult.COLLISION:
			tilt = deg_to_rad(18.0)
	# 꼬리와 착륙 장비가 땅에 닿고 기수가 위를 향한 착륙 자세.
	ship.position = Vector2(landing_x, ground - Tuning.SHIP_TAIL_DROP)
	ship.rotation = -PI * 0.5 + tilt
	ship.heading = ship.rotation
	ship.thrusting = false
	ship.fuel = GameState.fuel
	ship.hull = GameState.hull
	var astro_x := landing_x + 60.0
	astronaut.position = Vector2(astro_x, terrain_height_at(astro_x) - Astronaut.FOOT_OFFSET)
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
	sky.scroll_x = camera.position.x
	queue_redraw()


func _explore_camera_target() -> Vector2:
	return astronaut.position + Vector2(0, -40)


func _update_settle(delta: float) -> void:
	_settle_t += delta
	var t := clampf(_settle_t / Tuning.SETTLE_DURATION, 0.0, 1.0)
	var e := smoothstep(0.0, 1.0, t)
	camera.zoom = Vector2.ONE * lerpf(GameState.handoff_zoom, 1.0, e)
	# 원호 구간에서 평평한 지형 구간으로 보간: 행성 곡선이 땅으로 펴진다.
	curve_amount = 1.0 - e
	camera.position = camera.position.lerp(_explore_camera_target(), 1.0 - exp(-3.0 * delta))
	if t >= 1.0:
		_finish_settle()


func _finish_settle() -> void:
	if _phase != Phase.SETTLE:
		return
	_phase = Phase.EXPLORE
	curve_amount = 0.0
	camera.zoom = Vector2.ONE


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
	_prompt.visible = false
	ship.thrusting = true


func _update_takeoff(delta: float) -> void:
	_takeoff_t += delta
	var t := clampf(_takeoff_t / Tuning.TAKEOFF_DURATION, 0.0, 1.0)
	astronaut.modulate.a = clampf(1.0 - _takeoff_t / 0.4, 0.0, 1.0)
	ship.position.y -= (60.0 + _takeoff_t * 120.0) * delta
	ship.rotation = lerp_angle(ship.rotation, -PI * 0.5, 1.0 - exp(-3.0 * delta))
	ship.advance_visual(delta)
	# 이륙 역재생: 평지가 다시 곡선으로 휘고 카메라가 줌인한다.
	curve_amount = smoothstep(0.0, 1.0, t)
	camera.zoom = camera.zoom.lerp(Vector2.ONE * Tuning.HANDOFF_ZOOM, 1.0 - exp(-2.2 * delta))
	camera.position = camera.position.lerp(ship.position, 1.0 - exp(-4.0 * delta))
	if t >= 1.0:
		_phase = Phase.CHANGING
		GameState.returning_to_space = true
		GameState.return_planet_index = GameState.current_planet
		GameState.return_angle = fposmod(ship.position.x, map_width) / map_width * TAU
		GameState.handoff_zoom = camera.zoom.x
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
	var ground_points := PackedVector2Array()
	var poly := PackedVector2Array()
	if curve_amount <= 0.001:
		# 탐험 중: 미리 계산한 폴리곤을 그대로 사용.
		ground_points = _terrain_points
		poly = _terrain_poly
	else:
		# 모프 중: 미리 계산한 지점에 원호 처짐을 보간해 적용.
		var bottom := POLY_BOTTOM
		for pnt in _terrain_points:
			var gy: float = pnt.y + arc_drop(pnt.x) * curve_amount
			ground_points.append(Vector2(pnt.x, gy))
			bottom = maxf(bottom, gy + TERRAIN_STEP)
		poly = ground_points.duplicate()
		poly.append(Vector2(map_width + Tuning.DRAW_MARGIN, bottom))
		poly.append(Vector2(-Tuning.DRAW_MARGIN, bottom))
	draw_colored_polygon(poly, data.surface_color.darkened(0.35))
	draw_polyline(ground_points, data.surface_color2, 4.0)
	_draw_features()
	if GameState.last_landing_result == Planet.LandingResult.COLLISION:
		var crater_x := landing_x + 130.0
		draw_set_transform(Vector2(crater_x, terrain_draw_y(crater_x)), 0.0, Vector2(1.0, 0.35))
		draw_circle(Vector2.ZERO, 46.0, Color(0.05, 0.04, 0.03, 0.8))
		draw_arc(Vector2.ZERO, 46.0, PI, TAU, 24, data.surface_color2, 3.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 특징과 결정은 축소판에서 보이던 각도 위치와 대응하는 x좌표에 배치된다.
## 가장자리 지형과 특징은 둘레처럼 이어지도록 반대편 복제도 그린다.
func _draw_features() -> void:
	for f in data.features:
		var fx: float = data.feature_x(f["angle"])
		for off in [-map_width, 0.0, map_width]:
			var x: float = fx + off
			if x < -Tuning.DRAW_MARGIN or x > map_width + Tuning.DRAW_MARGIN:
				continue
			_draw_feature_detail(f, x)


func _draw_feature_detail(f: Dictionary, x: float) -> void:
	var s: float = f["size"]
	var base := Vector2(x, terrain_draw_y(x))
	draw_set_transform(base, 0.0, Vector2(s, s))
	var accent := data.accent_color
	var dark := data.surface_color.darkened(0.55)
	match f["kind"]:
		PlanetData.FEATURE_CRYSTAL:
			draw_circle(Vector2(3, 0), 14.0, Color(accent, 0.18))
			draw_colored_polygon(PackedVector2Array([
				Vector2(-9, 0), Vector2(-5, -15), Vector2(-1, 0),
			]), accent.darkened(0.15))
			draw_colored_polygon(PackedVector2Array([
				Vector2(-2, 0), Vector2(3, -24), Vector2(8, 0),
			]), accent)
			draw_colored_polygon(PackedVector2Array([
				Vector2(7, 0), Vector2(11, -13), Vector2(15, 0),
			]), accent.lightened(0.25))
		PlanetData.FEATURE_ICE_SPIRE:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-6, 0), Vector2(0, -34), Vector2(6, 0),
			]), accent.lightened(0.35))
			draw_colored_polygon(PackedVector2Array([
				Vector2(4, 0), Vector2(9, -22), Vector2(14, 0),
			]), accent)
		PlanetData.FEATURE_ROCK:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-12, 0), Vector2(-8, -9), Vector2(1, -13),
				Vector2(10, -6), Vector2(13, 0),
			]), dark)
		PlanetData.FEATURE_CRATER:
			draw_set_transform(base, 0.0, Vector2(s, s * 0.4))
			draw_circle(Vector2.ZERO, 13.0, Color(0.08, 0.06, 0.05, 0.65))
			draw_arc(Vector2.ZERO, 13.0, PI, TAU, 20, data.surface_color2, 2.5)
			draw_set_transform(base, 0.0, Vector2(s, s))
		PlanetData.FEATURE_VENT:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-10, 0), Vector2(-4, -7), Vector2(4, -7), Vector2(10, 0),
			]), dark)
			draw_circle(Vector2(0, -6), 3.2, Color(0.9, 0.4, 0.2, 0.85))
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
