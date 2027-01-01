extends Node2D

const ImpactEffect = preload("res://scripts/impact_effect.gd")
const UIStyle = preload("res://scripts/ui_style.gd")
const CraftingPanelScript = preload("res://scripts/crafting_panel.gd")
const CelestialBodyScript = preload("res://scripts/celestial_body.gd")
const NavGateLaneScript = preload("res://scripts/nav_gate_lane.gd")
const EndingScreenScript = preload("res://scripts/ending_screen.gd")
const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")
const CameraRigScript = preload("res://scripts/camera_rig.gd")
const PauseMenuScript = preload("res://scripts/pause_menu.gd")
const DamageReportScript = preload("res://scripts/damage_report.gd")
const NearMissSystemScript = preload("res://scripts/near_miss_system.gd")
const NearMissAudioScript = preload("res://scripts/near_miss_audio.gd")
const RETURN_GRACE := 2.0

enum Phase {
	PLAYING,
	TRANSITION,
	RETURN_TRANSITION,
	CHANGING,
	WRECK,
	ENDING,
	EARTH_LAUNCH,
}

@onready var starfield: Control = $StarfieldLayer/Starfield
@onready var planet_root: Node2D = $Planets
@onready var ship: Ship = $Ship
@onready var camera: Camera2D = $Camera
@onready var hud: Control = $HUDLayer/HUD
@onready var resource_hud: Control = $ResourceHUDLayer/ResourceHUD
@onready var joystick: Control = $JoystickLayer/VirtualJoystick

var _planets: Array = []
var _body_nodes: Array = []
var _body_nodes_by_id: Dictionary = {}
var _scan_bodies: Array = []
var _collision_invulnerability := 0.0
var _nebula_active := false
var _phase := Phase.PLAYING
var _landing_grace := 0.0
var _brake_button_pressed := false
var _brake_button: Button
var _craft_button: Button
var _drive_button: Button
var _drive_toggle_cooldown := 0.0
var _trap_suspect_time := 0.0
var _trap_suspect_reported := false
var _crafting_panel: Control
var _crafting_layer: CanvasLayer
var _touch_input_active := false
var _ending_screen: Control
var _ending_layer: CanvasLayer
var _gate_lane = NavGateLaneScript.new()
var _cruising := false
var _high_speed_time := 0.0
var _high_speed_notice_time := 0.0
var _previous_ship_position := Vector2.ZERO
var _earth_launch_elapsed := 0.0
var _earth_launch_start := Vector2.ZERO
var _earth_launch_end := Vector2.ZERO

var _transition_t := 0.0
var _transition_planet: Planet
var _transition_result := Planet.LandingResult.SAFE
var _transition_approach := 0.0
var _ship_angle := 0.0
var _focus_angle := 0.0
var _focus_point := Vector2.ZERO
var _ship_contact := Vector2.ZERO
var _start_contact_screen := Vector2.ZERO
var _start_zoom := 1.0
var _target_zoom := 1.0
var _start_cam_rot := 0.0
var _target_cam_rot := 0.0
var _start_ship_pos := Vector2.ZERO
var _end_ship_pos := Vector2.ZERO
var _start_ship_rot := 0.0
var _target_ship_rot := 0.0
var _start_render_zoom := 1.0
var _end_render_zoom := 1.0
var _start_landmark_scale := 1.0
var _end_landmark_scale := 1.0
var _impact_effect: Node2D

# Near-Miss Navigation. 판정은 충돌 응답 전의 의도된 이동 선분을 사용한다.
var _near_miss = NearMissSystemScript.new()
var _near_miss_audio
var _motion_active := false
var _motion_collision_observed := false
var _motion_previous_body_positions: Dictionary = {}
var _near_miss_flash := 0.0
var _near_miss_effect_position := Vector2.ZERO
var _near_miss_effect_direction := Vector2.RIGHT
var _near_miss_effect_chain := 0

var _return_t := 0.0
var _return_planet: Planet
var _return_angle := 0.0
var _return_contact_screen := Vector2.ZERO
var _return_start_camera := Vector2.ZERO
var _return_start_camera_rot := 0.0
var _return_start_ship := Vector2.ZERO
var _return_end_ship := Vector2.ZERO
var _return_starfield_start := Vector2.ZERO

var _pause_menu
var _wreck_timer := 0.0
## R12 첫 비행 안내 타이머. 착륙 전까지만 흐른다.
var _hint_elapsed := 0.0


func _ready() -> void:
	_near_miss.reset()
	_near_miss_audio = NearMissAudioScript.new()
	add_child(_near_miss_audio)
	if not GameState.discovery_logged.is_connected(_on_discovery_logged):
		GameState.discovery_logged.connect(_on_discovery_logged)
	_touch_input_active = GameState.touch_input_enabled()
	GameState.player_in_ship = true
	GameState.current_scene_kind = "space"
	_build_planets()
	hud.bind(ship, _planets, camera, _scan_bodies)
	hud.show_navigation = true
	hud.visible = true
	hud.modulate.a = 1.0
	_build_brake_button()
	_build_craft_button()
	_build_drive_button()
	_build_crafting_panel()
	_build_ending_screen()
	_build_pause_menu()
	resource_hud.visible = true
	resource_hud.modulate.a = 1.0
	_apply_input_mode()
	camera.make_current()
	camera.zoom = Vector2.ONE
	camera.rotation = 0.0
	if GameState.returning_to_space:
		_start_return_transition()
	else:
		ship.reset(GameState.ship_start)
		camera.position = ship.position
		starfield.focus = camera.position
	if GameState.restore_pending:
		ship.rotation = GameState.restore_heading
		ship.heading = GameState.restore_heading
		ship.velocity = GameState.restore_velocity
		camera.position = ship.position
		starfield.focus = ship.position
		GameState.restore_pending = false
	GameState.player_position = ship.position
	GameState.player_heading = ship.heading
	ship.fuel = GameState.fuel
	ship.hull = GameState.hull
	ship.sync_fuel_capacity()
	_apply_drive_state()
	if GameState.earth_launch_pending and not GameState.returning_to_space:
		_start_earth_launch()


func _input(event: InputEvent) -> void:
	if _phase == Phase.ENDING:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R and _ending_screen.can_restart():
			restart()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_set_touch_input(true)
	elif event is InputEventKey and event.pressed and not event.echo:
		_set_touch_input(false)
		if event.keycode == KEY_ESCAPE:
			if _is_crafting_open():
				_close_crafting()
				get_viewport().set_input_as_handled()
				return
			if _can_pause():
				_pause_menu.open()
				get_viewport().set_input_as_handled()
				return
		if event.is_action_pressed("mine"):
			_try_docking()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("craft"):
			_toggle_crafting()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("toggle_drive"):
			_toggle_drive()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("nav_target"):
			# R12: 목적지를 강제하지 않는 선택형 안내. 대상만 바꾸고 아무것도 요구하지 않는다.
			if _phase == Phase.PLAYING and not _is_crafting_open():
				hud.cycle_nav_target()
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


## R10 발견 알림. 목표 지시가 아니라 방금 만난 것의 이름만 알린다.
func _on_discovery_logged(category: String, display_name: String) -> void:
	match category:
		"systems":
			hud.show_notice("항성계 발견 · %s" % display_name)
		"planets":
			hud.show_notice("행성 발견 · %s" % display_name)
		"landmarks":
			# Near-Miss 단서는 성공 피드백 직후에 한 번만 표시한다.
			if not display_name.begins_with("근접 항해"):
				hud.show_notice("랜드마크 조사 · %s" % display_name)
		"resources":
			hud.show_notice("희귀 자원 발견 · %s" % display_name)


func _build_pause_menu() -> void:
	_pause_menu = PauseMenuScript.new()
	add_child(_pause_menu)


func _can_pause() -> bool:
	return _phase == Phase.PLAYING or _phase == Phase.EARTH_LAUNCH


func _build_ending_screen() -> void:
	_ending_layer = CanvasLayer.new()
	_ending_layer.layer = 40
	add_child(_ending_layer)
	_ending_screen = EndingScreenScript.new()
	_ending_layer.add_child(_ending_screen)
	_ending_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ending_screen.whiteout_reached.connect(_on_ending_whiteout)


func _begin_edge_ending() -> void:
	if _phase != Phase.PLAYING or not GameState.begin_edge_crossing():
		return
	_begin_ending(GameState.record_edge_discovery())


func _begin_ending(edge_discovery: Dictionary = {}) -> void:
	# 고속 항해 시간을 엔딩 진입 시점에 확정한다(런 요약에 반영).
	if _cruising:
		_cruising = false
		GameState.on_high_speed_exit(_high_speed_time)
		_high_speed_time = 0.0
	_gate_lane.stop()
	GameState.telemetry_event("ending", GameState.run_summary())
	if _ending_screen != null:
		_ending_screen.summary_text = GameState.run_summary_text()
		_ending_screen.discovery_text = ""
		if not edge_discovery.is_empty():
			var prefix := "새 발견" if bool(edge_discovery.get("added", false)) else "항해 일지"
			_ending_screen.discovery_text = "%s · %s" % [prefix, String(edge_discovery.get("label", "경계 항법 잔상"))]
	_phase = Phase.ENDING
	ship.velocity = Vector2.ZERO
	ship.control_enabled = false
	ship.thrusting = false
	# R5 엔진 정지: 우주 끝을 넘으면 드라이브를 끄고 추력·속도를 0으로 둔다.
	GameState.drive_active = false
	_apply_drive_state()
	_ending_screen.start()
	_apply_input_mode()
	GameState.ending_seen = true
	GameState.save_now("ending")


func _on_ending_whiteout() -> void:
	ship.thrusting = false
	ship.thrust_power = 0.0
	ship.velocity = Vector2.ZERO
	starfield.visible = false
	planet_root.visible = false
	ship.visible = false
	hud.visible = false
	resource_hud.visible = false
	_apply_input_mode()


func _set_touch_input(value: bool) -> void:
	if GameState.touch_mode != "auto":
		return
	if _touch_input_active == value:
		return
	_touch_input_active = value
	_apply_input_mode()


func _apply_input_mode() -> void:
	var playing := _phase == Phase.PLAYING and not _is_crafting_open()
	if joystick != null:
		joystick.visible = _touch_input_active and playing
	if _brake_button != null:
		_brake_button.visible = _touch_input_active and playing
	if _craft_button != null:
		_craft_button.visible = _touch_input_active and playing and GameState.player_in_ship
	if _drive_button != null:
		_drive_button.visible = _touch_input_active and playing and GameState.player_in_ship and GameState.drive_ready
		_update_drive_button_text()
	if _pause_menu != null:
		_pause_menu.set_pause_button_visible(_touch_input_active and _can_pause())
	# M8.2: 제작 패널·이야기 창이 열리면 뒤쪽 HUD·자원창을 숨겨
	# "모달 뒤로 목표 문구가 삐져나오고 [F] 도킹이 그대로 보이는" 겹침을 없앤다.
	# 전환 연출 중 가시성은 기존 코드가 관리하므로 PLAYING/이륙 상태에서만 건드린다.
	var modal_open := _is_crafting_open()
	if _phase == Phase.PLAYING or _phase == Phase.EARTH_LAUNCH:
		if hud != null:
			hud.visible = not modal_open
		if resource_hud != null:
			resource_hud.visible = not modal_open


func _is_crafting_open() -> bool:
	return _crafting_panel != null and _crafting_panel.visible


func _toggle_crafting() -> void:
	if _phase != Phase.PLAYING:
		return
	if _is_crafting_open():
		_close_crafting()
	elif GameState.player_in_ship:
		_open_crafting()


## M8.1 경계 드라이브 실시간 ON/OFF.
## 실제로 조종 가능한 PLAYING 상태에서만 동작하고, 제작 패널·이야기 창·지도·
## 이착륙 전환·워프·게임 오버·엔딩 중에는 무시된다. 키 반복은 cooldown으로 막는다.
func _toggle_drive() -> void:
	if _phase != Phase.PLAYING or not GameState.player_in_ship:
		return
	if _is_crafting_open():
		return
	if _drive_toggle_cooldown > 0.0:
		return
	if not GameState.drive_ready:
		hud.show_notice("경계 드라이브가 아직 없습니다")
		return
	_drive_toggle_cooldown = Tuning.DRIVE_TOGGLE_COOLDOWN
	var turning_on := not GameState.drive_active
	var context := {
		"speed": ship.velocity.length(),
		"ship_x": snappedf(ship.position.x, 0.1),
		"ship_y": snappedf(ship.position.y, 0.1),
	}
	if not GameState.set_drive_active(turning_on, context):
		return
	_apply_drive_state()
	if turning_on:
		hud.show_notice("경계 드라이브 ON · 고속 항해 가능")
	else:
		hud.show_notice("경계 드라이브 OFF · 일반 항해 규칙 복귀")
	_update_drive_button_text()
	_apply_input_mode()


func _open_crafting() -> void:
	if _is_crafting_open() or not GameState.player_in_ship:
		return
	ship.set_stick(Vector2.ZERO)
	ship.braking = false
	ship.thrusting = false
	_crafting_panel.open_panel()
	_apply_input_mode()


func _close_crafting() -> void:
	if _crafting_panel == null:
		return
	_crafting_panel.close_panel()
	_apply_input_mode()


func _craft_recipe(recipe_index: int) -> void:
	if not _is_crafting_open():
		return
	GameState.fuel = ship.fuel
	GameState.hull = ship.hull
	var result := GameState.craft_recipe(recipe_index)
	ship.fuel = GameState.fuel
	ship.hull = GameState.hull
	ship.sync_fuel_capacity()
	if bool(result["success"]):
		_crafting_panel.show_feedback(String(result["feedback"]))
		GameState.request_autosave("craft")
		_apply_drive_state()
		if GameState.drive_ready:
			hud.show_notice("경계 드라이브 제작 완료 · Q 키(모바일: 드라이브 버튼)로 켜세요")
			_update_drive_button_text()
	else:
		_crafting_panel.show_feedback(String(result["reason"]))
	_crafting_panel.refresh()


func _apply_drive_state() -> void:
	# M8.1: 제작 여부가 아니라 현재 가동 여부(drive_active)가 비행 성능을 결정한다.
	var active := GameState.drive_active
	# R3: 드라이브 개량 단계가 최고 속도·연료 소모를 바꾼다.
	ship.speed_cap = GameState.drive_speed_cap() if active else Tuning.SOFT_SPEED_CAP
	ship.thrust_acceleration = Tuning.DRIVE_THRUST_ACCEL if active else Tuning.THRUST_ACCEL
	ship.fuel_burn_rate = GameState.drive_fuel_burn() if active else Tuning.FUEL_BURN_RATE
	ship.drive_turn_scale = Tuning.DRIVE_TURN_RATE_SCALE if active else 1.0
	if not active:
		ship.cap_pull_rate = Tuning.SOFT_CAP_PULL


func _build_craft_button() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_craft_button = Button.new()
	_craft_button.text = "제작"
	_craft_button.focus_mode = Control.FOCUS_NONE
	_craft_button.custom_minimum_size = Vector2(144, 56)
	var font := _make_korean_font()
	_craft_button.add_theme_font_override("font", font)
	_craft_button.add_theme_font_size_override("font_size", 20)
	UIStyle.style_button(_craft_button)
	layer.add_child(_craft_button)
	_craft_button.anchor_left = 1.0
	_craft_button.anchor_right = 1.0
	_craft_button.anchor_top = 1.0
	_craft_button.anchor_bottom = 1.0
	_craft_button.offset_left = -164.0
	_craft_button.offset_right = -20.0
	_craft_button.offset_top = -164.0
	_craft_button.offset_bottom = -108.0
	_craft_button.pressed.connect(_toggle_crafting)
	_craft_button.visible = false


## M8.1 모바일 드라이브 ON/OFF 버튼. 제작 후에만 표시되며
## 기존 브레이크(-96~-40)·제작(-164~-108) 버튼 위(-232~-176)에 겹치지 않게 놓인다.
func _build_drive_button() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_drive_button = Button.new()
	_drive_button.text = "드라이브 OFF"
	_drive_button.focus_mode = Control.FOCUS_NONE
	_drive_button.custom_minimum_size = Vector2(144, 56)
	var font := _make_korean_font()
	_drive_button.add_theme_font_override("font", font)
	_drive_button.add_theme_font_size_override("font_size", 20)
	UIStyle.style_button(_drive_button, Color(0.72, 0.42, 1.0))
	layer.add_child(_drive_button)
	_drive_button.anchor_left = 1.0
	_drive_button.anchor_right = 1.0
	_drive_button.anchor_top = 1.0
	_drive_button.anchor_bottom = 1.0
	_drive_button.offset_left = -164.0
	_drive_button.offset_right = -20.0
	_drive_button.offset_top = -232.0
	_drive_button.offset_bottom = -176.0
	_drive_button.pressed.connect(_toggle_drive)
	_drive_button.visible = false


func _update_drive_button_text() -> void:
	if _drive_button == null:
		return
	_drive_button.text = "드라이브 ON" if GameState.drive_active else "드라이브 OFF"


func _build_crafting_panel() -> void:
	_crafting_layer = CanvasLayer.new()
	_crafting_layer.layer = 8
	add_child(_crafting_layer)
	_crafting_panel = CraftingPanelScript.new()
	_crafting_layer.add_child(_crafting_panel)
	_crafting_panel.craft_requested.connect(_craft_recipe)
	_crafting_panel.close_requested.connect(_close_crafting)


## R10 증분 갱신. 천체 ID를 키로 기존 노드를 유지하고,
## 새로 들어온 천체만 만들고, 빠진 천체만 지운다. 매 청크·셀 이동마다
## 전체를 다시 만들지 않으므로 전환 스파이크가 사라진다.
func _build_planets() -> void:
	var desired: Dictionary = {}
	for body_data in GameState.bodies:
		desired[body_data.id] = body_data
	for body_id in _body_nodes_by_id.keys():
		if desired.has(body_id):
			continue
		var stale: Node2D = _body_nodes_by_id[body_id]
		if stale != null and is_instance_valid(stale):
			stale.queue_free()
		_body_nodes_by_id.erase(body_id)
	for body_data in GameState.bodies:
		if _body_nodes_by_id.has(body_data.id):
			# 같은 ID라도 재생성된 천체 데이터로 바뀌었으면 노드가 새 데이터를 보게 한다.
			var existing: Node2D = _body_nodes_by_id[body_data.id]
			if existing != null and is_instance_valid(existing) and existing.data != body_data:
				existing.setup(body_data)
			continue
		var node := _make_body_node(body_data)
		planet_root.add_child(node)
		_body_nodes_by_id[body_data.id] = node
	_sync_body_arrays()
	hud.bind(ship, _planets, camera, _scan_bodies)
	queue_redraw()


func _clear_body_nodes() -> void:
	for body_id in _body_nodes_by_id.keys():
		var node: Node2D = _body_nodes_by_id[body_id]
		if node != null and is_instance_valid(node):
			node.queue_free()
	_body_nodes_by_id.clear()
	_body_nodes.clear()
	_planets.clear()
	_scan_bodies.clear()


func _make_body_node(body_data: PlanetData) -> Node2D:
	if body_data.landable:
		var planet := Planet.new()
		planet.setup(body_data)
		return planet
	var body := CelestialBodyScript.new()
	body.setup(body_data)
	return body


## 데이터 순서를 그대로 따라가도록 목록을 다시 만든다(HUD·스캔 대상이 같은 순서를 본다).
func _sync_body_arrays() -> void:
	_body_nodes.clear()
	_planets.clear()
	_scan_bodies.clear()
	for body_data in GameState.bodies:
		var node: Node2D = _body_nodes_by_id.get(body_data.id)
		if node == null or not is_instance_valid(node):
			continue
		_body_nodes.append(node)
		if body_data.landable:
			_planets.append(node)
		if body_data.landable or body_data.dockable:
			_scan_bodies.append(node)


func _process(delta: float) -> void:
	GameState.current_scene_kind = "space"
	GameState.player_position = ship.position
	GameState.player_heading = ship.heading
	GameState.player_velocity = ship.velocity
	_high_speed_notice_time = maxf(_high_speed_notice_time - delta, 0.0)
	_drive_toggle_cooldown = maxf(_drive_toggle_cooldown - delta, 0.0)
	_near_miss_flash = maxf(_near_miss_flash - delta, 0.0)
	match _phase:
		Phase.PLAYING:
			_follow_ship(delta)
			_update_environment(delta)
			_update_first_flight_hints(delta)
			# 개방형 루프: 관문 통과 횟수는 엔딩 조건이 아니다.
			# 드라이브를 켜고 우주 끝 거리에 도달하면 그대로 넘어간다.
			if GameState.drive_active and GameState.max_distance_from_earth >= Tuning.UNIVERSE_EDGE_DISTANCE:
				_begin_edge_ending()
		Phase.EARTH_LAUNCH:
			_update_earth_launch(delta)
		Phase.TRANSITION:
			_update_transition(delta)
		Phase.RETURN_TRANSITION:
			_update_return_transition(delta)
		Phase.WRECK:
			_wreck_timer = maxf(_wreck_timer - delta, 0.0)
			if _wreck_timer <= 0.0:
				_resolve_wreck()
		Phase.ENDING:
			pass
	if _phase != Phase.RETURN_TRANSITION and _phase != Phase.ENDING:
		starfield.focus = camera.position
	if _gate_lane.begun or _is_drive_cruising() or _nearest_planet_for_ring() != null or _near_miss_flash > 0.0 or ship.velocity.length() >= Tuning.NEAR_MISS_MIN_SPEED:
		queue_redraw()


func _physics_process(delta: float) -> void:
	if _is_crafting_open() or _phase == Phase.ENDING:
		ship.set_stick(Vector2.ZERO)
		ship.braking = false
		ship.thrusting = false
		return
	if _phase != Phase.PLAYING:
		return
	_landing_grace = maxf(_landing_grace - delta, 0.0)
	_collision_invulnerability = maxf(_collision_invulnerability - delta, 0.0)
	var previous_position := ship.position
	var previous_body_positions := _capture_body_positions()
	_motion_collision_observed = false
	# 천체 이동과 우주선 적분을 같은 시간 구간으로 묶어 상대 swept 선분을 만든다.
	_advance_comets(delta)
	GameState.advance_orbit(delta)
	_sync_orbit_positions()
	ship.set_stick(_read_input_direction())
	ship.braking = _read_brake()
	for planet in _planets:
		ship.apply_acceleration(planet.gravity_at(ship.position), delta)
		planet.apply_atmosphere_drag(ship, delta)
	# R2 환경 단서: 경계 지역에서는 위치만으로 결정되는 중력 이상이 걸리고
	# 조향 관성이 느려진다. 거리 d < 60,000에서는 둘 다 정확히 평범한 값이다.
	ship.apply_acceleration(CosmicField.gravity_at(ship.position, GameState.universe_seed), delta)
	ship.turn_rate_scale = lerpf(1.0, CosmicField.turn_scale(GameState.distance_from_earth), 1.0 - GameState.turn_anomaly_relief())
	# M8.1: 고속에서 드라이브 OFF로 전환한 구간은 완만한 감속률을 적용해
	# 일반 속도 범위로 자연스럽게 돌아오게 한다(순간이동·즉사 충돌 방지).
	if not GameState.drive_active and ship.velocity.length() > Tuning.SOFT_SPEED_CAP * Tuning.DRIVE_OFF_CAP_PULL_EXIT:
		ship.cap_pull_rate = Tuning.DRIVE_OFF_CAP_PULL
	else:
		ship.cap_pull_rate = Tuning.SOFT_CAP_PULL
	ship.integrate(delta)
	var intended_position := ship.position
	var intended_velocity := ship.velocity
	_motion_previous_body_positions = previous_body_positions
	_motion_active = true
	# M8: 고속 구간에서도 충돌·항성·착륙 판정을 끄지 않는다.
	# 충돌 응답을 먼저 적용한 뒤에도 Near-Miss는 저장해 둔 의도된 이동 선분을 본다.
	# 따라서 응답으로 바뀐 위치가 근접 거리를 인위적으로 만들거나 없애지 않는다.
	_constrain_star(previous_position)
	_check_obstacle_collisions(previous_position)
	_update_trap_suspect(delta)
	if _phase == Phase.PLAYING:
		_check_landing(previous_position)
	if _phase == Phase.PLAYING:
		_update_near_miss(previous_position, intended_position, intended_velocity, delta, _motion_collision_observed)
	_motion_active = false
	_motion_collision_observed = false
	_motion_previous_body_positions.clear()
	if _phase == Phase.PLAYING:
		# 공전 시계는 이 프레임 앞에서 한 번만 전진했다.
		_update_procedural_streaming(delta, false)
		_update_high_speed(previous_position, delta)
	GameState.fuel = ship.fuel
	GameState.hull = ship.hull


func _capture_body_positions() -> Dictionary:
	var positions: Dictionary = {}
	for node in _body_nodes:
		if node != null and is_instance_valid(node) and node.data != null:
			positions[String(node.data.id)] = node.position
	return positions


## 현재 프레임의 상대 이동을 Near-Miss 판정기에 전달한다.
## collision_already_handled가 참이면 실제 응답이 끝난 프레임이므로 새 보상을 커밋하지 않는다.
func _update_near_miss(previous: Vector2, intended: Vector2, intended_velocity: Vector2, delta: float, collision_already_handled: bool = false) -> void:
	var samples: Array = []
	if not collision_already_handled:
		for node in _body_nodes:
			if node == null or not is_instance_valid(node) or node.data == null or node is Planet:
				continue
			var body: PlanetData = node.data
			# 행성은 기존 착륙 규칙을 유지하고, 실제 충돌체와 항성만 근접 회피 대상이다.
			if not body.collidable and body.body_type != "star":
				continue
			var hit_radius := float(body.radius) + Ship.SHIP_RADIUS
			if body.body_type == "star":
				hit_radius += 8.0
			var body_id := String(body.id)
			var body_from: Vector2 = _motion_previous_body_positions.get(body_id, node.position)
			var broad_radius := hit_radius + Tuning.NEAR_MISS_GAP
			# 활성 천체가 많아도 원거리에는 샘플 Dictionary를 할당하지 않는다.
			# 상태가 있는 천체는 이탈 확인과 재무장을 위해 계속 전달한다.
			if not _near_miss.has_state(body_id) and NearMissSystemScript.segment_distance_squared(previous - body_from, intended - node.position, Vector2.ZERO) > broad_radius * broad_radius:
				continue
			samples.append({
				"id": body_id,
				"position": node.position,
				"previous_position": body_from,
				"hit_radius": hit_radius,
				"velocity": body.velocity,
				"display_name": body.display_name,
				"body_type": body.body_type,
				"zone": body.zone,
			})
	var result: Dictionary = _near_miss.update(delta, previous, intended, intended_velocity, samples)
	for event in result.get("events", []):
		_handle_near_miss_event(event)
	if bool(result.get("chain_broken", false)):
		hud.show_hint("항해 흐름이 끊겼습니다 · 다음 근접 통과에서 다시 시작하세요")
	hud.set_near_miss_flow(int(result.get("chain", 0)), float(result.get("chain_remaining", 0.0)), GameState.near_miss_scan_boost, GameState.near_miss_scan_bonus)


func _handle_near_miss_event(event: Dictionary) -> void:
	var reward: Dictionary = GameState.on_near_miss(event)
	hud.show_near_miss(event)
	_near_miss_audio.play(int(event.get("chain", 1)))
	_near_miss_flash = Tuning.NEAR_MISS_EFFECT_DURATION
	_near_miss_effect_position = event.get("position", ship.position)
	_near_miss_effect_direction = event.get("direction", ship.velocity.normalized())
	_near_miss_effect_chain = int(event.get("chain", 1))
	var clue := String(reward.get("clue", ""))
	if not clue.is_empty():
		hud.show_notice(clue)
	queue_redraw()


func _clear_near_miss_state() -> void:
	_near_miss.reset()
	GameState.clear_near_miss_transient()
	_near_miss_flash = 0.0
	_near_miss_effect_chain = 0
	_motion_active = false
	_motion_collision_observed = false
	_motion_previous_body_positions.clear()
	if hud != null:
		hud.clear_near_miss()


func _register_near_miss_collision(body_id: String) -> void:
	# 실제 응답이 일어난 접촉만 추가로 등록한다. swept 판정기가 이미 같은
	# 접촉을 처리했다면 had_chain이 false이므로 안내도 중복하지 않는다.
	_motion_collision_observed = true
	var had_chain := _near_miss.register_collision(body_id)
	if had_chain and hud != null:
		hud.show_hint("항해 흐름이 끊겼습니다 · 다음 근접 통과에서 다시 시작하세요")
		hud.set_near_miss_flow(0, 0.0, GameState.near_miss_scan_boost, GameState.near_miss_scan_bonus)


func _is_drive_cruising() -> bool:
	# M8.1: 제작 상태가 아니라 현재 가동 상태 + 실제 속도 기준으로 판정한다.
	return GameState.drive_active and ship.velocity.length() >= Tuning.DRIVE_CRUISE_SPEED


## M8.2: 착륙 판정선을 그릴 최근접 행성. 중력권 안에서만 반환한다.
func _nearest_planet_for_ring():
	var best = null
	var best_distance := INF
	for planet in _planets:
		var d := ship.position.distance_to(planet.position)
		if d <= planet.gravity_radius() * 1.1 and d < best_distance:
			best_distance = d
			best = planet
	return best


## M8 고속 항해: 경계 관문을 통과/놓치며 드라이브를 안정화한다.
## M8.1: 드라이브를 껐다 켜도 관문 항로는 이어서 사용된다(stop은 일시정지).
## 관문별 resolved 판정이 유지되어 보상·페널티·진행도가 중복 적용되지 않는다.
func _update_high_speed(previous_position: Vector2, delta: float) -> void:
	var cruising := _is_drive_cruising()
	if cruising and not _cruising:
		_cruising = true
		_high_speed_time = 0.0
		if not _gate_lane.begun:
			_gate_lane.begin(GameState.universe_seed, ship.position, ship.velocity.normalized())
		elif not _gate_lane.active:
			_gate_lane.active = true
		GameState.on_high_speed_enter()
		hud.show_notice("경계 항해 진입 · 전방 관문을 통과해 드라이브를 안정화하세요")
	elif not cruising and _cruising:
		_cruising = false
		_gate_lane.stop()
		GameState.on_high_speed_exit(_high_speed_time)
		_high_speed_time = 0.0
	if not cruising:
		return
	_high_speed_time += delta
	var result := _gate_lane.update(previous_position, ship.position)
	# 관문은 목표가 아니라 현상이다. 통과하면 이득, 놓치면 가벼운 손실만 있다.
	if int(result["cleared"]) > 0:
		ship.fuel = minf(GameState.fuel_max(), ship.fuel + Tuning.NAV_GATE_CLEAR_FUEL)
		GameState.on_nav_gate_result(true)
		hud.show_notice("경계 균열 통과 · 연료 +%d" % int(Tuning.NAV_GATE_CLEAR_FUEL))
	if int(result["missed"]) > 0:
		GameState.on_nav_gate_result(false)
		ship.velocity *= Tuning.NAV_GATE_MISS_SLOW
		ship.fuel = maxf(ship.fuel - Tuning.NAV_GATE_MISS_FUEL, 0.0)
		hud.show_notice("경계 균열을 지나쳤습니다 · 연료 -%d" % int(Tuning.NAV_GATE_MISS_FUEL))
	GameState.fuel = ship.fuel
	GameState.hull = ship.hull


## M8 swept circle 판정: 이전 위치 → 현재 위치 선분이 원과 겹치는지 검사한다.
## t/point는 최소 거리 지점, contact_t/contact_point는 충돌 응답의 진입 지점이다.
static func segment_hits_circle(from: Vector2, to: Vector2, center: Vector2, radius: float) -> Dictionary:
	var segment := to - from
	var length_squared := segment.length_squared()
	var closest_t := 0.0
	if length_squared > 0.0001:
		closest_t = clampf((center - from).dot(segment) / length_squared, 0.0, 1.0)
	var closest := from + segment * closest_t
	var distance := closest.distance_to(center)
	var hit := distance <= radius
	var contact_t := closest_t
	var contact_point := closest
	if hit and length_squared > 0.0001:
		var offset := from - center
		var b := 2.0 * offset.dot(segment)
		var c := offset.length_squared() - radius * radius
		var discriminant := b * b - 4.0 * length_squared * c
		if discriminant >= 0.0:
			var root := sqrt(maxf(discriminant, 0.0))
			var entry := (-b - root) / (2.0 * length_squared)
			contact_t = clampf(entry, 0.0, 1.0)
			contact_point = from + segment * contact_t
	return {
		"hit": hit,
		"t": closest_t,
		"closest_t": closest_t,
		"point": closest,
		"distance": distance,
		"contact_t": contact_t,
		"contact_point": contact_point,
	}


func _update_procedural_streaming(delta: float, advance_orbit_clock: bool = true) -> void:
	var direction := ship.velocity.normalized() if ship.velocity.length_squared() > 1.0 else Vector2.from_angle(ship.heading)
	var result: Dictionary = GameState.update_exploration(ship.position, direction, delta, advance_orbit_clock)
	if bool(result.get("changed", false)):
		_build_planets()
	_sync_orbit_positions()
	var emergency_resource := String(result.get("emergency_resource", ""))
	if not emergency_resource.is_empty() and GameState.assisted_mode:
		hud.show_notice("긴급 신호 포착 · 전방의 %s 화물을 확인하세요" % ResourceCatalogScript.display_name(emergency_resource))


## R11 공전 반영. 데이터가 들고 있는 위치를 노드에 그대로 옮긴다.
## 천체를 다시 만들지 않으므로(증분 갱신 유지) 공전이 재생성을 유발하지 않는다.
func _sync_orbit_positions() -> void:
	for body_data in GameState.bodies:
		var node: Node2D = _body_nodes_by_id.get(body_data.id)
		if node == null or not is_instance_valid(node):
			continue
		if node.position != body_data.space_position:
			node.position = body_data.space_position


func _advance_comets(delta: float) -> void:
	for planet in _planets:
		if planet.data.body_type == "comet":
			planet.advance_comet(delta)


func _constrain_star(previous: Vector2 = Vector2.INF) -> void:
	hud.star_warning = false
	for node in _body_nodes:
		if node.data.body_type == "star":
			_constrain_star_body(node.data, node.position, previous)


func _constrain_star_body(body: PlanetData, star_position: Vector2, previous: Vector2) -> void:
	var minimum := body.radius + Ship.SHIP_RADIUS + 8.0
	var offset := ship.position - star_position
	var distance := offset.length()
	var swept := _sweep_body_circle(String(body.id), star_position, previous, minimum)
	if distance < Tuning.STAR_WARNING_DISTANCE + Ship.SHIP_RADIUS or bool(swept["hit"]):
		hud.star_warning = true
	if distance >= minimum and not bool(swept["hit"]):
		return
	# M8.1 끼임 방지: 표면에서 막 벗어나는 중이면 응답하지 않는다.
	# 기존에는 접촉 프레임마다 position을 표면으로 되돌리고 velocity *= 0.72를
	# 적용해 항성 표면에 영구히 달라붙는 갇힘 버그가 있었다.
	var prev_distance := float(swept["start_distance"])
	var end_distance := float(swept["end_distance"])
	if float(swept.get("contact_t", swept["t"])) <= 0.001 and prev_distance >= minimum - 0.01 and end_distance >= minimum - 0.01:
		return
	var normal := offset.normalized() if distance > 0.001 else Vector2.RIGHT
	# 진입 법선은 현재 위치가 원 안쪽인지 바깥쪽인지와 무관하게 보존한다.
	# 반대쪽 내부에서 끝난 고속 이동을 현재 offset 법선으로 밀어내면 오히려
	# 항성을 관통시킨 채 반대편 표면에 놓는 결과가 되기 때문이다.
	var contact_normal := Vector2(swept.get("contact_normal", Vector2.ZERO))
	if contact_normal.length_squared() > 0.0001:
		normal = contact_normal.normalized()
	elif distance <= 0.001 or distance > minimum:
		normal = -ship.velocity.normalized() if ship.velocity.length_squared() > 0.0001 else normal
	_register_near_miss_collision(String(body.id))
	# 고속에서도 관통하지 않도록 접촉 지점 바깥(스킨 포함)으로 밀어낸다.
	ship.position = star_position + normal * (minimum + Tuning.STAR_COLLISION_SKIN)
	var inward := ship.velocity.dot(normal)
	if inward < 0.0:
		# 법선 성분만 반사하고 접선 성분은 보존한다.
		ship.velocity -= normal * inward * (1.0 + Tuning.COLLISION_RESTITUTION)
		ship.velocity *= Tuning.STAR_CONTACT_DAMP
	var outward_speed := ship.velocity.dot(normal)
	if outward_speed < Tuning.COLLISION_MIN_ESCAPE_SPEED:
		ship.velocity += normal * (Tuning.COLLISION_MIN_ESCAPE_SPEED - outward_speed)
	hud.star_warning = true


## M8.1 끼임 방지 충돌 응답.
## 기존 응답은 ① 세그먼트 시작점의 단순 접촉까지 swept 히트로 인정하고
## ② 우주선을 정확히 표면으로 되돌리며 ③ 속도를 법선 방향으로 "교체"해
## 접선 성분을 지웠다. 그 결과 작은 운석에 한 번 닿으면 영구히 달라붙어
## 바깥으로 풀 추력을 줘도 탈출할 수 없는 갇힘 버그가 발생했다.
## 이제 ① 떠나는 중(시작점만 접촉 + 양 끝이 표면 밖)이면 응답하지 않고
## ② 스킨 만큼 바깥에 놓으며 ③ 법선 성분만 반사하고 접선 성분을 보존해
## 표면을 따라 미끄러지듯 빠져나올 수 있게 한다.
func _check_obstacle_collisions(previous: Vector2 = Vector2.INF) -> void:
	for node in _body_nodes:
		if node is Planet:
			continue
		var body_data: PlanetData = node.data
		if not body_data.collidable:
			continue
		var minimum: float = body_data.radius + Ship.SHIP_RADIUS
		var swept := _sweep_body_circle(String(body_data.id), node.position, previous, minimum)
		if not bool(swept["hit"]):
			continue
		var offset: Vector2 = ship.position - node.position
		var distance: float = offset.length()
		var prev_distance := float(swept["start_distance"])
		var end_distance := float(swept["end_distance"])
		# 표면에서 막 벗어나는 중이면(시작점만 접촉하고 양 끝이 모두 표면 밖)
		# 응답하지 않는다. 이것이 갇힘 버그의 핵심 원인이다.
		if float(swept.get("contact_t", swept["t"])) <= 0.001 and prev_distance >= minimum - 0.01 and end_distance >= minimum - 0.01:
			continue
		var normal: Vector2 = offset.normalized() if distance > 0.001 else Vector2.RIGHT
		# 최소 거리점이 아니라 실제 원 진입점의 법선으로 되돌린다. 현재 위치가
		# 반대쪽 내부에 있어도 같은 규칙을 적용해 고속 관통을 출구로 밀어내지 않는다.
		# 정중앙 관통처럼 법선이 퇴화하면 온 방향의 반대로 튕겨낸다.
		var point_normal := Vector2(swept.get("contact_normal", Vector2.ZERO))
		if point_normal.length_squared() > 0.0001:
			normal = point_normal.normalized()
		elif (distance <= 0.001 or distance > minimum) and ship.velocity.length_squared() > 0.0001:
			normal = -ship.velocity.normalized()
		_register_near_miss_collision(String(body_data.id))
		# 스킨만큼 바깥에 놓아 다음 프레임의 swept가 "떠나는 중"으로 판정되게 한다.
		ship.position = node.position + normal * (minimum + Tuning.COLLISION_SKIN)
		var speed := ship.velocity.length()
		if speed >= Tuning.COLLISION_MIN_SPEED and _collision_invulnerability <= 0.0:
			var is_asteroid: bool = body_data.body_type == "asteroid"
			var damage_cap := Tuning.ASTEROID_COLLISION_DAMAGE_MAX if is_asteroid else Tuning.OBSTACLE_COLLISION_DAMAGE_MAX
			var damage := clampf((speed - Tuning.COLLISION_MIN_SPEED) * Tuning.COLLISION_DAMAGE_SCALE, 2.0, damage_cap)
			# R12: 첫 비행(착륙 전)에는 충돌 손상을 출항 보정 상한으로 낮춘다.
			if GameState.first_flight_assist():
				damage = minf(damage, Tuning.FIRST_FLIGHT_IMPACT_DAMAGE_MAX)
			ship.hull = maxf(ship.hull - damage, 0.0)
			GameState.hull = ship.hull
			_collision_invulnerability = Tuning.ASTEROID_COLLISION_INVULNERABILITY if is_asteroid else Tuning.COLLISION_INVULNERABILITY
			GameState.report_hull_damage(DamageReportScript.ASTEROID if is_asteroid else DamageReportScript.OBSTACLE, damage)
			if ship.hull <= 0.0:
				var cause_name := "소행성 충돌" if is_asteroid else "장애물 충돌"
				_handle_wreck(cause_name)
				return
		# 속도 응답: 법선 성분만 반사하고 접선 성분은 보존한다(표면 슬라이딩).
		var inward := ship.velocity.dot(normal)
		if inward < 0.0:
			ship.velocity -= normal * inward * (1.0 + Tuning.COLLISION_RESTITUTION)
		# 최소 이탈 속도를 보장해 저속으로 파묻힌 상태에서도 빠져나오게 한다.
		var outward_speed := ship.velocity.dot(normal)
		if outward_speed < Tuning.COLLISION_MIN_ESCAPE_SPEED:
			ship.velocity += normal * (Tuning.COLLISION_MIN_ESCAPE_SPEED - outward_speed)
		_landing_grace = maxf(_landing_grace, 0.35)
	_separate_collisions()


## 여러 충돌체가 겹칠 때 어떤 몸체에도 파묻히지 않도록 밀어낸다.
## M8.1: 스킨만큼 바깥에 놓아 다음 프레임 swept가 떠나는 중으로 판정되게 한다.
func _separate_collisions() -> void:
	for pass_index in 3:
		var moved := false
		for node in _body_nodes:
			if node is Planet:
				continue
			var body_data: PlanetData = node.data
			if not body_data.collidable:
				continue
			var minimum: float = body_data.radius + Ship.SHIP_RADIUS
			var offset: Vector2 = ship.position - node.position
			if offset.length() >= minimum:
				continue
			var normal: Vector2 = offset.normalized() if offset.length() > 0.001 else Vector2.RIGHT
			ship.position = node.position + normal * (minimum + Tuning.COLLISION_SKIN)
			moved = true
		if not moved:
			return


## swept 판정 시작점. 호출부가 이전 위치를 주지 않으면 현재 위치(정지 판정)로 본다.
func _sweep_origin(previous: Vector2) -> Vector2:
	if previous == Vector2.INF:
		return ship.position
	return previous


## 우주선과 원형 충돌체의 같은 시간 구간을 하나의 상대 선분으로 만든다.
## 실제 물리 프레임에서는 천체의 이전 위치까지 반영하고, 기존 테스트처럼
## _motion_active가 꺼진 직접 호출에서는 과거의 우주선만 보는 swept와 동일하다.
## 충돌 응답이 이미 위치를 바꿨다면 바뀐 현재 위치를 사용해 다음 천체를 검사한다.
func _sweep_body_circle(body_id: String, body_position: Vector2, previous: Vector2, radius: float, to_position: Vector2 = Vector2.INF) -> Dictionary:
	var sweep_from := _sweep_origin(previous)
	var sweep_to := ship.position if to_position == Vector2.INF else to_position
	var swept: Dictionary
	if _motion_active:
		var body_from: Vector2 = _motion_previous_body_positions.get(body_id, body_position)
		var relative_from := sweep_from - body_from
		var relative_to := sweep_to - body_position
		swept = segment_hits_circle(relative_from, relative_to, Vector2.ZERO, radius)
		swept["relative"] = true
		var contact_t := float(swept.get("contact_t", swept["t"]))
		var relative_contact_point := Vector2(swept.get("contact_point", swept["point"]))
		var contact_body_position := body_from.lerp(body_position, contact_t)
		swept["contact_body_position"] = contact_body_position
		swept["world_point"] = contact_body_position + relative_contact_point
		swept["contact_normal"] = relative_contact_point.normalized()
		swept["start_distance"] = relative_from.length()
		swept["end_distance"] = relative_to.length()
	else:
		swept = segment_hits_circle(sweep_from, sweep_to, body_position, radius)
		swept["relative"] = false
		var static_contact_point := Vector2(swept.get("contact_point", swept["point"]))
		swept["contact_body_position"] = body_position
		swept["world_point"] = static_contact_point
		swept["contact_normal"] = (static_contact_point - body_position).normalized()
		swept["start_distance"] = sweep_from.distance_to(body_position)
		swept["end_distance"] = sweep_to.distance_to(body_position)
	return swept


## M8.1 충돌 후 갇힘 의심 상태 계측. 로컬 opt-in 계측이 켜져 있을 때만
## 파일에 기록되며 사용자 식별정보는 collect하지 않는다.
func _update_trap_suspect(delta: float) -> void:
	var pushing := ship.stick_input.length_squared() > 0.0001 or ship.braking
	var slow := ship.velocity.length() < Tuning.TRAP_SUSPECT_SPEED
	var near_body = _nearest_collidable_within(Tuning.TRAP_SUSPECT_RANGE)
	if pushing and slow and near_body != null:
		_trap_suspect_time += delta
		if _trap_suspect_time >= Tuning.TRAP_SUSPECT_TIME and not _trap_suspect_reported:
			_trap_suspect_reported = true
			GameState.telemetry_event("collision_trap_suspect", {
				"body_id": String(near_body.data.id),
				"body_x": snappedf(near_body.position.x, 0.1),
				"body_y": snappedf(near_body.position.y, 0.1),
				"ship_x": snappedf(ship.position.x, 0.1),
				"ship_y": snappedf(ship.position.y, 0.1),
				"speed": snappedf(ship.velocity.length(), 0.1),
			})
	else:
		_trap_suspect_time = 0.0
		_trap_suspect_reported = false


func _nearest_collidable_within(extra_range: float):
	var best = null
	var best_gap := INF
	for node in _body_nodes:
		if node is Planet:
			continue
		if not node.data.collidable:
			continue
		var gap: float = ship.position.distance_to(node.position) - (float(node.data.radius) + Ship.SHIP_RADIUS)
		if gap <= extra_range and gap < best_gap:
			best_gap = gap
			best = node
	return best


func _nearest_dockable():
	var best = null
	var best_distance := INF
	for node in _scan_bodies:
		if not node.data.dockable:
			continue
		var distance := ship.position.distance_to(node.position)
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


func _try_docking() -> void:
	if _phase != Phase.PLAYING or _is_crafting_open():
		return
	var target = _nearest_dockable()
	if target == null:
		return
	var distance := ship.position.distance_to(target.position)
	# R3: 신호 증폭기가 있으면 엑시움 신호를 더 멀리서 붙잡는다.
	var dock_range := Tuning.DOCKING_RANGE
	if String(target.data.body_type) == "exotic_matter" and GameState.signal_amplifier_ready():
		dock_range *= Tuning.SIGNAL_AMPLIFIER_RANGE_SCALE
	if distance > target.data.radius + dock_range:
		hud.show_notice("도킹 범위 안으로 접근하세요")
		return
	if ship.velocity.length() > Tuning.DOCKING_MAX_SPEED:
		hud.show_notice("속도를 낮춘 후 도킹하세요")
		return
	if target.data.body_type in ["exotic_matter", "cache", "meteor"]:
		_collect_resource_body(target)
		ship.velocity = Vector2.ZERO
		return
	if not target.data.reward_claimed:
		for resource_id in ["ice", "methane", "iron_ore"]:
			GameState.gain_resource(resource_id, 2)
		ship.hull = minf(Ship.MAX_HULL, ship.hull + 10.0)
		GameState.hull = ship.hull
		target.data.reward_claimed = true
		target.queue_redraw()
		GameState.telemetry_event("derelict_interaction", {"target": String(target.data.id), "kind": "salvage"})
		var fragment := GameState.acquire_fragment(Knowledge.SOURCE_DERELICT, String(target.data.id))
		GameState.request_autosave("docking")
		if bool(fragment.get("added", false)):
			hud.show_notice("보상 획득: 자원 +2 · 선체 +10 · 데이터 조각")
		else:
			hud.show_notice("보상 획득: 자원 +2 · 선체 +10")
	else:
		hud.show_notice("이미 보상을 획득한 폐우주선입니다")
	ship.velocity = Vector2.ZERO


func _collect_resource_body(target: Node) -> void:
	var resource_id := String(target.data.resource_id)
	if resource_id == ResourceCatalogScript.EXIUM:
		# M8.2: 신호를 실제로 마주친 시점에 엑시움 관련 UI를 연다(사전 스포일러 방지 해제).
		GameState.note_exium_encounter()
	if target.data.reward_claimed:
		hud.show_notice("이미 회수한 신호입니다")
		return
	if resource_id.is_empty():
		return
	var amount := maxi(target.data.reward_amount, 1)
	GameState.gain_resource(resource_id, amount, "signal")
	target.data.reward_claimed = true
	target.queue_redraw()
	if resource_id == ResourceCatalogScript.EXIUM:
		GameState.telemetry_event("exium_acquired", {"amount": amount, "source": String(target.data.id)})
		var fragment := GameState.acquire_fragment(Knowledge.SOURCE_SIGNAL, String(target.data.id))
		if bool(fragment.get("added", false)):
			hud.show_notice("엑시움 +%d · 신호에서 데이터 조각" % amount)
		else:
			hud.show_notice("엑시움 +%d" % amount)
	else:
		hud.show_notice("%s +%d" % [ResourceCatalogScript.display_name(resource_id), amount])


## R3 발견 경로: 성단·성운에 가까이 가면 관측 기록이 남고 지식 조각을 얻는다.
## 충돌·도킹 없이 지나가도 된다(관측은 접촉이 아니다).
func _check_observation() -> void:
	for node in _body_nodes:
		var body_type := String(node.data.body_type)
		if body_type != "cluster" and body_type != "nebula":
			continue
		if node.data.reward_claimed:
			continue
		if ship.position.distance_to(node.position) > float(node.data.radius) + 40.0:
			continue
		node.data.reward_claimed = true
		var fragment := GameState.acquire_fragment(Knowledge.SOURCE_CLUSTER, String(node.data.id))
		if bool(fragment.get("added", false)):
			hud.show_notice("관측 기록 · 데이터 조각")
		else:
			hud.show_notice("관측 기록")


func _update_environment(delta: float = 0.5) -> void:
	# R2 환경 단서: 배경 별 밀도가 실제 천체 밀도와 같은 함수를 따른다.
	if starfield != null:
		starfield.set_star_density(CosmicField.star_density(GameState.distance_from_earth))
	_check_observation()
	var was_inside := _nebula_active
	var inside_nebula := false
	for node in _body_nodes:
		if node.data.body_type == "nebula" and ship.position.distance_to(node.position) < node.data.radius:
			inside_nebula = true
			break
	_nebula_active = inside_nebula
	hud.nebula_active = inside_nebula
	if inside_nebula and not was_inside:
		hud.show_notice("성운 진입")


func _read_input_direction() -> Vector2:
	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if joystick.direction.length_squared() > 0.0001:
		dir = joystick.direction.normalized()
	return dir


func _read_brake() -> bool:
	return Input.is_action_pressed("brake") or _brake_button_pressed


## M8.1 카메라 추적.
## 기존에는 position.lerp(ship.position, 5.0*delta)만 사용해 최고 속도에서
## 정상 상태 지연이 v/k = 4500/5 = 900px까지 커져 우주선이 화면 밖으로 사라졌다.
## 이제 ① 속도 비례 zoom ② 강한 추적 + 전방 look-ahead ③ 화면 안전 영역
## 하드 클램프로 원인을 해결한다. 클램프가 마지막 보루라 청크 리빌드·
## 장면 전환 직후에도 우주선이 화면 안에 항상 남는다.
## R12 첫 비행 안내. 조작 가능한 것만 알려주고, 위험한 순간에만 브레이크를 짚어 준다.
## 착륙을 마치면 더 이상 나오지 않는다(첫 비행 구간 전용).
func _update_first_flight_hints(delta: float) -> void:
	if GameState.landing_count > 0:
		return
	_hint_elapsed += delta
	if _hint_elapsed >= 0.8:
		hud.show_hint(GameState.hint_request(FlightHints.FLIGHT_CONTROLS))
	var nearest: Node2D = hud.nearest_planet() if hud != null else null
	if nearest != null and nearest is Planet:
		var dist: float = ship.position.distance_to(nearest.position)
		var approach: float = (nearest as Planet).approach_speed(ship.velocity, ship.position)
		if approach > Tuning.SAFE_MAX and dist < (nearest as Planet).gravity_radius() * 1.6:
			hud.show_hint(GameState.hint_request(FlightHints.BRAKE))
	if _hint_elapsed >= 7.0:
		hud.show_hint(GameState.hint_request(FlightHints.NAV_CYCLE))


func _follow_ship(delta: float) -> void:
	var speed := ship.velocity.length()
	var zoom_value := CameraRigScript.smooth_zoom(camera.zoom.x, CameraRigScript.zoom_for_speed(speed), delta)
	camera.zoom = Vector2.ONE * zoom_value
	var target := CameraRigScript.follow_target(ship.position, ship.velocity)
	camera.position = camera.position.lerp(target, 1.0 - exp(-Tuning.CAMERA_FOLLOW_STIFFNESS * delta))
	camera.position = CameraRigScript.clamp_to_safe_area(camera.position, ship.position, zoom_value, get_viewport_rect().size)
	camera.rotation = lerp_angle(camera.rotation, 0.0, 1.0 - exp(-2.5 * delta))


func _check_landing(previous: Vector2 = Vector2.INF) -> void:
	if _landing_grace > 0.0:
		return
	for i in _planets.size():
		var planet: Planet = _planets[i]
		var outer := planet.data.radius + Tuning.HEIGHT_AMPLITUDE + Ship.SHIP_RADIUS
		var swept := _sweep_body_circle(String(planet.data.id), planet.position, previous, outer, ship.position)
		if not bool(swept["hit"]):
			continue
		var contact: Vector2 = swept["world_point"]
		var contact_body_position: Vector2 = swept["contact_body_position"]
		var angle := (contact - contact_body_position).angle()
		var surface := planet.surface_radius_at(angle) + Ship.SHIP_RADIUS
		if float(swept["distance"]) > surface and planet.position.distance_to(ship.position) > planet.surface_radius_at((ship.position - planet.position).angle()) + Ship.SHIP_RADIUS:
			continue
		var approach := planet.approach_speed(ship.velocity, ship.position)
		# M8.1: 고속 표면 접촉 판정은 드라이브 ON/OFF가 아니라 "실제 속도" 기준이다.
		# 고속에서 드라이브를 끈 직후 감속 구간에서도 착륙 장면 대신 손상·급감속으로
		# 처리해 불공정한 즉사(접근 속도 400 초과 게임 오버)를 막는다.
		if ship.velocity.length() >= Tuning.HIGH_SPEED_IMPACT_SPEED:
			if _apply_high_speed_surface_impact(planet, angle):
				return
		_on_landing(i, planet.judge(approach), approach)
		return


## 경계 항해 중 행성 표면 접촉: 장면 전환 없이 손상·급감속으로 처리한다.
## 선체가 버티지 못하면 그대로 게임 오버가 된다.
func _apply_high_speed_surface_impact(planet: Planet, angle: float) -> bool:
	_register_near_miss_collision(String(planet.data.id))
	var outward := Vector2.from_angle(angle)
	var surface := planet.surface_radius_at(angle) + Ship.SHIP_RADIUS + 4.0
	ship.position = planet.position + outward * surface
	var inward := ship.velocity.dot(outward)
	if inward < 0.0:
		ship.velocity -= outward * inward * 1.8
	ship.velocity *= Tuning.HIGH_SPEED_SURFACE_SLOW
	ship.hull = maxf(ship.hull - Tuning.HIGH_SPEED_SURFACE_DAMAGE, 0.0)
	GameState.hull = ship.hull
	GameState.report_hull_damage(DamageReportScript.HIGH_SPEED_SURFACE, Tuning.HIGH_SPEED_SURFACE_DAMAGE)
	_collision_invulnerability = maxf(_collision_invulnerability, 1.0)
	_landing_grace = maxf(_landing_grace, 0.6)
	if ship.hull <= 0.0:
		_handle_wreck("고속 표면 충돌")
		return true
	return true


func _on_landing(index: int, result: Planet.LandingResult, approach: float) -> void:
	var planet: Planet = _planets[index]
	ship.velocity = Vector2.ZERO
	ship.thrusting = false
	ship.braking = false
	ship.control_enabled = false
	GameState.fuel = ship.fuel
	var damage := planet.landing_damage(approach)
	# R12: 첫 착륙은 탐험에 익숙해지는 과정이다. 손상을 상한까지만 적용하고
	# 파손(GAME_OVER)으로 이어지지 않게 한다. 두 번째 착륙부터는 기존 규칙 그대로다.
	var damage_cause := DamageReportScript.LANDING_COLLISION if result == Planet.LandingResult.COLLISION else DamageReportScript.LANDING_ROUGH
	if GameState.first_flight_assist():
		# 첫 착륙은 손상을 받지 않는다. 대신 무엇이 달랐는지 다음 착륙을 위해 알려준다.
		damage = 0.0
		damage_cause = DamageReportScript.LANDING_FIRST
		if result == Planet.LandingResult.GAME_OVER:
			result = Planet.LandingResult.COLLISION
	if damage > 0.0:
		ship.hull = maxf(ship.hull - damage, 0.0)
	GameState.hull = ship.hull
	GameState.last_landing_cause = damage_cause
	GameState.last_landing_damage = int(damage)
	if damage > 0.0:
		GameState.report_hull_damage(damage_cause, damage)
	if result == Planet.LandingResult.GAME_OVER or ship.hull <= 0.0:
		_handle_wreck("착륙 과속" if result == Planet.LandingResult.GAME_OVER else "착륙 충격")
		return
	GameState.current_planet = index
	GameState.player_in_ship = false
	GameState.on_landed(int(result))
	GameState.last_landing_result = result
	GameState.returning_to_space = false
	_start_transition(planet, result, approach)


func _start_transition(planet: Planet, result: Planet.LandingResult, approach: float) -> void:
	_close_crafting()
	_clear_near_miss_state()
	_phase = Phase.TRANSITION
	_transition_t = 0.0
	_transition_planet = planet
	_transition_result = result
	_transition_approach = approach
	_ship_angle = fposmod((ship.position - planet.position).angle(), TAU)
	_focus_angle = fposmod(_ship_angle + Tuning.ASTRO_TANGENT_OFFSET / Tuning.PLANET_SURFACE_RADIUS, TAU)
	_focus_point = planet.position + Vector2.from_angle(_focus_angle) * planet.surface_radius_at(_focus_angle)
	_ship_contact = planet.position + Vector2.from_angle(_ship_angle) * planet.surface_radius_at(_ship_angle)
	_start_zoom = camera.zoom.x
	_target_zoom = Tuning.PLANET_SURFACE_RADIUS / maxf(planet.data.radius, 1.0)
	_start_cam_rot = camera.rotation
	_target_cam_rot = _focus_angle + PI * 0.5
	camera.force_update_scroll()
	_start_contact_screen = get_viewport().get_canvas_transform() * _focus_point - get_viewport().get_visible_rect().size * 0.5
	_start_ship_pos = ship.position
	_end_ship_pos = _ship_contact + Vector2.from_angle(_ship_angle) * (Tuning.SHIP_TAIL_DROP / _target_zoom)
	_start_ship_rot = ship.rotation
	var tilt := 0.0
	match result:
		Planet.LandingResult.ROUGH:
			tilt = deg_to_rad(8.0)
		Planet.LandingResult.COLLISION:
			tilt = deg_to_rad(18.0)
	_target_ship_rot = _ship_angle + tilt
	_start_render_zoom = planet.render_zoom
	_end_render_zoom = _target_zoom
	_start_landmark_scale = planet.landmark_scale
	_end_landmark_scale = 2.5 / _target_zoom
	for other in _planets:
		if other != planet:
			other.render_zoom = 1.0
			other.landmark_scale = 1.0
			other.queue_redraw()
	hud.show_navigation = false
	resource_hud.visible = false
	_apply_input_mode()
	_spawn_impact_effect(planet, approach)


func _spawn_impact_effect(planet: Planet, approach: float) -> void:
	var effect := ImpactEffect.new()
	effect.position = _ship_contact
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
	var zoom_value := lerpf(_start_zoom, _target_zoom, e)
	var camera_rotation := lerp_angle(_start_cam_rot, _target_cam_rot, e)
	_set_transition_camera(zoom_value, camera_rotation)
	ship.position = _start_ship_pos.lerp(_end_ship_pos, e)
	ship.rotation = lerp_angle(_start_ship_rot, _target_ship_rot, smoothstep(0.0, 0.8, t))
	ship.heading = ship.rotation
	ship.scale = Vector2.ONE / zoom_value
	ship.thrusting = t > 0.12 and t < 0.92
	ship.advance_visual(delta)
	_transition_planet.render_zoom = lerpf(_start_render_zoom, _end_render_zoom, e)
	_transition_planet.landmark_scale = lerpf(_start_landmark_scale, _end_landmark_scale, e)
	_transition_planet.queue_redraw()
	if is_instance_valid(_impact_effect):
		_impact_effect.global_position = _ship_contact
		_impact_effect.scale = Vector2.ONE / zoom_value
	if _transition_result != Planet.LandingResult.SAFE:
		var shake := clampf((_transition_approach - Tuning.SAFE_MAX) / Tuning.COLLISION_MAX, 0.0, 1.0) * 5.0 * (1.0 - e)
		camera.position += Vector2(sin(_transition_t * 73.0), cos(_transition_t * 61.0)) * shake
	hud.modulate.a = 1.0 - clampf(t * 4.0, 0.0, 1.0)
	if t >= 1.0:
		_finish_transition()


func _set_transition_camera(zoom_value: float, camera_rotation: float) -> void:
	camera.zoom = Vector2.ONE * zoom_value
	camera.rotation = camera_rotation
	camera.position = _focus_point
	camera.force_update_scroll()
	_anchor_contact(_focus_point, _start_contact_screen)


func _anchor_contact(point: Vector2, desired_screen: Vector2) -> void:
	var canvas := get_viewport().get_canvas_transform()
	var center := get_viewport().get_visible_rect().size * 0.5
	var current_screen := canvas * point - center
	var basis := Transform2D(canvas.x, canvas.y, Vector2.ZERO)
	camera.position += basis.affine_inverse() * (current_screen - desired_screen)
	camera.force_update_scroll()


func _finish_transition() -> void:
	if _phase != Phase.TRANSITION:
		return
	_phase = Phase.CHANGING
	_set_transition_camera(_target_zoom, _target_cam_rot)
	ship.position = _end_ship_pos
	ship.rotation = _target_ship_rot
	ship.heading = ship.rotation
	ship.scale = Vector2.ONE / _target_zoom
	ship.thrusting = false
	_transition_planet.render_zoom = _end_render_zoom
	_transition_planet.landmark_scale = _end_landmark_scale
	_transition_planet.queue_redraw()
	_close_crafting()
	hud.visible = false
	resource_hud.visible = false
	_apply_input_mode()
	starfield.focus = camera.position
	GameState.handoff_zoom = 1.0
	GameState.handoff_angle = _focus_angle
	GameState.handoff_ship_angle = _ship_angle
	GameState.handoff_contact_screen = _start_contact_screen
	GameState.handoff_starfield_focus = starfield.focus
	GameState.current_scene_kind = "planet"
	GameState.surface_angle = _focus_angle
	GameState.request_autosave("landing")
	GameState.request_planet_scene()


func _start_earth_launch() -> void:
	_phase = Phase.EARTH_LAUNCH
	_earth_launch_elapsed = 0.0
	_earth_launch_start = ship.position
	_earth_launch_end = _earth_launch_start + Vector2.UP * Tuning.EARTH_LAUNCH_DISTANCE
	ship.velocity = Vector2.ZERO
	ship.rotation = -PI * 0.5
	ship.heading = ship.rotation
	ship.control_enabled = false
	ship.thrusting = true
	hud.show_navigation = false
	hud.modulate.a = 0.35
	hud.show_notice("지구 이륙 · 우주 끝 신호를 향해")
	_apply_input_mode()


func _update_earth_launch(delta: float) -> void:
	_earth_launch_elapsed += delta
	var t := clampf(_earth_launch_elapsed / Tuning.EARTH_LAUNCH_DURATION, 0.0, 1.0)
	var eased := smoothstep(0.0, 1.0, t)
	ship.position = _earth_launch_start.lerp(_earth_launch_end, eased)
	ship.thrusting = t < 0.92
	ship.advance_visual(delta)
	camera.position = ship.position
	starfield.focus = camera.position
	hud.modulate.a = lerpf(0.35, 1.0, eased)
	if t < 1.0:
		return
	GameState.earth_launch_pending = false
	GameState.telemetry_event("earth_launch_complete")
	_phase = Phase.PLAYING
	ship.control_enabled = true
	ship.velocity = Vector2.UP * 140.0
	ship.thrusting = false
	hud.show_navigation = true
	hud.modulate.a = 1.0
	hud.show_notice("지구 궤도 이탈")
	_apply_input_mode()
	_update_procedural_streaming(0.0)


func _start_return_transition() -> void:
	_phase = Phase.RETURN_TRANSITION
	_return_t = 0.0
	_return_planet = _planets[GameState.return_planet_index]
	_return_angle = fposmod(GameState.return_angle, TAU)
	_return_contact_screen = GameState.handoff_contact_screen
	var direction := Vector2.from_angle(_return_angle)
	var contact: Vector2 = _return_planet.position + direction * _return_planet.surface_radius_at(_return_angle)
	_return_start_camera_rot = _return_angle + PI * 0.5
	camera.zoom = Vector2.ONE
	camera.rotation = _return_start_camera_rot
	camera.position = contact
	camera.force_update_scroll()
	_anchor_contact(contact, _return_contact_screen)
	_return_start_camera = camera.position
	ship.reset(contact + direction * Tuning.TAKEOFF_SHIP_OFFSET)
	ship.rotation = _return_angle
	ship.heading = ship.rotation
	ship.scale = Vector2.ONE
	ship.velocity = Vector2.ZERO
	ship.control_enabled = false
	_return_start_ship = ship.position
	_return_end_ship = contact + direction * (Ship.SHIP_RADIUS + 40.0)
	_return_starfield_start = GameState.handoff_starfield_focus
	starfield.focus = _return_starfield_start
	var space_zoom := Tuning.PLANET_SURFACE_RADIUS / maxf(_return_planet.data.radius, 1.0)
	_return_planet.render_zoom = space_zoom
	_return_planet.landmark_scale = 2.5 / space_zoom
	_return_planet.queue_redraw()
	hud.visible = true
	hud.modulate.a = 0.0
	hud.show_navigation = false
	resource_hud.visible = true
	resource_hud.modulate.a = 0.0
	_apply_input_mode()
	_landing_grace = RETURN_GRACE


func _update_return_transition(delta: float) -> void:
	_return_t += delta
	var t := clampf(_return_t / Tuning.TRANSITION_DURATION, 0.0, 1.0)
	var e := smoothstep(0.0, 1.0, t)
	camera.zoom = Vector2.ONE
	camera.rotation = lerp_angle(_return_start_camera_rot, 0.0, e)
	camera.position = _return_start_camera.lerp(_return_end_ship, e)
	ship.position = _return_start_ship.lerp(_return_end_ship, e)
	ship.rotation = _return_angle
	ship.heading = ship.rotation
	ship.scale = Vector2.ONE
	starfield.focus = _return_starfield_start.lerp(camera.position, e)
	hud.modulate.a = e
	resource_hud.modulate.a = e
	if t >= 1.0:
		_finish_return_transition()


func _finish_return_transition() -> void:
	if _phase != Phase.RETURN_TRANSITION:
		return
	_phase = Phase.PLAYING
	camera.zoom = Vector2.ONE
	camera.rotation = 0.0
	camera.position = _return_end_ship
	ship.position = _return_end_ship
	ship.rotation = _return_angle
	ship.heading = ship.rotation
	ship.velocity = Vector2.from_angle(_return_angle) * 90.0
	ship.control_enabled = true
	ship.thrusting = false
	ship.braking = false
	_landing_grace = RETURN_GRACE
	GameState.returning_to_space = false
	GameState.player_in_ship = true
	GameState.current_scene_kind = "space"
	GameState.player_position = ship.position
	GameState.player_heading = ship.heading
	hud.show_navigation = true
	hud.modulate.a = 1.0
	hud.visible = true
	resource_hud.modulate.a = 1.0
	resource_hud.visible = true
	_apply_input_mode()
	starfield.focus = camera.position
	GameState.request_autosave("takeoff")


func _unhandled_input(event: InputEvent) -> void:
	if _phase == Phase.TRANSITION and _transition_t > 0.5 and _is_skip_event(event):
		_finish_transition()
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
	_close_crafting()
	if _ending_screen != null:
		_ending_screen.reset()
	starfield.visible = true
	planet_root.visible = true
	ship.visible = true
	_gate_lane.reset()
	_cruising = false
	_high_speed_time = 0.0
	_high_speed_notice_time = 0.0
	_drive_toggle_cooldown = 0.0
	_trap_suspect_time = 0.0
	_trap_suspect_reported = false
	GameState.restart_universe()
	_clear_near_miss_state()
	_clear_body_nodes()
	_build_planets()
	ship.reset(GameState.ship_start)
	ship.fuel = GameState.fuel
	ship.hull = GameState.hull
	_apply_drive_state()
	_update_drive_button_text()
	_phase = Phase.PLAYING
	_landing_grace = 0.0
	_collision_invulnerability = 0.0
	_nebula_active = false
	hud.star_warning = false
	hud.nebula_active = false
	camera.zoom = Vector2.ONE
	camera.rotation = 0.0
	camera.position = ship.position
	starfield.focus = camera.position
	hud.show_navigation = true
	hud.modulate.a = 1.0
	hud.visible = true
	resource_hud.modulate.a = 1.0
	resource_hud.visible = true
	GameState.earth_launch_pending = true
	_apply_input_mode()
	_start_earth_launch()


## R8: 선체 파손은 게임 오버 화면이 아니라 마지막 기록 지점 복귀다.
func _handle_wreck(cause: String) -> void:
	_clear_near_miss_state()
	GameState.hull = 0.0
	GameState.telemetry_event("wreck", {"cause": cause, "scene": "space"})
	_phase = Phase.WRECK
	_wreck_timer = Tuning.WRECK_RECOVERY_DELAY
	ship.velocity = Vector2.ZERO
	ship.thrusting = false
	ship.braking = false
	ship.control_enabled = false
	GameState.drive_active = false
	_apply_drive_state()
	_update_drive_button_text()
	hud.show_notice("선체 파손 · %s · 기록 지점에서 재개합니다" % cause)


func _resolve_wreck() -> void:
	var restored: bool = GameState.recover_from_wreck()
	if not restored:
		_resume_after_repair()
		return
	if GameState.auto_change_scenes:
		return
	_apply_recovery_in_place()


func _apply_recovery_in_place() -> void:
	_clear_near_miss_state()
	_clear_body_nodes()
	_build_planets()
	ship.reset(GameState.ship_start)
	ship.rotation = GameState.restore_heading
	ship.heading = GameState.restore_heading
	ship.velocity = GameState.restore_velocity
	ship.fuel = GameState.fuel
	ship.hull = GameState.hull
	ship.control_enabled = true
	camera.position = ship.position
	starfield.focus = ship.position
	_collision_invulnerability = Tuning.COLLISION_INVULNERABILITY
	_landing_grace = 0.0
	GameState.restore_pending = false
	_apply_drive_state()
	_update_drive_button_text()
	_phase = Phase.PLAYING
	hud.show_notice("마지막 기록 지점에서 재개")


func _resume_after_repair() -> void:
	_clear_near_miss_state()
	ship.hull = GameState.hull
	ship.fuel = GameState.fuel
	ship.velocity = Vector2.ZERO
	ship.control_enabled = true
	_collision_invulnerability = Tuning.COLLISION_INVULNERABILITY
	_landing_grace = 0.0
	_phase = Phase.PLAYING
	hud.show_notice("현장 수리 완료 · 선체 %d" % int(GameState.hull))


func _build_brake_button() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_brake_button = Button.new()
	_brake_button.text = "브레이크"
	_brake_button.focus_mode = Control.FOCUS_NONE
	_brake_button.custom_minimum_size = Vector2(144, 56)
	var font := _make_korean_font()
	_brake_button.add_theme_font_override("font", font)
	_brake_button.add_theme_font_size_override("font_size", 20)
	UIStyle.style_button(_brake_button)
	layer.add_child(_brake_button)
	_brake_button.anchor_left = 1.0
	_brake_button.anchor_right = 1.0
	_brake_button.anchor_top = 1.0
	_brake_button.anchor_bottom = 1.0
	_brake_button.offset_left = -164.0
	_brake_button.offset_right = -20.0
	_brake_button.offset_top = -96.0
	_brake_button.offset_bottom = -40.0
	_brake_button.button_down.connect(func() -> void: _brake_button_pressed = true)
	_brake_button.button_up.connect(func() -> void: _brake_button_pressed = false)
	_brake_button.visible = false


func _draw() -> void:
	if ship == null:
		return
	_draw_planet_contact_ring()
	# M8.1: 항로가 한 번 시작되면 드라이브 OFF 중에도 관문이 사라지지 않게 그린다.
	if _gate_lane.begun:
		_draw_nav_gates()
	if ship.velocity.length() >= Tuning.NEAR_MISS_MIN_SPEED:
		_draw_near_miss_warnings()
	if _is_drive_cruising():
		_draw_drive_streaks()
	if _near_miss_flash > 0.0:
		_draw_near_miss_effect()


## 고속에서만 가까운 충돌체의 근접 판정 링을 제한적으로 표시한다.
## 장애물을 새로 만들지 않고 기존 천체의 실루엣과 거리를 읽게 하는 보조선이다.
func _draw_near_miss_warnings() -> void:
	var drawn := 0
	for node in _body_nodes:
		if drawn >= Tuning.NEAR_MISS_WARNING_LIMIT or node == null or not is_instance_valid(node) or node.data == null or node is Planet:
			continue
		var body: PlanetData = node.data
		if not body.collidable and body.body_type != "star":
			continue
		var distance := ship.position.distance_to(node.position)
		if distance > Tuning.NEAR_MISS_WARNING_RANGE + float(body.radius):
			continue
		var radius := float(body.radius) + Ship.SHIP_RADIUS + Tuning.NEAR_MISS_GAP
		if body.body_type == "star":
			radius += 8.0
		var proximity := clampf(1.0 - distance / maxf(Tuning.NEAR_MISS_WARNING_RANGE + float(body.radius), 1.0), 0.0, 1.0)
		var color := Color(0.42, 0.82, 1.0, 0.10 + proximity * 0.30)
		draw_arc(node.position, radius, 0.0, TAU, 48, color, 1.5)
		drawn += 1


func _draw_near_miss_effect() -> void:
	var direction := _near_miss_effect_direction.normalized()
	if direction.length_squared() <= 0.001:
		direction = Vector2.RIGHT
	var side := Vector2(-direction.y, direction.x)
	var progress := 1.0 - clampf(_near_miss_flash / maxf(Tuning.NEAR_MISS_EFFECT_DURATION, 0.01), 0.0, 1.0)
	var alpha := clampf(_near_miss_flash / maxf(Tuning.NEAR_MISS_EFFECT_DURATION, 0.01), 0.0, 1.0)
	var color := Color(0.56, 0.90, 1.0, alpha * 0.72)
	draw_arc(_near_miss_effect_position, 24.0 + progress * 74.0, 0.0, TAU, 40, color, 2.0)
	for index in 7:
		var lateral := (float(index) - 3.0) * 13.0
		var start := _near_miss_effect_position + side * lateral - direction * (30.0 + progress * 90.0)
		var length := 46.0 + float(_near_miss_effect_chain) * 8.0 + progress * 70.0
		draw_line(start, start + direction * length, Color(0.62, 0.92, 1.0, alpha * 0.58), 2.0)


## M8.2 경계 관문 표시. 기존 "배에서 길게 뻗는 보라색 실선"은 길잡이인지
## 그래픽 버그인지 구분이 안 돼, ① 항로 중심선 점선 ② 다음 관문 방향의 짧은
## 점선 화살표로 교체했다. 거리 숫자는 HUD 우측 블록이 표시한다.
func _draw_nav_gates() -> void:
	var direction := _gate_lane.lane_direction()
	# 항로 중심선(지구에서 바깥으로 뻗는 레이)을 우주선 주변 구간만 점선으로 그린다.
	var radial := ship.position.dot(direction)
	var line_start := direction * maxf(radial - 1400.0, 0.0)
	var line_end := direction * (radial + 2600.0)
	_draw_dashed_line(line_start, line_end, Color(0.70, 0.50, 1.0, 0.16), 2.0, 60.0)
	var index := _gate_lane.next_gate_index(ship.position)
	if index < 0:
		return
	var center := _gate_lane.gate_center(index)
	var ring := Tuning.NAV_GATE_VISUAL_RADIUS
	draw_arc(center, ring, 0.0, TAU, 64, Color(0.70, 0.50, 1.0, 0.85), 4.0)
	draw_arc(center, ring * 0.72, 0.0, TAU, 48, Color(0.70, 0.50, 1.0, 0.35), 2.0)
	var side := Vector2(-direction.y, direction.x)
	for beacon_direction: float in [1.0, -1.0]:
		var beacon: Vector2 = center + side * ring * beacon_direction
		draw_circle(beacon, 8.0, Color(0.86, 0.74, 1.0, 0.9))


## M8.2: 가까운 행성 주위에 실제 착륙 접촉 반경을 점선으로 그려
## "어디까지 접근해야 착륙 판정이 되는지" 기준을 눈에 보이게 한다.
func _draw_planet_contact_ring() -> void:
	var planet = _nearest_planet_for_ring()
	if planet == null:
		return
	var ring_radius: float = planet.data.radius + Ship.SHIP_RADIUS
	_draw_dashed_circle(planet.position, ring_radius, Color(0.85, 0.92, 1.0, 0.22))


func _draw_dashed_circle(center: Vector2, radius: float, color: Color) -> void:
	var segments := 36
	for i in segments:
		if i % 2 == 1:
			continue
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		draw_arc(center, radius, a0, a1, 4, color, 1.5)


func _draw_dashed_line(from: Vector2, to: Vector2, color: Color, width: float, dash: float) -> void:
	var total := from.distance_to(to)
	if total < 0.01:
		return
	var dir := (to - from) / total
	var t := 0.0
	while t < total:
		var seg_end := minf(t + dash * 0.55, total)
		draw_line(from + dir * t, from + dir * seg_end, color, width)
		t += dash


func _draw_drive_streaks() -> void:
	var direction := ship.velocity.normalized()
	var side := Vector2(-direction.y, direction.x)
	var intensity := clampf(ship.velocity.length() / Tuning.DRIVE_SPEED_CAP, 0.0, 1.0)
	for index in 24:
		var noise := sin(float(index) * 91.17) * 43758.5453
		var lateral := fposmod(noise, 1.0) - 0.5
		var longitudinal := fposmod(noise * 1.37, 1.0)
		var start := ship.position + side * lateral * 1100.0 + direction * (longitudinal * 500.0 - 800.0)
		var streak_length := lerpf(90.0, 360.0, intensity) * (0.5 + fposmod(noise * 0.73, 1.0))
		draw_line(start, start - direction * streak_length, Color(0.62, 0.45, 1.0, 0.10 + intensity * 0.25), 1.0 + intensity * 2.0)


func _make_korean_font() -> Font:
	var system_font := SystemFont.new()
	system_font.font_names = PackedStringArray([
		"Noto Sans CJK KR", "Noto Sans KR", "Malgun Gothic",
		"Apple SD Gothic Neo", "NanumGothic", "sans-serif",
	])
	system_font.allow_system_fallback = true
	return system_font
