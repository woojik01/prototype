extends SceneTree

## Near-Miss Navigation의 판정·보상·저장·실제 씬 충돌 회귀 테스트.
## 외부 에셋이나 렌더링 드라이버 없이 실행된다.

const NearMissSystemScript = preload("res://scripts/near_miss_system.gd")
const NearMissAudioScript = preload("res://scripts/near_miss_audio.gd")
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
	_test_audio_waveform()
	await _test_scene_relative_sweep()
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
	_check(far_system.state_count() == 0, "멀리 있는 천체는 매 프레임 판정 상태를 할당하지 않는다")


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
	for node in scene._body_nodes:
		if String(node.data.id) == "starting_asteroid_0":
			asteroid = node
			break
	_check(asteroid != null, "씬 상대 swept 테스트용 소행성이 있다")
	if asteroid != null:
		# 다른 천체의 응답이 결과를 가리지 않도록 대상 하나만 남긴다.
		scene._body_nodes = [asteroid]
		scene._planets = []
		var minimum: float = asteroid.data.radius + ShipScript.SHIP_RADIUS
		var previous := asteroid.position + Vector2(-1000.0, 0.0)
		var intended := asteroid.position + Vector2(1000.0, 0.0)
		scene.ship.reset(previous)
		scene.ship.velocity = Vector2(20000.0, 0.0)
		scene.ship.position = intended
		scene._motion_active = true
		scene._motion_previous_body_positions = {String(asteroid.data.id): asteroid.position}
		scene._check_obstacle_collisions(previous)
		_check(scene.ship.hull < ShipScript.MAX_HULL, "실제 우주 씬에서도 고속 관통 충돌이 응답한다")
		_check(scene.ship.position.distance_to(asteroid.position) <= minimum + Tuning.COLLISION_SKIN + 0.1, "충돌 응답이 관통한 우주선을 표면 밖으로 되돌린다")
		# 같은 헬퍼에 이동 천체의 이전 위치를 넣으면 상대 충돌이 보인다.
		var moving_previous := Vector2(0.0, -100.0)
		var moving_current := Vector2(0.0, 100.0)
		asteroid.position = moving_current
		scene.ship.position = Vector2(200.0, 0.0)
		scene._motion_previous_body_positions = {String(asteroid.data.id): moving_previous}
		var swept: Dictionary = scene._sweep_body_circle(String(asteroid.data.id), moving_current, Vector2(-200.0, 0.0), minimum)
		_check(bool(swept["hit"]), "씬 헬퍼도 이동 천체의 상대 충돌을 검출한다")
		scene._motion_active = false
	scene.queue_free()
	await process_frame
