extends Node2D

const ImpactEffect = preload("res://scripts/impact_effect.gd")
const ResourceNodeScript = preload("res://scripts/resource_node.gd")
const MiningControllerScript = preload("res://scripts/mining_controller.gd")
const MiningEffectScript = preload("res://scripts/mining_effect.gd")
const UIStyle = preload("res://scripts/ui_style.gd")
const HudScript = preload("res://scripts/hud.gd")
const CraftingPanelScript = preload("res://scripts/crafting_panel.gd")
const PauseMenuScript = preload("res://scripts/pause_menu.gd")
const ExplorationSiteScript = preload("res://scripts/exploration_site.gd")
const INTERACT_RANGE := Tuning.SHIP_INTERACT_RANGE
const VISIBLE_ARC := 1.0

enum Phase {
	LANDING,
	EXPLORE,
	TAKEOFF,
	CHANGING,
	WRECK,
}

@onready var starfield: Control = $StarfieldLayer/Starfield
@onready var sky: Control = $SkyLayer/Sky
@onready var backdrop: Control = $SkyLayer/Backdrop
@onready var ship: Ship = $Ship
@onready var astronaut: Astronaut = $Astronaut
@onready var camera: Camera2D = $Camera
@onready var joystick: Control = $JoystickLayer/VirtualJoystick
@onready var resource_nodes_root: Node2D = $ResourceNodes
@onready var resource_hud: Control = $ResourceHUDLayer/ResourceHUD

var data: PlanetData
var _comet_travel := Vector2.ZERO

var _phase := Phase.LANDING
var _pause_menu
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
var _prompt_panel: PanelContainer
var _name_panel: PanelContainer
var _jump_button: Button
var _interact_button: Button
var _craft_button: Button
var _touch_input_active := false
var _status_hud: Control
var _status_layer: CanvasLayer
var _crafting_panel: Control
var _crafting_layer: CanvasLayer
var _notice_label: Label
var _notice_time := 0.0
var _dust: Node2D
var _ui_layer: CanvasLayer
var _resource_nodes: Array = []
var _mining_controller: MiningController
var _mining_effect: MiningEffect
var _mining_button: Button
var _mining_progress_bar: ProgressBar
var _mining_button_pressed := false
var _mining_input := 0.0
var _jump_button_requested := false
var _pickup_label: Label
## 조사 가능 거리(호 길이). 이 밖에서는 조사 프롬프트가 뜨지 않는다.
const LANDMARK_INVESTIGATE_ARC := 170.0
## R14: 조사 지점에 다가가 길게 누르면 관측이 시작되는 거리(px).
const SITE_INVESTIGATE_ARC := 210.0
## R14: 이 거리 안에 들어오면 지표 스캔 알림을 한 번 띄운다(px).
const SITE_NOTICE_ARC := 1800.0
var _pickup_time := 0.0
var _pickup_duration := 1.0
var _wreck_timer := 0.0

# --- R14: 조사 지점·지표 흔적 ------------------------------------------------
var _sites_root: Node2D
var _sites: Array = []
var _active_site_index := -1
var _site_progress := 0.0
var _announced_site := ""
var _scars: Array = []
var _was_mining := false
## R12: 얼음 신호 연출용 시간. 그리기만 쓰고 게임 상태에는 영향이 없다.
var _visual_time := 0.0
## R13 채집 타격감: 남은 흔들림 시간과 세기. 카메라 offset만 건드린다.
var _shake_time := 0.0
var _shake_duration := Tuning.MINING_SHAKE_DURATION
var _shake_strength := 0.0


func _ready() -> void:
	if not GameState.discovery_logged.is_connected(_on_discovery_logged):
		GameState.discovery_logged.connect(_on_discovery_logged)
	_touch_input_active = GameState.touch_input_enabled()
	GameState.player_in_ship = false
	GameState.current_scene_kind = "planet"
	data = GameState.landable_bodies[GameState.current_planet]
	# R10: 표면 장면에 들어올 때 이 행성의 지형·랜드마크·노드를 만든다.
	data.ensure_surface()
	_landing_angle = fposmod(GameState.handoff_ship_angle, TAU)
	_focus_angle = fposmod(GameState.handoff_angle, TAU)
	# R4 이어하기: 저장된 표면 각도에서 착륙 연출 없이 바로 걷기 상태로 시작한다.
	var restoring := GameState.restore_pending and GameState.restore_surface_angle >= 0.0
	if restoring:
		_landing_angle = fposmod(GameState.restore_surface_angle, TAU)
		_focus_angle = _landing_angle
	_contact_screen = GameState.handoff_contact_screen
	sky.setup(data)
	backdrop.setup(data)
	starfield.focus = GameState.handoff_starfield_focus
	_starfield_start = starfield.focus
	astronaut.center = Vector2.ZERO
	astronaut.surface_radius = data.surface_radius
	astronaut.height_query = Callable(data, "height_at")
	astronaut.gravity = Tuning.BASE_GRAVITY * data.gravity_scale
	astronaut.walk_speed = Tuning.WALK_SPEED
	astronaut.jump_speed = Tuning.JUMP_SPEED
	astronaut.physics_enabled = false
	astronaut.set_polar_state(_focus_angle)
	astronaut.flip_facing(-1)
	_build_surface()
	_build_resource_nodes()
	_build_sites()
	_place_ship()
	_build_ui()
	_build_status_hud()
	_build_crafting_panel()
	_build_mining_system()
	_build_pause_menu()
	if not GameState.rescue_requested.is_connected(_on_rescue_requested):
		GameState.rescue_requested.connect(_on_rescue_requested)
	resource_hud.panel_offset = Vector2(16, 274)
	resource_hud.set_active_planet(GameState.current_planet)
	resource_hud.visible = false
	_ui_layer.visible = false
	camera.make_current()
	_set_camera_for_focus(_focus_angle, 1.0)
	sky.atmosphere_strength = 0.85
	if not restoring:
		_spawn_landing_dust()
	if data.body_type == "comet":
		_show_notice("혜성 · 산소 소모 빠름")
	GameState.surface_angle = _focus_angle
	if restoring:
		GameState.restore_pending = false
		GameState.restore_surface_angle = -1.0
		_finish_landing()


func _build_status_hud() -> void:
	_status_layer = CanvasLayer.new()
	_status_layer.layer = 2
	add_child(_status_layer)
	_status_hud = HudScript.new()
	_status_hud.show_navigation = false
	_status_layer.add_child(_status_hud)
	_status_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_status_hud.offset_top = 52.0
	_status_hud.bind(ship, [], camera)
	_status_hud.visible = false


func _can_pause() -> bool:
	return _phase != Phase.CHANGING


func _build_pause_menu() -> void:
	_pause_menu = PauseMenuScript.new()
	add_child(_pause_menu)


func _build_crafting_panel() -> void:
	_crafting_layer = CanvasLayer.new()
	_crafting_layer.layer = 8
	add_child(_crafting_layer)
	_crafting_panel = CraftingPanelScript.new()
	_crafting_layer.add_child(_crafting_panel)
	_crafting_panel.craft_requested.connect(_craft_recipe)
	_crafting_panel.close_requested.connect(_close_crafting)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_set_touch_input(true)
	elif event is InputEventKey and event.pressed and not event.echo:
		_set_touch_input(false)
		if event.is_action_pressed("craft"):
			_toggle_crafting()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE and _is_crafting_open():
			_close_crafting()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE and _can_pause():
			_pause_menu.open()
			get_viewport().set_input_as_handled()
		elif _is_crafting_open() and event.keycode == KEY_TAB:
			_crafting_panel.turn_page(-1 if event.shift_pressed else 1)
			get_viewport().set_input_as_handled()
		elif _is_crafting_open() and event.keycode >= KEY_0 and event.keycode <= KEY_9:
			var digit: int = event.keycode - KEY_0
			if digit == 0:
				digit = 10
			var shortcut_index: int = _crafting_panel.recipe_for_shortcut(digit)
			if shortcut_index >= 0:
				_craft_recipe(shortcut_index)
			get_viewport().set_input_as_handled()


func _set_touch_input(value: bool) -> void:
	if GameState.touch_mode != "auto":
		return
	if _touch_input_active == value:
		return
	_touch_input_active = value
	_apply_input_mode()
	_update_prompt()


func _apply_input_mode() -> void:
	var exploring := _phase == Phase.EXPLORE and not _is_crafting_open()
	if joystick != null:
		joystick.visible = _touch_input_active and exploring
	if _jump_button != null:
		_jump_button.visible = _touch_input_active and exploring
	if _interact_button != null:
		_interact_button.visible = _touch_input_active and exploring
	if _craft_button != null:
		_craft_button.visible = _touch_input_active and exploring and _can_craft_here()
	if _pause_menu != null:
		_pause_menu.set_pause_button_visible(_touch_input_active and _can_pause())


func _build_resource_nodes() -> void:
	_resource_nodes.clear()
	var angles: Array = data.node_angles
	for i in angles.size():
		var node := ResourceNodeScript.new()
		resource_nodes_root.add_child(node)
		node.setup(data, i, angles[i], GameState.get_resource_node_state(data.id, i))
		_resource_nodes.append(node)


func _build_mining_system() -> void:
	_mining_controller = MiningControllerScript.new()
	add_child(_mining_controller)
	_mining_controller.setup(astronaut, _resource_nodes)
	_mining_controller.resource_collected.connect(_on_resource_collected)
	_mining_effect = MiningEffectScript.new()
	add_child(_mining_effect)


func _build_surface() -> void:
	_surface_points = PackedVector2Array()
	for i in Tuning.SAMPLE_COUNT:
		var angle := TAU * float(i) / float(Tuning.SAMPLE_COUNT)
		_surface_points.append(_surface_point(angle))
	_surface_closed = _surface_points.duplicate()
	_surface_closed.append(_surface_points[0])


func _surface_point(angle: float) -> Vector2:
	return Vector2.from_angle(angle) * (data.surface_radius + data.height_at(angle))


func _set_camera_for_focus(focus_angle: float, zoom_value: float) -> void:
	camera.rotation = focus_angle + PI * 0.5
	camera.zoom = Vector2.ONE * zoom_value
	camera.position = _surface_point(focus_angle)
	camera.offset = Vector2.ZERO
	camera.force_update_scroll()
	_anchor_contact(_surface_point(focus_angle), _contact_screen)
	camera.offset = _shake_offset()


func _anchor_contact(point: Vector2, desired_screen: Vector2) -> void:
	var canvas := get_viewport().get_canvas_transform()
	var center := get_viewport().get_visible_rect().size * 0.5
	var current_screen := canvas * point - center
	var basis := Transform2D(canvas.x, canvas.y, Vector2.ZERO)
	camera.position += basis.affine_inverse() * (current_screen - desired_screen)
	camera.force_update_scroll()


## R13 채집 타격감: 짧게 흔들리고 빠르게 잦아든다. 게임 상태에는 영향이 없다.
func _add_camera_shake(strength: float, duration: float = Tuning.MINING_SHAKE_DURATION) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_duration = maxf(duration, 0.01)
	_shake_time = _shake_duration


func _shake_offset() -> Vector2:
	if _shake_time <= 0.0 or _shake_strength <= 0.0:
		return Vector2.ZERO
	var falloff := _shake_time / maxf(_shake_duration, 0.001)
	var amplitude := _shake_strength * falloff * falloff
	return Vector2(sin(_visual_time * 96.0), cos(_visual_time * 71.0)) * amplitude


func _space_zoom() -> float:
	return data.surface_radius / maxf(data.radius, 1.0)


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
	ship.sync_fuel_capacity()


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
	effect.setup(data.surface_color_at(_landing_angle), count, speed, data.terrain_seed + 91)


func _oxygen_drain_active() -> bool:
	return _phase == Phase.EXPLORE and astronaut.physics_enabled and not _is_crafting_open() and not GameState.player_in_ship


func _process(delta: float) -> void:
	_visual_time += delta
	_shake_time = maxf(_shake_time - delta, 0.0)
	if _shake_time <= 0.0:
		_shake_strength = 0.0
	GameState.current_scene_kind = "planet"
	GameState.surface_angle = _focus_angle
	var drain_active := _oxygen_drain_active()
	_advance_comet_surface(delta)
	match _phase:
		Phase.LANDING:
			_update_landing(delta)
		Phase.EXPLORE:
			_update_explore(delta)
		Phase.TAKEOFF:
			_update_takeoff(delta)
		Phase.WRECK:
			_wreck_timer = maxf(_wreck_timer - delta, 0.0)
			if _wreck_timer <= 0.0:
				_resolve_wreck()
	var oxygen_multiplier := Tuning.COMET_OXYGEN_MULTIPLIER if data.body_type == "comet" else 1.0
	GameState.drain_oxygen(delta, drain_active, oxygen_multiplier)
	_update_sky()
	_update_backdrop(delta)
	_update_sites(delta)
	_update_prompt()
	_update_mining_visual()
	_update_pickup(delta)
	_update_notice(delta)
	queue_redraw()


func _advance_comet_surface(delta: float) -> void:
	if data == null or data.body_type != "comet" or _phase == Phase.CHANGING:
		return
	var motion := data.advance_comet(delta)
	_comet_travel += motion
	position = _comet_travel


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
	_mining_controller.set_enabled(true)
	_explore_blend = 0.0
	_ui_layer.visible = true
	_status_hud.visible = true
	resource_hud.visible = true
	_apply_input_mode()
	# R12: 표면에서 쓸 수 있는 조작만 한 줄로 알려준다(한 번만).
	_status_hud.show_hint(GameState.hint_request(FlightHints.LANDING_CONTROLS))
	# R12: 방금 착륙이 왜 손상을 줬는지(또는 첫 착륙 보정이었는지) 표면에서 바로 알린다.
	if not GameState.last_landing_cause.is_empty():
		_status_hud.notify_damage(GameState.last_landing_cause, GameState.last_landing_damage)
		# 한 번 보여 준 뒤 비운다. 저장에서 복귀했을 때 지난 착륙 문구가 다시 뜨지 않게 한다.
		GameState.last_landing_cause = ""
		GameState.last_landing_damage = 0
	# R14: 착륙 직후 "어디로 걸어갈 것인가"를 알려 준다.
	# 다른 알림(혜성 경고 등)이 떠 있으면 그대로 두고, 지점 안내는 표식과 프롬프트가 맡는다.
	if _notice_time <= 0.0:
		_announce_nearest_site()
	GameState.request_autosave("landing")


func _update_explore(delta: float) -> void:
	_focus_angle = astronaut.theta
	resource_hud.set_active_resource(data.resource_at_angle(astronaut.theta))
	camera.zoom = Vector2.ONE
	_set_camera_for_focus(_focus_angle, 1.0)
	_explore_blend = minf(_explore_blend + delta, 1.0)
	starfield.focus = _starfield_start.lerp(camera.position, _explore_blend)


func _physics_process(delta: float) -> void:
	if _is_crafting_open():
		_mining_input = 0.0
		astronaut.move_axis = 0.0
		astronaut.sprint_scale = 1.0
		_jump_button_requested = false
		return
	if _phase != Phase.EXPLORE:
		_mining_input = 0.0
		astronaut.sprint_scale = 1.0
		return
	var move_axis := _read_move_axis()
	astronaut.sprint_scale = Tuning.SURFACE_SPRINT_SCALE if _sprint_pressed(move_axis) else 1.0
	var jump_pressed := Input.is_action_just_pressed("jump") or _jump_button_requested
	_jump_button_requested = false
	if Input.is_action_just_pressed("interact"):
		try_takeoff()
		return
	if jump_pressed:
		astronaut.request_jump()
	astronaut.move_axis = move_axis
	# R3: 채굴 대상이 없을 때 F를 짧게 누르면 표면 랜드마크를 조사한다.
	if Input.is_action_just_pressed("mine") and (_mining_controller.current_node == null or not _nearest_ice_signal().is_empty()):
		_try_investigate_landmark()
	_mining_input = 1.0 if Input.is_action_pressed("mine") or _mining_button_pressed else 0.0
	_mining_controller.update_mining(delta, _mining_input, move_axis, jump_pressed, astronaut.on_floor)
	# R14: 채굴 대상이 없을 때의 길게 누르기는 "조사 지점 관측"으로 이어진다.
	_update_site_interaction(delta)


func _read_move_axis() -> float:
	var axis := Input.get_axis("move_left", "move_right")
	if absf(joystick.direction.x) > 0.01:
		axis = joystick.direction.x
	return axis


## R13 대시: 눌러야 빨라진다. 기본 보행 속도는 건드리지 않는다.
## 터치에서는 조이스틱을 끝까지 미는 것으로 같은 효과를 낸다.
func _sprint_pressed(move_axis: float) -> bool:
	if absf(move_axis) < Tuning.INPUT_DEADZONE:
		return false
	if Input.is_action_pressed("sprint"):
		return true
	return joystick.direction.length() >= Tuning.SURFACE_SPRINT_JOYSTICK_THRESHOLD


func _is_crafting_open() -> bool:
	return _crafting_panel != null and _crafting_panel.visible


func _can_craft_here() -> bool:
	if astronaut == null or ship == null:
		return false
	return GameState.can_open_crafting(astronaut.position.distance_to(ship.position))


func _toggle_crafting() -> void:
	if _phase != Phase.EXPLORE:
		return
	if _is_crafting_open():
		_close_crafting()
		return
	if not _can_craft_here():
		_show_notice("제작은 우주선 근처에서만 가능")
		return
	_open_crafting()


func _open_crafting() -> void:
	if _is_crafting_open() or not _can_craft_here():
		return
	_mining_controller.cancel()
	_mining_button_pressed = false
	_jump_button_requested = false
	astronaut.move_axis = 0.0
	_crafting_panel.open_panel()
	_apply_input_mode()
	_update_prompt()


func _close_crafting() -> void:
	if _crafting_panel == null:
		return
	_crafting_panel.close_panel()
	_apply_input_mode()
	_update_prompt()


func _craft_recipe(recipe_index: int) -> void:
	if not _is_crafting_open():
		return
	var result := GameState.craft_recipe(recipe_index)
	ship.fuel = GameState.fuel
	ship.hull = GameState.hull
	ship.sync_fuel_capacity()
	if _mining_controller != null:
		_mining_controller.refresh_equipment()
	if bool(result["success"]):
		_crafting_panel.show_feedback(String(result["feedback"]))
		GameState.request_autosave("craft")
	else:
		_crafting_panel.show_feedback(String(result["reason"]))
	_crafting_panel.refresh()


## R10 표면에서의 발견 알림(랜드마크 조사·희귀 자원 채집).
func _on_discovery_logged(category: String, display_name: String) -> void:
	match category:
		"landmarks":
			_show_notice("항해 일지 · 랜드마크 %s" % display_name)
		"resources":
			_show_notice("항해 일지 · 희귀 자원 %s" % display_name)


func _show_notice(message: String) -> void:
	if _notice_label == null:
		return
	_notice_label.text = message
	_notice_time = 2.5
	_notice_label.visible = true
	_update_notice(0.0)


func _update_notice(delta: float) -> void:
	if _notice_time <= 0.0:
		return
	_notice_time = maxf(_notice_time - delta, 0.0)
	if _notice_time <= 0.0:
		_notice_label.visible = false
		return
	var viewport_size := get_viewport_rect().size
	var label_size := _notice_label.get_combined_minimum_size()
	label_size.x = maxf(label_size.x, 420.0)
	_notice_label.size = label_size
	_notice_label.position = Vector2((viewport_size.x - label_size.x) * 0.5, 76.0)
	_notice_label.modulate.a = clampf(_notice_time * 2.0, 0.0, 1.0)


## R12: 지금 발밑에 있는, 아직 조사하지 않은 얼음 아래의 신호.
func _nearest_ice_signal() -> Dictionary:
	if _phase != Phase.EXPLORE or astronaut == null or data == null:
		return {}
	for index in data.landmarks.size():
		var landmark: Dictionary = data.landmarks[index]
		if String(landmark["kind"]) != PlanetData.ICE_SIGNAL_KIND:
			continue
		var key := "%s:%d" % [String(data.id), index]
		if GameState.landmark_investigated(key):
			continue
		var delta: float = data.angle_delta(astronaut.theta, float(landmark["angle"]))
		if absf(delta) * data.surface_radius <= LANDMARK_INVESTIGATE_ARC:
			return {"index": index, "kind": String(landmark["kind"]), "key": key}
	return {}


## 현재 서 있는 곳에서 가장 가까운, 아직 조사하지 않은 랜드마크.
func _nearest_landmark() -> Dictionary:
	# R12: 얼음 아래의 신호는 발밑에 있으면 다른 랜드마크보다 먼저 조사 대상이 된다.
	# 자원 노드가 사거리에 있어도 조사가 막히지 않게 하기 위한 우선순위다.
	var signal_landmark := _nearest_ice_signal()
	if not signal_landmark.is_empty():
		return signal_landmark
	var best := {}
	var best_arc := LANDMARK_INVESTIGATE_ARC
	for index in data.landmarks.size():
		var landmark: Dictionary = data.landmarks[index]
		var key := "%s:%d" % [String(data.id), index]
		if GameState.landmark_investigated(key):
			continue
		var delta: float = data.angle_delta(astronaut.theta, float(landmark["angle"]))
		var arc := absf(delta) * data.surface_radius
		if arc < best_arc:
			best_arc = arc
			best = {"index": index, "kind": String(landmark["kind"]), "key": key}
	return best


## R3 발견 경로: 표면 랜드마크 조사. 처음 조사하는 곳만 지식 조각을 준다.
func _try_investigate_landmark() -> void:
	if _phase != Phase.EXPLORE or not astronaut.on_floor:
		return
	var landmark := _nearest_landmark()
	if landmark.is_empty():
		return
	var result := GameState.investigate_landmark(String(data.id), int(landmark["index"]), String(landmark["kind"]))
	GameState.request_autosave("landmark")
	var fragment: Dictionary = result.get("fragment", {})
	var signal_reward: Dictionary = result.get("ice_signal", {})
	if not signal_reward.is_empty():
		# R12: 얼음 아래 신호는 발견 기록 + 엑시움 + 스캐너 설계로 이어진다.
		_show_notice("얼음 아래의 신호 · 엑시움 +%d · %s 설계" % [
			int(signal_reward["exium"]), String(signal_reward["recipe_name"]),
		])
	elif bool(fragment.get("added", false)):
		_show_notice("조사 완료 · 데이터 조각 확보")
	else:
		_show_notice("조사 완료")
	_update_prompt()


func _update_prompt() -> void:
	if _prompt == null or _mining_button == null or _prompt_panel == null:
		return
	if _phase != Phase.EXPLORE or _is_crafting_open():
		_prompt.visible = false
		_prompt_panel.visible = false
		_mining_button.visible = false
		if _craft_button != null:
			_craft_button.visible = false
		_mining_button_pressed = false
		return
	var node: ResourceNode = _mining_controller.current_node
	var can_mine := node != null and not node.is_depleted() and astronaut.on_floor
	var can_takeoff := astronaut.position.distance_to(ship.position) <= INTERACT_RANGE
	var can_craft := _can_craft_here()
	var landmark := _nearest_landmark()
	var can_investigate := not landmark.is_empty() and not can_mine and astronaut.on_floor
	var site_target := _nearest_site_target()
	var blocked: ResourceNode = _mining_controller.blocked_node if _mining_controller != null else null
	var drill_short := blocked != null and not can_mine
	var lines: Array[String] = []
	var signal_landmark := _nearest_ice_signal()
	if not signal_landmark.is_empty():
		lines.append("[조사] 얼음 아래의 신호" if _is_touch_layout() else "[F] 조사 · 얼음 아래의 신호")
	elif can_mine:
		lines.append("[채굴] 길게 누르기" if _is_touch_layout() else "[F] 길게 눌러 채굴")
		_status_hud.show_hint(GameState.hint_request(FlightHints.MINING))
	elif drill_short:
		# 등급이 모자란 자원은 숨기지 않고 필요한 등급을 알려준다.
		var grade := GameState.required_drill_grade(blocked.resource_id)
		lines.append("드릴 %s 필요 · %s" % [Equipment.ROMAN[clampi(grade, 0, Equipment.ROMAN.size() - 1)], blocked.resource_display_name])
	elif can_investigate:
		lines.append("[조사]" if _is_touch_layout() else "[F] 조사")
	elif site_target >= 0:
		# R14: 조사 지점은 이름과 진행률을 함께 보여 준다. 무엇을 조사하는지 알 수 있어야 한다.
		var site_entry := _site_entry(site_target)
		if not site_entry.is_empty():
			var site_label := String(site_entry.get("label", ""))
			var site_ratio := clampf(_site_progress / maxf(_site_hold_duration(site_target), 0.01), 0.0, 1.0)
			if site_ratio > 0.02:
				lines.append("[조사] %s · %d%%" % [site_label, int(site_ratio * 100.0)])
			elif _is_touch_layout():
				lines.append("[조사] %s · 길게 눌러 관측" % site_label)
			else:
				lines.append("[F] 길게 눌러 조사 · %s" % site_label)
	if can_takeoff:
		lines.append("[이륙]" if _is_touch_layout() else "[E] 이륙")
	if can_craft:
		lines.append("[제작] 패널" if _is_touch_layout() else "[C] 제작")
		_status_hud.show_hint(GameState.hint_request(FlightHints.CRAFTING))
	_mining_button.visible = can_mine and _touch_input_active
	if _craft_button != null:
		_craft_button.visible = can_craft and _touch_input_active
	# R12: 아직 첫 자원을 캐지 않았다면, 가장 가까운 자원 노드까지의 방향과 거리를 알려준다.
	# 노드가 사거리 밖이라 "[F] 채굴" 안내가 뜨지 않는 구간에서만 나온다.
	if not can_mine and GameState.mining_count == 0:
		var resource_hint := _nearest_resource_hint()
		if not resource_hint.is_empty():
			lines.append(resource_hint)
	if lines.is_empty():
		_prompt.visible = false
		_prompt_panel.visible = false
		return
	var prompt_text := ""
	for i in lines.size():
		if i > 0:
			prompt_text += "\n"
		prompt_text += lines[i]
	_prompt.text = prompt_text
	_prompt.visible = true
	_prompt_panel.visible = true
	_position_prompt_panel()


## R12: 가장 가까운 남은 자원 노드의 방향·거리. 채굴 사거리 근처면 빈 문자열.
func _nearest_resource_hint() -> String:
	if _resource_nodes.is_empty() or astronaut == null:
		return ""
	var best_distance := INF
	var best_delta := 0.0
	for node in _resource_nodes:
		if node == null or node.is_depleted():
			continue
		var delta: float = data.angle_delta(node.angle, astronaut.theta)
		var arc := absf(delta) * data.surface_radius
		if arc < best_distance:
			best_distance = arc
			best_delta = delta
	if best_distance == INF or best_distance <= MiningControllerScript.MINING_RANGE * 2.0:
		return ""
	var side := "오른쪽" if best_delta > 0.0 else "왼쪽"
	return "가장 가까운 자원 · %s %d m" % [side, int(best_distance)]


func _position_prompt_panel() -> void:
	var viewport_size := get_viewport_rect().size
	var panel_size := _prompt_panel.get_combined_minimum_size()
	_prompt_panel.size = panel_size
	_prompt_panel.position = Vector2((viewport_size.x - panel_size.x) * 0.5, viewport_size.y - panel_size.y - 34.0)


func _position_world_label(label: Label, world_position: Vector2, outward_distance: float) -> void:
	var canvas := get_viewport().get_canvas_transform()
	var point_screen := canvas * world_position
	var center_screen := canvas * Vector2.ZERO
	var outward := point_screen - center_screen
	if outward.length_squared() < 0.001:
		outward = Vector2.UP
	else:
		outward = outward.normalized()
	var desired := point_screen + outward * outward_distance
	var viewport_size := get_viewport_rect().size
	var half := label.size * 0.5
	desired.x = clampf(desired.x, half.x + 8.0, viewport_size.x - half.x - 8.0)
	desired.y = clampf(desired.y, half.y + 8.0, viewport_size.y - half.y - 8.0)
	label.position = desired - half


func _is_touch_layout() -> bool:
	return _touch_input_active


func _update_mining_visual() -> void:
	for node in _resource_nodes:
		if is_instance_valid(node):
			node.set_progress(0.0)
	var current: ResourceNode = _mining_controller.current_node if _mining_controller != null else null
	if current != null:
		current.set_progress(_mining_controller.get_progress_ratio())
		astronaut.drill_color = current.resource_color
		# R14: 채굴을 시작하는 순간 대상이 반응한다(불똥 + 몸이 흔들린다).
		if not _was_mining and _mining_effect != null:
			var start_top := current.get_top_position()
			_mining_effect.spark(start_top, current.resource_color, data.terrain_seed + current.node_index, -start_top.normalized())
			_add_camera_shake(Tuning.MINING_SHAKE_STRENGTH * 0.6, 0.12)
	_was_mining = current != null
	if _mining_progress_bar != null:
		var ratio := _mining_controller.get_progress_ratio() if _mining_controller != null else 0.0
		_mining_progress_bar.value = ratio * 100.0
		_mining_progress_bar.visible = _touch_input_active and _phase == Phase.EXPLORE and not _is_crafting_open() and (ratio > 0.001 or _mining_button_pressed)


func _on_resource_collected(node: ResourceNode, _resource_id: String) -> void:
	if _mining_effect == null:
		return
	var top := node.get_top_position()
	var toward_center := -top.normalized()
	_mining_effect.burst(top, node.resource_color, data.terrain_seed + node.node_index * 17 + node.remaining, toward_center)
	_mining_effect.collect(top, astronaut.to_global(Vector2(-17, -4)), node.resource_color)
	var gained := mini(_mining_controller.yield_per_hold if _mining_controller != null else 1, node.remaining + 1)
	_pickup_label.text = "+%d %s" % [maxi(gained, 1), node.resource_display_name]
	_pickup_label.add_theme_color_override("font_color", node.resource_color.lightened(0.25))
	_pickup_time = 1.0
	_pickup_duration = 1.0
	_pickup_label.visible = true
	# R14: 캐낸 자국을 남긴다. 같은 행성을 다시 걸어도 "여기를 캤다"가 보인다.
	_add_scar(node)
	# R14: 희귀 자원은 파편·충격·고리가 모두 다르게 터진다.
	var rare_yield := ResourceCatalog.is_rare(node.resource_id)
	if rare_yield:
		_mining_effect.ring(top, node.resource_color)
		_mining_effect.spark(top, node.resource_color.lightened(0.3), data.terrain_seed + node.node_index * 31, toward_center)
		_add_camera_shake(Tuning.MINING_SHAKE_STRENGTH * 1.7, 0.34)
		_show_notice("희귀 자원 · %s +%d" % [node.resource_display_name, maxi(gained, 1)])
	else:
		_add_camera_shake(Tuning.MINING_SHAKE_STRENGTH)
	GameState.request_autosave("mining")
	_update_prompt()
	_update_pickup(0.0)


func _update_pickup(delta: float) -> void:
	if _pickup_time <= 0.0:
		return
	_pickup_time = maxf(_pickup_time - delta, 0.0)
	if _pickup_time <= 0.0:
		_pickup_label.visible = false
		return
	var viewport_size := get_viewport_rect().size
	var progress := 1.0 - _pickup_time / maxf(_pickup_duration, 0.001)
	var prompt_top := viewport_size.y - 100.0
	if _prompt_panel != null and _prompt_panel.visible:
		prompt_top = _prompt_panel.position.y
	var label_size := _pickup_label.get_combined_minimum_size()
	label_size.x = maxf(label_size.x, 240.0)
	label_size.y = maxf(label_size.y, 40.0)
	_pickup_label.size = label_size
	_pickup_label.position = Vector2((viewport_size.x - label_size.x) * 0.5, prompt_top - label_size.y - 14.0 - progress * 28.0)
	_pickup_label.modulate.a = clampf(_pickup_time * 2.5, 0.0, 1.0)


func try_takeoff() -> void:
	if _phase != Phase.EXPLORE or _is_crafting_open():
		return
	if astronaut.position.distance_to(ship.position) > INTERACT_RANGE:
		return
	GameState.fuel = ship.fuel
	GameState.hull = ship.hull
	GameState.player_in_ship = true
	_phase = Phase.TAKEOFF
	_mining_controller.set_enabled(false)
	_mining_button.visible = false
	_prompt_panel.visible = false
	_mining_button_pressed = false
	_pickup_label.visible = false
	_pickup_time = 0.0
	resource_hud.visible = false
	_status_hud.visible = false
	_ui_layer.visible = false
	_apply_input_mode()
	_takeoff_t = 0.0
	_takeoff_start_theta = astronaut.theta
	_takeoff_start_position = astronaut.position
	_takeoff_ship_rotation = ship.rotation
	_takeoff_starfield_start = starfield.focus
	astronaut.physics_enabled = false
	astronaut.move_axis = 0.0
	_prompt.visible = false
	ship.thrusting = true


func _on_rescue_requested() -> void:
	if _phase != Phase.EXPLORE:
		return
	# R12: 구조는 선체·연료를 실제로 깎는다. HUD가 실제 값과 어긋나지 않게 즉시 동기화한다.
	ship.hull = GameState.hull
	ship.fuel = GameState.fuel
	_close_crafting()
	_mining_controller.cancel()
	GameState.player_in_ship = false
	astronaut.set_polar_state(_landing_angle)
	astronaut.physics_enabled = true
	astronaut.visible = true
	astronaut.modulate.a = 1.0
	_focus_angle = astronaut.theta
	_set_camera_for_focus(_focus_angle, 1.0)
	_apply_input_mode()
	_show_notice("산소 고갈: 우주선으로 구조됨")
	if GameState.hull <= 0.0:
		_handle_wreck()


## R8: 표면에서 선체가 0이 되면 게임 오버가 아니라 마지막 기록 지점 복귀다.
func _handle_wreck() -> void:
	GameState.telemetry_event("wreck", {"cause": "산소 고갈", "scene": "planet"})
	_phase = Phase.WRECK
	_wreck_timer = Tuning.WRECK_RECOVERY_DELAY
	astronaut.physics_enabled = false
	astronaut.move_axis = 0.0
	_close_crafting()
	_mining_controller.cancel()
	_prompt_panel.visible = false
	_prompt.visible = false
	_show_notice("선체 파손 · 기록 지점에서 재개합니다")


func _resolve_wreck() -> void:
	var restored: bool = GameState.recover_from_wreck()
	if restored and GameState.auto_change_scenes:
		return
	if not restored:
		GameState.emergency_repair()
	ship.hull = GameState.hull
	ship.fuel = GameState.fuel
	astronaut.physics_enabled = true
	_phase = Phase.EXPLORE
	_apply_input_mode()
	_show_notice("현장 수리 완료 · 선체 %d" % int(GameState.hull))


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
	GameState.current_scene_kind = "space"
	GameState.surface_angle = _landing_angle
	GameState.request_autosave("takeoff")
	GameState.request_space_scene()


func _update_sky() -> void:
	var viewport_height: float = get_viewport_rect().size.y
	sky.horizon_y = viewport_height * 0.5 + _contact_screen.y


func _draw() -> void:
	if data == null:
		return
	draw_polygon(_surface_points, _surface_colors())
	_draw_strata()
	_draw_surface_details()
	_draw_textures()
	_draw_ground_shadows()
	_draw_surface_objects()
	_draw_landmarks()
	_draw_features()
	_draw_scars()
	draw_polyline(_surface_closed, Color(data.surface_color.darkened(0.46), 0.82), 5.0)
	draw_polyline(_surface_closed, Color(data.surface_color2, 0.88), 2.0)


func _surface_colors() -> PackedColorArray:
	var colors := PackedColorArray()
	for i in Tuning.SAMPLE_COUNT:
		colors.append(data.surface_color_at(TAU * float(i) / float(Tuning.SAMPLE_COUNT)))
	return colors


func _draw_strata() -> void:
	for offset in data.strata_offsets:
		var points := PackedVector2Array()
		for i in 33:
			var angle := _focus_angle - VISIBLE_ARC + VISIBLE_ARC * 2.0 * float(i) / 32.0
			var radius := data.surface_radius + data.height_at(angle) - float(offset)
			points.append(Vector2.from_angle(angle) * radius)
		draw_polyline(points, Color(data.surface_color.darkened(0.32), 0.20), 1.2)


func _draw_surface_details() -> void:
	for patch in data.surface_patches:
		var angle: float = patch["angle"]
		if absf(data.angle_delta(angle, _focus_angle)) > VISIBLE_ARC:
			continue
		var direction := Vector2.from_angle(angle)
		var base := _surface_point(angle) - direction * float(patch["depth"])
		var tone: int = patch["tone"]
		var patch_color := data.surface_color2 if tone == 0 else data.surface_color.darkened(0.30)
		draw_set_transform(base, angle + PI * 0.5, Vector2(1.0, 0.30))
		draw_circle(Vector2.ZERO, float(patch["size"]), Color(patch_color, 0.16))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for speck in data.surface_specks:
		var angle: float = speck["angle"]
		if absf(data.angle_delta(angle, _focus_angle)) > VISIBLE_ARC:
			continue
		var direction := Vector2.from_angle(angle)
		var base := _surface_point(angle) - direction * float(speck["depth"])
		var tone: int = speck["tone"]
		var speck_color := data.surface_color2 if tone == 0 else data.surface_color.darkened(0.38)
		draw_circle(base, float(speck["size"]), Color(speck_color, 0.28))


func _draw_ground_shadows() -> void:
	var astronaut_ground := _surface_point(astronaut.theta)
	_draw_ground_shadow(astronaut_ground, astronaut.theta, 18.0, 0.24)
	var ship_alpha := 0.24
	if _phase == Phase.TAKEOFF:
		ship_alpha *= clampf(1.0 - _takeoff_t / Tuning.TAKEOFF_DURATION, 0.0, 1.0)
	_draw_ground_shadow(_surface_point(_landing_angle), _landing_angle, 27.0, ship_alpha)


func _draw_ground_shadow(at: Vector2, angle: float, radius: float, alpha: float) -> void:
	draw_set_transform(at, angle + PI * 0.5, Vector2(1.0, 0.24))
	draw_circle(Vector2.ZERO, radius, Color(0.015, 0.035, 0.065, alpha))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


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
			"ice_vein":
				# 얼음판 아래로 갈라진 결. 두 갈래로 갈라져 밝은 선이 남는다.
				draw_polyline(PackedVector2Array([
					base - tangent * 14.0 - direction * 1.5,
					base - tangent * 4.0 - direction * 4.0 * texture_size,
					base + tangent * 5.0 - direction * 2.0,
					base + tangent * 13.0 - direction * 5.5,
				]), Color(0.86, 0.96, 1.0, 0.35), 1.4)
				draw_line(base - tangent * 4.0 - direction * 4.0 * texture_size,
					base - tangent * 9.0 - direction * 1.0, Color(0.72, 0.90, 1.0, 0.28), 1.0)
			"marsh_ring":
				draw_set_transform(base, angle + PI * 0.5, Vector2(1.0, 0.32))
				draw_arc(Vector2.ZERO, 9.0 * texture_size, 0.0, TAU, 18, Color(data.surface_color2, 0.4), 1.4)
				draw_arc(Vector2.ZERO, 5.0 * texture_size, 0.0, TAU, 14, Color(data.accent_color, 0.22), 1.0)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"crystal_facet":
				draw_colored_polygon(PackedVector2Array([
					base - tangent * 5.0 * texture_size - direction * 2.0,
					base + tangent * 2.0 * texture_size - direction * 6.0 * texture_size,
					base + tangent * 6.0 * texture_size - direction * 1.0,
				]), Color(data.accent_color, 0.30))
				draw_line(base - tangent * 5.0 * texture_size - direction * 2.0,
					base + tangent * 2.0 * texture_size - direction * 6.0 * texture_size,
					Color(1.0, 1.0, 1.0, 0.32), 1.0)
			"gravel_dot":
				draw_circle(base - direction * 2.0, 1.3 * texture_size, Color(data.surface_color.darkened(0.4), 0.45))
				draw_circle(base + tangent * 4.0 - direction * 3.0, 0.9 * texture_size, Color(data.surface_color2, 0.3))
			"canyon_band":
				draw_line(base - tangent * 11.0 - direction * 2.0, base + tangent * 11.0 - direction * 1.0,
					Color(data.surface_color.darkened(0.34), 0.42), 2.4)
				draw_line(base - tangent * 9.0 - direction * 4.4, base + tangent * 9.0 - direction * 3.4,
					Color(data.surface_color2, 0.26), 1.2)
			"glass_shimmer":
				draw_line(base - tangent * 7.0 - direction * 1.0, base + tangent * 7.0 - direction * 2.0,
					Color(1.0, 1.0, 1.0, 0.18 + 0.12 * sin(_visual_time * 1.6 + angle * 3.0)), 1.6)
				draw_circle(base + tangent * 2.0 - direction * 3.0, 1.1 * texture_size, Color(data.accent_color, 0.30))
			"basalt_hex":
				var hex := PackedVector2Array()
				for edge in 6:
					var hex_angle := TAU * float(edge) / 6.0 + angle
					hex.append(base - direction * 2.0 + Vector2(cos(hex_angle), sin(hex_angle)) * 5.2 * texture_size)
				hex.append(hex[0])
				draw_polyline(hex, Color(data.surface_color.darkened(0.45), 0.45), 1.2)
			"ash_layer":
				draw_set_transform(base, angle + PI * 0.5, Vector2(1.0, 0.26))
				draw_circle(Vector2.ZERO, 8.0 * texture_size, Color(0.10, 0.09, 0.10, 0.22))
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				draw_circle(base + tangent * 6.0 - direction * 2.0, 1.1 * texture_size, Color(data.accent_color, 0.24))
			"wave_line":
				draw_polyline(PackedVector2Array([
					base - tangent * 12.0 - direction * 2.0,
					base - tangent * 4.0 - direction * 3.4,
					base + tangent * 4.0 - direction * 2.4,
					base + tangent * 12.0 - direction * 3.8,
				]), Color(data.surface_color2, 0.30), 1.2)
			"salt_crack":
				draw_polyline(PackedVector2Array([
					base - tangent * 9.0 - direction * 1.0,
					base - tangent * 2.0 - direction * 3.0,
					base + tangent * 3.0 - direction * 1.6,
					base + tangent * 8.0 - direction * 3.2,
				]), Color(0.94, 0.94, 0.90, 0.34), 1.2)
			"dune_ripple":
				draw_arc(base - direction * 3.0, 7.0 * texture_size, PI * 1.15, PI * 1.85, 12,
					Color(data.surface_color2, 0.34), 1.2)
				draw_arc(base - direction * 6.0, 12.0 * texture_size, PI * 1.2, PI * 1.8, 14,
					Color(data.surface_color.darkened(0.24), 0.26), 1.0)


## R12 대표 장면: 얼음 아래에서 새어 나오는 빛.
## 보라색은 미지 물질·경계 현상 예약색이므로 이 신호에만 쓴다.
func _draw_ice_signal() -> void:
	var pulse := 0.5 + 0.5 * sin(_visual_time * 1.3)
	var glow := Color(0.62, 0.46, 1.0)
	# 벌어진 얼음 틈: 어두운 안쪽과 그 사이로 비치는 빛
	draw_colored_polygon(PackedVector2Array([
		Vector2(-30, 1), Vector2(-14, -6), Vector2(4, -4), Vector2(22, -7),
		Vector2(31, -1), Vector2(18, 4), Vector2(-2, 3), Vector2(-18, 5),
	]), Color(0.02, 0.05, 0.10, 0.95))
	draw_colored_polygon(PackedVector2Array([
		Vector2(-24, 0), Vector2(-12, -3), Vector2(3, -2), Vector2(20, -4),
		Vector2(26, -1), Vector2(17, 2), Vector2(-4, 1.5), Vector2(-15, 2),
	]), Color(glow, 0.55 + pulse * 0.35))
	# 위로 퍼지는 빛무리와 빛기둥
	draw_circle(Vector2(1, -10), 15.0, Color(glow, 0.08 + pulse * 0.10))
	draw_circle(Vector2(1, -20), 8.0, Color(glow.lightened(0.25), 0.09 + pulse * 0.11))
	draw_colored_polygon(PackedVector2Array([
		Vector2(-5, -4), Vector2(-10, -46), Vector2(-1, -60),
		Vector2(8, -44), Vector2(5, -4),
	]), Color(glow, 0.07 + pulse * 0.07))
	draw_circle(Vector2(1, -7), 2.4 + pulse * 1.2, Color(0.95, 0.92, 1.0, 0.85))


func _draw_landmarks() -> void:
	for landmark in data.landmarks:
		var angle: float = landmark["angle"]
		if absf(data.angle_delta(angle, _focus_angle)) > VISIBLE_ARC:
			continue
		var landmark_size: float = landmark["size"]
		draw_set_transform(_surface_point(angle), angle + PI * 0.5, Vector2(landmark_size, landmark_size))
		_draw_landmark_shapes(landmark)
		# R14: 희귀 랜드마크는 멀리서도 보이도록 빛기둥을 세운다.
		if Biome.is_rare_landmark(String(landmark["kind"])):
			_draw_rare_landmark_beacon(landmark)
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
				var height: float = 17.0 + (15.0 - absf(offset)) * 0.35
				draw_colored_polygon(PackedVector2Array([
					Vector2(offset - 8, 0), Vector2(offset - 4, -height * 0.65),
					Vector2(offset + 3, -height), Vector2(offset + 8, 0),
				]), Color(data.accent_color, 0.58))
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
				var height: float = 15.0 + (16.0 - absf(offset)) * 0.35
				draw_colored_polygon(PackedVector2Array([
					Vector2(offset - 7, 0), Vector2(offset - 3, -height * 0.6),
					Vector2(offset + 3, -height), Vector2(offset + 7, 0),
				]), Color(data.accent_color, 0.52))
		"gas_pool":
			draw_circle(Vector2(-7, 3), 2.5, Color(data.surface_color2, 0.5))
			draw_circle(Vector2(0, 5), 1.8, Color(data.atmosphere_color, 0.35))
			draw_circle(Vector2(7, 3), 1.5, Color(data.surface_color2, 0.45))
		"underice_signal":
			_draw_ice_signal()
		"rock_spire":
			draw_colored_polygon(PackedVector2Array([
				Vector2(-20, 0), Vector2(-13, -17), Vector2(-2, -30),
				Vector2(10, -20), Vector2(20, 0),
			]), Color(dark, 0.72))
			draw_polyline(PackedVector2Array([
				Vector2(-11, -16), Vector2(-2, -28), Vector2(8, -19),
			]), Color(data.surface_color2, 0.48), 2.0)
		"lava_fissure":
			draw_polyline(PackedVector2Array([
				Vector2(-30, 2), Vector2(-18, -3), Vector2(-6, 3),
				Vector2(7, -4), Vector2(20, 2), Vector2(30, -2),
			]), Color(data.accent_color, 0.9), 3.0)
		"glass_arch":
			draw_arc(Vector2(0, 0), 26.0, PI, TAU, 26, Color(data.surface_color2, 0.72), 5.0)
			draw_arc(Vector2(0, 0), 26.0, PI, TAU, 26, Color(data.accent_color, 0.85), 1.6)
			draw_line(Vector2(-26, 0), Vector2(-26, -10), Color(light, 0.65), 2.0)
			draw_line(Vector2(26, 0), Vector2(26, -10), Color(light, 0.65), 2.0)
		"sulfur_vent":
			draw_colored_polygon(PackedVector2Array([
				Vector2(-16, 0), Vector2(-8, -13), Vector2(6, -16), Vector2(16, 0),
			]), dark)
			draw_circle(Vector2(0, -18), 6.0, Color(data.accent_color, 0.42))
			draw_circle(Vector2(5, -27), 4.0, Color(data.accent_color, 0.28))
			draw_circle(Vector2(-3, -9), 2.5, Color(1.0, 1.0, 0.72, 0.55))
		"salt_spire":
			for offset in [-14.0, 0.0, 14.0]:
				var spire: float = 18.0 + (14.0 - absf(offset)) * 0.9
				draw_colored_polygon(PackedVector2Array([
					Vector2(offset - 7, 0), Vector2(offset - 2, -spire * 0.6),
					Vector2(offset + 3, -spire), Vector2(offset + 7, 0),
				]), Color(data.surface_color2, 0.62))
		"ruin":
			draw_colored_polygon(PackedVector2Array([
				Vector2(-24, 0), Vector2(-22, -26), Vector2(-8, -24),
				Vector2(-6, -12), Vector2(6, -14), Vector2(8, -30),
				Vector2(23, -28), Vector2(24, 0),
			]), Color(dark, 0.85))
			for column in [-16.0, -2.0, 12.0]:
				draw_line(Vector2(column, 0), Vector2(column, -22.0), Color(light, 0.55), 2.0)
			draw_line(Vector2(-24, -26), Vector2(24, -28), Color(data.accent_color, 0.45), 2.0)
		"wreck_field":
			for plate in [
				[-20.0, -3.0, 12.0, -0.22], [2.0, -8.0, 9.0, 0.34], [18.0, -2.0, 8.0, -0.12],
			]:
				var px: float = plate[0]
				var py: float = plate[1]
				var plate_size: float = plate[2]
				var tilt: float = plate[3]
				draw_set_transform(Vector2(px, py), tilt, Vector2(1.0, 0.7))
				draw_colored_polygon(PackedVector2Array([
					Vector2(-plate_size, 0), Vector2(-plate_size * 0.4, -plate_size * 0.55),
					Vector2(plate_size, -plate_size * 0.2), Vector2(plate_size * 0.6, plate_size * 0.4),
				]), Color(dark, 0.9))
				draw_polyline(PackedVector2Array([
					Vector2(-plate_size, 0), Vector2(plate_size, -plate_size * 0.2),
					Vector2(plate_size * 0.6, plate_size * 0.4),
				]), Color(data.accent_color, 0.5), 1.5)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"anomaly":
			draw_arc(Vector2(0, -18), 18.0, 0.0, TAU, 28, Color(data.accent_color, 0.68), 2.0)
			draw_arc(Vector2(0, -18), 11.0, 0.0, TAU, 22, Color(data.surface_color2, 0.55), 1.5)
			draw_circle(Vector2(0, -18), 4.0, Color(1.0, 1.0, 1.0, 0.75))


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
				Vector2(-9, 0), Vector2(-5, -5), Vector2(0, -8),
				Vector2(6, -4), Vector2(9, 0),
			]), Color(accent, 0.46))
			draw_arc(Vector2(0, 0), 8.0, PI, TAU, 16, Color(data.surface_color2, 0.42), 1.5)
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
		PlanetData.FEATURE_SPIKE:
			# 얼음·결정 첨탑: 뾰족한 기둥 두 개가 비스듬히 선다.
			draw_colored_polygon(PackedVector2Array([
				Vector2(-7, 0), Vector2(-2, -16), Vector2(1, -24), Vector2(4, -14), Vector2(7, 0),
			]), Color(data.surface_color2.lightened(0.18), 0.85))
			draw_colored_polygon(PackedVector2Array([
				Vector2(6, 0), Vector2(9, -9), Vector2(12, -14), Vector2(15, -7), Vector2(16, 0),
			]), Color(data.surface_color2, 0.6))
			draw_line(Vector2(1, -24), Vector2(4, -2), Color(1, 1, 1, 0.35), 1.0)
		PlanetData.FEATURE_SHARD:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-6, 0), Vector2(-1, -9), Vector2(6, -12), Vector2(9, -3), Vector2(3, 0),
			]), Color(accent, 0.55))
			draw_line(Vector2(6, -12), Vector2(-1, -9), Color(1, 1, 1, 0.34), 1.0)
		PlanetData.FEATURE_MOUND:
			draw_arc(Vector2(0, 2), 15.0, PI, TAU, 20, Color(data.surface_color.lightened(0.10), 0.75), 3.0)
			draw_arc(Vector2(0, 4), 8.0, PI, TAU, 16, Color(data.surface_color2, 0.35), 1.2)
			draw_line(Vector2(-13, 1), Vector2(13, 1), Color(dark, 0.35), 1.2)
		PlanetData.FEATURE_BASALT:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-11, 0), Vector2(-8, -8), Vector2(-1, -12), Vector2(7, -8), Vector2(12, 0),
			]), dark)
			draw_line(Vector2(-7, -3), Vector2(6, -5), Color(data.atmosphere_color, 0.45), 1.2)
			draw_circle(Vector2(2, -6), 1.6, Color(data.accent_color, 0.5))


func _build_ui() -> void:
	var font := _make_korean_font()
	_ui_layer = CanvasLayer.new()
	add_child(_ui_layer)
	_name_panel = PanelContainer.new()
	_name_panel.position = Vector2(16, 12)
	_name_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_panel.add_theme_stylebox_override("panel", UIStyle.panel_style(14))
	_ui_layer.add_child(_name_panel)
	var name_label := UIStyle.make_label("%s · %s" % [data.display_name, _kind_text()], font, 20)
	_name_panel.add_child(name_label)
	_prompt_panel = PanelContainer.new()
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel", UIStyle.panel_style(14, Color(0.025, 0.045, 0.10, 0.92)))
	_ui_layer.add_child(_prompt_panel)
	_prompt = UIStyle.make_label("", font, 20)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt)
	_prompt_panel.visible = false
	_jump_button = _make_touch_button("점프", font, -96.0)
	_jump_button.pressed.connect(_on_jump_pressed)
	_interact_button = _make_touch_button("이륙", font, -164.0)
	_interact_button.pressed.connect(try_takeoff)
	_mining_button = _make_touch_button("채굴", font, -232.0)
	_mining_button.button_down.connect(_on_mining_button_down)
	_mining_button.button_up.connect(_on_mining_button_up)
	_mining_progress_bar = ProgressBar.new()
	_mining_progress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mining_progress_bar.show_percentage = false
	_mining_progress_bar.max_value = 100.0
	_mining_progress_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mining_progress_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	_mining_progress_bar.add_theme_stylebox_override("fill", UIStyle.panel_style(14, Color(0.35, 0.68, 0.92, 0.38), Color(0.35, 0.68, 0.92, 0.0)))
	_mining_button.add_child(_mining_progress_bar)
	_mining_progress_bar.visible = false
	_mining_button.visible = false
	_craft_button = _make_touch_button("제작", font, -300.0)
	_craft_button.pressed.connect(_toggle_crafting)
	_craft_button.visible = false
	_notice_label = UIStyle.make_label("", font, 18)
	_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_label.size = Vector2(520, 36)
	_ui_layer.add_child(_notice_label)
	_notice_label.visible = false
	_pickup_label = UIStyle.make_label("", font, 22)
	_pickup_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pickup_label.size = Vector2(240, 40)
	_ui_layer.add_child(_pickup_label)
	_pickup_label.visible = false
	_apply_input_mode()


func _make_touch_button(text_value: String, font: Font, top: float) -> Button:
	var button := Button.new()
	button.text = text_value
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(144, 56)
	button.add_theme_font_override("font", font)
	button.add_theme_font_size_override("font_size", 20)
	UIStyle.style_button(button)
	_ui_layer.add_child(button)
	button.anchor_left = 1.0
	button.anchor_right = 1.0
	button.anchor_top = 1.0
	button.anchor_bottom = 1.0
	button.offset_left = -164.0
	button.offset_right = -20.0
	button.offset_top = top
	button.offset_bottom = top + 56.0
	return button


func _on_jump_pressed() -> void:
	if _phase == Phase.EXPLORE and not _is_crafting_open():
		_jump_button_requested = true


func _on_mining_button_down() -> void:
	if not _is_crafting_open():
		_mining_button_pressed = true
		if _mining_controller.current_node == null:
			_try_investigate_landmark()


func _on_mining_button_up() -> void:
	_mining_button_pressed = false


func _kind_text() -> String:
	return data.kind_text()


func _make_korean_font() -> Font:
	var system_font := SystemFont.new()
	system_font.font_names = PackedStringArray([
		"Noto Sans CJK KR", "Noto Sans KR", "Malgun Gothic",
		"Apple SD Gothic Neo", "NanumGothic", "sans-serif",
	])
	system_font.allow_system_fallback = true
	return system_font


# --- R14: 탐험 지점 · 지표 흔적 · 원경 ---------------------------------------
#
# 랜드마크가 "지형"이라면 조사 지점은 "왜 여기까지 걸어왔는가"다.
# 멀리서 빛기둥으로 보이고, 다가가면 실루엣이 드러나고, 길게 누르면 관측이 끝난다.

## 착륙 지점 주변에 조사 지점을 세운다. 배치는 행성 시드에서 결정론적으로 나온다.
func _build_sites() -> void:
	_sites.clear()
	_sites_root = Node2D.new()
	_sites_root.name = "Sites"
	add_child(_sites_root)
	move_child(_sites_root, 0)
	if data == null:
		return
	for site in data.sites:
		var marker := ExplorationSiteScript.new()
		_sites_root.add_child(marker)
		marker.setup(data, site, GameState.site_investigated(String(site["id"])))
		_sites.append(marker)


## 바이옴 경계를 넘을 때만 원경을 다시 만든다(매 프레임 비용은 시차 이동뿐).
func _update_backdrop(delta: float) -> void:
	if backdrop == null or data == null:
		return
	backdrop.horizon_y = sky.horizon_y
	backdrop.opacity = clampf(float(sky.atmosphere_strength) / 0.85, 0.0, 1.0)
	backdrop.update_focus(_focus_angle, data.surface_radius, delta)


func _update_sites(_delta: float) -> void:
	if _sites.is_empty() or astronaut == null or data == null:
		return
	var target := _nearest_site_target()
	for marker in _sites:
		var arc := absf(data.angle_delta(float(marker.angle), astronaut.theta)) * data.surface_radius
		marker.set_distance(arc)
		marker.set_highlighted(target >= 0 and int(marker.site_index) == target)
		var active := int(marker.site_index) == _active_site_index and _site_progress > 0.001
		marker.set_investigating(active)
		marker.set_progress(_site_progress if active else 0.0)


## 조사 지점 사거리 안에서 가장 가까운, 아직 조사하지 않은 지점. 없으면 -1.
func _nearest_site_target() -> int:
	if _phase != Phase.EXPLORE or astronaut == null or data == null or _sites.is_empty():
		return -1
	var best := -1
	var best_arc := SITE_INVESTIGATE_ARC
	for site in data.sites:
		if GameState.site_investigated(String(site["id"])):
			continue
		var arc := absf(data.angle_delta(astronaut.theta, float(site["angle"]))) * data.surface_radius
		if arc < best_arc:
			best_arc = arc
			best = int(site["index"])
	return best


func _site_entry(index: int) -> Dictionary:
	if data == null:
		return {}
	for site in data.sites:
		if int(site["index"]) == index:
			return site
	return {}


func _site_hold_duration(index: int) -> float:
	var site := _site_entry(index)
	if site.is_empty():
		return 1.2
	return maxf(float(site.get("hold", 1.2)), 0.2)


func _set_site_highlight(index: int) -> void:
	for marker in _sites:
		marker.set_highlighted(index >= 0 and int(marker.site_index) == index)


func _cancel_site_progress() -> void:
	if _site_progress > 0.0 or _active_site_index >= 0:
		for marker in _sites:
			marker.set_investigating(false)
			marker.set_progress(0.0)
	_site_progress = 0.0
	_active_site_index = -1


## 채굴 대상이 없을 때의 길게 누르기 = 조사 지점 관측.
## 자원 노드·랜드마크가 사거리에 있으면 그쪽이 우선이라 여기서는 아무 일도 하지 않는다.
func _update_site_interaction(delta: float) -> void:
	var node: ResourceNode = _mining_controller.current_node if _mining_controller != null else null
	var target := _nearest_site_target()
	if node != null or target < 0 or not astronaut.on_floor or not _nearest_landmark().is_empty():
		_cancel_site_progress()
		return
	if _mining_input <= 0.0:
		if _site_progress > 0.0:
			_site_progress = maxf(_site_progress - delta * 2.4, 0.0)
			if _site_progress <= 0.0:
				_cancel_site_progress()
		return
	if target != _active_site_index:
		_cancel_site_progress()
		_active_site_index = target
		_set_site_highlight(target)
	var hold := _site_hold_duration(target)
	_site_progress = minf(_site_progress + delta, hold)
	if _site_progress >= hold - 0.0001:
		_investigate_site(target)


## 관측 완료. 보상·연출·기록이 모두 여기서 한 번에 일어난다.
func _investigate_site(index: int) -> void:
	var site := _site_entry(index)
	_cancel_site_progress()
	if site.is_empty() or astronaut == null:
		return
	var kind := String(site["kind"])
	var biome_resource := data.resource_at_angle(float(site["angle"]))
	if SiteCatalog.requires_drill(kind) and not GameState.can_mine_resource(biome_resource):
		var grade := GameState.required_drill_grade(biome_resource)
		_show_notice("%s · 드릴 %s 필요" % [
			String(site.get("label", "")),
			Equipment.ROMAN[clampi(grade, 0, Equipment.ROMAN.size() - 1)],
		])
		return
	var result := GameState.investigate_site(String(data.id), index, kind, biome_resource)
	GameState.request_autosave("site")
	if not bool(result.get("first", false)):
		_show_notice("%s · 이미 조사한 지점" % String(result.get("label", "")))
		_update_prompt()
		return
	for marker in _sites:
		if int(marker.site_index) == index:
			marker.set_investigated(true)
	_play_site_effect(site)
	var message := "%s · %s" % [String(result.get("label", "")), String(result.get("text", ""))]
	if bool(result.get("reveals", false)):
		var traced := _trace_next_site(index)
		if not traced.is_empty():
			message += " · " + traced
	_show_notice(message)
	_update_prompt()


## 조사 성공 연출. 지점 종류의 색으로 고리와 파편이 터지고 화면이 크게 흔들린다.
func _play_site_effect(site: Dictionary) -> void:
	if _mining_effect == null:
		return
	var angle := float(site["angle"])
	var direction := Vector2.from_angle(angle)
	var at := direction * (data.surface_radius + data.height_at(angle) + 26.0)
	var color := SiteCatalog.color(String(site["kind"]))
	_mining_effect.burst(at, color, data.terrain_seed + int(site["index"]) * 29, -direction)
	_mining_effect.spark(at, color.lightened(0.25), data.terrain_seed + int(site["index"]) * 13, -direction)
	_mining_effect.ring(at, color)
	_add_camera_shake(Tuning.MINING_SHAKE_STRENGTH * 1.4, 0.32)


## 특수 신호 추적: 다음 조사 지점의 방향과 거리를 알려 준다.
func _trace_next_site(from_index: int) -> String:
	var origin := float(_site_entry(from_index).get("angle", 0.0))
	var best := {}
	var best_arc := INF
	for site in data.sites:
		if int(site["index"]) == from_index:
			continue
		if GameState.site_investigated(String(site["id"])):
			continue
		var arc := absf(data.angle_delta(origin, float(site["angle"]))) * data.surface_radius
		if arc < best_arc:
			best_arc = arc
			best = site
	if best.is_empty():
		return ""
	var side := "오른쪽" if data.angle_delta(origin, float(best["angle"])) > 0.0 else "왼쪽"
	return "다음 신호 %s %d m" % [side, int(best_arc)]


## 사거리에 들어온 조사 지점을 한 번만 알린다. 착륙 직후 "어디로 갈지"가 생긴다.
func _announce_nearest_site() -> void:
	if _phase != Phase.EXPLORE or astronaut == null or data == null or _sites.is_empty():
		return
	var best := {}
	var best_arc := SITE_NOTICE_ARC
	for site in data.sites:
		if GameState.site_investigated(String(site["id"])):
			continue
		var arc := absf(data.angle_delta(astronaut.theta, float(site["angle"]))) * data.surface_radius
		if arc < best_arc:
			best_arc = arc
			best = site
	if best.is_empty():
		return
	var key := String(best["id"])
	if key == _announced_site:
		return
	_announced_site = key
	_show_notice("지표 스캔 · %s · %d m" % [String(best.get("label", "")), int(best_arc)])


# --- R14: 중경 오브젝트 -------------------------------------------------------

## 바이옴마다 다른 중경 오브젝트. 지형 위에 서서 "같은 행성"이 아님을 알린다.
func _draw_surface_objects() -> void:
	if data.surface_objects.is_empty():
		return
	for entry in data.surface_objects:
		var angle := float(entry["angle"])
		if absf(data.angle_delta(angle, _focus_angle)) > VISIBLE_ARC:
			continue
		var object_scale := float(entry["size"])
		var flip := -1.0 if bool(entry["flip"]) else 1.0
		draw_set_transform(_surface_point(angle), angle + PI * 0.5, Vector2(object_scale * flip, object_scale))
		_draw_surface_object_shape(String(entry["kind"]))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_surface_object_shape(kind: String) -> void:
	var dark := data.surface_color.darkened(0.44)
	var mid := data.surface_color.darkened(0.18)
	var light := data.surface_color2
	var accent := data.accent_color
	match kind:
		SurfaceVisuals.OBJECT_ICE_SPIKE:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-8, 0), Vector2(-3, -30), Vector2(0, -44), Vector2(4, -28), Vector2(8, 0),
			]), Color(0.82, 0.94, 1.0, 0.92))
			draw_line(Vector2(0, -42), Vector2(4, -6), Color(1, 1, 1, 0.55), 1.2)
			draw_colored_polygon(PackedVector2Array([
				Vector2(6, 0), Vector2(9, -14), Vector2(12, -22), Vector2(15, -10), Vector2(17, 0),
			]), Color(0.66, 0.86, 1.0, 0.8))
		SurfaceVisuals.OBJECT_ICE_SLAB:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-22, 0), Vector2(-16, -10), Vector2(4, -14), Vector2(21, -5), Vector2(24, 0),
			]), Color(0.78, 0.92, 1.0, 0.9))
			draw_line(Vector2(-16, -9), Vector2(21, -6), Color(1, 1, 1, 0.5), 1.4)
			draw_line(Vector2(-6, -12), Vector2(2, -2), Color(0.55, 0.78, 0.98, 0.5), 1.0)
		SurfaceVisuals.OBJECT_ICE_BOULDER:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-15, 0), Vector2(-11, -12), Vector2(0, -17), Vector2(11, -10), Vector2(15, 0),
			]), Color(0.60, 0.82, 0.96, 0.95))
			draw_colored_polygon(PackedVector2Array([
				Vector2(-4, -15), Vector2(3, -17), Vector2(8, -9), Vector2(-1, -8),
			]), Color(0.90, 0.98, 1.0, 0.7))
		SurfaceVisuals.OBJECT_REED:
			for blade in 4:
				var lean := -6.0 + float(blade) * 4.0
				draw_line(Vector2(lean * 0.4, 0), Vector2(lean, -22.0 - float(blade % 2) * 8.0),
					Color(0.42, 0.72, 0.52, 0.85), 1.6)
			draw_circle(Vector2(0, -26), 2.4, Color(accent, 0.6))
		SurfaceVisuals.OBJECT_GAS_VENT:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-12, 0), Vector2(-7, -8), Vector2(7, -8), Vector2(12, 0),
			]), mid)
			draw_circle(Vector2(0, -8), 4.0, Color(accent, 0.55))
			draw_colored_polygon(PackedVector2Array([
				Vector2(-5, -10), Vector2(-2, -30), Vector2(2, -34), Vector2(4, -12),
			]), Color(accent, 0.16))
		SurfaceVisuals.OBJECT_CRYSTAL_CLUSTER:
			for shard_index in 3:
				var offset := -9.0 + float(shard_index) * 9.0
				var shard_height := 20.0 + float(shard_index) * 7.0
				draw_colored_polygon(PackedVector2Array([
					Vector2(offset - 4.0, 0), Vector2(offset + 0.5, -shard_height),
					Vector2(offset + 4.0, 0),
				]), Color(accent, 0.72))
				draw_line(Vector2(offset + 0.5, -shard_height), Vector2(offset + 2.0, -2.0),
					Color(1, 1, 1, 0.42), 1.0)
			draw_circle(Vector2(0, -18), 12.0, Color(accent, 0.10))
		SurfaceVisuals.OBJECT_STONE:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-9, 0), Vector2(-6, -7), Vector2(1, -9), Vector2(8, -4), Vector2(9, 0),
			]), mid)
			draw_line(Vector2(-6, -6), Vector2(7, -4), Color(light, 0.4), 1.2)
		SurfaceVisuals.OBJECT_BOULDER:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-16, 0), Vector2(-12, -13), Vector2(-2, -19), Vector2(10, -12), Vector2(16, 0),
			]), dark)
			draw_colored_polygon(PackedVector2Array([
				Vector2(-2, -19), Vector2(10, -12), Vector2(2, -10),
			]), Color(light, 0.32))
		SurfaceVisuals.OBJECT_ROCK_CHUNK:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-8, 0), Vector2(-3, -9), Vector2(5, -6), Vector2(8, 0),
			]), dark)
			draw_colored_polygon(PackedVector2Array([
				Vector2(9, -1), Vector2(13, -7), Vector2(17, -1),
			]), Color(mid, 0.8))
		SurfaceVisuals.OBJECT_SHARD:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-7, 0), Vector2(-1, -12), Vector2(6, -16), Vector2(9, -4), Vector2(4, 0),
			]), Color(accent, 0.62))
			draw_line(Vector2(6, -16), Vector2(-1, -12), Color(1, 1, 1, 0.42), 1.1)
		SurfaceVisuals.OBJECT_GLASS_SHARD:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-10, 0), Vector2(-2, -8), Vector2(9, -12), Vector2(12, -2), Vector2(2, 0),
			]), Color(0.80, 0.92, 1.0, 0.42))
			draw_line(Vector2(9, -12), Vector2(-2, -8), Color(1, 1, 1, 0.55), 1.2)
			draw_line(Vector2(-2, -8), Vector2(2, -1), Color(1, 1, 1, 0.3), 1.0)
		SurfaceVisuals.OBJECT_DUNE_MOUND:
			draw_arc(Vector2(0, 3), 22.0, PI, TAU, 22, Color(data.surface_color.lightened(0.12), 0.8), 5.0)
			draw_arc(Vector2(-2, 5), 13.0, PI * 1.1, PI * 1.9, 16, Color(light, 0.35), 1.6)
			draw_line(Vector2(-20, 2), Vector2(20, 2), Color(dark, 0.25), 1.2)
		SurfaceVisuals.OBJECT_BASALT_CHUNK:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-12, 0), Vector2(-9, -11), Vector2(-1, -15), Vector2(8, -9), Vector2(12, 0),
			]), Color(0.12, 0.11, 0.13, 0.95))
			draw_line(Vector2(-8, -6), Vector2(7, -8), Color(accent, 0.35), 1.2)
		SurfaceVisuals.OBJECT_LAVA_STONE:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-13, 0), Vector2(-9, -10), Vector2(0, -14), Vector2(9, -8), Vector2(13, 0),
			]), Color(0.10, 0.09, 0.11, 0.96))
			draw_line(Vector2(-7, -4), Vector2(2, -8), Color(1.0, 0.42, 0.16, 0.85), 2.0)
			draw_line(Vector2(2, -8), Vector2(8, -3), Color(1.0, 0.62, 0.24, 0.7), 1.4)
			draw_circle(Vector2(0, -12), 1.8, Color(1.0, 0.75, 0.35, 0.55))
		SurfaceVisuals.OBJECT_ASH_HEAP:
			draw_arc(Vector2(0, 2), 17.0, PI, TAU, 20, Color(0.24, 0.22, 0.24, 0.75), 4.0)
			draw_arc(Vector2(1, 4), 10.0, PI, TAU, 16, Color(0.32, 0.30, 0.32, 0.55), 2.0)
			draw_circle(Vector2(-3, -1), 1.4, Color(accent, 0.4))
		SurfaceVisuals.OBJECT_SEA_STACK:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-11, 0), Vector2(-8, -30), Vector2(-2, -38), Vector2(5, -28), Vector2(11, 0),
			]), dark)
			draw_colored_polygon(PackedVector2Array([
				Vector2(-2, -38), Vector2(5, -28), Vector2(1, -26), Vector2(-3, -32),
			]), Color(light, 0.3))
			draw_line(Vector2(-14, 1), Vector2(14, 1), Color(light, 0.35), 1.4)
		SurfaceVisuals.OBJECT_SALT_CRYSTAL:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-9, 0), Vector2(-5, -14), Vector2(0, -20), Vector2(5, -13), Vector2(9, 0),
			]), Color(0.96, 0.96, 0.92, 0.85))
			draw_line(Vector2(0, -19), Vector2(3, -3), Color(1, 1, 1, 0.6), 1.0)
			draw_line(Vector2(-8, -1), Vector2(9, -1), Color(0.90, 0.88, 0.80, 0.5), 1.2)
		SurfaceVisuals.OBJECT_MESA_STONE:
			draw_colored_polygon(PackedVector2Array([
				Vector2(-13, 0), Vector2(-11, -10), Vector2(-4, -13), Vector2(6, -11), Vector2(10, -6), Vector2(13, 0),
			]), mid)
			draw_colored_polygon(PackedVector2Array([
				Vector2(-11, -10), Vector2(-4, -13), Vector2(6, -11), Vector2(-2, -8),
			]), Color(light, 0.45))
		_:
			draw_circle(Vector2(0, -4), 5.0, Color(mid, 0.8))


# --- R14: 지표 흔적 -----------------------------------------------------------

func _add_scar(node: ResourceNode) -> void:
	_scars.append({
		"angle": fposmod(node.angle, TAU),
		"size": clampf(0.85 + 0.2 * float(node.node_index % 3), 0.7, 1.3),
		"color": node.resource_color,
	})
	if _scars.size() > 48:
		_scars.pop_front()


## 채굴로 파인 자리. 지나온 길에 남아 "여기를 캤다"가 보인다.
func _draw_scars() -> void:
	if _scars.is_empty():
		return
	for scar in _scars:
		var angle := float(scar["angle"])
		if absf(data.angle_delta(angle, _focus_angle)) > VISIBLE_ARC:
			continue
		var base := _surface_point(angle)
		var scar_scale := float(scar["size"])
		draw_set_transform(base, angle + PI * 0.5, Vector2(scar_scale, scar_scale * 0.36))
		draw_circle(Vector2.ZERO, 16.0, Color(0.02, 0.04, 0.07, 0.40))
		draw_circle(Vector2(1.0, -1.0), 9.0, Color(0.03, 0.05, 0.09, 0.55))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_set_transform(base, angle + PI * 0.5, Vector2(scar_scale, scar_scale))
		draw_colored_polygon(PackedVector2Array([
			Vector2(-12, 1), Vector2(-7, -5), Vector2(-3, 0),
		]), Color(data.surface_color.darkened(0.5), 0.75))
		draw_colored_polygon(PackedVector2Array([
			Vector2(5, 1), Vector2(9, -4), Vector2(13, 1),
		]), Color(data.surface_color.darkened(0.5), 0.62))
		draw_circle(Vector2(-3, -4), 1.5, Color(scar["color"], 0.5))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 희귀 랜드마크 위로 솟는 빛기둥. 일반 소품과 확실히 구분되는 표식이다.
func _draw_rare_landmark_beacon(landmark: Dictionary) -> void:
	var pulse := 0.5 + 0.5 * sin(_visual_time * 1.1 + float(landmark["angle"]) * 3.0)
	var glow := data.accent_color.lightened(0.25)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-7, -30), Vector2(-2, -190), Vector2(2, -190), Vector2(7, -30),
	]), Color(glow, 0.05 + 0.04 * pulse))
	draw_circle(Vector2(0, -34), 22.0 + pulse * 6.0, Color(glow, 0.05 + 0.05 * pulse))
	draw_circle(Vector2(0, -34), 4.5, Color(glow, 0.45 + 0.35 * pulse))
