extends SceneTree

## R11 렌더 프레임 측정.
##
## 헤드리스(`--headless`)에는 렌더 파이프라인이 없어 프레임을 잴 수 없다.
## 그래서 이 러너는 **실제 렌더러가 있는 실행**(창 또는 Xvfb + 소프트웨어 GL)에서만
## 측정하고, 헤드리스에서는 측정 불가를 명시하고 조용히 끝난다.
##
## 측정 방식: 우주 씬을 실제로 띄운 뒤 예열하고, **ON/OFF를 번갈아 4회** 측정한다
## (ON, OFF, ON, OFF). 한 번의 5초 표본은 공유 러너에서 흔들리므로 각 조건의
## **중앙값**으로 비교한다. FPS는 Engine.get_frames_per_second()가 아니라
## "프레임 수 / 실제 경과 시간"으로 계산한다(소프트웨어 렌더러에서도 왜곡이 적다).
##
## 실행 예:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --script res://tests/fps_runner.gd

const SPACE_SCENE := "res://scenes/space_scene.tscn"
const WARMUP_SECONDS := 2.0
const SAMPLE_SECONDS := 4.0
const SEED := 424242
## ON/OFF를 번갈아 재는 순서. 각 조건 표본의 중앙값을 쓴다.
const PHASES := [1.0, 0.0, 1.0, 0.0]

var _gs: Node = null
var _scene: Node = null
var _phase := 0
var _phase_elapsed := 0.0
var _phase_frames := 0
var _result: Dictionary = {"orbit_on": [], "orbit_off": []}
var _started := false


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("R11 render perf: SKIP (headless display driver, no render pipeline)")
		quit(0)
		return
	call_deferred("_start")


func _start() -> void:
	_gs = root.get_node("GameState")
	_gs.auto_change_scenes = false
	_gs.generate_procedural_universe(SEED)
	_gs.orbit_rate = 1.0
	var packed: PackedScene = load(SPACE_SCENE)
	if packed == null:
		print("R11 render perf: FAIL (space scene missing)")
		quit(1)
		return
	_scene = packed.instantiate()
	root.add_child(_scene)
	_started = true
	_phase = 0
	_phase_elapsed = 0.0
	_phase_frames = 0
	_gs.orbit_rate = PHASES[0]
	print("R11 render perf: driver=%s renderer=%s size=%s" % [DisplayServer.get_name(), RenderingServer.get_video_adapter_name(), str(root.size)])


func _process(delta: float) -> bool:
	if not _started:
		return false
	_phase_elapsed += delta
	_phase_frames += 1
	# 단계: 0 = 예열, 그 뒤로는 PHASES 순서대로 표본을 잰다.
	var sample_index := _phase - 1
	if _phase == 0:
		if _phase_elapsed >= WARMUP_SECONDS:
			_phase = 1
			_phase_elapsed = 0.0
			_phase_frames = 0
	return false if sample_index < 0 else _advance_sample(sample_index)


func _advance_sample(sample_index: int) -> bool:
	if sample_index >= PHASES.size():
		return true
	if _phase_elapsed < SAMPLE_SECONDS:
		return false
	_record(sample_index)
	_phase += 1
	_phase_elapsed = 0.0
	_phase_frames = 0
	var next_index := _phase - 1
	if next_index < PHASES.size():
		_gs.orbit_rate = PHASES[next_index]
	else:
		_finish()
		return true
	return false


func _record(sample_index: int) -> void:
	var elapsed := maxf(_phase_elapsed, 0.0001)
	var label := "orbit_on" if PHASES[sample_index] > 0.0 else "orbit_off"
	(_result[label] as Array).append(float(_phase_frames) / elapsed)


func _median(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var sorted_values: Array = values.duplicate()
	sorted_values.sort()
	var middle := sorted_values.size() / 2
	if sorted_values.size() % 2 == 1:
		return float(sorted_values[middle])
	return (float(sorted_values[middle - 1]) + float(sorted_values[middle])) * 0.5


func _finish() -> void:
	var bodies: int = _gs.bodies.size()
	var on_samples: Array = _result.get("orbit_on", [])
	var off_samples: Array = _result.get("orbit_off", [])
	var on_fps := _median(on_samples)
	var off_fps := _median(off_samples)
	var drop := 0.0
	if off_fps > 0.0:
		drop = (off_fps - on_fps) / off_fps * 100.0
	print("R11 render perf: bodies=%d active_cells=%d" % [bodies, _gs.procedural.active_cell_count()])
	print("R11 render perf: orbit_on=%.1ffps (samples %s)" % [on_fps, str(on_samples)])
	print("R11 render perf: orbit_off=%.1ffps (samples %s)" % [off_fps, str(off_samples)])
	print("R11 render perf: orbit_cost=%.1f%% (양수면 공전이 더 느림)" % drop)
	if on_fps <= 0.0 or off_fps <= 0.0 or on_samples.size() < 2 or off_samples.size() < 2:
		print("R11 render perf: FAIL (프레임을 충분히 세지 못했습니다)")
		quit(1)
		return
	print("R11 render perf PASSED")
	quit(0)
