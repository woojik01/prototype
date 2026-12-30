extends SceneTree

## R11 렌더 프레임 측정.
##
## 헤드리스(`--headless`)에는 렌더 파이프라인이 없어 프레임을 잴 수 없다.
## 그래서 이 러너는 **실제 렌더러가 있는 실행**(창 또는 Xvfb + 소프트웨어 GL)에서만
## 측정하고, 헤드리스에서는 측정 불가를 명시하고 조용히 끝난다.
##
## 측정 방식: 우주 씬을 실제로 띄운 뒤
##   1) 예열 → 공전 ON 5초 프레임 수
##   2) 예열 → 공전 OFF 5초 프레임 수
## 를 비교한다. FPS는 Engine.get_frames_per_second()가 아니라
## "프레임 수 / 실제 경과 시간"으로 계산한다(소프트웨어 렌더러에서도 왜곡이 적다).
##
## 실행 예:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --script res://tests/fps_runner.gd

const SPACE_SCENE := "res://scenes/space_scene.tscn"
const WARMUP_SECONDS := 2.0
const SAMPLE_SECONDS := 5.0
const SEED := 424242

var _gs: Node = null
var _scene: Node = null
var _phase := 0
var _phase_elapsed := 0.0
var _phase_frames := 0
var _result: Dictionary = {}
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
	print("R11 render perf: driver=%s renderer=%s size=%s" % [DisplayServer.get_name(), RenderingServer.get_video_adapter_name(), str(root.size)])


func _process(delta: float) -> bool:
	if not _started:
		return false
	_phase_elapsed += delta
	_phase_frames += 1
	match _phase:
		0:
			if _phase_elapsed >= WARMUP_SECONDS:
				_phase = 1
				_phase_elapsed = 0.0
				_phase_frames = 0
		1:
			if _phase_elapsed >= SAMPLE_SECONDS:
				_record("orbit_on")
				_phase = 2
				_phase_elapsed = 0.0
				_phase_frames = 0
				_gs.orbit_rate = 0.0
		2:
			if _phase_elapsed >= WARMUP_SECONDS:
				_phase = 3
				_phase_elapsed = 0.0
				_phase_frames = 0
		3:
			if _phase_elapsed >= SAMPLE_SECONDS:
				_record("orbit_off")
				_finish()
				return true
	return false


func _record(label: String) -> void:
	var elapsed := maxf(_phase_elapsed, 0.0001)
	_result[label] = {
		"frames": _phase_frames,
		"seconds": elapsed,
		"fps": float(_phase_frames) / elapsed,
	}


func _finish() -> void:
	var bodies: int = _gs.bodies.size()
	var on_fps: float = float(_result.get("orbit_on", {}).get("fps", 0.0))
	var off_fps: float = float(_result.get("orbit_off", {}).get("fps", 0.0))
	var drop := 0.0
	if off_fps > 0.0:
		drop = (off_fps - on_fps) / off_fps * 100.0
	print("R11 render perf: bodies=%d active_cells=%d" % [bodies, _gs.procedural.active_cell_count()])
	print("R11 render perf: orbit_on=%.1ffps frames=%d" % [on_fps, int(_result.get("orbit_on", {}).get("frames", 0))])
	print("R11 render perf: orbit_off=%.1ffps frames=%d" % [off_fps, int(_result.get("orbit_off", {}).get("frames", 0))])
	print("R11 render perf: orbit_cost=%.1f%% (양수면 공전이 더 느림)" % drop)
	if on_fps <= 0.0 or off_fps <= 0.0:
		print("R11 render perf: FAIL (프레임을 세지 못했습니다)")
		quit(1)
		return
	print("R11 render perf PASSED")
	quit(0)
