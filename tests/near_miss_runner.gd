extends SceneTree

## Near-Miss Navigation의 판정·보상·저장·실제 씬 충돌 회귀 테스트.
## 외부 에셋이나 렌더링 드라이버 없이 실행된다.

const NearMissSystemScript = preload("res://scripts/near_miss_system.gd")
const NearMissAudioScript = preload("res://scripts/near_miss_audio.gd")
const EndingScreenScript = preload("res://scripts/ending_screen.gd")
const ShipScript = preload("res://scripts/ship.gd")

var _failures: Array[String] = []
var _gs: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node("GameState")
	_gs.auto_change_scenes = false
	_test_low_speed_and_duplicate_guard()
	_test_high_speed_and_tunneling()
	_test_collision_and_chain()
	_test_relative_motion()
	_test_sweep_contact_and_atomic_reward()
	_test_reward_and_save()
	_test_edge_discovery_and_save()
	_test_audio_waveform()
	await _test_scene_relative_sweep()
	await _test_scene_near_miss_integration()
	await _test_scene_edge_ending()
	_gs.reset_progress()
	if _failures.is_empty():
		print("Near-Miss navigation tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _body(id: String, position: Vector2 = Vector2.ZERO, radius: float = 20.0, previous: Vector2 = Vector2.INF, velocity: Vector2 = Vector2.ZERO) -> Dictionary:
	return {
		"id": id,
		"position": position,
		"previous_position": position if previous == Vector2.INF else previous,
		"hit_radius": radius,
		"velocity": velocity,
		"display_name": id,
		"body_type": "asteroid",
		"zone": "home",
	}


func _high_speed_pass(system, id: String, y: float = 40.0) -> Dictionary:
	return system.update(0.1, Vector2(-200.0, y), Vector2(200.0, y), Vector2(4000.0, 0.0), [_body(id, Vector2.ZERO, 20.0)])


func _test_low_speed_and_duplicate_guard() -> void:
	var system = NearMissSystemScript.new()
	# 속도와 이동 거리가 일치하는 저속 통과는 몇 번 반복해도 보상이 없다.
	for index in 5:
		var result: Dictionary = system.update(1.0, Vector2(-100.0, 25.0), Vector2(100.0, 25.0), Vector2(200.0, 0.0), [_body("slow")])
		_check(result["events"].is_empty(), "저속 근접은 반복해도 Near-Miss가 아니다 (%d)" % index)
	# 고속으로 근접 구역에 들어온 뒤 저속으로 빠져나가도 소급 보상하지 않는다.
	var armed: Dictionary = system.update(0.1, Vector2(-200.0, 40.0), Vector2(-20.0, 40.0), Vector2(4000.0, 0.0), [_body("slow_down")])
	_check(armed["events"].is_empty(), "근접 구역 진입만으로 성공하지 않는다")
	var slowed: Dictionary = system.update(1.0, Vector2(-20.0, 40.0), Vector2(200.0, 40.0), Vector2(220.0, 0.0), [_body("slow_down")])
	_check(slowed["events"].is_empty(), "근접 구역에서 감속한 통과는 보상하지 않는다")

	var passing = NearMissSystemScript.new()
	var first: Dictionary = _high_speed_pass(passing, "once")
	_check(first["events"].size() == 1, "고속 근접 통과는 한 번 판정된다")
	for index in 3:
		var repeated: Dictionary = _high_speed_pass(passing, "once")
		_check(repeated["events"].is_empty(), "같은 통과를 재생해도 중복 보상하지 않는다 (%d)" % index)
	# 충분한 거리에서 새 관찰이 있으면 같은 천체도 다시 판정할 수 있다.
	passing.update(0.1, Vector2(200.0, 40.0), Vector2(400.0, 40.0), Vector2(2000.0, 0.0), [_body("once")])
	passing.update(0.1, Vector2(400.0, 40.0), Vector2(600.0, 40.0), Vector2(2000.0, 0.0), [_body("once")])
	var new_pass: Dictionary = _high_speed_pass(passing, "once")
	_check(new_pass["events"].size() == 1, "충분히 이탈한 뒤의 새 통과는 다시 판정된다")


func _test_high_speed_and_tunneling() -> void:
	var system = NearMissSystemScript.new()
	var result: Dictionary = system.update(0.1, Vector2(-1000.0, 40.0), Vector2(1000.0, 40.0), Vector2(20000.0, 0.0), [_body("fast")])
	_check(result["events"].size() == 1, "프레임 사이의 고속 근접 통과도 선분 최소 거리로 판정된다")
	if not result["events"].is_empty():
		_check(absf(float(result["events"][0]["gap"]) - 20.0) < 0.01, "Near-Miss gap은 충돌 반경을 뺀 거리다")
		_check(int(result["events"][0]["chain"]) == 1, "첫 성공은 chain 1이다")
	var hit: Dictionary = system.update(0.1, Vector2(-1000.0, 0.0), Vector2(1000.0, 0.0), Vector2(20000.0, 0.0), [_body("tunnel")])
	_check(hit["events"].is_empty() and hit["collisions"].size() == 1, "고속으로 장애물을 관통해도 실제 충돌은 놓치지 않는다")


func _test_collision_and_chain() -> void:
	var system = NearMissSystemScript.new()
	_high_speed_pass(system, "chain_a")
	var second: Dictionary = _high_speed_pass(system, "chain_b")
	_check(second["events"].size() == 1 and int(second["chain"]) == 2, "다른 장애물의 연속 근접은 chain을 유지한다")
	var timeout: Dictionary = system.update(Tuning.NEAR_MISS_CHAIN_WINDOW + 0.1, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, [])
	_check(int(timeout["chain"]) == 0 and bool(timeout["chain_ended"]), "회피가 없으면 chain이 시간 종료된다")
	_check(int(timeout["best_chain"]) == 2, "chain 종료 후에도 최고 기록은 남는다")

	var collision_system = NearMissSystemScript.new()
	_high_speed_pass(collision_system, "before_hit")
	var hit: Dictionary = collision_system.update(0.1, Vector2(-200.0, 0.0), Vector2(200.0, 0.0), Vector2(4000.0, 0.0), [_body("hit")])
	_check(hit["events"].is_empty(), "실제 충돌은 Near-Miss 이벤트가 아니다")
	_check(bool(hit["chain_broken"]) and int(hit["chain"]) == 0, "실제 충돌은 항해 흐름을 종료한다")


func _test_relative_motion() -> void:
	var system = NearMissSystemScript.new()
	# 우주선만 보면 현재 장애물(0,100)에서 100px 떨어져 있지만,
	# 같은 시간 구간의 상대 선분은 원점을 지나므로 충돌해야 한다.
	var moving := _body("moving", Vector2(0.0, 100.0), 20.0, Vector2(0.0, -100.0), Vector2(0.0, 2000.0))
	var result: Dictionary = system.update(0.1, Vector2(-200.0, 0.0), Vector2(200.0, 0.0), Vector2(4000.0, 0.0), [moving])
	_check(result["collisions"].size() == 1 and result["events"].is_empty(), "이동 장애물은 이전/현재 위치를 포함한 상대 선분으로 판정한다")

	# 근접 구역 안에서 시작해 그냥 나가는 것은 접근 통과가 아니다.
	var spawn_system = NearMissSystemScript.new()
	var spawned: Dictionary = spawn_system.update(0.1, Vector2(0.0, 25.0), Vector2(0.0, 200.0), Vector2(0.0, 1750.0), [_body("spawn")])
	_check(spawned["events"].is_empty(), "근접 구역 안 spawn 후 이탈은 보상이 아니다")


func _test_sweep_contact_and_atomic_reward() -> void:
	var swept: Dictionary = NearMissSystemScript.segment_hits_circle(Vector2(-1000.0, 0.0), Vector2(1000.0, 0.0), Vector2.ZERO, 20.0)
	_check(bool(swept["hit"]), "swept 접촉 테스트의 선분은 원을 지난다")
	_check(absf(Vector2(swept["contact_point"]).length() - 20.0) < 0.01, "충돌 응답은 최소 거리점이 아닌 원 진입점을 쓴다")
	_check(Vector2(swept["contact_point"]).x < 0.0, "진입 법선은 진행 방향의 반대쪽 표면을 가리킨다")

	var system = NearMissSystemScript.new()
	_high_speed_pass(system, "before_atomic")
	var simultaneous: Dictionary = system.update(0.1, Vector2(-200.0, 40.0), Vector2(200.0, 40.0), Vector2(4000.0, 0.0), [
		_body("near", Vector2.ZERO, 20.0),
		_body("hit", Vector2(0.0, 40.0), 20.0),
	])
	_check(simultaneous["events"].is_empty(), "같은 프레임의 실제 충돌은 다른 천체의 Near-Miss 보상도 커밋하지 않는다")
	_check(simultaneous["collisions"].size() == 1 and int(simultaneous["chain"]) == 0, "동시 충돌은 한 번 보고하고 chain을 닫는다")
	_check(bool(simultaneous["chain_broken"]), "기존 chain이 있던 동시 충돌은 흐름 종료를 알린다")

	var spawn_inward = NearMissSystemScript.new()
	spawn_inward.update(0.001, Vector2(0.0, 25.0), Vector2(0.0, 24.0), Vector2(0.0, -1000.0), [_body("spawn_inward")])
	var spawned_exit: Dictionary = spawn_inward.update(0.1, Vector2(0.0, 24.0), Vector2(0.0, 200.0), Vector2(0.0, 1760.0), [_body("spawn_inward")])
	_check(spawned_exit["events"].is_empty(), "근접 구역 안에서 안쪽으로 시작한 spawn도 이탈 보상을 얻지 않는다")

	var far_system = NearMissSystemScript.new()
	far_system.update(0.1, Vector2(1000.0, 1000.0), Vector2(1100.0, 1000.0), Vector2(1000.0, 0.0), [_body("far")])
	_check(far_system.state_count() == 0 and not far_system.has_state("far"), "멀리 있는 천체는 광역 단계에서 제외하고 판정 상태도 할당하지 않는다")
	_check(NearMissSystemScript.segment_distance_squared(Vector2(-1000.0, 40.0), Vector2(1000.0, 40.0), Vector2.ZERO) == 1600.0, "광역 거리도 프레임 사이를 관통하는 선분의 최소 거리를 사용한다")


func _test_reward_and_save() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var event := {
		"body_id": "reward_rock",
		"body_type": "asteroid",
		"zone": "home",
		"position": Vector2(1000.0, 0.0),
		"distance": 1000.0,
		"gap": 12.0,
		"speed": 1200.0,
		"chain": 3,
	}
	var first: Dictionary = _gs.on_near_miss(event)
	_check(not String(first.get("clue", "")).is_empty(), "첫 구역 근접 항해는 탐사 단서를 남긴다")
	_check(_gs.near_miss_count == 1 and _gs.near_miss_best_chain == 3, "Near-Miss 누적·최고 chain이 기록된다")
	_check(_gs.near_miss_scan_scale() > 1.0, "보상은 자원 대신 일시적 탐사 스캔 거리를 강화한다")
	var second: Dictionary = _gs.on_near_miss(event)
	_check(String(second.get("clue", "")).is_empty(), "같은 구역 단서는 중복으로 지급되지 않는다")
	_check(_gs.discovery.count("landmarks") == 1, "기존 landmarks 카테고리에 구역당 한 번만 기록된다")
	var before_tick := float(_gs.near_miss_scan_boost)
	_gs.update_exploration(_gs.player_position, Vector2.RIGHT, 1.0, false)
	_check(absf((before_tick - float(_gs.near_miss_scan_boost)) - 1.0) < 0.001, "스캔 boost는 탐험 업데이트에서 한 번만 감소한다")

	var saved: Dictionary = _gs.snapshot()
	_gs.near_miss_count = 0
	_gs.near_miss_best_chain = 0
	_gs.clear_near_miss_transient()
	_check(_gs.restore_from(saved), "Near-Miss 기록이 포함된 저장을 복원한다")
	_check(_gs.near_miss_count == 2 and _gs.near_miss_best_chain == 3, "누적 횟수와 최고 chain만 저장 왕복한다")
	_check(_gs.near_miss_scan_boost <= 0.0 and _gs.near_miss_scan_bonus <= 0.0, "일시 boost와 활성 chain은 복원하지 않는다")
	_check(_gs.discovery.has("landmarks", "near_miss:home"), "탐사 단서도 기존 발견 저장에 함께 왕복한다")


func _test_edge_discovery_and_save() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	_gs.player_position = Vector2(Tuning.UNIVERSE_EDGE_DISTANCE + 250.0, 0.0)
	_gs.distance_from_earth = _gs.player_position.length()
	_gs.near_miss_count = 7
	_gs.near_miss_best_chain = 4
	var first: Dictionary = _gs.record_edge_discovery()
	_check(bool(first.get("added", false)), "우주 끝 도달은 새로운 탐사 발견을 남긴다")
	_check(_gs.discovery.has("landmarks", "edge_crossing"), "경계 발견은 기존 landmarks 일지에 기록된다")
	var entry: Dictionary = _gs.discovery.entry("landmarks", "edge_crossing")
	_check(String(entry.get("zone", "")) == "edge" and int(entry.get("distance", 0)) == int(Tuning.UNIVERSE_EDGE_DISTANCE + 250.0), "경계 발견의 구역과 도달 거리가 보존된다")
	var landmark_count: int = _gs.discovery.count("landmarks")
	var second: Dictionary = _gs.record_edge_discovery()
	_check(not bool(second.get("added", true)) and _gs.discovery.count("landmarks") == landmark_count, "같은 우주 끝 발견은 중복 기록되지 않는다")

	var screen = EndingScreenScript.new()
	screen.discovery_text = "새 발견 · " + String(first.get("label", ""))
	var ending_texts: Array = []
	for line in screen.lines():
		ending_texts.append(String(line["text"]))
	_check(ending_texts.has("항법 좌표: 잔상 기록") and ending_texts.has(screen.discovery_text), "엔딩은 일반 좌표 없음 문구 대신 경계 발견을 보여준다")
	screen.discovery_text = ""
	ending_texts.clear()
	for line in screen.lines():
		ending_texts.append(String(line["text"]))
	_check(ending_texts.has("항법 좌표: 없음") and not ending_texts.has("항법 좌표: 잔상 기록"), "발견이 없는 기존 엔딩 문구는 그대로 유지된다")
	screen.free()

	var saved: Dictionary = _gs.snapshot()
	_gs.discovery.reset()
	_check(_gs.restore_from(saved), "경계 발견이 포함된 저장을 복원한다")
	_check(_gs.discovery.has("landmarks", "edge_crossing"), "경계 발견도 저장 후 불러오기에 유지된다")
	_check(_gs.near_miss_count == 7 and _gs.near_miss_best_chain == 4, "경계 발견과 Near-Miss 런 기록이 함께 왕복한다")


func _test_audio_waveform() -> void:
	var stream: AudioStreamWAV = NearMissAudioScript.make_stream()
	_check(stream != null and stream.data.size() > 0, "외부 파일 없이 Near-Miss 효과음 파형이 생성된다")
	_check(stream.mix_rate == 22050 and stream.format == AudioStreamWAV.FORMAT_16_BITS, "효과음은 작은 절차적 PCM 파형이다")


func _test_scene_relative_sweep() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var scene = load("res://scenes/space_scene.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	scene.set_physics_process(false)
	var asteroid = null
	var star = null
	for node in scene._body_nodes:
		if String(node.data.id) == "starting_asteroid_0":
			asteroid = node
		elif String(node.data.id) == "starting_star":
			star = node
	_check(asteroid != null, "씬 상대 swept 테스트용 소행성이 있다")
	_check(star != null, "항성 진입 법선 테스트용 시작 항성이 있다")
	if asteroid != null:
		# 다른 천체의 응답이 결과를 가리지 않도록 대상 하나만 남긴다.
		scene._body_nodes = [asteroid]
		scene._planets = []
		var minimum: float = asteroid.data.radius + ShipScript.SHIP_RADIUS
		var previous: Vector2 = asteroid.position + Vector2(-1000.0, 0.0)
		var intended: Vector2 = asteroid.position + Vector2(1000.0, 0.0)
		scene.ship.reset(previous)
		scene.ship.velocity = Vector2(20000.0, 0.0)
		scene.ship.position = intended
		scene._motion_active = true
		scene._motion_previous_body_positions = {String(asteroid.data.id): asteroid.position}
		scene._check_obstacle_collisions(previous)
		_check(scene.ship.hull < ShipScript.MAX_HULL, "실제 우주 씬에서도 고속 관통 충돌이 응답한다")
		var resolved_distance: float = scene.ship.position.distance_to(asteroid.position)
		_check(resolved_distance >= minimum and resolved_distance <= minimum + Tuning.COLLISION_SKIN + 0.1, "충돌 응답이 관통한 우주선을 표면 밖으로 되돌린다")

		# 반대쪽 '내부'에서 끝나도 출구 법선이 아니라 진입 법선으로 되돌려야 한다.
		var inside_intended: Vector2 = asteroid.position + Vector2(minimum * 0.5, 0.0)
		scene.ship.reset(previous)
		scene.ship.velocity = Vector2(20000.0, 0.0)
		scene.ship.position = inside_intended
		scene._motion_collision_observed = false
		scene._motion_previous_body_positions = {String(asteroid.data.id): asteroid.position}
		scene._check_obstacle_collisions(previous)
		_check(scene.ship.position.x < asteroid.position.x, "반대쪽 내부에서 끝난 고속 충돌도 진입 방향으로 되돌린다")

		# 같은 헬퍼에 이동 천체의 이전 위치를 넣으면 상대 충돌이 보인다.
		var moving_previous := Vector2(0.0, -100.0)
		var moving_current := Vector2(0.0, 100.0)
		asteroid.position = moving_current
		scene.ship.position = Vector2(200.0, 0.0)
		scene._motion_previous_body_positions = {String(asteroid.data.id): moving_previous}
		var swept: Dictionary = scene._sweep_body_circle(String(asteroid.data.id), moving_current, Vector2(-200.0, 0.0), minimum)
		_check(bool(swept["hit"]), "씬 헬퍼도 이동 천체의 상대 충돌을 검출한다")
	if star != null:
		var star_minimum: float = star.data.radius + ShipScript.SHIP_RADIUS + 8.0
		var star_previous: Vector2 = star.position + Vector2(-1000.0, 0.0)
		var star_inside: Vector2 = star.position + Vector2(star_minimum * 0.5, 0.0)
		scene.ship.reset(star_previous)
		scene.ship.velocity = Vector2(20000.0, 0.0)
		scene.ship.position = star_inside
		scene._motion_active = true
		scene._motion_previous_body_positions = {String(star.data.id): star.position}
		scene._constrain_star_body(star.data, star.position, star_previous)
		_check(scene.ship.position.x < star.position.x, "항성도 반대쪽 내부에서 끝난 충돌을 진입 방향으로 되돌린다")
	scene._motion_active = false
	scene._motion_collision_observed = false
	scene._motion_previous_body_positions.clear()
	scene.queue_free()
	await process_frame


func _test_scene_near_miss_integration() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var scene = load("res://scenes/space_scene.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	scene.set_physics_process(false)
	var asteroid = null
	for node in scene._body_nodes:
		if String(node.data.id) == "starting_asteroid_0":
			asteroid = node
			break
	_check(asteroid != null, "Near-Miss 씬 통합 테스트용 소행성이 있다")
	if asteroid != null:
		scene._body_nodes = [asteroid]
		scene._planets = []
		var body_id := String(asteroid.data.id)
		var previous: Vector2 = asteroid.position + Vector2(-200.0, 40.0)
		var intended: Vector2 = asteroid.position + Vector2(200.0, 40.0)
		scene.ship.reset(previous)
		scene.ship.velocity = Vector2(4000.0, 0.0)
		scene.ship.position = intended
		scene._motion_active = true
		scene._motion_collision_observed = false
		scene._motion_previous_body_positions = {body_id: asteroid.position}
		scene._update_near_miss(previous, intended, Vector2(4000.0, 0.0), 0.1, false)
		_check(_gs.near_miss_count == 1 and scene._near_miss.get_chain() == 1, "실제 우주 씬의 근접 통과가 보상과 chain에 연결된다")
		_check(scene.hud.near_miss_time > 0.0 and scene.hud.near_miss_chain == 1, "실제 HUD에 Near-Miss 성공과 항해 흐름이 표시된다")

		scene._update_near_miss(previous, intended, Vector2(4000.0, 0.0), 0.1, false)
		_check(_gs.near_miss_count == 1, "같은 씬 통과를 재생해도 보상이 중복되지 않는다")
		# 추적 상태는 원거리 광역 단계에서도 살아 있어 두 번의 먼 관찰 후 재무장한다.
		var far_first: Vector2 = asteroid.position + Vector2(400.0, 40.0)
		var far_second: Vector2 = asteroid.position + Vector2(600.0, 40.0)
		scene._update_near_miss(intended, far_first, Vector2(2000.0, 0.0), 0.1, false)
		scene._update_near_miss(far_first, far_second, Vector2(2000.0, 0.0), 0.1, false)
		scene._update_near_miss(previous, intended, Vector2(4000.0, 0.0), 0.1, false)
		_check(_gs.near_miss_count == 2 and scene._near_miss.get_chain() == 2, "씬에서도 충분한 이탈 후 새 통과와 연속 chain이 다시 판정된다")

		# 실제 충돌 응답이 끝난 프레임을 통합 경로에 전달하면 보상이 커밋되지 않는다.
		var hit_previous: Vector2 = asteroid.position + Vector2(-200.0, 0.0)
		var hit_intended: Vector2 = asteroid.position + Vector2(200.0, 0.0)
		scene.ship.reset(hit_previous)
		scene.ship.velocity = Vector2(4000.0, 0.0)
		scene.ship.position = hit_intended
		scene._motion_collision_observed = false
		scene._motion_previous_body_positions = {body_id: asteroid.position}
		scene._check_obstacle_collisions(hit_previous)
		scene._update_near_miss(hit_previous, hit_intended, Vector2(4000.0, 0.0), 0.1, scene._motion_collision_observed)
		_check(_gs.near_miss_count == 2 and scene._near_miss.get_chain() == 0, "실제 씬 충돌은 Near-Miss 보상을 남기지 않고 chain을 닫는다")
		_check(scene.hud.near_miss_chain == 0, "충돌 후 HUD의 항해 흐름도 닫힌다")
	scene._motion_active = false
	scene._motion_collision_observed = false
	scene._motion_previous_body_positions.clear()
	scene.queue_free()
	await process_frame


func _test_scene_edge_ending() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var previous_save_enabled: bool = _gs.save_enabled
	_gs.save_enabled = false
	_gs.drive_ready = true
	_gs.near_miss_count = 7
	_gs.near_miss_best_chain = 4
	var scene = load("res://scenes/space_scene.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	scene.set_physics_process(false)
	_gs.player_position = Vector2(Tuning.UNIVERSE_EDGE_DISTANCE + 250.0, 0.0)
	_gs.distance_from_earth = _gs.player_position.length()
	scene._phase = scene.Phase.PLAYING
	scene._begin_edge_ending()
	_check(scene._phase == scene.Phase.ENDING, "실제 우주 씬의 경계 도달이 엔딩으로 연결된다")
	_check(_gs.discovery.has("landmarks", "edge_crossing"), "경계 엔딩 진입 전에 발견이 기록된다")
	var first_text: String = scene._ending_screen.discovery_text
	_check(first_text.begins_with("새 발견"), "첫 경계 도달은 새 발견으로 엔딩에 표시된다")
	_check(scene._ending_screen.summary_text.contains("Near-Miss 7"), "엔딩 요약에 Near-Miss 기록이 유지된다")
	var landmark_count: int = _gs.discovery.count("landmarks")
	scene._phase = scene.Phase.PLAYING
	scene._begin_edge_ending()
	var second_text: String = scene._ending_screen.discovery_text
	_check(second_text.begins_with("항해 일지"), "같은 경계의 재도달은 중복 발견 대신 기존 일지로 표시된다")
	_check(_gs.discovery.count("landmarks") == landmark_count, "경계 엔딩을 다시 진입해도 발견이 중복되지 않는다")
	scene.queue_free()
	await process_frame
	_gs.save_enabled = previous_save_enabled
