extends SceneTree

## 다중 시드 은하 통계 리포트 (검증 보조 도구).
## 시드별 항성계 수, 최소 쌍 거리, 워프 연결성, 종류 분포, 시작계 거리를 출력한다.

const GalaxyGeneratorScript = preload("res://scripts/galaxy_generator.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var seeds := [1, 2, 3, 7, 42, 99, 4242, 20261226, 987654, 123456789]
	var all_ok := true
	for seed_value in seeds:
		var generator := GalaxyGeneratorScript.new()
		var result: Dictionary = generator.generate(seed_value)
		if result.is_empty():
			print("seed=%d GENERATION FAILED" % seed_value)
			all_ok = false
			continue
		var systems: Array = result.systems
		var min_pair := INF
		for i in systems.size():
			for j in range(i + 1, systems.size()):
				min_pair = minf(min_pair, Vector2(systems[i].position).distance_to(Vector2(systems[j].position)))
		# 워프 연결성 (BFS, 거리 42 이하 간선)
		var visited := {0: true}
		var frontier: Array[int] = [0]
		while not frontier.is_empty():
			var current: int = frontier.pop_front()
			for index in systems.size():
				if visited.has(index):
					continue
				if Vector2(systems[current].position).distance_to(Vector2(systems[index].position)) <= GalaxyGeneratorScript.WARP_RANGE:
					visited[index] = true
					frontier.append(index)
		var type_counts := {}
		for index in range(1, systems.size()):
			var kind: String = systems[index].type
			type_counts[kind] = int(type_counts.get(kind, 0)) + 1
		var start_radius: float = Vector2(systems[0].position).length()
		var max_radius := 0.0
		for system in systems:
			max_radius = maxf(max_radius, Vector2(system.position).length())
		var connected: bool = visited.size() == systems.size()
		if systems.size() != 16 or min_pair < 20.0 or not connected or start_radius < 70.0 or start_radius > 85.0 or max_radius > 110.0:
			all_ok = false
		print("seed=%-10d systems=%d min_pair=%.1f connected=%s start_r=%.1f max_r=%.1f types=%s" % [
			seed_value, systems.size(), min_pair, str(connected), start_radius, max_radius, str(type_counts)])
	# 동일 시드 재현성
	var a := GalaxyGeneratorScript.new()
	var b := GalaxyGeneratorScript.new()
	var ra: Dictionary = a.generate(42)
	var rb: Dictionary = b.generate(42)
	var same := true
	for i in ra.systems.size():
		if Vector2(ra.systems[i].position).distance_to(Vector2(rb.systems[i].position)) > 0.0001:
			same = false
		if String(ra.systems[i].type) != String(rb.systems[i].type) or int(ra.systems[i].seed) != int(rb.systems[i].seed):
			same = false
	print("determinism seed=42 identical=%s" % str(same))
	var c := GalaxyGeneratorScript.new()
	var rc: Dictionary = c.generate(43)
	var diff := false
	for i in rc.systems.size():
		if Vector2(ra.systems[i].position).distance_to(Vector2(rc.systems[i].position)) > 0.001:
			diff = true
	print("different seed=43 layout_differs=%s" % str(diff))
	print("ALL SEEDS OK=%s" % str(all_ok and same and diff))
	quit(0)
