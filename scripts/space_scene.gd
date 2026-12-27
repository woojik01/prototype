extends Node2D

const ImpactEffect = preload("res://scripts/impact_effect.gd")
const UIStyle = preload("res://scripts/ui_style.gd")
const CraftingPanelScript = preload("res://scripts/crafting_panel.gd")
const CelestialBodyScript = preload("res://scripts/celestial_body.gd")
const GalaxyMapScript = preload("res://scripts/galaxy_map.gd")
const GalaxyGeneratorScript = preload("res://scripts/galaxy_generator.gd")
const WarpEffectScript = preload("res://scripts/warp_effect.gd")
const StoryStateScript = preload("res://scripts/story_state.gd")
const NavGateLaneScript = preload("res://scripts/nav_gate_lane.gd")
const StoryPanelScript = preload("res://scripts/story_panel.gd")
const EndingScreenScript = preload("res://scripts/ending_screen.gd")
const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")
const CameraRigScript = preload("res://scripts/camera_rig.gd")
const RETURN_GRACE := 2.0

enum Phase {
	PLAYING,
	TRANSITION,
	RETURN_TRANSITION,
	CHANGING,
	GAME_OVER,
	WARP,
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
var _scan_bodies: Array = []
var _star_body: PlanetData
var _collision_invulnerability := 0.0
var _current_zone := ""
var _pending_zone := ""
var _pending_zone_time := 0.0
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
var _galaxy_map: Control
var _warp_effect: Control
var _warp_target_id := ""
var _warp_elapsed := 0.0
var _warp_cost := 0.0
var _boundary_crossing := false
var _story_panel: Control
var _story_layer: CanvasLayer
var _story_target: Node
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

var _return_t := 0.0
var _return_planet: Planet
var _return_angle := 0.0
var _return_contact_screen := Vector2.ZERO
var _return_start_camera := Vector2.ZERO
var _return_start_camera_rot := 0.0
var _return_start_ship := Vector2.ZERO
var _return_end_ship := Vector2.ZERO
var _return_starfield_start := Vector2.ZERO

var _result_root: Control
var _result_title: Label
var _result_detail: Label


func _ready() -> void:
	_touch_input_active = OS.has_feature("mobile")
	GameState.player_in_ship = true
	_build_planets()
	var initial_system := GameState.get_system_by_id(GameState.current_system_id)
	if not initial_system.is_empty():
		starfield.set_system_tint(initial_system.star_color)
	hud.bind(ship, _planets, camera, _scan_bodies)
	hud.show_navigation = true
	hud.visible = true
	hud.modulate.a = 1.0
	_build_result_screen()
	_build_brake_button()
	_build_craft_button()
	_build_drive_button()
	_build_crafting_panel()
	if not GameState.procedural_mode:
		_build_galaxy_map()
	_build_warp_effect()
	_build_story_panel()
	_build_ending_screen()
	_result_root.visible = false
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
	ship.fuel = GameState.fuel
	ship.hull = GameState.hull
	_apply_drive_state()
	if GameState.procedural_mode and GameState.earth_launch_pending and not GameState.returning_to_space:
		_start_earth_launch()
	_show_intro_if_needed()


func _input(event: InputEvent) -> void:
	if _phase == Phase.ENDING:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R and _ending_screen.can_restart():
			restart()
			get_viewport().set_input_as_handled()
		return
	if _is_story_open():
		if event is InputEventKey and event.pressed and not event.echo:
			_set_touch_input(false)
			if _story_panel.handle_input(event):
				get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_set_touch_input(true)
	elif event is InputEventKey and event.pressed and not event.echo:
		_set_touch_input(false)
		if event.keycode == KEY_M:
			if _is_galaxy_map_open():
				_close_galaxy_map()
			else:
				_open_galaxy_map()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE:
			if _is_galaxy_map_open():
				_close_galaxy_map()
				get_viewport().set_input_as_handled()
				return
			if _is_crafting_open():
				_close_crafting()
				get_viewport().set_input_as_handled()
				return
		if _is_galaxy_map_open():
			if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
				_request_warp(_galaxy_map.selected_system_id)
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
		elif _is_crafting_open() and event.keycode >= KEY_1 and event.keycode <= KEY_5:
			_craft_recipe(event.keycode - KEY_1)
			get_viewport().set_input_as_handled()



func _build_story_panel() -> void:
	_story_layer = CanvasLayer.new()
	_story_layer.layer = 30
	add_child(_story_layer)
	_story_panel = StoryPanelScript.new()
	_story_layer.add_child(_story_panel)
	_story_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_story_panel.action_selected.connect(_on_story_action)


func _build_ending_screen() -> void:
	_ending_layer = CanvasLayer.new()
	_ending_layer.layer = 40
	add_child(_ending_layer)
	_ending_screen = EndingScreenScript.new()
	_ending_layer.add_child(_ending_screen)
	_ending_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ending_screen.whiteout_reached.connect(_on_ending_whiteout)


func _show_intro_if_needed() -> void:
	if GameState.procedural_mode:
		return
	if GameState.story.intro_seen or get_tree().current_scene != self:
		return
	GameState.story.intro_seen = true
	_open_story_record(
		"지구 수신 기록",
		"신호의 방향은 확인됐지만, 발신지는 현재 항법 좌표계 바깥으로 계산됩니다.\n우선 신호를 따라 갈 수 있는 곳까지 항해합니다.",
		"확인"
	)


func _is_story_open() -> bool:
	return _story_panel != null and _story_panel.visible


func _open_story_record(title_text: String, body_text: String, button_text: String = "확인") -> void:
	_prepare_story_panel()
	_story_panel.open_record(title_text, body_text, button_text)
	_apply_input_mode()


func _open_story_choice(title_text: String, body_text: String, confirm_text: String, confirm_action: String, cancel_text: String = "취소") -> void:
	_prepare_story_panel()
	_story_panel.open_choice(title_text, body_text, confirm_text, confirm_action, cancel_text)
	_apply_input_mode()


func _prepare_story_panel() -> void:
	ship.set_stick(Vector2.ZERO)
	ship.braking = false
	ship.thrusting = false


func _close_story_panel() -> void:
	if _story_panel != null:
		_story_panel.close_panel()
	_apply_input_mode()


func _on_story_action(action: String) -> void:
	match action:
		"install_drive":
			if GameState.story.install_boundary_drive():
				if is_instance_valid(_story_target):
					_story_target.data.reward_claimed = true
					_story_target.queue_redraw()
				hud.show_notice("경계 드라이브 연결 · 1회용")
				if _galaxy_map != null:
					_galaxy_map.queue_redraw()
		"cross_boundary":
			_begin_boundary_crossing()
		"cancel":
			if GameState.story.stage == StoryStateScript.Stage.MATERIAL_FOUND:
				hud.show_notice("지구 신호 손실 · 이카루스에서 다시 연결할 수 있습니다")
		"close":
			pass
	_apply_input_mode()


func _request_boundary_crossing() -> void:
	if _phase != Phase.PLAYING or not GameState.player_in_ship or _is_crafting_open() or _is_story_open():
		return
	if not GameState.story.boundary_signal_visible():
		hud.show_notice("아직 경계 신호가 확인되지 않았습니다")
		return
	if GameState.current_system_id != GameState.story.story_system_id:
		hud.show_notice("경계 접근계에서만 실행할 수 있습니다")
		return
	if not GameState.story.can_cross_boundary(GameState.current_system_id):
		hud.show_notice("경계 드라이브가 준비되지 않았습니다")
		return
	_open_story_choice(
		"경계 신호",
		"지구와의 통신이 끊겼습니다.\n경계 너머로 이동하면 돌아올 수 없습니다.\n경계를 넘하시겠습니까?",
		"경계를 넘기",
		"cross_boundary",
		"돌아가기"
	)


func _begin_boundary_crossing() -> void:
	if not GameState.story.begin_boundary_crossing(GameState.current_system_id):
		hud.show_notice("경계 워프를 실행할 수 없습니다")
		return
	_boundary_crossing = true
	_warp_target_id = StoryStateScript.BOUNDARY_ID
	_warp_elapsed = 0.0
	_warp_cost = 0.0
	ship.velocity = Vector2.ZERO
	ship.control_enabled = false
	ship.thrusting = false
	_close_galaxy_map()
	_close_crafting()
	_phase = Phase.WARP
	_warp_effect.visible = true
	_warp_effect.set_progress(0.0)
	_apply_input_mode()


func _begin_edge_ending() -> void:
	if _phase != Phase.PLAYING or not GameState.begin_edge_crossing():
		return
	_begin_ending()


func _begin_ending() -> void:
	# 고속 항해 시간을 엔딩 진입 시점에 확정한다(런 요약에 반영).
	if _cruising:
		_cruising = false
		GameState.on_high_speed_exit(_high_speed_time)
		_high_speed_time = 0.0
	_gate_lane.stop()
	GameState.telemetry_event("ending", GameState.run_summary())
	if _ending_screen != null:
		_ending_screen.summary_text = GameState.run_summary_text()
	_phase = Phase.ENDING
	_boundary_crossing = false
	_warp_effect.visible = false
	ship.velocity = Vector2.ZERO
	ship.control_enabled = false
	ship.thrusting = false
	_ending_screen.start()
	_apply_input_mode()


func _on_ending_whiteout() -> void:
	ship.thrusting = false
	ship.thrust_power = 0.0
	ship.velocity = Vector2.ZERO
	starfield.visible = false
	planet_root.visible = false
	ship.visible = false
	hud.visible = false
	resource_hud.visible = false
	GameState.story.finish_ending()
	_apply_input_mode()


func _earth_link_notice(link: int) -> String:
	match link:
		StoryStateScript.EarthLink.DELAYED:
			return "지구 회신이 늦어지고 있습니다"
		StoryStateScript.EarthLink.ONE_WAY:
			return "지구 자동 송신만 수신됩니다 · 응답을 기다리고 있습니다"
		StoryStateScript.EarthLink.LOST:
			return "지구 신호 손실"
		_:
			return ""


func _build_galaxy_map() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_galaxy_map = GalaxyMapScript.new()
	_galaxy_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_galaxy_map.visible = false
	layer.add_child(_galaxy_map)
	_galaxy_map.warp_requested.connect(_request_warp)


func _build_warp_effect() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 19
	add_child(layer)
	_warp_effect = WarpEffectScript.new()
	_warp_effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_warp_effect.visible = false
	layer.add_child(_warp_effect)


func _open_galaxy_map() -> void:
	if GameState.procedural_mode:
		hud.show_notice("항법 지도 없음 · 진행 방향으로 항해하세요")
		return
	if _phase != Phase.PLAYING or _is_crafting_open() or _is_story_open() or not GameState.player_in_ship:
		return
	ship.set_stick(Vector2.ZERO)
	ship.braking = false
	ship.thrusting = false
	_galaxy_map.visible = true
	_galaxy_map.selected_system_id = GameState.current_system_id
	_galaxy_map.queue_redraw()
	_apply_input_mode()


func _close_galaxy_map() -> void:
	if _galaxy_map == null:
		return
	_galaxy_map.visible = false
	_apply_input_mode()


func _request_warp(system_id: String) -> void:
	if GameState.procedural_mode:
		return
	if system_id == StoryStateScript.BOUNDARY_ID:
		_request_boundary_crossing()
		return
	if _phase != Phase.PLAYING or not GameState.player_in_ship or _is_crafting_open() or _is_story_open():
		return
	var current := GameState.get_system_by_id(GameState.current_system_id)
	var target := GameState.get_system_by_id(system_id)
	if current.is_empty() or target.is_empty() or system_id == GameState.current_system_id:
		return
	var distance: float = current.position.distance_to(target.position)
	if distance > GalaxyGeneratorScript.WARP_RANGE:
		hud.show_notice("워프 범위를 벗어났습니다")
		return
	var cost := GalaxyGeneratorScript.warp_fuel_cost(distance)
	if ship.fuel < cost:
		hud.show_notice("연료가 %d 부족합니다" % int(ceil(float(cost) - ship.fuel)))
		_galaxy_map.queue_redraw()
		return
	_warp_target_id = system_id
	_warp_elapsed = 0.0
	_warp_cost = float(cost)
	ship.fuel -= _warp_cost
	GameState.fuel = ship.fuel
	ship.velocity = Vector2.ZERO
	ship.control_enabled = false
	ship.thrusting = false
	_close_galaxy_map()
	_phase = Phase.WARP
	_warp_effect.visible = true
	_warp_effect.set_progress(0.0)
	_apply_input_mode()


func _update_warp(delta: float) -> void:
	_warp_elapsed += delta
	var progress := clampf(_warp_elapsed / Tuning.GALAXY_WARP_DURATION, 0.0, 1.0)
	_warp_effect.set_progress(progress)
	if progress < 1.0:
		return
	if _boundary_crossing:
		_begin_ending()
		return
	var remaining_fuel := ship.fuel
	var remaining_hull := ship.hull
	var previous_earth_link: int = GameState.story.earth_link
	if GameState.switch_system(_warp_target_id):
		_current_zone = ""
		_pending_zone = ""
		_pending_zone_time = 0.0
		_nebula_active = false
		_landing_grace = 0.0
		_build_planets()
		ship.reset(GameState.ship_start)
		ship.fuel = remaining_fuel
		ship.hull = remaining_hull
		GameState.fuel = remaining_fuel
		GameState.hull = remaining_hull
		camera.position = ship.position
		camera.zoom = Vector2.ONE
		camera.rotation = 0.0
		starfield.focus = camera.position
		starfield.set_system_tint(GameState.get_system_by_id(GameState.current_system_id).star_color)
		_collision_invulnerability = 1.0
		var arrived := GameState.get_system_by_id(GameState.current_system_id)
		var arrival_notice := "%s 항성계 · %s" % [String(arrived.name), _system_type_label(String(arrived.type))]
		var link_notice := _earth_link_notice(GameState.story.earth_link)
		if previous_earth_link != GameState.story.earth_link and not link_notice.is_empty():
			arrival_notice += " · " + link_notice
		hud.show_notice(arrival_notice)
	else:
		ship.control_enabled = true
		ship.velocity = Vector2.ZERO
		ship.fuel = minf(ship.fuel + _warp_cost, Ship.MAX_FUEL)
		GameState.fuel = ship.fuel
		hud.show_notice("워프 실패: 연료 반환")
	_phase = Phase.PLAYING
	_warp_effect.visible = false
	_warp_target_id = ""
	_warp_cost = 0.0
	_apply_input_mode()


func _system_type_label(system_type: String) -> String:
	match system_type:
		"start":
			return "시작계"
		"ice":
			return "얼음계"
		"methane":
			return "메탄계"
		"metal":
			return "금속계"
		"mixed":
			return "혼합계"
		"ruin":
			return "폐허계"
		"nebula":
			return "성운계"
		_:
			return "미확인"


func _set_touch_input(value: bool) -> void:
	if _touch_input_active == value:
		return
	_touch_input_active = value
	_apply_input_mode()


func _apply_input_mode() -> void:
	var playing := _phase == Phase.PLAYING and not _is_crafting_open() and not _is_story_open()
	if joystick != null:
		joystick.visible = _touch_input_active and playing
	if _brake_button != null:
		_brake_button.visible = _touch_input_active and playing
	if _craft_button != null:
		_craft_button.visible = _touch_input_active and playing and GameState.player_in_ship
	if _drive_button != null:
		_drive_button.visible = _touch_input_active and playing and GameState.player_in_ship and GameState.drive_ready
		_update_drive_button_text()
	# M8.2: 제작 패널·이야기 창이 열리면 뒤쪽 HUD·자원창을 숨겨
	# "모달 뒤로 목표 문구가 삐져나오고 [F] 도킹이 그대로 보이는" 겹침을 없앤다.
	# 전환 연출 중 가시성은 기존 코드가 관리하므로 PLAYING/이륙 상태에서만 건드린다.
	var modal_open := _is_crafting_open() or _is_story_open()
	if _phase == Phase.PLAYING or _phase == Phase.EARTH_LAUNCH:
		if hud != null:
			hud.visible = not modal_open
		if resource_hud != null:
			resource_hud.visible = not modal_open


func _is_galaxy_map_open() -> bool:
	return _galaxy_map != null and _galaxy_map.visible


func _is_crafting_open() -> bool:
	return _crafting_panel != null and _crafting_panel.visible


func _toggle_crafting() -> void:
	if _phase != Phase.PLAYING or _is_story_open():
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
	if _is_crafting_open() or _is_story_open() or _is_galaxy_map_open():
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
	if _is_crafting_open() or _is_story_open() or not GameState.player_in_ship:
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
	if bool(result["success"]):
		_crafting_panel.show_feedback(String(result["feedback"]))
		_apply_drive_state()
		if GameState.drive_ready:
			hud.show_notice("경계 드라이브 제작 완료 · Q 키(모바일: 드라이브 버튼)로 켜세요")
			_update_drive_button_text()
		elif GameState.decoder_ready:
			hud.show_notice("신호 해독기 완성 · 엑시움 신호를 회수할 수 있습니다")
	else:
		_crafting_panel.show_feedback(String(result["reason"]))
	_crafting_panel.refresh()


func _apply_drive_state() -> void:
	# M8.1: 제작 여부가 아니라 현재 가동 여부(drive_active)가 비행 성능을 결정한다.
	var active := GameState.drive_active
	ship.speed_cap = Tuning.DRIVE_SPEED_CAP if active else Tuning.SOFT_SPEED_CAP
	ship.thrust_acceleration = Tuning.DRIVE_THRUST_ACCEL if active else Tuning.THRUST_ACCEL
	ship.fuel_burn_rate = Tuning.DRIVE_FUEL_BURN_RATE if active else Tuning.FUEL_BURN_RATE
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


func _build_planets() -> void:
	for child in planet_root.get_children():
		child.queue_free()
	_planets.clear()
	_body_nodes.clear()
	_scan_bodies.clear()
	for body_data in GameState.bodies:
		var node: Node2D
		if body_data.landable:
			var planet := Planet.new()
			planet.setup(body_data)
			node = planet
			_planets.append(planet)
			_scan_bodies.append(planet)
		else:
			var body := CelestialBodyScript.new()
			body.setup(body_data)
			node = body
			if body_data.dockable or GameState.procedural_mode:
				_scan_bodies.append(body)
		planet_root.add_child(node)
		_body_nodes.append(node)
	_star_body = null
	for body_data in GameState.bodies:
		if body_data.body_type == "star":
			_star_body = GameState.get_body_by_id(body_data.id)
			break
	hud.bind(ship, _planets, camera, _scan_bodies)
	queue_redraw()


func _process(delta: float) -> void:
	_high_speed_notice_time = maxf(_high_speed_notice_time - delta, 0.0)
	_drive_toggle_cooldown = maxf(_drive_toggle_cooldown - delta, 0.0)
	match _phase:
		Phase.PLAYING:
			_follow_ship(delta)
			_update_environment(delta)
			_update_objective_marker()
			if GameState.procedural_mode and GameState.drive_active and GameState.max_distance_from_earth >= Tuning.UNIVERSE_EDGE_DISTANCE:
				if GameState.nav_gates_cleared >= Tuning.NAV_GATE_MIN_CLEARED:
					_begin_edge_ending()
				elif _high_speed_notice_time <= 0.0:
					_high_speed_notice_time = 4.0
					hud.show_notice("경계 안정화 부족 · 관문 %d/%d · 남은 관문을 통과하세요" % [
						GameState.nav_gates_cleared, Tuning.NAV_GATE_MIN_CLEARED,
					])
		Phase.EARTH_LAUNCH:
			_update_earth_launch(delta)
		Phase.TRANSITION:
			_update_transition(delta)
		Phase.RETURN_TRANSITION:
			_update_return_transition(delta)
		Phase.WARP:
			_update_warp(delta)
		Phase.ENDING:
			pass
	if _phase != Phase.RETURN_TRANSITION and _phase != Phase.ENDING:
		starfield.focus = camera.position
	if _gate_lane.begun or _is_drive_cruising() or _nearest_planet_for_ring() != null:
		queue_redraw()


func _physics_process(delta: float) -> void:
	if _is_crafting_open() or _is_story_open() or _is_galaxy_map_open() or _phase == Phase.WARP or _phase == Phase.ENDING:
		ship.set_stick(Vector2.ZERO)
		ship.braking = false
		ship.thrusting = false
		return
	if _phase != Phase.PLAYING:
		return
	_landing_grace = maxf(_landing_grace - delta, 0.0)
	_collision_invulnerability = maxf(_collision_invulnerability - delta, 0.0)
	_advance_comets(delta)
	ship.set_stick(_read_input_direction())
	ship.braking = _read_brake()
	for planet in _planets:
		ship.apply_acceleration(planet.gravity_at(ship.position), delta)
		planet.apply_atmosphere_drag(ship, delta)
	var previous_position := ship.position
	# M8.1: 고속에서 드라이브 OFF로 전환한 구간은 완만한 감속률을 적용해
	# 일반 속도 범위로 자연스럽게 돌아오게 한다(순간이동·즉사 충돌 방지).
	if not GameState.drive_active and ship.velocity.length() > Tuning.SOFT_SPEED_CAP * Tuning.DRIVE_OFF_CAP_PULL_EXIT:
		ship.cap_pull_rate = Tuning.DRIVE_OFF_CAP_PULL
	else:
		ship.cap_pull_rate = Tuning.SOFT_CAP_PULL
	ship.integrate(delta)
	# M8: 고속 구간에서도 충돌·항성·착륙 판정을 끄지 않는다.
	# 이전 위치와 현재 위치를 잇는 swept 판정으로 터널링을 막는다.
	_constrain_star(previous_position)
	_check_obstacle_collisions(previous_position)
	_update_trap_suspect(delta)
	if _phase == Phase.PLAYING:
		_check_landing(previous_position)
	if GameState.procedural_mode and _phase == Phase.PLAYING:
		_update_procedural_streaming(delta)
		_update_high_speed(previous_position, delta)
	GameState.fuel = ship.fuel
	GameState.hull = ship.hull


func _is_drive_cruising() -> bool:
	# M8.1: 제작 상태가 아니라 현재 가동 상태 + 실제 속도 기준으로 판정한다.
	return GameState.procedural_mode and GameState.drive_active and ship.velocity.length() >= Tuning.DRIVE_CRUISE_SPEED


## M8.2: HUD에 현재 목표의 월드 위치와 라벨을 전달해 방향 화살표를 그리게 한다.
## 퀘스트 텍스트(next_objective)와 같은 상태 머신(GameState.next_objective_kind)을
## 공유하므로 "목표 문구"와 "화살표 방향"이 어긋나지 않는다.
func _update_objective_marker() -> void:
	if hud == null:
		return
	hud.objective_marker = _compute_objective_marker()
	if _is_drive_cruising() and _gate_lane.begun:
		var index := _gate_lane.next_gate_index(ship.position)
		var gate_distance := 0.0
		if index >= 0:
			gate_distance = ship.position.distance_to(_gate_lane.gate_center(index))
		hud.cruise_info = {
			"active": true,
			"gate_distance": gate_distance,
			"lateral": absf(_gate_lane.lane_lateral_of(ship.position)),
		}
	elif hud.cruise_info.get("active", false):
		hud.cruise_info = {}


func _compute_objective_marker() -> Dictionary:
	if not GameState.procedural_mode:
		return {}
	match GameState.next_objective_kind():
		"gate":
			if _gate_lane.begun:
				var index := _gate_lane.next_gate_index(ship.position)
				if index >= 0:
					return {"pos": _gate_lane.gate_center(index), "label": "다음 관문"}
			return {}
		"exium":
			var target = _nearest_unclaimed_exium()
			if target != null:
				return {"pos": target.position, "label": "엑시움 신호"}
			return {}
		"argo":
			var argo = _find_body_node("starting_derelict")
			if argo != null:
				return {"pos": argo.position, "label": "폐우주선 아르고"}
			return {}
		"planet":
			var best = null
			var best_distance := INF
			for planet in _planets:
				if not planet.data.landable:
					continue
				var d := ship.position.distance_to(planet.position)
				if d < best_distance:
					best_distance = d
					best = planet
			if best != null:
				return {"pos": best.position, "label": best.data.label_text()}
			return {}
		"edge":
			var dir := ship.position.normalized() if ship.position.length_squared() > 1.0 else Vector2.from_angle(ship.heading)
			return {"pos": ship.position + dir * 5000.0, "label": "우주 끝 방향"}
	return {}


func _find_body_node(body_id: String):
	for node in _body_nodes:
		if String(node.data.id) == body_id:
			return node
	return null


func _nearest_unclaimed_exium():
	var best = null
	var best_distance := INF
	for node in _scan_bodies:
		if node.data.body_type != "exotic_matter" or node.data.reward_claimed:
			continue
		var d := ship.position.distance_to(node.position)
		if d < best_distance:
			best_distance = d
			best = node
	return best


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
	if int(result["cleared"]) > 0:
		ship.fuel = minf(Ship.MAX_FUEL, ship.fuel + Tuning.NAV_GATE_CLEAR_FUEL)
		GameState.on_nav_gate_result(true)
		hud.show_notice("관문 통과 %d/%d · 드라이브 안정 · 연료 +%d" % [
			GameState.nav_gates_cleared, Tuning.NAV_GATE_MIN_CLEARED, int(Tuning.NAV_GATE_CLEAR_FUEL),
		])
	if int(result["missed"]) > 0:
		GameState.on_nav_gate_result(false)
		ship.velocity *= Tuning.NAV_GATE_MISS_SLOW
		ship.fuel = maxf(ship.fuel - Tuning.NAV_GATE_MISS_FUEL, 0.0)
		ship.hull = maxf(ship.hull - Tuning.NAV_GATE_MISS_HULL, 0.0)
		_collision_invulnerability = maxf(_collision_invulnerability, 0.6)
		# M8.2: 이탈 기준(링 밖 통과)과 복귀 방법(항로 중심선)을 문구에 명시한다.
		hud.show_notice("관문 링 밖 통과 · 감속 · 연료 -%d · 선체 -%d · 항로 중심선으로 복귀하세요" % [
			int(Tuning.NAV_GATE_MISS_FUEL), int(Tuning.NAV_GATE_MISS_HULL),
		])
		if ship.hull <= 0.0:
			GameState.hull = 0.0
			_phase = Phase.GAME_OVER
			_show_game_over("관문 이탈 누적", "관문 이탈 페널티가 누적되어 선체가 파괴되었습니다.")
	GameState.fuel = ship.fuel
	GameState.hull = ship.hull


## M8 swept circle 판정: 이전 위치 → 현재 위치 선분이 원과 겹치는지 검사한다.
static func segment_hits_circle(from: Vector2, to: Vector2, center: Vector2, radius: float) -> Dictionary:
	var segment := to - from
	var length_squared := segment.length_squared()
	var t := 0.0
	if length_squared > 0.0001:
		t = clampf((center - from).dot(segment) / length_squared, 0.0, 1.0)
	var closest := from + segment * t
	var distance := closest.distance_to(center)
	return {
		"hit": distance <= radius,
		"t": t,
		"point": closest,
		"distance": distance,
	}


func _update_procedural_streaming(delta: float) -> void:
	var direction := ship.velocity.normalized() if ship.velocity.length_squared() > 1.0 else Vector2.from_angle(ship.heading)
	var result: Dictionary = GameState.update_exploration(ship.position, direction, delta)
	if bool(result.get("changed", false)):
		_build_planets()
	var emergency_resource := String(result.get("emergency_resource", ""))
	if not emergency_resource.is_empty() and GameState.assisted_mode:
		hud.show_notice("긴급 신호 포착 · 전방의 %s 화물을 확인하세요" % ResourceCatalogScript.display_name(emergency_resource))


func _advance_comets(delta: float) -> void:
	for planet in _planets:
		if planet.data.body_type == "comet":
			planet.advance_comet(delta)


func _constrain_star(previous: Vector2 = Vector2.INF) -> void:
	hud.star_warning = false
	if GameState.procedural_mode:
		for node in _body_nodes:
			if node.data.body_type == "star":
				_constrain_star_body(node.data, node.position, previous)
		return
	if _star_body != null:
		_constrain_star_body(_star_body, _star_body.space_position, previous)


func _constrain_star_body(body: PlanetData, star_position: Vector2, previous: Vector2) -> void:
	var minimum := body.radius + Ship.SHIP_RADIUS + 8.0
	var offset := ship.position - star_position
	var distance := offset.length()
	var sweep_from := _sweep_origin(previous)
	var swept := segment_hits_circle(sweep_from, ship.position, star_position, minimum)
	if distance < Tuning.STAR_WARNING_DISTANCE + Ship.SHIP_RADIUS or bool(swept["hit"]):
		hud.star_warning = true
	if distance >= minimum and not bool(swept["hit"]):
		return
	# M8.1 끼임 방지: 표면에서 막 벗어나는 중이면 응답하지 않는다.
	# 기존에는 접촉 프레임마다 position을 표면으로 되돌리고 velocity *= 0.72를
	# 적용해 항성 표면에 영구히 달라붙는 갇힘 버그가 있었다.
	var prev_distance := sweep_from.distance_to(star_position)
	if float(swept["t"]) <= 0.001 and prev_distance >= minimum - 0.01 and distance >= minimum - 0.01:
		return
	var normal := offset.normalized()
	if distance <= 0.001:
		normal = -ship.velocity.normalized() if ship.velocity.length_squared() > 0.0001 else Vector2.RIGHT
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
	var sweep_from := _sweep_origin(previous)
	for node in _body_nodes:
		if node is Planet:
			continue
		var body_data: PlanetData = node.data
		if not body_data.collidable:
			continue
		var minimum: float = body_data.radius + Ship.SHIP_RADIUS
		var swept := segment_hits_circle(sweep_from, ship.position, node.position, minimum)
		if not bool(swept["hit"]):
			continue
		var offset: Vector2 = ship.position - node.position
		var distance: float = offset.length()
		var prev_distance: float = sweep_from.distance_to(node.position)
		# 표면에서 막 벗어나는 중이면(시작점만 접촉하고 양 끝이 모두 표면 밖)
		# 응답하지 않는다. 이것이 갇힘 버그의 핵심 원인이다.
		if float(swept["t"]) <= 0.001 and prev_distance >= minimum - 0.01 and distance >= minimum - 0.01:
			continue
		var normal: Vector2 = offset.normalized() if distance > 0.001 else Vector2.RIGHT
		if distance > minimum:
			# 관통했다면 접촉 지점 기준으로 되돌리되, 정중앙 관통처럼
			# 접촉 법선이 퇴화하면 온 방향의 반대로 튕겨낸다.
			var point_normal: Vector2 = Vector2(swept["point"]) - node.position
			if point_normal.length_squared() > 0.0001:
				normal = point_normal.normalized()
			elif ship.velocity.length_squared() > 0.0001:
				normal = -ship.velocity.normalized()
		elif distance <= 0.001 and ship.velocity.length_squared() > 0.0001:
			normal = -ship.velocity.normalized()
		# 스킨만큼 바깥에 놓아 다음 프레임의 swept가 "떠나는 중"으로 판정되게 한다.
		ship.position = node.position + normal * (minimum + Tuning.COLLISION_SKIN)
		var speed := ship.velocity.length()
		if speed >= Tuning.COLLISION_MIN_SPEED and _collision_invulnerability <= 0.0:
			var damage_cap := Tuning.ASTEROID_COLLISION_DAMAGE_MAX if body_data.body_type == "asteroid" else Tuning.OBSTACLE_COLLISION_DAMAGE_MAX
			var damage := clampf((speed - Tuning.COLLISION_MIN_SPEED) * Tuning.COLLISION_DAMAGE_SCALE, 2.0, damage_cap)
			ship.hull = maxf(ship.hull - damage, 0.0)
			_collision_invulnerability = Tuning.ASTEROID_COLLISION_INVULNERABILITY if body_data.body_type == "asteroid" else Tuning.COLLISION_INVULNERABILITY
			if ship.hull <= 0.0:
				GameState.hull = 0.0
				_phase = Phase.GAME_OVER
				var cause_name := "소행성 충돌" if body_data.body_type == "asteroid" else "장애물 충돌"
				_show_game_over(cause_name, "%s으로 선체가 파괴되었습니다. (충돌 속도 %d)" % [cause_name, int(speed)])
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
	if _phase != Phase.PLAYING or _is_crafting_open() or _is_story_open():
		return
	var target = _nearest_dockable()
	if target == null:
		return
	var distance := ship.position.distance_to(target.position)
	if distance > target.data.radius + Tuning.DOCKING_RANGE:
		hud.show_notice("도킹 범위 안으로 접근하세요")
		return
	if ship.velocity.length() > Tuning.DOCKING_MAX_SPEED:
		hud.show_notice("속도를 낮춘 후 도킹하세요")
		return
	if target.data.body_type in ["exotic_matter", "cache", "meteor"]:
		_collect_resource_body(target)
		ship.velocity = Vector2.ZERO
		return
	if String(target.data.story_role) == "argo":
		_investigate_argo(target)
		ship.velocity = Vector2.ZERO
		return
	if target.data.story_role == StoryStateScript.MATERIAL_ROLE:
		_try_story_docking(target)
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
		hud.show_notice("보상 획득: 자원 +2 · 선체 +10")
	else:
		hud.show_notice("이미 보상을 획득한 폐우주선입니다")
	ship.velocity = Vector2.ZERO


## 시작 폐우주선 아르고. 항법 기록과 해독기 설계도를 주고, 막혔을 때만 철광석을 보충한다.
func _investigate_argo(target: Node) -> void:
	var result := GameState.investigate_argo()
	if bool(result["first"]):
		target.data.reward_claimed = true
		target.queue_redraw()
		_open_story_record(
			"폐우주선 아르고 · 항법 기록",
			"아르고의 항법 기록을 복원했습니다.
지구 궤도에서 잡힌 경계 신호는 암호화되어 있어 그대로는 회수할 수 없습니다.

" +
			"기록에 남은 해독기 설계도: 철광석 2개를 성형해 코일을 만들 것.
" +
			"해독기를 완성하면 엑시움 신호를 읽고 회수할 수 있습니다.",
			"확인"
		)
		return
	if bool(result["salvage"]):
		target.queue_redraw()
		_open_story_record(
			"폐우주선 아르고 · 잔해 재조사",
			"해독기 재료를 만들 수 있는 광맥이 남아 있지 않습니다.
아르고의 선체 합금판을 뜯어 철광석 %d개를 확보했습니다." % int(result["amount"]),
			"확인"
		)
		return
	_open_story_record(
		"폐우주선 아르고",
		"%s

해독기 제작에는 철광석 %d개가 필요합니다.
행성 표면에서 채굴한 뒤 제작 패널(C)에서 신호 해독기를 만드세요." % [
			GameState.decoder_status_text(),
			int(Tuning.CRAFTING_RECIPES[Tuning.DECODER_RECIPE_INDEX]["resource_amount"]),
		],
		"확인"
	)


func _collect_resource_body(target: Node) -> void:
	var resource_id := String(target.data.resource_id)
	if resource_id == ResourceCatalogScript.EXIUM:
		# M8.2: 신호를 실제로 마주친 시점에 엑시움 관련 UI를 연다(사전 스포일러 방지 해제).
		GameState.note_exium_encounter()
	if resource_id == ResourceCatalogScript.EXIUM and not GameState.can_recover_exium():
		# M8: 해독 없이는 엑시움 신호를 회수할 수 없다(즉시 회수 우회 차단).
		hud.show_notice("암호화된 신호 · 해독기 없이는 회수할 수 없습니다")
		_open_story_record(
			"경계 신호 · 암호화",
			"신호는 잡히지만 좌표가 열리지 않습니다.
아르고 항법 기록과 신호 해독기가 있어야 이 물질을 회수할 수 있습니다.

미충족 조건: %s" % GameState.unmet_requirement_text(),
			"확인"
		)
		return
	if target.data.reward_claimed:
		if String(target.data.story_role) == "boundary_signal" and not GameState.drive_ready and GameState.get_resource_count(ResourceCatalogScript.EXIUM) < Tuning.EXIUM_PER_DRIVE:
			target.data.reward_claimed = false
			target.queue_redraw()
			hud.show_notice("경계 신호가 다시 동조되었습니다 · 재회수 가능")
			return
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
		hud.show_notice("엑시움 +%d · C 제작에서 경계 드라이브를 만드세요" % amount)
	else:
		hud.show_notice("%s +%d" % [ResourceCatalogScript.display_name(resource_id), amount])


func _try_story_docking(target: Node) -> void:
	_story_target = target
	match GameState.story.stage:
		StoryStateScript.Stage.SEARCHING:
			GameState.story.on_material_discovered()
			target.data.reward_claimed = true
			target.queue_redraw()
			_open_story_choice(
				"폐우주선 이카루스",
				"엔진 잔해에서 기존 물질과 반응하는 미지의 결정이 발견됩니다.\n분석할 시간은 없습니다. 무모한 선택이라는 것도 알고 있습니다.\n지금 할 수 있는 것은 직접 연결하는 것뿐입니다.",
				"엔진에 연결",
				"install_drive",
				"연결하지 않음"
			)
		StoryStateScript.Stage.MATERIAL_FOUND:
			_open_story_choice(
				"폐우주선 이카루스",
				"미지의 결정은 아직 엔진에 연결되지 않았습니다.\n지구 신호는 이미 끊겼습니다. 지금 연결하시겠습니까?",
				"엔진에 연결",
				"install_drive",
				"연결하지 않음"
			)
		StoryStateScript.Stage.DRIVE_READY:
			hud.show_notice("이미 경계 드라이브가 연결되었습니다")
		_:
			pass


func _update_environment(delta: float = 0.5) -> void:
	var was_inside := _nebula_active
	var inside_nebula := false
	for node in _body_nodes:
		if node.data.body_type == "nebula" and ship.position.distance_to(node.position) < node.data.radius:
			inside_nebula = true
			break
	_nebula_active = inside_nebula
	hud.nebula_active = inside_nebula
	if GameState.procedural_mode:
		if inside_nebula and not was_inside:
			hud.show_notice("성운 진입")
		return
	var next_zone := _zone_for_position(ship.position)
	if next_zone == _current_zone:
		_pending_zone = ""
		_pending_zone_time = 0.0
	elif next_zone != _pending_zone:
		_pending_zone = next_zone
		_pending_zone_time = delta
	else:
		_pending_zone_time += delta
	if _pending_zone == next_zone and _pending_zone_time >= 0.5 and next_zone != _current_zone:
		_current_zone = next_zone
		_pending_zone = ""
		_pending_zone_time = 0.0
		if not _current_zone.is_empty() and not inside_nebula:
			hud.show_notice(_zone_label(_current_zone))
	if inside_nebula and not was_inside:
		hud.show_notice("성운 진입")


func _zone_for_position(world_position: Vector2) -> String:
	var radial := world_position.length()
	if radial >= 600.0 and radial <= 950.0:
		return "inner"
	if radial >= 980.0 and radial <= 1120.0:
		return "asteroid_belt"
	if radial >= 1150.0 and radial <= 1550.0:
		return "middle"
	if radial >= 1800.0 and radial <= 2350.0:
		return "outer"
	return ""


func _zone_label(zone_id: String) -> String:
	match zone_id:
		"inner":
			return "안쪽 궤도 구역"
		"asteroid_belt":
			return "소행성대"
		"middle":
			return "중간 궤도 구역"
		"outer":
			return "바깥 궤도 구역"
		_:
			return ""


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
	var sweep_from := _sweep_origin(previous)
	for i in _planets.size():
		var planet: Planet = _planets[i]
		var outer := planet.data.radius + Tuning.HEIGHT_AMPLITUDE + Ship.SHIP_RADIUS
		var swept := segment_hits_circle(sweep_from, ship.position, planet.position, outer)
		if not bool(swept["hit"]):
			continue
		var contact: Vector2 = swept["point"]
		var angle := (contact - planet.position).angle()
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
	var outward := Vector2.from_angle(angle)
	var surface := planet.surface_radius_at(angle) + Ship.SHIP_RADIUS + 4.0
	ship.position = planet.position + outward * surface
	var inward := ship.velocity.dot(outward)
	if inward < 0.0:
		ship.velocity -= outward * inward * 1.8
	ship.velocity *= Tuning.HIGH_SPEED_SURFACE_SLOW
	ship.hull = maxf(ship.hull - Tuning.HIGH_SPEED_SURFACE_DAMAGE, 0.0)
	GameState.hull = ship.hull
	_collision_invulnerability = maxf(_collision_invulnerability, 1.0)
	_landing_grace = maxf(_landing_grace, 0.6)
	if ship.hull <= 0.0:
		GameState.hull = 0.0
		_phase = Phase.GAME_OVER
		_show_game_over("고속 표면 충돌", "고속 표면 충돌로 선체가 파괴되었습니다.")
		return true
	hud.show_notice("표면 충돌 · 급감속 · 선체 -%d" % int(Tuning.HIGH_SPEED_SURFACE_DAMAGE))
	return true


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
		if result == Planet.LandingResult.GAME_OVER:
			_show_game_over("착륙 과속", "과도한 접근 속도로 우주선이 파괴되었습니다. (접근 속도 %d)" % int(approach))
		else:
			_show_game_over("착륙 충격", "착륙 충격으로 선체가 파괴되었습니다.")
		return
	GameState.current_planet = index
	GameState.player_in_ship = false
	GameState.on_landed(int(result))
	GameState.last_landing_result = result
	GameState.returning_to_space = false
	_start_transition(planet, result, approach)


func _start_transition(planet: Planet, result: Planet.LandingResult, approach: float) -> void:
	_close_crafting()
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
	hud.show_notice("지구 궤도 이탈 · WASD/조이스틱으로 비행한 뒤 가까운 행성에 착륙해 보세요")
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
	hud.show_navigation = true
	hud.modulate.a = 1.0
	hud.visible = true
	resource_hud.modulate.a = 1.0
	resource_hud.visible = true
	_apply_input_mode()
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
	_close_story_panel()
	_close_crafting()
	if _ending_screen != null:
		_ending_screen.reset()
	_boundary_crossing = false
	_story_target = null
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
	var initial_system := GameState.get_system_by_id(GameState.current_system_id)
	if not initial_system.is_empty():
		starfield.set_system_tint(initial_system.star_color)
	for node in _body_nodes:
		node.queue_free()
	_build_planets()
	ship.reset(GameState.ship_start)
	ship.fuel = GameState.fuel
	ship.hull = GameState.hull
	_apply_drive_state()
	_update_drive_button_text()
	_phase = Phase.PLAYING
	_landing_grace = 0.0
	_collision_invulnerability = 0.0
	_current_zone = ""
	_pending_zone = ""
	_pending_zone_time = 0.0
	_nebula_active = false
	hud.star_warning = false
	hud.nebula_active = false
	hud.objective_marker = {}
	hud.cruise_info = {}
	camera.zoom = Vector2.ONE
	camera.rotation = 0.0
	camera.position = ship.position
	starfield.focus = camera.position
	hud.show_navigation = true
	hud.modulate.a = 1.0
	hud.visible = true
	resource_hud.modulate.a = 1.0
	resource_hud.visible = true
	_result_root.visible = false
	if _galaxy_map != null:
		_galaxy_map.visible = false
	GameState.earth_launch_pending = GameState.procedural_mode
	_warp_effect.visible = false
	_warp_target_id = ""
	_warp_cost = 0.0
	_apply_input_mode()
	if GameState.procedural_mode:
		_start_earth_launch()
	else:
		_show_intro_if_needed()


## M8.2: 사망 원인 문구를 실제 원인과 일치시킨다. 기존에는 소행성 충돌·고속 표면
## 충돌·관문 이탈 누적도 모두 "착륙 충격"으로 표시돼 상태와 문구가 어긋났다.
func _show_game_over(cause: String, detail: String) -> void:
	GameState.telemetry_event("game_over", {"cause": cause})
	_result_title.text = "게임 오버"
	_result_detail.text = "%s\n%s" % [detail, GameState.run_summary_text()]
	_result_root.visible = true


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
	UIStyle.style_button(button)
	button.add_theme_font_override("font", font)
	button.add_theme_font_size_override("font_size", 22)
	button.pressed.connect(restart)
	button_center.add_child(button)


func _draw() -> void:
	if GameState.procedural_mode:
		if ship != null:
			_draw_planet_contact_ring()
			# M8.1: 항로가 한 번 시작되면 드라이브 OFF 중에도 관문이 사라지지 않게 그린다.
			if _gate_lane.begun:
				_draw_nav_gates()
			if _is_drive_cruising():
				_draw_drive_streaks()
		return
	for radial in [600.0, 950.0, 980.0, 1120.0, 1150.0, 1550.0, 1800.0, 2350.0]:
		draw_arc(Tuning.UNIVERSE_CENTER, radial, 0.0, TAU, 192, Color(0.48, 0.62, 0.82, 0.045), 1.2)
	for body in GameState.landable_bodies:
		if body.body_type != "moon":
			continue
		var parent = GameState.get_body_by_id(body.parent_id)
		if parent != null:
			draw_arc(parent.space_position, body.orbit_radius, 0.0, TAU, 96, Color(0.62, 0.74, 0.88, 0.10), 1.0)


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
	# 다음 관문 방향의 짧은 점선 화살표(최대 220px) — 긴 실선 유도를 대체한다.
	var offset := center - ship.position
	if offset.length() > 1.0:
		var arrow_dir := offset.normalized()
		var arrow_end := ship.position + arrow_dir * minf(offset.length(), 220.0)
		_draw_dashed_line(ship.position + arrow_dir * 40.0, arrow_end, Color(0.78, 0.58, 1.0, 0.55), 2.5, 18.0)
		var arrow_side := Vector2(-arrow_dir.y, arrow_dir.x)
		draw_colored_polygon(PackedVector2Array([
			arrow_end + arrow_dir * 12.0,
			arrow_end - arrow_dir * 4.0 + arrow_side * 8.0,
			arrow_end - arrow_dir * 4.0 - arrow_side * 8.0,
		]), Color(0.78, 0.58, 1.0, 0.75))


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
