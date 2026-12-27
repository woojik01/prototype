extends SceneTree

## M8 계측 opt-in 확인: `--m8-telemetry` 인자를 주었을 때만 파일이 생성되는지 검증한다.
## 실행: godot --headless --path . --script res://tests/m8_telemetry_flag_runner.gd --m8-telemetry

const TelemetryScript = preload("res://scripts/telemetry.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var requested := TelemetryScript.requested_from_command_line()
	if not requested:
		failures.append("--m8-telemetry 인자를 주었는데 계측이 켜지지 않았다")
	var absolute := ProjectSettings.globalize_path(TelemetryScript.TEST_PATH)
	if FileAccess.file_exists(absolute):
		DirAccess.remove_absolute(absolute)
	var telemetry = TelemetryScript.new()
	telemetry.configure(requested, TelemetryScript.TEST_PATH)
	telemetry.begin_run("flag_run")
	telemetry.write("prologue_complete", {"world_seed": 1, "distance_from_earth": 0})
	telemetry.close()
	var events: Array = TelemetryScript.read_events(absolute)
	if events.size() != 1:
		failures.append("이벤트 1건이 기록되어야 하는데 %d건이다" % events.size())
	if events.size() == 1:
		var record: Dictionary = events[0]
		for key in ["event", "ts", "run_id", "world_seed", "distance_from_earth"]:
			if not record.has(key):
				failures.append("이벤트에 %s 필드가 없다" % key)
		if String(record.get("event", "")) != "prologue_complete":
			failures.append("이벤트 이름이 다르다: %s" % String(record.get("event", "")))
	if FileAccess.file_exists(absolute):
		DirAccess.remove_absolute(absolute)
	if failures.is_empty():
		print("M8 telemetry flag tests passed")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
