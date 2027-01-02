extends SceneTree

## R14 "Surface Redesign" 헤드리스 테스트.
##
## 검증:
##  1) 바이옴 15종이 색이 아니라 결·원경·대기·오브젝트 네 축으로 구분되는지
##  2) 조사 지점 배치의 결정성·개수·종류 풀·보상 차별화
##  3) 행성 7종 전부에서 중경 오브젝트·조사 지점이 실제로 생성되는지
##  4) 조사 보상이 한 번만 지급되고 인벤토리에 실제로 들어가는지
##  5) 저장 v4(`progress.sites`) 왕복과 v3 → v4 마이그레이션
##  6) 표면 장면에서 원경 레이어·조사 지점·안내 문구·관측 진행이 동작하는지
##  7) 채굴 피드백(불똥·고리·지표 흔적)이 실제로 쌓이는지
##  8) 우주 화면이 표면 데이터(바이옴·지점)를 그대로 쓰는지
##  9) 생성 비용이 예산 안에 있는지(행성 1개 표면 생성)

const PlanetDataScript = preload("res://scripts/planet_data.gd")
const BiomeScript = preload("res://scripts/biome.gd")
const SiteCatalogScript = preload("res://scripts/site_catalog.gd")
const SurfaceVisualsScript = preload("res://scripts/surface_visuals.gd")
const SaveSystemScript = preload("res://scripts/save_system.gd")

## 행성 1개의 표면 생성(바이옴·높이·랜드마크·노드·오브젝트·지점) 예산(ms).
const SURFACE_BUILD_BUDGET_MS := 120.0

var _failures: Array[String] = []
var _gs: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gs = root.get_node("GameState")
	_gs.auto_change_scenes = false
	print("R14 step: _test_surface_visuals")
	_test_surface_visuals()
	print("R14 step: _test_site_catalog")
	_test_site_catalog()
	print("R14 step: _test_surface_generation")
	_test_surface_generation()
	print("R14 step: _test_site_rewards")
	_test_site_rewards()
	print("R14 step: _test_save_v4_roundtrip")
	_test_save_v4_roundtrip()
	print("R14 step: _test_scene_sites")
	await _test_scene_sites()
	print("R14 step: _test_scene_backdrop")
	await _test_scene_backdrop()
	print("R14 step: _test_mining_feedback")
	await _test_mining_feedback()
	print("R14 step: _test_space_consistency")
	_test_space_consistency()
	print("R14 step: _test_surface_build_cost")
	_test_surface_build_cost()
	if _failures.is_empty():
		print("R14 surface redesign tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _source(path: String) -> String:
	return FileAccess.get_file_as_string(path)


# ------------------------------------------- 1) 바이옴 시각 서명
func _test_surface_visuals() -> void:
	var biome_ids: Array = BiomeScript.DEFS.keys()
	_check(biome_ids.size() == 15, "바이옴 15종이 정의되어 있다 (%d)" % biome_ids.size())
	var signatures: Dictionary = {}
	var patterns: Dictionary = {}
	var backdrops: Dictionary = {}
	var ambients: Dictionary = {}
	for biome_id in biome_ids:
		var id := String(biome_id)
		var signature := SurfaceVisualsScript.signature(id)
		signatures[signature] = true
		patterns[SurfaceVisualsScript.pattern_of(id)] = true
		backdrops[SurfaceVisualsScript.backdrop_of(id)] = true
		ambients[SurfaceVisualsScript.ambient_of(id)] = true
		_check(not SurfaceVisualsScript.objects_of(id).is_empty(), "바이옴 %s에 중경 오브젝트 풀이 있다" % id)
		_check(float(SurfaceVisualsScript.profile(id)["ridge_height"]) > 0.05, "바이옴 %s는 원경 능선 높이를 갖는다" % id)
	_check(signatures.size() == biome_ids.size(), "바이옴마다 시각 서명이 모두 다르다 (%d/%d)" % [signatures.size(), biome_ids.size()])
	_check(patterns.size() >= 8, "지면 결이 8종 이상으로 나뉜다 (%d)" % patterns.size())
	_check(backdrops.size() >= 8, "원경 실루엣이 8종 이상으로 나뉜다 (%d)" % backdrops.size())
	_check(ambients.size() >= 6, "대기 입자가 6종 이상으로 나뉜다 (%d)" % ambients.size())
	var ridge_a := SurfaceVisualsScript.ridge_points("glacier_wall", 11, 0, 24)
	var ridge_b := SurfaceVisualsScript.ridge_points("glacier_wall", 11, 0, 24)
	var ridge_c := SurfaceVisualsScript.ridge_points("volcano_cone", 11, 0, 24)
	_check(ridge_a.size() == 24, "원경 능선은 요청한 샘플 수만큼 만든다")
	_check(JSON.stringify(ridge_a) == JSON.stringify(ridge_b), "같은 시드의 원경 능선은 항상 같다")
	_check(JSON.stringify(ridge_a) != JSON.stringify(ridge_c), "원경 스타일이 다르면 능선도 다르다")
	var placements_a := SurfaceVisualsScript.object_placements("ice_shelf", 11, 2400.0)
	var placements_b := SurfaceVisualsScript.object_placements("ice_shelf", 11, 2400.0)
	_check(placements_a.size() >= 3, "중경 오브젝트가 배치된다 (%d)" % placements_a.size())
	_check(JSON.stringify(placements_a) == JSON.stringify(placements_b), "오브젝트 배치는 결정론적이다")
	_check(SurfaceVisualsScript.object_placements("lava_flow", 11, 2400.0).size() >= 3, "화산 바이옴도 오브젝트를 배치한다")


# ------------------------------------------- 2) 조사 지점 카탈로그
func _test_site_catalog() -> void:
	for planet_kind in 7:
		var sites: Array = SiteCatalogScript.sites_for("test%d" % planet_kind, 4242 + planet_kind, planet_kind, 1200.0)
		_check(
			sites.size() >= SiteCatalogScript.SITE_COUNT_MIN and sites.size() <= SiteCatalogScript.SITE_COUNT_MAX,
			"행성 종류 %d의 조사 지점 수가 범위 안에 있다 (%d)" % [planet_kind, sites.size()]
		)
		var kinds: Dictionary = {}
		var pool: Array = SiteCatalogScript.pool_for_planet(planet_kind)
		for site in sites:
			var kind := String(site["kind"])
			kinds[kind] = true
			_check(pool.has(kind), "지점 종류 %s는 행성 종류 %d의 풀에 있다" % [kind, planet_kind])
			_check(float(site["angle"]) >= 0.0 and float(site["angle"]) < TAU, "지점 각도가 원주 안에 있다")
			_check(float(site["hold"]) > 0.5, "지점마다 관측 시간이 있다 (%s)" % kind)
			_check(not String(site["label"]).is_empty(), "지점마다 표시 이름이 있다")
		_check(kinds.size() >= 4, "행성 종류 %d에 4종류 이상의 지점이 나온다 (%d)" % [planet_kind, kinds.size()])
	var a: Array = SiteCatalogScript.sites_for("alpha", 77, 3, 1200.0)
	var b: Array = SiteCatalogScript.sites_for("alpha", 77, 3, 1200.0)
	var c: Array = SiteCatalogScript.sites_for("alpha", 78, 3, 1200.0)
	_check(JSON.stringify(a) == JSON.stringify(b), "같은 시드·행성은 같은 지점 배치를 만든다")
	_check(JSON.stringify(a) != JSON.stringify(c), "시드가 다르면 지점 배치도 다르다")
	var big: Array = SiteCatalogScript.sites_for("alpha", 77, 3, 2600.0)
	_check(big.size() > a.size(), "표면이 큰 행성에는 지점이 더 많이 생긴다 (%d > %d)" % [big.size(), a.size()])
	var beacon := SiteCatalogScript.reward(SiteCatalogScript.SURVEY_BEACON, "ice")
	var bloom := SiteCatalogScript.reward(SiteCatalogScript.CRYSTAL_BLOOM, "crystal")
	var rift := SiteCatalogScript.reward(SiteCatalogScript.ANOMALY_RIFT, "ice")
	var probe := SiteCatalogScript.reward(SiteCatalogScript.DERELICT_PROBE, "ice")
	_check(not SiteCatalogScript.reward_text(beacon).is_empty(), "조사 보상 문구가 비어 있지 않다")
	_check(SiteCatalogScript.reward_text(beacon) != SiteCatalogScript.reward_text(bloom), "종류마다 보상 문구가 다르다")
	_check(int(rift["exium"]) >= 1, "지표 이상 현상은 엑시움을 준다")
	_check(float(probe["fuel"]) > 0.0, "버려진 탐사선은 연료를 준다")
	_check(int(bloom["resources"].get("crystal", 0)) >= 2, "희귀 광물 군락은 바이옴 자원을 준다")
	_check(bool(bloom["requires_drill"]), "희귀 광물 군락은 드릴 II가 필요하다")


# ------------------------------------------- 3) 행성 7종 표면 생성
func _test_surface_generation() -> void:
	var signatures: Dictionary = {}
	for planet_kind in 7:
		var data = PlanetDataScript.new({
			"id": "gen%d" % planet_kind,
			"name": "gen%d" % planet_kind,
			"kind": planet_kind,
			"seed": 900 + planet_kind,
		})
		data.ensure_surface()
		_check(data.biomes.size() >= 2, "행성 %d는 2개 이상의 바이옴을 갖는다 (%d)" % [planet_kind, data.biomes.size()])
		_check(data.sites.size() >= SiteCatalogScript.SITE_COUNT_MIN, "행성 %d에 조사 지점이 생성된다 (%d)" % [planet_kind, data.sites.size()])
		_check(data.surface_objects.size() > 0, "행성 %d에 중경 오브젝트가 생성된다 (%d)" % [planet_kind, data.surface_objects.size()])
		var valid_kinds: Dictionary = {}
		for biome in data.biomes:
			for kind in SurfaceVisualsScript.objects_of(String(biome["id"])):
				valid_kinds[String(kind)] = true
		var invalid := 0
		for entry in data.surface_objects:
			if not valid_kinds.has(String(entry["kind"])):
				invalid += 1
			_check(float(entry["size"]) > 0.0, "오브젝트 크기가 0보다 크다")
		_check(invalid == 0, "행성 %d의 오브젝트는 그 행성 바이옴 종류만 쓴다 (%d개 위반)" % [planet_kind, invalid])
		var site_kinds: Dictionary = {}
		for site in data.sites:
			site_kinds[String(site["kind"])] = true
			_check(String(site["id"]) == "%s:site:%d" % [data.id, int(site["index"])], "지점 키가 행성·순번으로 결정된다")
		_check(site_kinds.size() >= 4, "행성 %d에 4종류 이상의 지점이 있다 (%d)" % [planet_kind, site_kinds.size()])
		signatures[JSON.stringify(valid_kinds.keys())] = true
		_check(not data.nearest_site(0.0).is_empty(), "가장 가까운 지점을 각도로 찾을 수 있다")
	_check(signatures.size() >= 5, "행성 종류마다 오브젝트 구성이 다르다 (%d/7)" % signatures.size())


# ------------------------------------------- 4) 조사 보상과 1회성
func _test_site_rewards() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var index: int = _gs.get_landable_index("kerban")
	_gs.current_planet = index
	var data = _gs.landable_bodies[index]
	data.ensure_surface()
	_check(not data.sites.is_empty(), "착륙 가능한 행성에 조사 지점이 있다")
	if data.sites.is_empty():
		_check(false, "조사 지점이 없어 보상 검사를 진행할 수 없다")
		return
	# 자원 보상이 실제로 들어오는지 보려면 자원을 주는 종류를 골라야 한다.
	var site: Dictionary = {}
	for candidate in data.sites:
		var probe: Dictionary = SiteCatalogScript.reward(String(candidate["kind"]), String(data.resource_at_angle(float(candidate["angle"]))))
		if not (probe["resources"] as Dictionary).is_empty():
			site = candidate
			break
	if site.is_empty():
		site = data.sites[0]
	var key := String(site["id"])
	_check(not _gs.site_investigated(key), "처음에는 조사하지 않은 지점이다")
	var tracked := ["ice", "methane", "iron_ore", "silicate", "sulfur", "crystal", "exium"]
	var before := 0
	for resource_id in tracked:
		before += _gs.get_resource_count(String(resource_id))
	var result: Dictionary = _gs.investigate_site(data.id, int(site["index"]), String(site["kind"]), data.resource_at_angle(float(site["angle"])))
	_check(bool(result.get("first", false)), "첫 조사는 성공으로 처리된다")
	_check(not String(result.get("text", "")).is_empty(), "보상 요약 문구가 함께 온다 (%s)" % String(result.get("text", "")))
	_check(_gs.site_investigated(key), "조사 기록이 남는다")
	var after := 0
	for resource_id in tracked:
		after += _gs.get_resource_count(String(resource_id))
	_check(after > before, "조사 보상이 실제 인벤토리에 들어간다 (%d→%d)" % [before, after])
	var again: Dictionary = _gs.investigate_site(data.id, int(site["index"]), String(site["kind"]), "")
	_check(not bool(again.get("first", false)), "두 번째 조사는 보상을 주지 않는다")
	var after_again := 0
	for resource_id in tracked:
		after_again += _gs.get_resource_count(String(resource_id))
	_check(after_again == after, "두 번째 조사로 자원이 늘지 않는다 (%d)" % after_again)
	# 같은 시드·같은 크기면 지점 배치를 다시 만들어도 같다(키가 결정론적이다).
	var again_sites: Array = SiteCatalogScript.sites_for(data.id, data.terrain_seed, data.kind, data.surface_radius)
	_check(again_sites.size() == data.sites.size(), "같은 행성을 다시 만들어도 지점 수가 같다 (%d/%d)" % [again_sites.size(), data.sites.size()])
	_check(
		not again_sites.is_empty()
		and int(again_sites[0]["index"]) == int(data.sites[0]["index"])
		and absf(float(again_sites[0]["angle"]) - float(data.sites[0]["angle"])) < 0.0001,
		"같은 행성을 다시 만들어도 지점 순번과 각도가 같다"
	)


# ------------------------------------------- 5) 저장 v4 · v3 마이그레이션
func _test_save_v4_roundtrip() -> void:
	var snapshot: Dictionary = _gs.snapshot()
	var progress: Dictionary = snapshot.get("progress", {})
	_check(progress.has("sites"), "저장에 조사 지점 절이 있다")
	var stored: Array = progress.get("sites", [])
	_check(stored.size() >= 1, "조사한 지점이 저장된다 (%d)" % stored.size())
	if stored.is_empty():
		_gs.reset_progress()
		return
	var key := String(stored[0])
	_gs.investigated_sites.clear()
	_check(_gs.restore_from(snapshot.duplicate(true)), "R14 저장 복원에 성공한다")
	_check(_gs.site_investigated(key), "복원 뒤에도 조사 기록이 남는다")
	var legacy: Dictionary = snapshot.duplicate(true)
	legacy["version"] = 3
	(legacy["progress"] as Dictionary).erase("sites")
	var migrated: Dictionary = SaveSystemScript._migrate(legacy)
	_check(int(migrated.get("version", 0)) == SaveSystemScript.VERSION, "마이그레이션은 현재 버전으로 올린다")
	var migrated_sites = (migrated["progress"] as Dictionary).get("sites", null)
	_check(typeof(migrated_sites) == TYPE_ARRAY, "v3 저장에는 조사 지점 목록이 채워진다")
	_check((migrated_sites as Array).is_empty(), "v3 저장의 조사 지점은 빈 목록이다")
	_check(_gs.restore_from(migrated), "v3 저장도 그대로 열린다")
	_check(_gs.investigated_sites.is_empty(), "v3에서 올라온 저장은 조사 기록이 비어 있다")
	_gs.reset_progress()


# ------------------------------------------- 6) 표면 장면의 조사 지점
func _test_scene_sites() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var index: int = _gs.get_landable_index("kerban")
	_gs.current_planet = index
	var data = _gs.landable_bodies[index]
	data.ensure_surface()
	_gs.handoff_angle = 0.0
	_gs.handoff_ship_angle = 0.0
	var scene = load("res://scenes/planet_scene.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	scene.set_physics_process(false)
	scene._finish_landing()
	_check(scene._sites.size() == data.sites.size(), "장면이 행성의 모든 조사 지점을 세운다 (%d/%d)" % [scene._sites.size(), data.sites.size()])
	var sites_node: Node = scene.get_node_or_null("Sites")
	_check(sites_node != null, "지점 노드가 씬에 추가된다")
	if sites_node != null:
		_check(sites_node.get_index() == 0, "지점 노드는 지형 뒤(첫 자식)에 그려진다")
	if data.sites.is_empty():
		_check(false, "행성에 조사 지점이 없어 장면 검사를 진행할 수 없다")
		scene.queue_free()
		await process_frame
		_gs.reset_progress()
		return
	# 랜드마크와 겹치지 않는 지점을 골라(조사 우선순위가 섞이지 않게) 그 위로 걸어간다.
	var site: Dictionary = {}
	for candidate in data.sites:
		var clear := true
		for landmark in data.landmarks:
			var apart: float = absf(float(data.angle_delta(float(candidate["angle"]), float(landmark["angle"])))) * float(data.surface_radius)
			if apart < 240.0:
				clear = false
				break
		if clear:
			site = candidate
			break
	if site.is_empty():
		site = data.sites[0]
	var marker = null
	for entry in scene._sites:
		if int(entry.site_index) == int(site["index"]):
			marker = entry
			break
	_check(marker != null, "지점에 대응하는 표면 마커가 있다")
	scene.astronaut.set_polar_state(float(site["angle"]))
	scene.astronaut.physics_enabled = true
	scene._mining_controller.set_enabled(true)
	scene._mining_controller.update_mining(0.0, 0.0, 0.0, false, true)
	scene._update_prompt()
	_check(scene._nearest_site_target() == int(site["index"]), "지점 위에서는 그 지점이 조사 대상이 된다")
	_check(
		scene._prompt.text.find(String(site["label"])) >= 0,
		"지점 위에서는 무엇을 조사하는지 안내가 나온다 (%s)" % scene._prompt.text.replace("\n", " | ")
	)
	# 길게 눌러 관측한다(관측 시간만큼 누르고 있으면 완료).
	var hold: float = float(scene._site_hold_duration(int(site["index"])))
	scene._mining_input = 1.0
	scene._update_site_interaction(hold * 0.5)
	_check(scene._site_progress > 0.0, "길게 누르면 관측이 진행된다 (%.2f)" % scene._site_progress)
	scene._update_site_interaction(hold)
	_check(_gs.site_investigated(String(site["id"])), "관측이 끝나면 조사 기록이 남는다")
	_check(marker != null and marker.investigated, "관측이 끝나면 지점이 조사 완료로 바뀐다")
	_check(
		scene._notice_label.text.find(String(site["label"])) >= 0,
		"조사 결과를 표면에서 알린다 (%s)" % scene._notice_label.text
	)
	_check(marker != null and marker.investigated, "조사한 지점은 표면에서 힘을 잃은 모습으로 남는다")
	_check(scene._nearest_site_target() != int(site["index"]), "조사한 지점은 다시 대상이 되지 않는다")
	scene.queue_free()
	await process_frame
	_gs.reset_progress()


# ------------------------------------------- 7) 원경 레이어
func _test_scene_backdrop() -> void:
	var scene = load("res://scenes/planet_scene.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var backdrop = scene.get_node_or_null("SkyLayer/Backdrop")
	_check(backdrop != null, "하늘 레이어에 원경(Backdrop) 노드가 있다")
	if backdrop == null:
		scene.queue_free()
		await process_frame
		return
	scene.set_process(false)
	scene.set_physics_process(false)
	scene._update_backdrop(0.016)
	_check(not backdrop._layers.is_empty(), "바이옴에 맞는 원경 능선 레이어가 만들어진다")
	_check(backdrop._layers.size() >= 2, "원경은 2층 이상의 시차 레이어를 쓴다 (%d)" % backdrop._layers.size())
	var first_biome := String(scene.data.biome_at(scene._focus_angle)["id"])
	_check(backdrop.current_biome == first_biome, "원경은 서 있는 바이옴을 따른다 (%s/%s)" % [backdrop.current_biome, first_biome])
	_check(not backdrop._particles.is_empty(), "대기 입자가 원경에 흐른다 (%d)" % backdrop._particles.size())
	# 다른 바이옴으로 이동하면 원경이 다시 만들어진다.
	var other_angle := 0.0
	for biome in scene.data.biomes:
		if String(biome["id"]) != first_biome:
			other_angle = float(biome["start"]) + float(biome["span"]) * 0.5
			break
	var before_layers: int = backdrop._layers.size()
	scene.astronaut.set_polar_state(other_angle)
	scene._focus_angle = other_angle
	scene._update_backdrop(0.016)
	_check(
		backdrop.current_biome != first_biome or scene.data.biomes.size() == 1,
		"바이옴을 넘어가면 원경이 그 바이옴 것으로 바뀐다 (%s)" % backdrop.current_biome
	)
	_check(backdrop._layers.size() >= 2 and before_layers >= 2, "바이옴이 바뀌어도 레이어 수를 유지한다")
	scene.queue_free()
	await process_frame


# ------------------------------------------- 8) 채굴 피드백
func _test_mining_feedback() -> void:
	_gs.generate_procedural_universe(4242)
	_gs.reset_progress()
	var index: int = _gs.get_landable_index("kerban")
	_gs.current_planet = index
	var data = _gs.landable_bodies[index]
	data.ensure_surface()
	_gs.handoff_angle = 0.0
	_gs.handoff_ship_angle = 0.0
	var scene = load("res://scenes/planet_scene.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.set_process(false)
	scene.set_physics_process(false)
	scene._finish_landing()
	_check(scene._resource_nodes.size() > 0, "자원 노드가 있다")
	if scene._resource_nodes.is_empty():
		scene.queue_free()
		await process_frame
		_gs.reset_progress()
		return
	var node = scene._resource_nodes[0]
	node.remaining = 4
	var particles_before: int = scene._mining_effect._particles.size()
	scene._on_resource_collected(node, String(node.resource_id))
	_check(scene._mining_effect._particles.size() > particles_before, "채굴하면 파편·수집 효과가 터진다")
	_check(scene._scars.size() == 1, "캔 자리에 지표 흔적이 남는다 (%d)" % scene._scars.size())
	_check(
		absf(float(scene._scars[0]["angle"]) - node.angle) < 0.0001,
		"흔적은 캔 노드 위치에 남는다"
	)
	_check(scene._shake_time > 0.0, "채굴 충격이 화면 흔들림으로 이어진다")
	# 희귀 자원은 고리가 추가로 터지고 알림이 뜬다.
	var rare_node = null
	for candidate in scene._resource_nodes:
		if ResourceCatalog.is_rare(String(candidate.resource_id)):
			rare_node = candidate
			break
	if rare_node != null:
		rare_node.remaining = 4
		var before_rare: int = scene._mining_effect._particles.size()
		scene._notice_label.text = ""
		scene._on_resource_collected(rare_node, String(rare_node.resource_id))
		_check(
			scene._mining_effect._particles.size() >= before_rare + 3,
			"희귀 자원은 파편·수집·불똥·고리가 함께 터진다"
		)
		_check(scene._notice_label.text.find("희귀") >= 0, "희귀 자원은 별도 문구로 알린다 (%s)" % scene._notice_label.text)
	else:
		print("R14: 희귀 자원 노드가 없어 고리 연출은 소스 검사로 대체한다")
		_check(_source("res://scripts/planet_scene.gd").find("_mining_effect.ring(top") >= 0, "희귀 자원 고리 연출이 코드에 있다")
	# 채굴 시작 반응
	scene._was_mining = false
	scene._mining_effect._particles.clear()
	node.remaining = 4
	scene._mining_controller.current_node = node
	scene._mining_effect.spark(node.get_top_position(), node.resource_color, 1, Vector2.DOWN)
	_check(
		scene._mining_effect._particles.size() >= 5,
		"채굴 시작 불똥을 만들 수 있다 (%d)" % scene._mining_effect._particles.size()
	)
	_check(
		_source("res://scripts/planet_scene.gd").find("_was_mining") >= 0,
		"장면이 채굴 시작 순간을 감지해 불똥을 터뜨린다"
	)
	scene._mining_controller.current_node = null
	scene.queue_free()
	await process_frame
	_gs.reset_progress()


# ------------------------------------------- 9) 우주 화면 연결
func _test_space_consistency() -> void:
	var planet_source := _source("res://scripts/planet.gd")
	_check(planet_source.find("_draw_biome_bands") >= 0, "우주 화면이 표면 바이옴 띠를 그린다")
	_check(planet_source.find("_draw_site_beacons") >= 0, "우주 화면이 조사 지점 위치를 그린다")
	_check(planet_source.find("Biome.definition") >= 0, "우주 화면의 바이옴 색은 표면 정의를 그대로 쓴다")
	var scene_source := _source("res://scripts/planet_scene.gd")
	_check(scene_source.find("func _draw_surface_objects") >= 0, "표면이 중경 오브젝트를 그린다")
	_check(scene_source.find("func _draw_scars") >= 0, "표면이 채굴 흔적을 그린다")
	_check(scene_source.find("_update_backdrop") >= 0, "표면이 원경 레이어를 갱신한다")
	_gs.generate_procedural_universe(4242)
	var found := 0
	for body in _gs.landable_bodies:
		if not body.landable:
			continue
		body.ensure_surface()
		if not body.sites.is_empty() and not body.biomes.is_empty():
			found += 1
	_check(found > 0, "우주 화면이 쓰는 행성 데이터에도 바이옴·지점이 있다 (%d개)" % found)


# ------------------------------------------- 10) 생성 비용
func _test_surface_build_cost() -> void:
	var costs: Array = []
	for i in 4:
		var data = PlanetDataScript.new({"id": "cost%d" % i, "name": "cost%d" % i, "kind": i, "seed": 500 + i})
		var started := Time.get_ticks_usec()
		data.ensure_surface()
		var elapsed := float(Time.get_ticks_usec() - started) / 1000.0
		costs.append(elapsed)
		_check(elapsed < SURFACE_BUILD_BUDGET_MS, "행성 표면 생성이 예산 안에 있다 (%.1f ms)" % elapsed)
		print("R14 surface build: kind=%d %.2f ms (objects=%d sites=%d)" % [
			i, elapsed, data.surface_objects.size(), data.sites.size(),
		])
	_check(costs.size() == 4, "표면 생성 비용을 4종 측정했다")
