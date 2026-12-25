extends Node2D

const ImpactEffect = preload("res://scripts/impact_effect.gd")

const SHIP_START := Vector2(200, 360)
const TRANSITION_DURATION := 1.8
const MAX_TRANSITION_ZOOM := 6.0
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

var _transition_t := 0.0
var _transition_planet: Planet
var _transition_result := Planet.LandingResult.SAFE
var _contact_point := Vector2.ZERO
var _contact_normal := Vector2.ZERO
var _start_zoom := 1.0
var _start_rot := 0.0
var _target_rot := 0.0

var _result_root: Control
var _result_title: Label
var _result_detail: Label


func _ready() -> void:
	_build_planets()
	hud.bind(ship, _planets, camera)
	_build_result_screen()
	_result_root.visible = false
	camera.make_current()
	if GameState.returning_to_space:
		var p: Planet = _planets[GameState.return_planet_index]
		var outward := (SHIP_START - p.position).normalized()
		ship.reset(p.position + outward * (p.data.radius + Ship.SHIP_RADIUS + 70.0))
		ship.velocity = outward * 80.0
		_landing_grace = RETURN_GRACE
		GameState.returning_to_space = false
	else:
		ship.reset(SHIP_START)
	ship.fuel = GameState.fuel
	ship.hull = GameState.hull
	camera.position = ship.position
	starfield.focus = camera.position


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
	ship.apply_thrust(_read_input_direction(), delta)
	for p in _planets:
		ship.apply_acceleration(p.gravity_at(ship.position), delta)
	ship.integrate(delta)
	_check_landing()


func _read_input_direction() -> Vector2:
	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if joystick.direction.length_squared() > 0.0001:
		dir = joystick.direction.normalized()
	return dir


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


func _check_landing() -> void:
	if _landing_grace > 0.0:
		return
	for i in _planets.size():
		var p: Planet = _planets[i]
		var dist := p.position.distance_to(ship.position)
		if dist <= p.data.radius + Ship.SHIP_RADIUS:
			var approach := p.approach_speed(ship.velocity, ship.position)
			_on_landing(i, p.judge(approach), approach)
			return


func _on_landing(index: int, result: Planet.LandingResult, approach: float) -> void:
	var p: Planet = _planets[index]
	ship.velocity = Vector2.ZERO
	ship.thrusting = false
	ship.control_enabled = false
	GameState.fuel = ship.fuel
	if result == Planet.LandingResult.ROUGH:
		ship.hull = maxf(ship.hull - Planet.ROUGH_DAMAGE, 0.0)
	elif result == Planet.LandingResult.COLLISION:
		ship.hull = maxf(ship.hull - Planet.COLLISION_DAMAGE, 0.0)
	GameState.hull = ship.hull
	if result == Planet.LandingResult.GAME_OVER or ship.hull <= 0.0:
		GameState.hull = 0.0
		_phase = Phase.GAME_OVER
		_show_game_over(approach, result)
		return
	GameState.current_planet = index
	GameState.last_landing_result = result
	GameState.returning_to_space = false
	_start_transition(p, result)


func _start_transition(p: Planet, result: Planet.LandingResult) -> void:
	_phase = Phase.TRANSITION
	_transition_t = 0.0
	_transition_planet = p
	_transition_result = result
	_contact_normal = (ship.position - p.position).normalized()
	_contact_point = p.position + _contact_normal * p.data.radius
	_start_zoom = camera.zoom.x
	_start_rot = ship.rotation
	var tilt := 0.0
	match result:
		Planet.LandingResult.ROUGH:
			tilt = deg_to_rad(10.0)
		Planet.LandingResult.COLLISION:
			tilt = deg_to_rad(22.0)
	_target_rot = _contact_normal.angle() + tilt
	if result == Planet.LandingResult.COLLISION:
		p.add_crater(p.to_local(_contact_point))
	_spawn_impact_effect(p, result)


func _spawn_impact_effect(p: Planet, result: Planet.LandingResult) -> void:
	var effect := ImpactEffect.new()
	effect.position = _contact_point
	planet_root.add_child(effect)
	var count := 14
	var speed := 90.0
	match result:
		Planet.LandingResult.ROUGH:
			count = 26
			speed = 140.0
		Planet.LandingResult.COLLISION:
			count = 40
			speed = 200.0
	effect.setup(p.data.surface_color2, count, speed, p.data.terrain_seed + int(_transition_t * 100.0))


func _update_transition(delta: float) -> void:
	_transition_t += delta
	var t := clampf(_transition_t / TRANSITION_DURATION, 0.0, 1.0)
	ship.rotation = lerp_angle(_start_rot, _target_rot, smoothstep(0.0, 0.45, t))
	var focus := ship.position.lerp(_contact_point, smoothstep(0.1, 0.8, t))
	camera.position = camera.position.lerp(focus, 1.0 - exp(-6.0 * delta))
	var zoom_target := lerpf(_start_zoom, MAX_TRANSITION_ZOOM, smoothstep(0.05, 0.9, t))
	camera.zoom = camera.zoom.lerp(Vector2.ONE * zoom_target, 1.0 - exp(-6.0 * delta))
	if _transition_t >= TRANSITION_DURATION:
		_finish_transition()


func _finish_transition() -> void:
	if _phase != Phase.TRANSITION:
		return
	_phase = Phase.CHANGING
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
	camera.position = ship.position
	_result_root.visible = false


func _show_game_over(approach: float, result: Planet.LandingResult) -> void:
	_result_title.text = "게임 오버"
	if result == Planet.LandingResult.GAME_OVER:
		_result_detail.text = "과도한 접근 속도로 우주선이 파괴되었습니다. (접근 속도 %d)" % int(approach)
	else:
		_result_detail.text = "착륙 충격으로 선체가 파괴되었습니다."
	_result_root.visible = true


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
