extends Node2D

const ImpactEffect = preload("res://scripts/impact_effect.gd")

const SHIP_START := Vector2(200, 360)
const RETURN_GRACE := 2.0

enum Phase {
	PLAYING,
	TRANSITION,
	RETURN_TRANSITION,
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
var _contact_local := Vector2.ZERO
var _start_zoom := 1.0
var _start_ship_rot := 0.0
var _target_ship_rot := 0.0
var _target_planet_rot := 0.0
var _start_ship_local := Vector2.ZERO
var _settle_ship_local := Vector2.ZERO
var _camera_offset := Vector2.ZERO
var _impact_effect: Node2D

var _return_t := 0.0
var _return_planet: Planet
var _return_contact_local := Vector2.ZERO
var _return_start_ship_local := Vector2.ZERO
var _return_end_ship_local := Vector2.ZERO
var _return_start_ship_rot := 0.0
var _return_end_ship_rot := 0.0
var _return_planet_rot := 0.0
var _return_camera_offset := Vector2.ZERO
var _return_starfield_start := Vector2.ZERO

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
	camera.zoom = Vector2.ONE
	camera.rotation = 0.0
	if GameState.returning_to_space:
		_start_return_transition()
	else:
		ship.reset(SHIP_START)
		camera.position = ship.position
		starfield.focus = camera.position
	ship.fuel = GameState.fuel
	ship.hull = GameState.hull


func _build_planets() -> void:
	for planet_data in GameState.planets:
		var planet := Planet.new()
		planet.setup(planet_data)
		planet_root.add_child(planet)
		_planets.append(planet)


func _process(delta: float) -> void:
	match _phase:
		Phase.PLAYING:
			_follow_ship(delta)
		Phase.TRANSITION:
			_update_transition(delta)
		Phase.RETURN_TRANSITION:
			_update_return_transition(delta)
	if _phase != Phase.RETURN_TRANSITION:
		starfield.focus = camera.position


func _physics_process(delta: float) -> void:
	if _phase != Phase.PLAYING:
		return
	_landing_grace = maxf(_landing_grace - delta, 0.0)
	ship.set_stick(_read_input_direction())
	ship.braking = _read_brake()
	for planet in _planets:
		ship.apply_acceleration(planet.gravity_at(ship.position), delta)
		planet.apply_atmosphere_drag(ship, delta)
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
	camera.zoom = camera.zoom.lerp(Vector2.ONE, 1.0 - exp(-3.0 * delta))
	camera.position = camera.position.lerp(ship.position, 1.0 - exp(-5.0 * delta))
	camera.rotation = lerp_angle(camera.rotation, 0.0, 1.0 - exp(-2.5 * delta))


func _check_landing() -> void:
	if _landing_grace > 0.0:
		return
	for i in _planets.size():
		var planet: Planet = _planets[i]
		var angle := (ship.position - planet.position).angle()
		var dist := planet.position.distance_to(ship.position)
		if dist <= planet.surface_radius_at(angle) + Ship.SHIP_RADIUS:
			var approach := planet.approach_speed(ship.velocity, ship.position)
			_on_landing(i, planet.judge(approach), approach)
			return


func _on_landing(index: int, result: Planet.LandingResult, approach: float) -> void:
	var planet: Planet = _planets[index]
	ship.velocity = Vector2.ZERO
	ship.thrusting = false
	ship.braking = false
	ship.control_enabled = false
	GameState.fuel = ship.fuel
	var damage := planet.landing_damage(approach)
	if damage > 0.0:
		ship.hull = maxf(ship.hull - damage, 0.0)
	GameState.hull = ship.hull
	if result == Planet.LandingResult.GAME_OVER or ship.hull <= 0.0:
		GameState.hull = 0.0
		_phase = Phase.GAME_OVER
		_show_game_over(approach, result)
		return
	GameState.current_planet = index
	GameState.last_landing_result = result
	GameState.returning_to_space = false
	_start_transition(planet, result, approach)


func _start_transition(planet: Planet, result: Planet.LandingResult, approach: float) -> void:
	_phase = Phase.TRANSITION
	_transition_t = 0.0
	_transition_planet = planet
	_transition_result = result
	_transition_approach = approach
	_contact_normal = (ship.position - planet.position).normalized()
	_contact_point = planet.position + _contact_normal * planet.surface_radius_at(_contact_normal.angle())
	_contact_local = planet.to_local(_contact_point)
	_start_zoom = camera.zoom.x
	_start_ship_rot = ship.rotation
	_start_ship_local = planet.to_local(ship.position)
	_camera_offset = camera.position - _contact_point
	_target_planet_rot = -PI * 0.5 - _contact_normal.angle()
	var tilt := 0.0
	match result:
		Planet.LandingResult.ROUGH:
			tilt = deg_to_rad(8.0)
		Planet.LandingResult.COLLISION:
			tilt = deg_to_rad(18.0)
	_target_ship_rot = -PI * 0.5 + tilt
	_settle_ship_local = _contact_local + _contact_normal * (Tuning.SHIP_TAIL_DROP / Tuning.DETAIL_SCALE)
	if result == Planet.LandingResult.COLLISION:
		planet.add_crater(_contact_local)
		_contact_point = planet.position + _contact_normal * planet.surface_radius_at(_contact_normal.angle())
		_contact_local = planet.to_local(_contact_point)
		_camera_offset = camera.position - _contact_point
		_settle_ship_local = _contact_local + _contact_normal * (Tuning.SHIP_TAIL_DROP / Tuning.DETAIL_SCALE)
	_spawn_impact_effect(planet, approach)


func _spawn_impact_effect(planet: Planet, approach: float) -> void:
	var effect := ImpactEffect.new()
	effect.position = _contact_point
	planet_root.add_child(effect)
	_impact_effect = effect
	var t := clampf((approach - Tuning.SAFE_MAX) / (Tuning.COLLISION_MAX - Tuning.SAFE_MAX), 0.15, 1.0)
	var count := int(lerpf(10.0, 40.0, t))
	var speed := lerpf(80.0, 200.0, t)
	effect.setup(planet.data.surface_color2, count, speed, planet.data.terrain_seed + int(approach))


func _update_transition(delta: float) -> void:
	_transition_t += delta
	var t := clampf(_transition_t / Tuning.TRANSITION_DURATION, 0.0, 1.0)
	var e := smoothstep(0.0, 1.0, t)
	_transition_planet.scale = Vector2.ONE * lerpf(1.0, Tuning.DETAIL_SCALE, e)
	_transition_planet.rotation = lerp_angle(0.0, _target_planet_rot, e)
	var current_contact: Vector2 = _transition_planet.to_global(_contact_local)
	camera.position = current_contact + _camera_offset
	camera.zoom = Vector2.ONE * _start_zoom
	camera.rotation = 0.0
	ship.position = _transition_planet.to_global(_start_ship_local.lerp(_settle_ship_local, e))
	ship.rotation = lerp_angle(_start_ship_rot, _target_ship_rot, smoothstep(0.0, 0.8, t))
	ship.heading = ship.rotation
	if is_instance_valid(_impact_effect):
		_impact_effect.global_position = current_contact
	if t >= 1.0:
		_finish_transition()


func _finish_transition() -> void:
	if _phase != Phase.TRANSITION:
		return
	_phase = Phase.CHANGING
	_transition_planet.scale = Vector2.ONE * Tuning.DETAIL_SCALE
	_transition_planet.rotation = _target_planet_rot
	var final_contact: Vector2 = _transition_planet.to_global(_contact_local)
	camera.position = final_contact + _camera_offset
	ship.position = _transition_planet.to_global(_settle_ship_local)
	ship.rotation = _target_ship_rot
	ship.heading = ship.rotation
	starfield.focus = camera.position
	GameState.handoff_zoom = camera.zoom.x
	GameState.handoff_angle = _contact_normal.angle()
	GameState.handoff_camera_offset = _camera_offset
	GameState.handoff_starfield_focus = starfield.focus
	GameState.request_planet_scene()


func _start_return_transition() -> void:
	_phase = Phase.RETURN_TRANSITION
	_return_t = 0.0
	_return_planet = _planets[GameState.return_planet_index]
	var angle := fposmod(GameState.return_angle, TAU)
	var normal := Vector2.from_angle(angle)
	_return_planet.scale = Vector2.ONE * Tuning.DETAIL_SCALE
	_return_planet.rotation = -PI * 0.5 - angle
	_return_planet_rot = _return_planet.rotation
	_return_contact_local = normal * _return_planet.surface_radius_at(angle)
	var contact: Vector2 = _return_planet.to_global(_return_contact_local)
	camera.position = contact + GameState.handoff_camera_offset
	camera.zoom = Vector2.ONE * GameState.handoff_zoom
	camera.rotation = 0.0
	ship.reset(contact + Vector2(0, -Tuning.TAKEOFF_SHIP_OFFSET))
	ship.rotation = -PI * 0.5
	ship.heading = ship.rotation
	ship.velocity = Vector2.ZERO
	ship.control_enabled = false
	_return_start_ship_local = _return_planet.to_local(ship.position)
	_return_end_ship_local = _return_contact_local + normal * Tuning.TAKEOFF_SHIP_OFFSET
	_return_start_ship_rot = -PI * 0.5
	_return_end_ship_rot = angle
	_return_camera_offset = GameState.handoff_camera_offset
	_return_starfield_start = GameState.handoff_starfield_focus
	starfield.focus = _return_starfield_start
	_landing_grace = RETURN_GRACE


func _update_return_transition(delta: float) -> void:
	_return_t += delta
	var t := clampf(_return_t / Tuning.TRANSITION_DURATION, 0.0, 1.0)
	var e := smoothstep(0.0, 1.0, t)
	_return_planet.scale = Vector2.ONE * lerpf(Tuning.DETAIL_SCALE, 1.0, e)
	_return_planet.rotation = lerp_angle(_return_planet_rot, 0.0, e)
	var current_contact: Vector2 = _return_planet.to_global(_return_contact_local)
	ship.position = _return_planet.to_global(_return_start_ship_local.lerp(_return_end_ship_local, e))
	ship.rotation = lerp_angle(_return_start_ship_rot, _return_end_ship_rot, e)
	ship.heading = ship.rotation
	camera.position = current_contact + _return_camera_offset
	camera.zoom = Vector2.ONE * GameState.handoff_zoom
	camera.rotation = 0.0
	starfield.focus = _return_starfield_start.lerp(camera.position, e)
	if t >= 1.0:
		_finish_return_transition()


func _finish_return_transition() -> void:
	if _phase != Phase.RETURN_TRANSITION:
		return
	_phase = Phase.PLAYING
	_return_planet.scale = Vector2.ONE
	_return_planet.rotation = 0.0
	ship.position = _return_planet.to_global(_return_end_ship_local)
	ship.rotation = _return_end_ship_rot
	ship.heading = ship.rotation
	ship.velocity = Vector2.from_angle(_return_end_ship_rot) * 90.0
	ship.control_enabled = true
	ship.thrusting = false
	ship.braking = false
	_landing_grace = RETURN_GRACE
	GameState.returning_to_space = false
	starfield.focus = camera.position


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
	for planet in _planets:
		planet.reset()
	ship.reset(SHIP_START)
	ship.fuel = GameState.fuel
	ship.hull = GameState.hull
	_phase = Phase.PLAYING
	_landing_grace = 0.0
	camera.zoom = Vector2.ONE
	camera.rotation = 0.0
	camera.position = ship.position
	starfield.focus = camera.position
	_result_root.visible = false


func _show_game_over(approach: float, result: Planet.LandingResult) -> void:
	_result_title.text = "게임 오버"
	if result == Planet.LandingResult.GAME_OVER:
		_result_detail.text = "과도한 접근 속도로 우주선이 파괴되었습니다. (접근 속도 %d)" % int(approach)
	else:
		_result_detail.text = "착륙 충격으로 선체가 파괴되었습니다."
	_result_root.visible = true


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
