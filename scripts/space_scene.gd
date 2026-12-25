extends Node2D

const SHIP_START := Vector2(200, 360)

@onready var starfield: Node2D = $Starfield
@onready var planet: Planet = $Planet
@onready var ship: Ship = $Ship
@onready var hud: Control = $HUDLayer/HUD
@onready var joystick: Control = $JoystickLayer/VirtualJoystick

var _result_index := -1
var _result_root: Control
var _result_title: Label
var _result_detail: Label


func _ready() -> void:
	_setup_input_actions()
	ship.reset(SHIP_START)
	planet.reset()
	hud.bind(ship, planet)
	starfield.focus = ship.position
	_build_result_screen()
	_result_root.visible = false


func _setup_input_actions() -> void:
	_add_key_action("move_left", [KEY_A, KEY_LEFT])
	_add_key_action("move_right", [KEY_D, KEY_RIGHT])
	_add_key_action("move_up", [KEY_W, KEY_UP])
	_add_key_action("move_down", [KEY_S, KEY_DOWN])


func _add_key_action(action: StringName, keys: Array) -> void:
	if InputMap.has_action(action):
		InputMap.erase_action(action)
	InputMap.add_action(action, 0.2)
	for key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		InputMap.action_add_event(action, event)


func _physics_process(delta: float) -> void:
	if _result_index >= 0:
		return
	ship.apply_thrust(_read_input_direction(), delta)
	ship.apply_acceleration(planet.gravity_at(ship.position), delta)
	ship.integrate(delta)
	starfield.focus = ship.position
	_check_landing()


func _read_input_direction() -> Vector2:
	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if joystick.direction.length_squared() > 0.0001:
		dir = joystick.direction.normalized()
	return dir


func _check_landing() -> void:
	var dist := planet.position.distance_to(ship.position)
	if dist > planet.RADIUS + Ship.SHIP_RADIUS:
		return
	var approach := planet.approach_speed(ship.velocity, ship.position)
	_finish_landing(planet.judge(approach), approach)


func _finish_landing(result: Planet.LandingResult, approach: float) -> void:
	ship.control_enabled = false
	ship.velocity = Vector2.ZERO
	ship.thrusting = false
	planet.landed = true
	match result:
		Planet.LandingResult.ROUGH:
			ship.hull = maxf(ship.hull - Planet.ROUGH_DAMAGE, 0.0)
			_result_index = Planet.LandingResult.GAME_OVER if ship.hull <= 0.0 else Planet.LandingResult.ROUGH
		Planet.LandingResult.COLLISION:
			ship.hull = maxf(ship.hull - Planet.COLLISION_DAMAGE, 0.0)
			_result_index = Planet.LandingResult.GAME_OVER if ship.hull <= 0.0 else Planet.LandingResult.COLLISION
		Planet.LandingResult.GAME_OVER:
			_result_index = Planet.LandingResult.GAME_OVER
		_:
			_result_index = Planet.LandingResult.SAFE
	_show_result(approach)


func _show_result(approach: float) -> void:
	var title := ""
	var detail := ""
	match _result_index:
		Planet.LandingResult.SAFE:
			title = "안전 착륙!"
			detail = "우주선이 무사히 행성에 착륙했습니다."
		Planet.LandingResult.ROUGH:
			title = "거친 착륙"
			detail = "선체에 소량의 손상이 있습니다. (선체 -%d, 남은 선체 %d)" % [Planet.ROUGH_DAMAGE, int(ship.hull)]
		Planet.LandingResult.COLLISION:
			title = "충돌!"
			detail = "선체에 큰 손상이 있습니다. (선체 -%d, 남은 선체 %d)" % [Planet.COLLISION_DAMAGE, int(ship.hull)]
		_:
			title = "게임 오버"
			detail = "과도한 접근 속도로 우주선이 파괴되었습니다. (접근 속도 %d)" % int(approach)
	_result_title.text = title
	_result_detail.text = detail
	_result_root.visible = true


func restart() -> void:
	ship.reset(SHIP_START)
	planet.reset()
	_result_index = -1
	_result_root.visible = false
	starfield.focus = ship.position


func _unhandled_key_input(event: InputEvent) -> void:
	if _result_index >= 0 and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		restart()
		get_viewport().set_input_as_handled()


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
