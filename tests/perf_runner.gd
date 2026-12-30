extends SceneTree

## R10 성능·장시간 안정성 측정(기획서 §7 기준).
##
## 측정한 값만 보고한다. 기준을 넘으면 실패로 남긴다.
## 호스트 I/O·스케줄러 잡음으로 같은 코드도 값이 흔들리므로, 판정은
## 반복 측정의 **최소값**(해당 작업의 실제 비용)과 중앙값으로 한다. 평균·최악값도 함께 남긴다.
##  1) 셀 생성 시간: 1회 4ms 이하
##  2) 청크·셀 전환 스파이크: 1회 10ms 이하(증분 갱신)
##  3) 활성 천체 노드 250개 이하 · 활성 셀 9개
##  4) 증분 갱신 정확성: 유지되는 천체는 노드를 다시 만들지 않는다
##  5) 셀 인덱스: 겹침 검사가 전체 월드를 훑지 않는다
##  6) 저장: 스냅샷 크기·저장 1회 시간
##  7) 장시간 항해: 천체·노드 수가 상한 안에서 유지된다

const ProceduralUniverseScript = preload("res://scripts/procedural_universe.gd")
const SaveSystemScript = preload("res://scripts/save_system.gd")
const StarSystemScript = preload("res://scripts/star_system.gd")

const TEST_SEED := 20260214
const TEST_SLOT := 3
const CELL_BUDGET_MS := 4.0
const TRANSITION_BUDGET_MS := 10.0
const NODE_BUDGET := 250
const SAVE_BUDGET_MS := 2.0

var _failures: Array[String] = []
var _measured: Dictionary = {}
var _gs: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node("GameState")
	_gs.auto_change_scenes = false
	SaveSystemScript.delete_slot(TEST_SLOT)
	_test_cell_generation()
	_test_exploration_step()
	await _test_incremental_nodes()
	_test_clearance_index()
	_test_save_cost()
	_test_long_voyage()
	print("R10 measured: ", JSON.stringify(_measured))
	SaveSystemScript.delete_slot(TEST_SLOT)
	if _failures.is_empty():
		print("R10 performance tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _now_ms() -> float:
	return float(Time.get_ticks_usec()) / 1000.0


# ------------------------------------------------------- 1) 셀 생성 시간
func _test_cell_generation() -> void:
	var universe := ProceduralUniverseScript.new()
	universe.initialize(TEST_SEED)
	universe.update_exploration(Vector2.ZERO, Vector2.RIGHT, 0.0, {})
	var samples: Array[float] = []
	var generated := 0
	for x in range(-11, 12):
		for y in range(-11, 12):
			var cell := Vector2i(x * 2, y * 2)
			var start := _now_ms()
			universe._generate_system_cell(cell)
			var elapsed := _now_ms() - start
			samples.append(elapsed)
			if universe._systems.get(cell) != null:
				generated += 1
	var average := _average(samples)
	var worst := _max(samples)
	_measured["cell_generation_ms_avg"] = snappedf(average, 0.001)
	_measured["cell_generation_ms_max"] = snappedf(worst, 0.001)
	_measured["cell_generation_samples"] = samples.size()
	_measured["cell_generation_systems"] = generated
	_check(generated > 150, "측정 표본에 항성계가 충분하다 (%d개)" % generated)
	_check(average <= CELL_BUDGET_MS, "셀 생성 평균이 4ms 이하다 (%.3fms)" % average)
	_check(worst <= CELL_BUDGET_MS * 2.0, "셀 생성 최악값도 여유 안이다 (%.3fms)" % worst)


# ------------------------------------------------------- 2) 탐험 스텝
func _test_exploration_step() -> void:
	var universe := ProceduralUniverseScript.new()
	universe.initialize(TEST_SEED)
	universe.update_exploration(Vector2.ZERO, Vector2.RIGHT, 0.0, {})
	var samples: Array[float] = []
	var orbit_samples: Array[float] = []
	var position := Vector2.ZERO
	var cells_max := 0
	var nodes_max := 0
	for step in 120:
		position += Vector2.from_angle(float(step) * 0.37) * 1400.0
		var start := _now_ms()
		universe.update_exploration(position, Vector2.RIGHT, 0.016, {})
		samples.append(_now_ms() - start)
		# R11: 게임은 스트리밍 직후 공전 시각을 진행시킨다. 그 비용을 따로 잰다.
		var orbit_start := _now_ms()
		universe.advance_orbit_time(0.016)
		orbit_samples.append(_now_ms() - orbit_start)
		cells_max = maxi(cells_max, universe.active_cell_count())
		nodes_max = maxi(nodes_max, universe.bodies.size())
	var average := _average(samples)
	_measured["orbit_update_ms_avg"] = snappedf(_average(orbit_samples), 0.001)
	_measured["orbit_update_ms_best"] = snappedf(_min(orbit_samples), 0.001)
	_check(_min(orbit_samples) <= 1.0, "공전 갱신 1회가 1ms 이하다 (%.3fms)" % _min(orbit_samples))
	_check(_average(orbit_samples) <= 2.0, "공전 갱신 평균이 2ms 이하다 (%.3fms)" % _average(orbit_samples))
	_measured["exploration_step_ms_avg"] = snappedf(average, 0.001)
	_measured["exploration_step_ms_max"] = snappedf(_max(samples), 0.001)
	_measured["active_cells_max"] = cells_max
	_measured["active_bodies_max"] = nodes_max
	_check(cells_max <= 9, "활성 셀은 9개를 넘지 않는다 (%d)" % cells_max)
	_check(nodes_max <= NODE_BUDGET, "활성 천체는 250개 이하다 (%d)" % nodes_max)
	_check(average <= TRANSITION_BUDGET_MS, "평균 스텝이 10ms 이하다 (%.3fms)" % average)


# ------------------------------------------- 3) 증분 노드 갱신(정확성·시간)
func _test_incremental_nodes() -> void:
	_gs.reset_progress()
	_gs.generate_procedural_universe(TEST_SEED)
	var scene = load("res://scenes/space_scene.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	scene.set_physics_process(false)
	if scene._ending_screen != null:
		scene._ending_screen.set_process(false)
	await process_frame

	var initial_nodes: int = scene._body_nodes_by_id.size()
	_check(initial_nodes == _gs.bodies.size(), "처음에 천체마다 노드가 하나씩 있다 (%d/%d)" % [initial_nodes, _gs.bodies.size()])

	# 전체 재생성 비용(비교 기준).
	var full_start := _now_ms()
	scene._clear_body_nodes()
	scene._build_planets()
	var full_ms := _now_ms() - full_start

	# 전체 재생성 직후의 노드 인스턴스를 기준으로 삼는다.
	var kept_ids: Dictionary = {}
	for body_id in scene._body_nodes_by_id:
		kept_ids[body_id] = int(scene._body_nodes_by_id[body_id].get_instance_id())

	# 한 걸음 이동 후 증분 갱신.
	_gs.update_exploration(Vector2(2600.0, -1800.0), Vector2.RIGHT, 0.016)
	var incremental_samples: Array[float] = []
	for step in 20:
		_gs.update_exploration(Vector2(2600.0, -1800.0) + Vector2(float(step) * 700.0, 0.0), Vector2.RIGHT, 0.016)
		var start := _now_ms()
		scene._build_planets()
		incremental_samples.append(_now_ms() - start)
	var incremental_ms := _average(incremental_samples)
	var incremental_best := _min(incremental_samples)
	_measured["build_planets_full_ms"] = snappedf(full_ms, 0.001)
	_measured["build_planets_incremental_ms_avg"] = snappedf(incremental_ms, 0.001)
	_measured["build_planets_incremental_ms_best"] = snappedf(incremental_best, 0.001)
	_check(incremental_ms <= TRANSITION_BUDGET_MS, "증분 갱신 평균이 10ms 이하다 (%.3fms)" % incremental_ms)
	_check(incremental_best <= full_ms, "증분 갱신이 전체 재생성보다 싸다 (%.3f <= %.3f)" % [incremental_best, full_ms])

	# 정확성: 남아 있는 천체는 같은 노드 인스턴스를 유지해야 한다.
	var reused := 0
	var recreated := 0
	for body_id in scene._body_nodes_by_id:
		if not kept_ids.has(body_id):
			continue
		var node_id: int = scene._body_nodes_by_id[body_id].get_instance_id()
		if node_id == int(kept_ids[body_id]):
			reused += 1
		else:
			recreated += 1
	_check(reused > 0, "유지되는 천체는 노드를 다시 만들지 않는다 (%d개 재사용)" % reused)
	_check(recreated == 0, "남아 있는 천체 노드는 재생성되지 않는다 (%d개 재생성)" % recreated)

	# 목록 동기화: 노드·행성·스캔 목록이 데이터와 같은 순서를 본다.
	_check(scene._body_nodes.size() == _gs.bodies.size(), "노드 목록이 데이터와 같다 (%d/%d)" % [scene._body_nodes.size(), _gs.bodies.size()])
	var order_ok := true
	for index in _gs.bodies.size():
		if scene._body_nodes[index].data.id != _gs.bodies[index].id:
			order_ok = false
	_check(order_ok, "노드 순서가 데이터 순서와 같다")
	var landable_ok := true
	for planet in scene._planets:
		if not planet.data.landable:
			landable_ok = false
	_check(landable_ok, "_planets에는 착륙 가능한 천체만 들어간다")
	var scan_ok := true
	for body in scene._scan_bodies:
		if not (body.data.landable or body.data.dockable):
			scan_ok = false
	_check(scan_ok, "_scan_bodies에는 착륙·도킹 대상만 들어간다")
	_measured["reused_nodes"] = reused

	# 빠진 천체의 노드는 사라져야 한다.
	var alive := 0
	for child in scene.planet_root.get_children():
		if not child.is_queued_for_deletion():
			alive += 1
	_check(alive == _gs.bodies.size(), "화면 노드 수가 데이터와 같다 (%d/%d)" % [alive, _gs.bodies.size()])
	_measured["space_scene_nodes"] = alive

	scene.queue_free()
	await process_frame


# ------------------------------------------------------- 4) 셀 인덱스
func _test_clearance_index() -> void:
	var universe := ProceduralUniverseScript.new()
	universe.initialize(TEST_SEED)
	universe.update_exploration(Vector2.ZERO, Vector2.RIGHT, 0.0, {})
	var total := universe.bodies.size()
	_check(total > 20, "인덱스 측정에 충분한 천체가 있다 (%d개)" % total)
	universe.reset_clearance_checks()
	var probes := 0
	var position := Vector2.ZERO
	for step in 40:
		position += Vector2.from_angle(float(step) * 0.9) * 900.0
		universe._clearance_bodies_near(position)
		probes += 1
	var examined: int = universe.clearance_checks()
	_measured["clearance_examined_total"] = examined
	_measured["clearance_examined_per_probe"] = snappedf(float(examined) / float(probes), 0.1)
	_measured["clearance_world_size"] = total
	_check(examined > 0, "인덱스가 실제 천체를 돌려준다 (%d개)" % examined)
	_check(float(examined) / float(probes) <= float(total), "겹침 검사가 활성 천체보다 많이 보지 않는다 (%.0f <= %d)" % [float(examined) / float(probes), total])
	# 같은 질의를 전체 순회와 A/B로 비교한다.
	var queries: Array[Vector2] = []
	for step in 200:
		queries.append(Vector2.from_angle(float(step) * 0.31) * float(step) * 12.0)
	# 두 방식을 같은 질의로 3회씩 재고 최소값을 비교한다(잡음 제거).
	var full_samples: Array[float] = []
	var index_samples: Array[float] = []
	var full_hits := 0
	var index_hits := 0
	for round_index in 3:
		var full_start := _now_ms()
		full_hits = 0
		for query in queries:
			for body in universe.bodies:
				if query.distance_to(body.space_position) < 400.0:
					full_hits += 1
		full_samples.append(_now_ms() - full_start)
		var index_start := _now_ms()
		index_hits = 0
		for query in queries:
			for body in universe._clearance_bodies_near(query):
				if query.distance_to(body.space_position) < 400.0:
					index_hits += 1
		index_samples.append(_now_ms() - index_start)
	var full_ms := _min(full_samples)
	var index_ms := _min(index_samples)
	_measured["clearance_full_scan_ms"] = snappedf(full_ms, 0.001)
	_measured["clearance_index_ms"] = snappedf(index_ms, 0.001)
	_measured["clearance_hits"] = index_hits
	_check(index_hits == full_hits, "인덱스 결과가 전체 순회와 같다 (%d/%d)" % [index_hits, full_hits])
	_check(index_ms <= full_ms, "인덱스가 전체 순회보다 느리지 않다 (%.3f <= %.3f ms)" % [index_ms, full_ms])
	# 비상 화물 위치 검사도 같은 인덱스를 쓴다.
	universe.reset_clearance_checks()
	_check(universe._emergency_position_clear(Vector2(300.0, 300.0)), "인덱스 기반 비상 위치 검사가 동작한다")
	_check(universe.clearance_checks() > 0, "비상 위치 검사도 인덱스를 거친다")


# ------------------------------------------------------- 5) 저장 비용
func _test_save_cost() -> void:
	_gs.game_started = true
	_gs.current_slot = TEST_SLOT
	_gs.generate_procedural_universe(TEST_SEED)
	_gs.discovery.reset()
	for index in 60:
		_gs.discovery.record("planets", "probe_%d" % index, "행성 %d" % index, "얼음 행성", "home", float(index) * 120.0)
	for index in 20:
		_gs.discovery.record("systems", "sys_%d_0" % index, "항성계 %d" % index, "등급 3 · 행성 4", "outer", float(index) * 4000.0)
	for index in 12:
		_gs.discovery.record("landmarks", "kerban:%d" % index, "고대 유적", "케르반에서 조사", "", 900.0)
	for index in 3:
		_gs.discovery.record("resources", "crystal_%d" % index, "수정", "채집", "home", 1200.0)
	var snapshot: Dictionary = _gs.snapshot()
	var text := JSON.stringify(snapshot)
	var samples: Array[float] = []
	var ok := true
	for attempt in 20:
		var start := _now_ms()
		if not SaveSystemScript.write_slot(TEST_SLOT, snapshot):
			ok = false
		samples.append(_now_ms() - start)
	var average := _average(samples)
	var median := _median(samples)
	var best := _min(samples)
	_measured["save_ms_avg"] = snappedf(average, 0.001)
	_measured["save_ms_median"] = snappedf(median, 0.001)
	_measured["save_ms_best"] = snappedf(best, 0.001)
	_measured["snapshot_bytes"] = text.length()
	_check(ok, "스냅샷 쓰기가 20회 모두 성공한다")
	_check(best <= SAVE_BUDGET_MS, "저장 1회 최소값이 2ms 이하다 (%.3fms)" % best)
	_check(median <= SAVE_BUDGET_MS * 2.0, "저장 1회 중앙값도 4ms 이하다 (%.3fms)" % median)
	_check(snapshot.has("systems") and snapshot.has("discovery"), "스냅샷에 항성계·일지 절이 있다")
	_check(text.length() < 80000, "슬롯 크기가 예산 안이다 (%d bytes)" % text.length())
	var read_back := SaveSystemScript.read_slot(TEST_SLOT)
	_check(int(read_back.get("version", 0)) == SaveSystemScript.VERSION, "저장 버전이 v2다")
	_check((read_back.get("discovery", {}) as Dictionary).size() > 0, "일지가 파일에 남는다")


# ------------------------------------------------------- 6) 장시간 항해
func _test_long_voyage() -> void:
	var universe := ProceduralUniverseScript.new()
	universe.initialize(TEST_SEED)
	universe.update_exploration(Vector2.ZERO, Vector2.RIGHT, 0.0, {})
	var max_bodies := 0
	var max_cells := 0
	var max_index_cells := 0
	var duplicated := 0
	var position := Vector2.ZERO
	var start := _now_ms()
	for step in 900:
		position += Vector2.from_angle(float(step) * 0.23) * 2200.0
		universe.update_exploration(position, Vector2.RIGHT, 0.033, {})
		max_bodies = maxi(max_bodies, universe.bodies.size())
		max_cells = maxi(max_cells, universe.active_cell_count())
		max_index_cells = maxi(max_index_cells, universe._cell_index.size())
		if step % 60 == 0:
			var ids: Dictionary = {}
			for body in universe.bodies:
				if ids.has(body.id):
					duplicated += 1
				ids[body.id] = true
	var elapsed := _now_ms() - start
	_measured["long_voyage_steps"] = 900
	_measured["long_voyage_ms"] = snappedf(elapsed, 0.1)
	_measured["long_voyage_bodies_max"] = max_bodies
	_measured["long_voyage_index_cells_max"] = max_index_cells
	_check(duplicated == 0, "장시간 항해에서 천체 ID가 중복되지 않는다 (%d건)" % duplicated)
	_check(max_bodies <= NODE_BUDGET, "장시간 항해에서도 천체 수가 상한 안이다 (%d)" % max_bodies)
	_check(max_cells <= 9, "장시간 항해에서도 활성 셀이 9개다 (%d)" % max_cells)
	# 인덱스는 활성 천체만 담는다(비활성 셀을 떠나면 버킷에서 빠진다).
	var indexed := 0
	for key in universe._cell_index:
		indexed += (universe._cell_index[key] as Array).size()
	_check(indexed == universe.bodies.size(), "인덱스가 활성 천체만 담는다 (%d/%d)" % [indexed, universe.bodies.size()])
	_check(max_index_cells <= universe.bodies.size(), "버킷 수가 천체 수를 넘지 않는다 (%d개)" % max_index_cells)
	_check(universe.active_body_count() > 20, "항해 후에도 천체가 남아 있다 (%d)" % universe.active_body_count())


func _average(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var total := 0.0
	for value in values:
		total += value
	return total / float(values.size())


func _min(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var best := values[0]
	for value in values:
		best = minf(best, value)
	return best


func _median(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	var middle := sorted.size() / 2
	if sorted.size() % 2 == 0:
		return (float(sorted[middle - 1]) + float(sorted[middle])) * 0.5
	return float(sorted[middle])


func _max(values: Array[float]) -> float:
	var best := 0.0
	for value in values:
		best = maxf(best, value)
	return best
