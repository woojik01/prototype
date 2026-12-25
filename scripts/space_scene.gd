extends Node2D

const ImpactEffect = preload("res://scripts/impact_effect.gd")

const SHIP_START := Vector2(200, 360)
const TRANSITION_DURATION := 1.8
const RETURN_GRACE := 2.0

enum Phase {
	PLAYING,
	TRANSITION,
	CHANGING,
	GAME_OVER,
}

@onready var starfield: Control = $StarfieldLayer/Starfield
@onready var planet_root: Node2D = $Planets
@onready var ship: Ship = $Ship
@onready var camera: Camera2D = $Camera
@onready var hud: Control = $HUDLayer/HUD
@onready var joystick: Control = $JoystickLayer/VirtualJoystick

var _planets: Array = []
var _phase := Phase.PLAYING
var _landing_grace := 0.0
var _brake_button_pressed := false

var _transition_t := 0.0
var _transition_planet: Planet
var _transition_result := Planet.LandingResult.SAFE
var _transition_approach := 0.0
var _contact_point := Vector2.ZERO
var _contact_normal := Vector2.ZERO
var _start_zoom := 1.0
var _start_cam_rot := 0.0
var _target_cam_rot := 0.0
var _start_ship_rot := 0.0
var _target_ship_rot := 0.0
var _start_ship_pos := Vector2.ZERO
var _settle_ship_pos := Vector2.ZERO

var _result_root: Control
var _result_title: Label
var _result_detail: Label


func _ready() -> void:
	_build_planets()
	hud.bind(ship, _planets, camera)
	_build_result_screen()
	_build_brake_button()
	_result_root.visible = false
	camera.make_current()
	if GameState.returning_to_space:
		_place_after_takeoff()
	else:
		ship.reset(SHIP_START)
		camera.rotation = 0.0
	ship.fuel = GameState.fuel
	ship.hull = GameState.hull
	camera.position = ship.position
	starfield.focus = camera.position


## 이륙 역재생: 착륙했던(이륙한) 각도 근처에서 접지된 크기(줌) 그대로 시작.
func _place_after_takeoff() -> void:
	var p: Planet = _planets[GameState.return_planet_index]
	var n := Vector2.from_angle(GameState.return_angle)
	var surf := p.surface_radius_at(GameState.return_angle)
	ship.reset(p.position + n * (surf + Ship.SHIP_RADIUS + 40.0))
	ship.rotation = GameState.return_angle
	ship.heading = GameState.return_angle
	ship.velocity = n * 90.0
	_landing_grace = RETURN_GRACE
	camera.position = ship.position
	camera.zoom = Vector2.ONE * GameState.handoff_zoom
	camera.rotation = GameState.return_angle + PI * 0.5
	GameState.returning_to_space = false


func _build_planets() -> void:
	for data in GameState.planets:
		var p := Planet.new()
		p.setup(data)
		planet_root.add_child(p)
		_planets.append(p)


func _process(delta: float) -> void:
	match _phase:
		Phase.PLAYING:
			_follow_ship(delta)
		Phase.TRANSITION:
			_update_transition(delta)
	starfield.focus = camera.position


func _physics_process(delta: float) -> void:
	if _phase != Phase.PLAYING:
		return
	_landing_grace = maxf(_landing_grace - delta, 0.0)
	ship.set_stick(_read_input_direction())
	ship.braking = _read_brake()
	for p in _planets:
		ship.apply_acceleration(p.gravity_at(ship.position), delta)
		p.apply_atmosphere_drag(ship, delta)
	ship.integrate(delta)
	_check_landing()


func _read_input_direction() -> Vector2:
	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if joystick.direction.length_squared() > 0.0001:
		dir = joystick.direction.normalized()
	return dir


func _read_brake() -> bool:
	return Input.is_action_pressed("brake") or _brake_button_pressed


func _follow_ship(delta: float) -> void:
	var target_zoom := 1.0
	var nearest: Planet = hud.nearest_planet()
	if nearest != null:
		var dist := ship.position.distance_to(nearest.position)
		var zone: float = nearest.gravity_radius() * 1.2
		if dist < zone:
			target_zoom = 1.0 + 0.3 * (1.0 - dist / zone)
	camera.zoom = camera.zoom.lerp(Vector2.ONE * target_zoom, 1.0 - exp(-3.0 * delta))
	camera.position = camera.position.lerp(ship.position, 1.0 - exp(-5.0 * delta))
	# 이륙 복귀 시 착륙 전환에서 돌렸던 카메라 회전을 되돌린다.
	if absf(camera.rotation) > 0.001:
		camera.rotation = lerp_angle(camera.rotation, 0.0, 1.0 - exp(-2.5 * delta))


func _check_landing() -> void:
	if _landing_grace > 0.0:
		return
	for i in _planets.size():
		var p: Planet = _planets[i]
		var ang := (ship.position - p.position).angle()
		var dist := p.position.distance_to(ship.position)
		# 축소판 외곽선(높이 샘플)을 따라가는 실제 표면 반지름으로 접촉 판정.
		if dist <= p.surface_radius_at(ang) + Ship.SHIP_RADIUS:
			var approach := p.approach_speed(ship.velocity, ship.position)
			_on_landing(i, p.judge(approach), approach)
			return


func _on_landing(index: int, result: Planet.LandingResult, approach: float) -> void:
	var p: Planet = _planets[index]
	ship.velocity = Vector2.ZERO
	ship.thrusting = false
	ship.braking = false
	ship.control_enabled = false
	GameState.fuel = ship.fuel
	# 판정은 접촉 순간 한 번만: 이후 물리가 멈춰 손상이 중복 적용되지 않는다.
	var dmg := p.landing_damage(approach)
	if dmg > 0.0:
		ship.hull = maxf(ship.hull - dmg, 0.0)
	GameState.hull = ship.hull
	if result == Planet.LandingResult.GAME_OVER or ship.hull <= 0.0:
		GameState.hull = 0.0
		_phase = Phase.GAME_OVER
		_show_game_over(approach, result)
		return
	GameState.current_planet = index
	GameState.last_landing_result = result
	GameState.returning_to_space = false
	_start_transition(p, result, approach)


func _start_transition(p: Planet, result: Planet.LandingResult, approach: float) -> void:
	_phase = Phase.TRANSITION
	_transition_t = 0.0
	_transition_planet = p
	_transition_result = result
	_transition_approach = approach
	_contact_normal = (ship.position - p.position).normalized()
	_contact_point = p.position + _contact_normal * p.surface_radius_at(_contact_normal.angle())
	_start_zoom = camera.zoom.x
	_start_cam_rot = camera.rotation
	# 표면 접선이 수평이 되도록 카메라를 회전시킨다.
	_target_cam_rot = _contact_normal.angle() + PI * 0.5
	_start_ship_rot = ship.rotation
	var tilt := 0.0
	match result:
		Planet.LandingResult.ROUGH:
			tilt = deg_to_rad(10.0)
		Planet.LandingResult.COLLISION:
			tilt = deg_to_rad(22.0)
	_target_ship_rot = _contact_normal.angle() + tilt
	_start_ship_pos = ship.position
	# 착륙 장비가 접촉 지점에 닿는 최종 자세.
	_settle_ship_pos = _contact_point + _contact_normal * Tuning.SHIP_TAIL_DROP
	if result == Planet.LandingResult.COLLISION:
		p.add_crater(p.to_local(_contact_point))
	_spawn_impact_effect(p, approach)


func _spawn_impact_effect(p: Planet, approach: float) -> void:
	var effect := ImpactEffect.new()
	effect.position = _contact_point
	planet_root.add_child(effect)
	# 먼지/불꽃 세기는 접근 속도에 비례하되 과하지 않게.
	var t := clampf((approach - Tuning.SAFE_MAX) / (Tuning.COLLISION_MAX - Tuning.SAFE_MAX), 0.15, 1.0)
	var count := int(lerpf(10.0, 40.0, t))
	var speed := lerpf(80.0, 200.0, t)
	effect.setup(p.data.surface_color2, count, speed, p.data.terrain_seed + int(approach))


func _update_transition(delta: float) -> void:
	_transition_t += delta
	var t := clampf(_transition_t / TRANSITION_DURATION, 0.0, 1.0)
	ship.rotation = lerp_angle(_start_ship_rot, _target_ship_rot, smoothstep(0.0, 0.45, t))
	ship.position = _start_ship_pos.lerp(_settle_ship_pos, smoothstep(0.3, 0.9, t))
	camera.position = camera.position.lerp(_contact_point, 1.0 - exp(-6.0 * delta))
	var zoom_target := lerpf(_start_zoom, Tuning.HANDOFF_ZOOM, smoothstep(0.05, 0.9, t))
	camera.zoom = camera.zoom.lerp(Vector2.ONE * zoom_target, 1.0 - exp(-6.0 * delta))
	camera.rotation = lerp_angle(_start_cam_rot, _target_cam_rot, smoothstep(0.1, 0.7, t))
	if _transition_t >= TRANSITION_DURATION:
		_finish_transition()


func _finish_transition() -> void:
	if _phase != Phase.TRANSITION:
		return
	_phase = Phase.CHANGING
	# 상세 맵으로 갈라 끼울 때 크기 연속성을 유지하기 위해 현재 줌을 넘긴다.
	GameState.handoff_zoom = camera.zoom.x
	GameState.handoff_angle = _contact_normal.angle()
	GameState.request_planet_scene()


func _unhandled_input(event: InputEvent) -> void:
	if _phase == Phase.TRANSITION and _transition_t > 0.5 and _is_skip_event(event):
		_finish_transition()
		get_viewport().set_input_as_handled()
	elif _phase == Phase.GAME_OVER and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		restart()
		get_viewport().set_input_as_handled()


func _is_skip_event(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ENTER:
		return true
	if event is InputEventScreenTouch and event.pressed:
		return true
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		return true
	return false


func restart() -> void:
	GameState.reset_progress()
	for p in _planets:
		p.reset()
	ship.reset(SHIP_START)
	ship.fuel = GameState.fuel
	ship.hull = GameState.hull
	_phase = Phase.PLAYING
	_landing_grace = 0.0
	camera.zoom = Vector2.ONE
	camera.rotation = 0.0
	camera.position = ship.position
	_result_root.visible = false


func _show_game_over(approach: float, result: Planet.LandingResult) -> void:
	_result_title.text = "게임 오버"
	if result == Planet.LandingResult.GAME_OVER:
		_result_detail.text = "과도한 접근 속도로 우주선이 파괴되었습니다. (접근 속도 %d)" % int(approach)
	else:
		_result_detail.text = "착륙 충격으로 선체가 파괴되었습니다."
	_result_root.visible = true


## 모바일 브레이크 버튼: 조이스틱(좌하단)과 접근 속도 게이지(하단 중앙)를 가리지 않게 우측에 둔다.
func _build_brake_button() -> void:
	if not DisplayServer.is_touchscreen_available():
		return
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	var button := Button.new()
	button.text = "브레이크"
	var font := _make_korean_font()
	button.add_theme_font_override("font", font)
	button.add_theme_font_size_override("font_size", 20)
	layer.add_child(button)
	button.anchor_left = 1.0
	button.anchor_right = 1.0
	button.anchor_top = 1.0
	button.anchor_bottom = 1.0
	button.offset_left = -180.0
	button.offset_right = -30.0
	button.offset_top = -230.0
	button.offset_bottom = -170.0
	button.button_down.connect(func() -> void: _brake_button_pressed = true)
	button.button_up.connect(func() -> void: _brake_button_pressed = false)


func _build_result_screen() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_result_root = Control.new()
	layer.add_child(_result_root)
	_result_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_root.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 24)
	center.add_child(box)
	var font := _make_korean_font()
	_result_title = Label.new()
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_title.add_theme_font_override("font", font)
	_result_title.add_theme_font_size_override("font_size", 48)
	box.add_child(_result_title)
	_result_detail = Label.new()
	_result_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_detail.add_theme_font_override("font", font)
	_result_detail.add_theme_font_size_override("font_size", 22)
	box.add_child(_result_detail)
	var button_center := CenterContainer.new()
	box.add_child(button_center)
	var button := Button.new()
	button.text = "다시 시작 (R)"
	button.custom_minimum_size = Vector2(260, 56)
	button.add_theme_font_override("font", font)
	button.add_theme_font_size_override("font_size", 22)
	button.pressed.connect(restart)
	button_center.add_child(button)


func _make_korean_font() -> Font:
	var system_font := SystemFont.new()
	system_font.font_names = PackedStringArray([
		"Noto Sans CJK KR", "Noto Sans KR", "Malgun Gothic",
		"Apple SD Gothic Neo", "NanumGothic", "sans-serif",
	])
	system_font.allow_system_fallback = true
	return system_font
