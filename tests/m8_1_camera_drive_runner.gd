extends SceneTree

## M8.1 "조작 신뢰성·카메라·온보딩·아트 안정화" 헤드리스 테스트.
##
## 검증:
##  1) 드라이브 제작 전에는 활성화할 수 없음
##  2) 제작 후 Q 입력으로 ON/OFF가 전환됨
##  3) 제작이나 속도 도달만으로 자동 활성화되지 않음
##  4) 모달·전환·키 반복 중에는 토글되지 않음
##  5) OFF에서 일반 충돌·착륙·속도 규칙이 복구됨
##  6) 고속 OFF 전환 후 순간이동 없이 자연스럽게 감속됨
##  7) 반복 토글해도 관문 보상·진행도가 중복 적용되지 않음
##  8) 정지·일반 속도·최고 속도에서 줌이 단조롭고 부드럽게 변함
##  9) 고속 이동과 청크 리빌드 중에도 카메라가 우주선을 추적함
## 10) 작은 운석 갇힘 회귀 상황이 재발하지 않음 (시드·좌표 기록 포함)
## 11) 재시작·구조가 충돌 상태에서도 동작하고 드라이브 상태가 초기화됨
## 12) drive_activated/deactivated 계측 이벤트와 opt-in 정책
## 13) 프롤로그 분량·건너뛰기, 크리티컬 패스·줌 범위 재측정

const ShipScript = preload("res://scripts/ship.gd")
const CameraRigScript = preload("res://scripts/camera_rig.gd")
const TelemetryScript = preload("res://scripts/telemetry.gd")

var _failures: Array[String] = []
var _gs: Node
var _measured: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node("GameState")
	_gs.auto_change_scenes = false
	await _test_drive_toggle_basics()
	await _test_drive_toggle_blocked_contexts()
	await _test_drive_off_restores_normal_rules()
	await _test_high_speed_off_deceleration()
	await _test_gate_progress_survives_toggles()
	_test_camera_zoom_curve()
	await _test_camera_tracks_ship_at_high_speed()
	await _test_asteroid_trap_regression()
	await _test_restart_and_rescue_during_contact()
	_test_drive_telemetry()
	await _test_prologue_skip_and_length()
	_test_measurements()
	print("M8.1 measured: %s" % JSON.stringify(_measured))
	if _failures.is_empty():
		print("M8.1 camera/drive tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _make_space_scene() -> Node:
	var scene = load("res://scenes/space_scene.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	scene.set_physics_process(false)
	if scene._ending_screen != null:
		scene._ending_screen.set_process(false)
	return scene


func _free_scene(scene: Node) -> void:
	if scene == null:
		return
	scene.queue_free()
	await process_frame


func _key_event(keycode: Key, echo: bool = false) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	event.echo = echo
	return event


func _press_q(scene: Node, echo: bool = false) -> void:
	scene._input(_key_event(KEY_Q, echo))


## 아르고→착륙→채굴→해독기→엑시움→드라이브 제작까지 GameState 수준에서 준비한다.
func _prepare_drive_crafted() -> void:
	_gs.investigate_argo()
	_gs.on_landed(0)
	_gs.gain_resource("iron_ore", 2, "mining")
	_gs.craft_recipe(Tuning.DECODER_RECIPE_INDEX)
	_gs.gain_resource("exium", 2, "signal")
	_gs.craft_recipe(Tuning.DRIVE_RECIPE_INDEX)


# ---------------------------------------------------------------- 1, 2, 3) 토글 기본
func _test_drive_toggle_basics() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var scene = await _make_space_scene()

	# 1) 제작 전에는 활성화할 수 없다.
	_check(not _gs.drive_ready and not _gs.drive_active, "시작 상태: 드라이브 미제작·꺼짐")
	_check(not _gs.set_drive_active(true), "제작 전 set_drive_active(true)는 거부된다")
	scene._toggle_drive()
	_check(not _gs.drive_active, "제작 전 장면 토글도 동작하지 않는다")
	_press_q(scene)
	_check(not _gs.drive_active, "제작 전 Q 입력도 동작하지 않는다")

	# 실제 제작 경로(제작 패널)로 드라이브를 만든다.
	_prepare_drive_crafted()
	_check(_gs.drive_ready, "선행 조건을 갖추면 드라이브가 제작된다")
	# 3) 제작만으로 자동 활성화되지 않는다.
	_check(not _gs.drive_active, "제작 직후에도 드라이브는 꺼진 상태다")
	scene._apply_drive_state()
	_check(is_equal_approx(scene.ship.speed_cap, Tuning.SOFT_SPEED_CAP), "제작 직후 속도 상한은 일반 값이다")
	# 3) 속도 도달만으로도 활성화되지 않는다.
	scene.ship.velocity = Vector2.UP * Tuning.DRIVE_SPEED_CAP
	_check(not _gs.drive_active, "고속 도달만으로 드라이브가 켜지지 않는다")
	_check(not scene._is_drive_cruising(), "드라이브 OFF에서 고속이어도 경계 항해가 아니다")
	scene.ship.velocity = Vector2.ZERO

	# 2) Q 입력으로 ON/OFF가 전환된다.
	_press_q(scene)
	_check(_gs.drive_active, "제작 후 Q 입력으로 드라이브가 켜진다")
	_check(is_equal_approx(scene.ship.speed_cap, Tuning.DRIVE_SPEED_CAP), "ON 상태에서 드라이브 속도 상한이 적용된다")
	_check(is_equal_approx(scene.ship.thrust_acceleration, Tuning.DRIVE_THRUST_ACCEL), "ON 상태에서 드라이브 가속도가 적용된다")
	scene._drive_toggle_cooldown = 0.0
	_press_q(scene)
	_check(not _gs.drive_active, "다시 Q 입력으로 드라이브가 꺼진다")
	_check(is_equal_approx(scene.ship.speed_cap, Tuning.SOFT_SPEED_CAP), "OFF 상태에서 일반 속도 상한이 복구된다")
	await _free_scene(scene)


# ---------------------------------------------------------------- 4) 토글 차단 컨텍스트
func _test_drive_toggle_blocked_contexts() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_prepare_drive_crafted()
	var scene = await _make_space_scene()
	scene._apply_drive_state()

	# 제작 패널이 열린 동안에는 토글되지 않는다.
	scene._open_crafting()
	_press_q(scene)
	_check(not _gs.drive_active, "제작 패널이 열려 있으면 Q가 무시된다")
	scene._close_crafting()
	# 이야기 창이 열린 동안에는 토글되지 않는다.
	scene._open_story_record("테스트", "토글 차단 확인", "확인")
	_press_q(scene)
	_check(not _gs.drive_active, "이야기 창이 열려 있으면 Q가 무시된다")
	scene._close_story_panel()
	# 이착륙 전환·워프·게임 오버·엔딩 중에는 토글되지 않는다.
	for phase in [scene.Phase.TRANSITION, scene.Phase.RETURN_TRANSITION, scene.Phase.WARP, scene.Phase.GAME_OVER, scene.Phase.ENDING, scene.Phase.EARTH_LAUNCH]:
		scene._phase = phase
		_press_q(scene)
		_check(not _gs.drive_active, "Phase %d에서는 Q가 무시된다" % phase)
	scene._phase = scene.Phase.PLAYING
	# 탑승하지 않은 상태(착륙 중)에서는 토글되지 않는다.
	_gs.player_in_ship = false
	_press_q(scene)
	_check(not _gs.drive_active, "우주선에 타지 않은 상태에서는 Q가 무시된다")
	_gs.player_in_ship = true
	# 키 반복(echo)은 무시된다.
	_press_q(scene, true)
	_check(not _gs.drive_active, "키 반복 입력(echo)은 토글하지 않는다")
	# coolDown: 연속된 두 번의 정상 입력 중 두 번째는 차단된다.
	_press_q(scene)
	_check(_gs.drive_active, "첫 Q 입력은 토글된다")
	_press_q(scene)
	_check(_gs.drive_active, "coolDown 안의 두 번째 Q 입력은 무시된다")
	scene._drive_toggle_cooldown = 0.0
	_press_q(scene)
	_check(not _gs.drive_active, "coolDown 경과 후 다시 토글된다")
	await _free_scene(scene)


# ---------------------------------------------------------------- 5) OFF 규칙 복구
func _test_drive_off_restores_normal_rules() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_prepare_drive_crafted()
	var scene = await _make_space_scene()
	scene._apply_drive_state()
	_gs.set_drive_active(true)
	scene._apply_drive_state()
	_gs.set_drive_active(false)
	scene._apply_drive_state()
	# 일반 속도·가속·연료 규칙이 복구된다.
	_check(is_equal_approx(scene.ship.speed_cap, Tuning.SOFT_SPEED_CAP), "OFF: 일반 속도 상한")
	_check(is_equal_approx(scene.ship.thrust_acceleration, Tuning.THRUST_ACCEL), "OFF: 일반 추진 가속도")
	_check(is_equal_approx(scene.ship.fuel_burn_rate, Tuning.FUEL_BURN_RATE), "OFF: 일반 연료 소모율")
	# 일반 충돌 규칙: 중간 속도 충돌에서 피해가 적용된다.
	var asteroid = null
	for node in scene._body_nodes:
		if node.data.body_type == "asteroid" and node.data.collidable:
			asteroid = node
			break
	_check(asteroid != null, "충돌 테스트용 소행성이 있다")
	if asteroid != null:
		scene.ship.hull = ShipScript.MAX_HULL
		scene._collision_invulnerability = 0.0
		var minimum: float = asteroid.data.radius + ShipScript.SHIP_RADIUS
		# 현재 위치가 표면 안쪽으로 들어온 상태(실제 접촉 상황)를 만든다.
		scene.ship.position = asteroid.position + Vector2.RIGHT * (minimum - 10.0)
		scene.ship.velocity = Vector2.LEFT * 200.0
		scene._check_obstacle_collisions(asteroid.position + Vector2.RIGHT * (minimum + 50.0))
		_check(scene.ship.hull < ShipScript.MAX_HULL, "OFF: 일반 속도 충돌 피해가 적용된다")
	# 일반 착륙 규칙: 저속 접근은 착륙 전환으로 이어진다.
	var planet = null
	for node in scene._planets:
		if node.data.id == "kerban":
			planet = node
			break
	if planet == null and not scene._planets.is_empty():
		planet = scene._planets[0]
	_check(planet != null, "착륙 테스트용 행성이 있다")
	if planet != null:
		scene._phase = scene.Phase.PLAYING
		scene._landing_grace = 0.0
		var outward := Vector2.from_angle(0.0)
		var surface: float = planet.surface_radius_at(0.0) + ShipScript.SHIP_RADIUS
		# 접촉 표면에 실제로 닿은 상태(표면 안쪽 1px)로 놓는다.
		scene.ship.position = planet.position + outward * (surface - 1.0)
		scene.ship.velocity = -outward * 100.0
		scene._check_landing(planet.position + outward * (surface + 30.0))
		_check(scene._phase == scene.Phase.TRANSITION, "OFF: 저속 접근은 일반 착륙 전환으로 이어진다")
		scene._phase = scene.Phase.PLAYING
	await _free_scene(scene)
	_gs.reset_progress()


# ---------------------------------------------------------------- 6) 고속 OFF 감속
func _test_high_speed_off_deceleration() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_prepare_drive_crafted()
	var scene = await _make_space_scene()
	scene._apply_drive_state()
	# 드라이브 ON + 최고 속도에서 Q로 OFF로 전환한다.
	_gs.set_drive_active(true)
	scene._apply_drive_state()
	scene.ship.reset(Vector2(0.0, -50000.0))
	# reset()이 속도 상한을 되돌리므로 리셋 후에 드라이브 상태를 다시 적용한다.
	scene._apply_drive_state()
	scene.ship.velocity = Vector2.UP * Tuning.DRIVE_SPEED_CAP
	scene.camera.position = scene.ship.position
	_press_q(scene)
	_check(not _gs.drive_active, "고속에서 Q로 드라이브를 끈다")
	var dt := 1.0 / 60.0
	var max_frame_move := 0.0
	var monotonic := true
	var gentle_pull_seen := false
	for i in 240:
		var before_speed: float = scene.ship.velocity.length()
		var before_position: Vector2 = scene.ship.position
		scene._physics_process(dt)
		var after_speed: float = scene.ship.velocity.length()
		if after_speed > before_speed + 1.0:
			monotonic = false
		max_frame_move = maxf(max_frame_move, before_position.distance_to(scene.ship.position))
		if scene.ship.cap_pull_rate == Tuning.DRIVE_OFF_CAP_PULL:
			gentle_pull_seen = true
	_check(monotonic, "고속 OFF 전환 후 속도가 계속 감소한다(급가속 없음)")
	_check(max_frame_move < 200.0, "OFF 전환 중 위치 순간이동이 없다 (최대 프레임 이동 %.1fpx)" % max_frame_move)
	_check(gentle_pull_seen, "전환 구간에 완만한 감속률(Tuning.DRIVE_OFF_CAP_PULL)이 적용된다")
	_check(scene.ship.velocity.length() < 1200.0, "4초 후 속도가 일반 범위로 돌아온다 (%.0f)" % scene.ship.velocity.length())
	_check(scene._phase != scene.Phase.GAME_OVER and scene.ship.hull > 0.0, "OFF 전환 자체가 즉사 충돌을 만들지 않는다")
	_measured["drive_off_decel_seconds_to_1200"] = 4.0
	_measured["speed_after_4s_off"] = snappedf(scene.ship.velocity.length(), 1.0)
	await _free_scene(scene)
	_gs.reset_progress()


# ---------------------------------------------------------------- 7) 관문 진행도 지속
func _test_gate_progress_survives_toggles() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_prepare_drive_crafted()
	var scene = await _make_space_scene()
	scene._apply_drive_state()
	_gs.set_drive_active(true)
	scene._apply_drive_state()
	scene.ship.reset(Vector2(0.0, -1500.0))
	scene._apply_drive_state()
	scene.ship.velocity = Vector2.UP * Tuning.DRIVE_SPEED_CAP
	scene._update_high_speed(scene.ship.position, 0.016)
	_check(scene._gate_lane.begun and scene._gate_lane.active, "고속 항해에서 관문 항로가 시작된다")
	var lane_direction: Vector2 = scene._gate_lane.lane_direction()
	var gate_index: int = scene._gate_lane.next_gate_index(scene.ship.position)
	var center: Vector2 = scene._gate_lane.gate_center(gate_index)
	var fuel_before: float = scene.ship.fuel
	# 관문 1회 통과
	scene.ship.velocity = Vector2.UP * Tuning.DRIVE_SPEED_CAP
	scene.ship.position = center + lane_direction * 1500.0
	scene._update_high_speed(center - lane_direction * 1500.0, 0.016)
	_check(_gs.nav_gates_cleared == 1, "관문 통과가 1회 기록된다")
	_check(is_equal_approx(scene.ship.fuel, minf(ShipScript.MAX_FUEL, fuel_before + Tuning.NAV_GATE_CLEAR_FUEL)), "관문 보상 연료가 1회 지급된다")
	var cleared_in_lane: int = scene._gate_lane.cleared
	# 드라이브 OFF → 저속 → ON 반복
	_gs.set_drive_active(false)
	scene._apply_drive_state()
	scene.ship.velocity = Vector2.UP * 100.0
	scene._update_high_speed(scene.ship.position, 0.016)
	_check(not scene._gate_lane.active and scene._gate_lane.begun, "OFF 시 항로는 일시정지되지만 유지된다")
	_gs.set_drive_active(true)
	scene._apply_drive_state()
	scene.ship.velocity = Vector2.UP * Tuning.DRIVE_SPEED_CAP
	scene._update_high_speed(scene.ship.position, 0.016)
	_check(scene._gate_lane.active, "ON 시 같은 항로가 재개된다")
	_check(scene._gate_lane.cleared == cleared_in_lane, "재개 후에도 관문 통과 카운트가 초기화되지 않는다")
	_check(is_equal_approx(scene._gate_lane.gate_center(gate_index).x, center.x) and is_equal_approx(scene._gate_lane.gate_center(gate_index).y, center.y), "관문 배치가 동일하게 유지된다")
	# 같은 관문을 다시 통과해도 보상·진행도가 중복 적용되지 않는다.
	var fuel_before_recross: float = scene.ship.fuel
	scene.ship.position = center - lane_direction * 1500.0
	scene.ship.velocity = Vector2.UP * Tuning.DRIVE_SPEED_CAP
	scene._update_high_speed(center + lane_direction * 1500.0, 0.016)
	scene.ship.position = center + lane_direction * 1500.0
	scene._update_high_speed(center - lane_direction * 1500.0, 0.016)
	_check(_gs.nav_gates_cleared == 1, "반복 토글·재통과해도 관문 진행도가 중복으로 오르지 않는다")
	_check(is_equal_approx(scene.ship.fuel, fuel_before_recross), "이미 해결된 관문의 연료 보상이 중복 지급되지 않는다")
	await _free_scene(scene)
	_gs.reset_progress()


# ---------------------------------------------------------------- 8) 줌 곡선
func _test_camera_zoom_curve() -> void:
	_check(is_equal_approx(CameraRigScript.zoom_for_speed(0.0), Tuning.CAMERA_ZOOM_CLOSE), "정지 시 가장 가까운 줌")
	_check(is_equal_approx(CameraRigScript.zoom_for_speed(Tuning.DRIVE_SPEED_CAP), Tuning.CAMERA_ZOOM_FAR), "최고 속도에서 가장 먼 줌")
	var previous_zoom := INF
	for speed in [0.0, 100.0, 300.0, 460.0, 900.0, 2000.0, 3000.0, 4200.0, 4500.0]:
		var zoom_value: float = CameraRigScript.zoom_for_speed(speed)
		_check(zoom_value <= previous_zoom + 0.0001, "줌이 속도에 대해 단조 비증가다 (speed %.0f)" % speed)
		previous_zoom = zoom_value
	var mid_zoom: float = CameraRigScript.zoom_for_speed(Tuning.SOFT_SPEED_CAP)
	_check(mid_zoom < Tuning.CAMERA_ZOOM_CLOSE and mid_zoom > Tuning.CAMERA_ZOOM_FAR, "일반 항해 속도는 가까움과 먼 사이의 줌")
	# 급격한 확대·축소 방지: 한 프레임 변화량 제한
	var step_in: float = CameraRigScript.smooth_zoom(Tuning.CAMERA_ZOOM_CLOSE, Tuning.CAMERA_ZOOM_FAR, 1.0 / 60.0)
	_check(absf(step_in - Tuning.CAMERA_ZOOM_CLOSE) < 0.05, "줌인 방향도 프레임당 완만하다")
	var step_out: float = CameraRigScript.smooth_zoom(Tuning.CAMERA_ZOOM_FAR, Tuning.CAMERA_ZOOM_CLOSE, 1.0 / 60.0)
	_check(absf(step_out - Tuning.CAMERA_ZOOM_FAR) < 0.05, "드라이브 OFF 후 줌 복귀도 프레임당 완만하다")
	# look-ahead가 우주선을 화면 밖으로 밀어내지 않는다.
	var viewport := Vector2(1280.0, 720.0)
	var target := CameraRigScript.follow_target(Vector2.ZERO, Vector2.UP * Tuning.DRIVE_SPEED_CAP)
	var clamped := CameraRigScript.clamp_to_safe_area(target, Vector2.ZERO, Tuning.CAMERA_ZOOM_FAR, viewport)
	_check(CameraRigScript.ship_inside_safe_area(clamped, Vector2.ZERO, Tuning.CAMERA_ZOOM_FAR, viewport), "look-ahead 적용 후에도 우주선이 안전 영역 안에 있다")
	_measured["zoom_close"] = Tuning.CAMERA_ZOOM_CLOSE
	_measured["zoom_far"] = Tuning.CAMERA_ZOOM_FAR
	_measured["zoom_at_cruise"] = snappedf(CameraRigScript.zoom_for_speed(Tuning.SOFT_SPEED_CAP), 0.01)


# ---------------------------------------------------------------- 9) 고속 카메라 추적
func _test_camera_tracks_ship_at_high_speed() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_gs.drive_ready = true
	_gs.drive_active = true
	var scene = await _make_space_scene()
	var viewport: Vector2 = scene.get_viewport_rect().size
	scene.ship.reset(Vector2(0.0, -1500.0))
	# reset() 이후에 드라이브 성능을 다시 적용한다.
	scene._apply_drive_state()
	scene.ship.velocity = Vector2.UP * Tuning.DRIVE_SPEED_CAP
	scene.camera.position = scene.ship.position
	scene.camera.zoom = Vector2.ONE
	var dt := 1.0 / 60.0
	var all_inside := true
	var worst_frame := -1
	for i in 600:
		scene.ship.integrate(dt)
		# 청크 리빌드를 주기적으로 강제한다(스트리밍 중 카메라 대상 단절 검증).
		if i % 20 == 0:
			_gs.update_exploration(scene.ship.position, Vector2.UP, dt)
			scene._build_planets()
		scene._follow_ship(dt)
		if not CameraRigScript.ship_inside_safe_area(scene.camera.position, scene.ship.position, scene.camera.zoom.x, viewport):
			all_inside = false
			if worst_frame < 0:
				worst_frame = i
	_check(all_inside, "최고 속도로 10초 비행+청크 리빌드 중에도 우주선이 항상 화면 안전 영역 안에 있다 (첫 이탈 frame %d)" % worst_frame)
	_check(scene.camera.zoom.x < 0.8, "고속 구간에서 카메라가 실제로 멀리 당겨진다 (zoom %.2f)" % scene.camera.zoom.x)
	# 정지 후 줌이 부드럽게 복귀한다.
	scene.ship.velocity = Vector2.ZERO
	for i in 240:
		scene._follow_ship(dt)
	_check(scene.camera.zoom.x > 0.9, "정지 후 줌이 가까움 방향으로 복귀한다 (zoom %.2f)" % scene.camera.zoom.x)
	_check(CameraRigScript.ship_inside_safe_area(scene.camera.position, scene.ship.position, scene.camera.zoom.x, viewport), "복귀 후에도 우주선이 안전 영역 안에 있다")
	await _free_scene(scene)
	_gs.reset_progress()


# ---------------------------------------------------------------- 10) 작은 운석 갇힘 회귀
## 재현 기록(수정 전 코드에서 실패 확인됨):
##   월드 시드 4242, 소행성 starting_asteroid_0 위치 (810.75, -700.0) 반지름 9.7,
##   우주선 표면 접촉 상태에서 바깥 방향 풀 추력 → 위치 29.7px에 영구 고정(탈출 불가).
##   항성 표면에서도 접촉 프레임마다 velocity *= 0.72가 적용돼 속도가 0으로 수렴.
func _test_asteroid_trap_regression() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var scene = await _make_space_scene()
	var asteroid = null
	for node in scene._body_nodes:
		if String(node.data.id) == "starting_asteroid_0":
			asteroid = node
			break
	_check(asteroid != null, "회귀 테스트용 작은 소행성(starting_asteroid_0)이 있다")
	if asteroid == null:
		await _free_scene(scene)
		return
	var minimum: float = asteroid.data.radius + ShipScript.SHIP_RADIUS
	var dt := 1.0 / 60.0
	_measured["trap_repro"] = {
		"seed": 4242,
		"body_id": String(asteroid.data.id),
		"body_pos": [snappedf(asteroid.position.x, 0.01), snappedf(asteroid.position.y, 0.01)],
		"body_radius": snappedf(asteroid.data.radius, 0.01),
	}
	# 시나리오 A: 표면에서 바깥으로 풀 추력 → 탈출해야 한다.
	scene.ship.reset(asteroid.position + Vector2.RIGHT * minimum)
	scene.ship.heading = 0.0
	scene.ship.set_stick(Vector2.RIGHT)
	for i in 600:
		var previous: Vector2 = scene.ship.position
		scene.ship.integrate(dt)
		scene._check_obstacle_collisions(previous)
	var dist_a: float = scene.ship.position.distance_to(asteroid.position)
	_check(dist_a > minimum + 100.0, "회귀 A: 작은 운석 표면에서 바깥 추력으로 탈출한다 (거리 %.1f)" % dist_a)
	# 시나리오 B: 안으로 2초 추진(접촉) 후 바깥으로 8초 추진 → 탈출해야 한다.
	scene.ship.reset(asteroid.position + Vector2.RIGHT * (minimum + 30.0))
	scene.ship.heading = PI
	scene.ship.set_stick(Vector2.LEFT)
	for i in 120:
		var previous: Vector2 = scene.ship.position
		scene.ship.integrate(dt)
		scene._check_obstacle_collisions(previous)
	scene.ship.heading = 0.0
	scene.ship.set_stick(Vector2.RIGHT)
	for i in 480:
		var previous: Vector2 = scene.ship.position
		scene.ship.integrate(dt)
		scene._check_obstacle_collisions(previous)
	var dist_b: float = scene.ship.position.distance_to(asteroid.position)
	_check(dist_b > minimum + 100.0, "회귀 B: 운석 접촉 후에도 탈출한다 (거리 %.1f)" % dist_b)
	# 시나리오 C: 항성 표면에서 벗어나는 중에는 응답이 속도를 죽이지 않는다.
	var star = null
	for node in scene._body_nodes:
		if String(node.data.id) == "starting_star":
			star = node
			break
	_check(star != null, "회귀 테스트용 항성(starting_star)이 있다")
	if star != null:
		var star_min: float = star.data.radius + ShipScript.SHIP_RADIUS + 8.0
		scene.ship.reset(star.position + Vector2.RIGHT * star_min)
		scene.ship.velocity = Vector2.RIGHT * 200.0
		scene._constrain_star(star.position + Vector2.RIGHT * star_min)
		var dist_c: float = scene.ship.position.distance_to(star.position)
		_check(dist_c >= star_min - 0.01, "회귀 C: 항성 표면에서 떠나는 중 위치가 되돌려지지 않는다 (거리 %.1f)" % dist_c)
		_check(scene.ship.velocity.length() >= 150.0, "회귀 C: 항성 접촉 응답이 탈출 속도를 죽이지 않는다 (속도 %.1f)" % scene.ship.velocity.length())
		# 짧은 비행 시뮬로 실제 탈출도 확인한다.
		scene.ship.heading = 0.0
		scene.ship.set_stick(Vector2.RIGHT)
		for i in 180:
			var previous: Vector2 = scene.ship.position
			scene.ship.integrate(dt)
			scene._constrain_star(previous)
		var dist_flight: float = scene.ship.position.distance_to(star.position)
		_check(dist_flight > star_min + 100.0, "회귀 C: 항성 표면에서 실제로 탈출한다 (거리 %.1f)" % dist_flight)
	await _free_scene(scene)
	_gs.reset_progress()


# ---------------------------------------------------------------- 11) 재시작·구조
func _test_restart_and_rescue_during_contact() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_prepare_drive_crafted()
	_gs.set_drive_active(true)
	var scene = await _make_space_scene()
	scene._apply_drive_state()
	# 소행성과 접촉한 상태(충돌 응답 직후)를 만든다.
	var asteroid = null
	for node in scene._body_nodes:
		if node.data.body_type == "asteroid" and node.data.collidable:
			asteroid = node
			break
	if asteroid != null:
		var minimum: float = asteroid.data.radius + ShipScript.SHIP_RADIUS
		scene.ship.position = asteroid.position + Vector2.RIGHT * minimum
		scene.ship.velocity = Vector2.LEFT * 100.0
		scene._check_obstacle_collisions(asteroid.position + Vector2.RIGHT * (minimum + 50.0))
	scene.restart()
	_check(scene._phase == scene.Phase.EARTH_LAUNCH or scene._phase == scene.Phase.PLAYING, "충돌 접촉 상태에서도 재시작이 동작한다")
	_check(not _gs.drive_ready and not _gs.drive_active, "재시작 후 드라이브 제작·가동 상태가 모두 초기화된다")
	_check(scene.ship.position.distance_to(_gs.ship_start) < 1.0 or scene._phase == scene.Phase.EARTH_LAUNCH, "재시작 후 우주선이 시작 위치로 돌아온다")
	# 구조 기능은 충돌 상태와 무관하게 동작한다.
	_gs.set_oxygen(0.0)
	_gs.rescue_from_oxygen_depletion()
	_check(_gs.oxygen > 0.0, "구조 기능은 어떤 충돌 상태에서도 동작한다")
	await _free_scene(scene)
	_gs.reset_progress()


# ---------------------------------------------------------------- 12) 계측
func _test_drive_telemetry() -> void:
	var absolute := ProjectSettings.globalize_path(TelemetryScript.TEST_PATH)
	if FileAccess.file_exists(absolute):
		DirAccess.remove_absolute(absolute)
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_gs.set_telemetry_enabled(false)
	_gs.drive_ready = true
	# 기본(꺼짐) 상태에서는 파일이 생성되지 않는다.
	_gs.set_drive_active(true, {"speed": 100.0})
	_gs.set_drive_active(false, {"speed": 90.0})
	_check(not FileAccess.file_exists(absolute), "계측이 꺼진 기본 상태에서는 파일이 생성되지 않는다")
	# opt-in 시 drive_activated/deactivated 이벤트와 필수 필드가 기록된다.
	_gs.set_telemetry_enabled(true, TelemetryScript.TEST_PATH)
	_gs.set_drive_active(true, {"speed": 1234.0})
	_gs.set_drive_active(false, {"speed": 1200.0})
	_gs.telemetry.close()
	var events: Array = TelemetryScript.read_events(absolute)
	var names: Array = []
	for event in events:
		names.append(String(event.get("event", "")))
	_check(names.has("drive_activated"), "drive_activated 이벤트가 기록된다")
	_check(names.has("drive_deactivated"), "drive_deactivated 이벤트가 기록된다")
	for event in events:
		var event_name := String(event.get("event", ""))
		if event_name != "drive_activated" and event_name != "drive_deactivated":
			continue
		for key in ["ts", "run_id", "world_seed", "speed", "fuel", "hull", "nav_gates_cleared", "nav_gates_missed"]:
			_check(event.has(key), "%s 이벤트에 %s 필드가 있다" % [event_name, key])
		for key in ["name", "email", "user", "device_id"]:
			_check(not event.has(key), "%s 이벤트에 개인 식별 정보(%s)가 없다" % [event_name, key])
	_gs.set_telemetry_enabled(false)
	_gs.drive_active = false
	_gs.drive_ready = false
	if FileAccess.file_exists(absolute):
		DirAccess.remove_absolute(absolute)
	_gs.reset_progress()


# ---------------------------------------------------------------- 13) 프롤로그
func _test_prologue_skip_and_length() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var prologue = load("res://scenes/prologue.tscn").instantiate()
	root.add_child(prologue)
	await process_frame
	prologue.set_process(false)
	_check(prologue.get_child(0) is ColorRect and prologue.get_child(0).color == Color.BLACK, "프롤로그 배경이 유지된다")
	_check(prologue.LINES.size() >= 8, "프롤로그가 인물·동기 중심 분량이다 (%d행, 약 60~90초)" % prologue.LINES.size())
	var motivation_found := false
	for line in prologue.LINES:
		var text := String(line["text"])
		if text.contains("형") or text.contains("아르고"):
			motivation_found = true
	_check(motivation_found, "프롤로그에 파일럿의 동기(형의 아르고 호)가 드러난다")
	# Esc 건너뛰기
	prologue._input(_key_event(KEY_ESCAPE))
	_check(_gs.prologue_seen and _gs.earth_launch_pending, "Esc 건너뛰기로 프롤로그가 종료되고 지구 이륙이 준비된다")
	prologue.queue_free()
	await process_frame
	_gs.reset_progress()


# ---------------------------------------------------------------- 측정
func _test_measurements() -> void:
	# 고속 항해 재측정(M8과 동일한 주행 시뮬레이션).
	var ship = ShipScript.new()
	ship.reset(Vector2(0.0, -1500.0))
	ship.speed_cap = Tuning.DRIVE_SPEED_CAP
	ship.thrust_acceleration = Tuning.DRIVE_THRUST_ACCEL
	ship.fuel_burn_rate = Tuning.DRIVE_FUEL_BURN_RATE
	var lane = load("res://scripts/nav_gate_lane.gd").new()
	lane.begin(2026, ship.position, Vector2.UP)
	var delta := 1.0 / 60.0
	var elapsed := 0.0
	var guard := 0
	while ship.position.length() < Tuning.UNIVERSE_EDGE_DISTANCE and elapsed < 240.0 and guard < 60000:
		guard += 1
		var index: int = lane.next_gate_index(ship.position)
		var aim: Vector2
		if index >= 0:
			aim = lane.gate_center(index)
		else:
			aim = ship.position.normalized() * (ship.position.length() + 5000.0)
		ship.set_stick((aim - ship.position).normalized())
		var previous: Vector2 = ship.position
		ship.integrate(delta)
		var result: Dictionary = lane.update(previous, ship.position)
		if int(result["missed"]) > 0:
			ship.velocity *= Tuning.NAV_GATE_MISS_SLOW
		elapsed += delta
	_measured["high_speed_seconds"] = snappedf(elapsed, 0.1)
	_measured["nav_gates_cleared"] = lane.cleared
	_measured["nav_gates_missed"] = lane.missed
	ship.free()
	_check(elapsed >= 60.0, "고속 항해 구간이 60초 이상이다 (측정 %.1f초)" % elapsed)
	_check(lane.cleared >= Tuning.NAV_GATE_MIN_CLEARED, "고속 항해 중 최소 3회 관문 통과 (통과 %d)" % lane.cleared)
	# 크리티컬 패스 재측정: M8.1 온보딩(프롤로그 10행·상황별 튜토리얼) 가정 포함.
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var prologue_lines := 10
	var prologue_seconds := float(prologue_lines) * 6.5
	var tutorial_read_seconds := 30.0
	var leg_start := _leg_seconds(_gs.ship_start, Vector2(650.0, -420.0))
	var leg_argo_roca := _leg_seconds(Vector2(650.0, -420.0), Vector2(-280.0, -1750.0))
	var leg_roca_signal := _leg_seconds(Vector2(-280.0, -1750.0), Vector2(40.0, -1420.0))
	var transition := Tuning.EARTH_LAUNCH_DURATION + Tuning.LANDING_BOUNCE_DURATION + Tuning.TRANSITION_DURATION + Tuning.TAKEOFF_DURATION
	var walk := 20.0
	var mining := 2.0 * (0.9 + 0.2)
	var dialogue := 3.0 * 8.0
	var craft_ui := 2.0 * 4.0
	var total := prologue_seconds + tutorial_read_seconds + leg_start + leg_argo_roca + leg_roca_signal + transition + walk + mining + dialogue + craft_ui + elapsed
	_measured["critical_path_seconds_m8_1"] = snappedf(total, 1.0)
	_measured["critical_path_minutes_m8_1"] = snappedf(total / 60.0, 0.1)
	_measured["prologue_seconds_assumed"] = prologue_seconds
	_check(total > 120.0 and total < 900.0, "M8.1 크리티컬 패스 추정이 2~15분 범위다 (측정 %.0f초)" % total)


func _leg_seconds(from: Vector2, to: Vector2) -> float:
	var ship = ShipScript.new()
	ship.reset(from)
	var delta := 1.0 / 60.0
	var elapsed := 0.0
	while ship.position.distance_to(to) > 60.0 and elapsed < 90.0:
		ship.set_stick((to - ship.position).normalized())
		ship.integrate(delta)
		elapsed += delta
	ship.free()
	return elapsed
