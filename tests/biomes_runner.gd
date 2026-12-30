extends SceneTree

## R9 행성 다양성 검증. 바이옴 구간·경계 연속성·결정론·표면 반지름 파생·
## 바이옴별 노드 자원·랜드마크 수와 희귀도·희귀 자원 레시피를 확인한다.

const PlanetDataScript = preload("res://scripts/planet_data.gd")
const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")
const ResourceNodeScript = preload("res://scripts/resource_node.gd")

var _failures: Array[String] = []
var _gs: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node("GameState")
	_gs.auto_change_scenes = false
	_test_catalog()
	_test_surface_radius()
	_test_biomes_and_heights()
	_test_determinism()
	_test_nodes()
	_test_landmarks()
	_test_rare_landmark_distance()
	_test_resource_node_binding()
	_test_rare_recipes()
	if _failures.is_empty():
		print("R9 planet variety tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _make_planet(kind: int, seed_value: int, radius: float, distance: float) -> PlanetData:
	var planet := PlanetDataScript.new({
		"id": "probe_%d_%d" % [kind, seed_value],
		"name": "탐사 행성",
		"kind": kind,
		"seed": seed_value,
		"radius": radius,
		"pos": Vector2(distance, 0.0),
		"landable": true,
	})
	# R10: 표면 데이터는 첫 접근(착륙·근접 관측) 시점에 만들어진다.
	planet.ensure_surface()
	return planet


func _signature(data: PlanetData) -> String:
	var parts: Array = [str(data.height_samples), str(data.node_angles), str(data.node_resource_ids)]
	for biome in data.biomes:
		parts.append("%s:%.5f:%.5f" % [String(biome["id"]), float(biome["start"]), float(biome["span"])])
	for landmark in data.landmarks:
		parts.append("%s:%.5f:%.5f" % [String(landmark["kind"]), float(landmark["angle"]), float(landmark["size"])])
	return "|".join(parts)


func _test_catalog() -> void:
	_check(ResourceCatalogScript.IDS.size() == 7, "자원은 7종이다")
	_check(ResourceCatalogScript.RARE_IDS.size() == 3, "희귀 자원은 3종이다")
	for kind in PlanetDataScript.KIND_DEFS:
		var resource_id := ResourceCatalogScript.for_planet_kind(int(kind))
		_check(ResourceCatalogScript.IDS.has(resource_id), "행성 종류 %d의 자원이 카탈로그에 있다" % int(kind))
		_check(not ResourceCatalogScript.display_name(resource_id).is_empty(), "자원 이름이 있다")
	var purple_free := true
	for resource_id in ResourceCatalogScript.RARE_IDS:
		var color: Color = ResourceCatalogScript.color(resource_id)
		var hue := color.h
		if hue > 0.70 and hue < 0.86:
			purple_free = false
	_check(purple_free, "희귀 자원 색은 보라(미지 물질 예약색)를 피한다")


func _test_surface_radius() -> void:
	_check(absf(PlanetDataScript.derive_surface_radius(58.0) - PlanetDataScript.SURFACE_RADIUS_MIN) < 0.01, "가장 작은 행성의 표면 반지름")
	_check(absf(PlanetDataScript.derive_surface_radius(112.0) - PlanetDataScript.SURFACE_RADIUS_MAX) < 0.01, "가장 큰 행성의 표면 반지름")
	var previous := -1.0
	for step in 12:
		var space_radius := 58.0 + float(step) * 4.5
		var surface_radius := PlanetDataScript.derive_surface_radius(space_radius)
		_check(surface_radius > previous, "표면 반지름은 우주 반지름에 대해 단조 증가한다")
		previous = surface_radius
	var small_lap: float = TAU * PlanetDataScript.derive_surface_radius(58.0) / Tuning.WALK_SPEED
	var large_lap: float = TAU * PlanetDataScript.derive_surface_radius(112.0) / Tuning.WALK_SPEED
	_check(small_lap > 55.0 and large_lap < 140.0, "한 바퀴는 55~140초 범위다 (%.1f~%.1f)" % [small_lap, large_lap])
	_check(large_lap > small_lap * 1.8, "큰 행성은 작은 행성보다 확실히 넓다")


func _test_biomes_and_heights() -> void:
	for kind in PlanetDataScript.KIND_DEFS:
		var allowed: Array = Biome.biome_ids_for_kind(int(kind))
		for seed_value in [3, 11, 4242]:
			var data := _make_planet(int(kind), seed_value, 76.0, 2400.0)
			_check(data.biomes.size() >= 2 and data.biomes.size() <= 4, "바이옴 개수 %d" % data.biomes.size())
			var total := 0.0
			for biome in data.biomes:
				total += float(biome["span"])
				_check(allowed.has(String(biome["id"])), "행성 종류에 맞는 바이옴 %s" % String(biome["id"]))
				_check(float(biome["span"]) > 0.0, "바이옴 구간은 양수다")
			_check(absf(total - TAU) < 0.001, "바이옴 구간이 원주를 정확히 덮는다 (%.4f)" % total)
			var max_step := 0.0
			for i in Tuning.SAMPLE_COUNT:
				var next: int = (i + 1) % Tuning.SAMPLE_COUNT
				max_step = maxf(max_step, absf(data.height_samples[next] - data.height_samples[i]))
			_check(max_step <= Tuning.MAX_HEIGHT_SAMPLE_DELTA + 0.0005, "경사 상한을 넘지 않는다 (%.4f)" % max_step)
			for biome in data.biomes:
				var boundary := float(biome["start"])
				var before := data.height_at(boundary - 0.05)
				var after := data.height_at(boundary + 0.05)
				_check(absf(after - before) < Tuning.HEIGHT_AMPLITUDE * 0.35, "바이옴 경계 높이가 연속이다 (%.2f)" % absf(after - before))
				var color_before := data.surface_color_at(boundary - 0.05)
				var color_after := data.surface_color_at(boundary + 0.05)
				var difference := absf(color_before.r - color_after.r) + absf(color_before.g - color_after.g) + absf(color_before.b - color_after.b)
				_check(difference < 0.6, "바이옴 경계 색이 급변하지 않는다 (%.3f)" % difference)


func _test_determinism() -> void:
	for kind in [0, 2, 4]:
		var first := _make_planet(int(kind), 909, 92.0, 12000.0)
		var second := _make_planet(int(kind), 909, 92.0, 12000.0)
		_check(_signature(first) == _signature(second), "같은 시드·같은 행성은 같은 표면을 만든다 (종류 %d)" % int(kind))


func _test_nodes() -> void:
	for kind in PlanetDataScript.KIND_DEFS:
		var data := _make_planet(int(kind), 77, 100.0, 8000.0)
		_check(data.node_count == data.node_angles.size(), "노드 수와 각도 수가 같다")
		_check(data.node_count >= PlanetDataScript.NODE_COUNT_MIN and data.node_count <= PlanetDataScript.NODE_COUNT_MAX, "노드 수 6~18 (%d)" % data.node_count)
		var sorted: Array = data.node_angles.duplicate()
		sorted.sort()
		for i in sorted.size():
			var gap := fposmod(float(sorted[(i + 1) % sorted.size()]) - float(sorted[i]), TAU)
			_check(gap + 0.0001 >= data.node_min_gap(sorted.size()), "노드 최소 간격")
		for i in data.node_count:
			var resource_id := String(data.node_resource_ids[i])
			_check(ResourceCatalogScript.IDS.has(resource_id), "노드 자원이 카탈로그에 있다 (%s)" % resource_id)
			_check(resource_id == data.resource_at_angle(float(data.node_angles[i])), "노드 자원은 그 각도의 바이옴 자원이다")
		_check(data.node_count >= 6 and data.node_count <= 18, "큰 행성일수록 노드가 많다")


func _test_landmarks() -> void:
	for kind in PlanetDataScript.KIND_DEFS:
		var data := _make_planet(int(kind), 55, 88.0, 5200.0)
		_check(data.landmarks.size() >= PlanetDataScript.LANDMARK_COUNT_MIN and data.landmarks.size() <= PlanetDataScript.LANDMARK_COUNT_MAX, "랜드마크 6~10 (%d)" % data.landmarks.size())
		var sorted: Array = []
		for landmark in data.landmarks:
			var landmark_kind := String(landmark["kind"])
			_check(Biome.landmark_kind(landmark_kind) or Biome.is_rare_landmark(landmark_kind), "랜드마크 종류는 정의된 것만 쓴다 (%s)" % landmark_kind)
			var angle := float(landmark["angle"])
			_check(angle >= 0.0 and angle < TAU, "랜드마크 각도 범위")
			sorted.append(angle)
		sorted.sort()
		for i in sorted.size():
			var gap := fposmod(float(sorted[(i + 1) % sorted.size()]) - float(sorted[i]), TAU)
			_check(gap > 0.05, "랜드마크가 겹치지 않는다 (%.3f)" % gap)


func _test_rare_landmark_distance() -> void:
	var near_count := _count_rare_landmarks(2, 500.0)
	var far_count := _count_rare_landmarks(2, Tuning.UNIVERSE_EDGE_DISTANCE - 20000.0)
	_check(far_count > near_count, "먼 행성일수록 희귀 랜드마크가 많다 (근 %d / 원 %d)" % [near_count, far_count])


func _count_rare_landmarks(kind: int, distance: float) -> int:
	var total := 0
	for seed_value in range(1, 41):
		var data := _make_planet(kind, seed_value, 90.0, distance)
		for landmark in data.landmarks:
			if Biome.is_rare_landmark(String(landmark["kind"])):
				total += 1
	return total


func _test_resource_node_binding() -> void:
	_gs.reset_progress()
	var planet_data: PlanetData = _gs.planets[0]
	var angle := float(planet_data.node_angles[0])
	var node := ResourceNodeScript.new()
	node.setup(planet_data, 0, angle, {"remaining": 3})
	_check(node.resource_id == String(planet_data.node_resource_ids[0]), "노드는 자기 바이옴 자원을 쓴다")
	_check(node.resource_display_name == ResourceCatalogScript.display_name(node.resource_id), "노드 이름이 카탈로그와 같다")
	var expected: Vector2 = Vector2.from_angle(angle) * (planet_data.surface_radius + planet_data.height_at(angle))
	_check(node.position.distance_to(expected) < 0.01, "노드는 행성 표면 반지름 위에 놓인다")
	node.free()


func _test_rare_recipes() -> void:
	_gs.reset_progress()
	_gs.hull = 40.0
	_gs.gain_resource("silicate", 1)
	var index := Knowledge.index_of("silicate_seal")
	_check(index >= 0, "규화물 실런트 레시피가 있다")
	_check(_gs.crafting_unavailable_reason(index) == "지식 부족", "희귀 자원 레시피도 지식이 필요하다")
	_gs.knowledge.add_fragment_for("silicate_seal", "probe:1")
	_gs.knowledge.add_fragment_for("silicate_seal", "probe:2")
	_check(_gs.crafting_unavailable_reason(index) == "", "조각 2개로 해금된다")
	var result: Dictionary = _gs.craft_recipe(index)
	_check(bool(result["success"]), "규화물로 선체를 보수할 수 있다")
	_check(absf(_gs.hull - 56.0) < 0.001, "규화물 실런트는 선체를 16 회복한다 (%.2f)" % _gs.hull)
	_check(_gs.get_resource_count("silicate") == 0, "재료를 소모한다")
	_gs.reset_progress()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
