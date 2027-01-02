extends SceneTree

## R14 표면 렌더 확인.
##
## "테스트 통과"와 별개로, 실제로 화면에 무엇이 그려지는지 확인한다.
## 행성 종류를 바꿔 가며 표면 장면을 띄우고, 화면 아래쪽(지면) 영역의
## 평균색·색 가짓수·명암 폭을 잰다. 이 값이 행성마다 달라야
## "색만 바꾼 것이 아니라 다른 풍경"이라고 말할 수 있다.
##
## 헤드리스에는 렌더 파이프라인이 없으므로, 그때는 측정 불가를 알리고 끝난다.
##
## 실행 예:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --script res://tests/r14_render_check_runner.gd --rendering-driver opengl3

const SEED := 2027
## 얼음 · 수정 · 사막 · 화산. 표면 인상이 가장 크게 갈리는 종류들.
const KINDS := [0, 3, 6, 4]
const WARMUP_FRAMES := 10
## 지면 영역(화면 아래쪽)에서 볼 최소 색 가짓수.
const MIN_COLORS := 24
## 명암 폭(지형 높낮이 + 조명) 최소치.
const MIN_CONTRAST := 0.12

var _failures: Array[String] = []


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("R14 render check: SKIP (headless display driver, no render pipeline)")
		quit(0)
		return
	call_deferred("_run")


func _run() -> void:
	var gs = root.get_node("GameState")
	gs.auto_change_scenes = false
	gs.generate_procedural_universe(SEED)
	print("R14 render check: driver=%s renderer=%s size=%s" % [
		DisplayServer.get_name(), RenderingServer.get_video_adapter_name(), str(root.size),
	])
	var results: Array = []
	for kind in KINDS:
		var index := -1
		for i in gs.landable_bodies.size():
			var body = gs.landable_bodies[i]
			if body.landable and int(body.kind) == kind:
				index = i
				break
		if index < 0:
			print("R14 render check: 행성 종류 %d 없음 · 건너뜀" % kind)
			continue
		gs.current_planet = index
		gs.handoff_angle = 0.0
		gs.handoff_ship_angle = 0.0
		gs.restore_pending = false
		var scene = load("res://scenes/planet_scene.tscn").instantiate()
		root.add_child(scene)
		await process_frame
		scene._finish_landing()
		for i in WARMUP_FRAMES:
			await process_frame
		await RenderingServer.frame_post_draw
		var image: Image = root.get_texture().get_image()
		if image == null or image.get_width() < 320:
			print("R14 render check: SKIP (no framebuffer)")
			scene.queue_free()
			await process_frame
			quit(0)
			return
		var stats := _measure(image)
		results.append({"kind": kind, "stats": stats})
		print("R14 render kind=%d mean=(%.3f,%.3f,%.3f) colors=%d contrast=%.3f samples=%d" % [
			kind, float(stats["r"]), float(stats["g"]), float(stats["b"]),
			int(stats["colors"]), float(stats["contrast"]), int(stats["samples"]),
		])
		if int(stats["colors"]) < MIN_COLORS:
			_failures.append("행성 종류 %d의 지면 색 가짓수가 너무 적다 (%d)" % [kind, int(stats["colors"])])
		if float(stats["contrast"]) < MIN_CONTRAST:
			_failures.append("행성 종류 %d의 지면 명암 폭이 너무 좁다 (%.3f)" % [kind, float(stats["contrast"])])
		scene.queue_free()
		await process_frame
	if results.size() >= 2:
		for a in range(results.size()):
			for b in range(a + 1, results.size()):
				var distance := _distance(results[a]["stats"], results[b]["stats"])
				print("R14 render pair %d-%d color distance=%.3f" % [
					int(results[a]["kind"]), int(results[b]["kind"]), distance,
				])
				if distance < 0.02:
					_failures.append("행성 종류 %d와 %d의 화면이 거의 같다 (%.3f)" % [
						int(results[a]["kind"]), int(results[b]["kind"]), distance,
					])
	if _failures.is_empty():
		print("R14 render check tests passed")
		quit(0)
	else:
		for failure in _failures:
			push_error(failure)
		quit(1)


## 지면 영역(화면 아래 55% ~ 90%)만 본다. 하늘·HUD는 제외한다.
func _measure(image: Image) -> Dictionary:
	var width := image.get_width()
	var height := image.get_height()
	var total := Vector3.ZERO
	var samples := 0
	var colors: Dictionary = {}
	var min_luma := 2.0
	var max_luma := -1.0
	var step := maxi(2, int(width / 320.0))
	for y in range(int(height * 0.55), int(height * 0.90), step):
		for x in range(0, width, step):
			var color := image.get_pixel(x, y)
			total += Vector3(color.r, color.g, color.b)
			samples += 1
			var luma := color.get_luminance()
			min_luma = minf(min_luma, luma)
			max_luma = maxf(max_luma, luma)
			colors["%d_%d_%d" % [int(color.r * 23.0), int(color.g * 23.0), int(color.b * 23.0)]] = true
	var count := float(maxi(samples, 1))
	return {
		"r": total.x / count,
		"g": total.y / count,
		"b": total.z / count,
		"colors": colors.size(),
		"contrast": maxf(max_luma - min_luma, 0.0),
		"samples": samples,
	}


func _distance(a: Dictionary, b: Dictionary) -> float:
	var dr := float(a["r"]) - float(b["r"])
	var dg := float(a["g"]) - float(b["g"])
	var db := float(a["b"]) - float(b["b"])
	return sqrt(dr * dr + dg * dg + db * db)
