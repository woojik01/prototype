class_name Telemetry
extends RefCounted

## M8 로컬 전용 계측.
##
## 기본값은 꺼짐. `--m8-telemetry`(또는 `--debug-telemetry`) 실행 인자나
## 명시적인 `GameState.set_telemetry_enabled(true)` 로만 켜진다.
## 네트워크 전송은 하지 않고 `user://` 아래 JSONL 파일에만 기록한다.
## 사용자 식별정보(이름·계정·기기 ID 등)는 수집하지 않는다.

const DEFAULT_PATH := "user://m8_telemetry.jsonl"
const TEST_PATH := "user://m8_telemetry_test.jsonl"
const FLAGS := ["--m8-telemetry", "--debug-telemetry"]

var enabled := false
var path := DEFAULT_PATH
var run_id := ""
var written_events := 0

var _file: FileAccess


static func requested_from_command_line() -> bool:
	for argument in OS.get_cmdline_args():
		if FLAGS.has(argument):
			return true
	return false


func configure(requested: bool, path_override: String = "") -> void:
	if not path_override.is_empty():
		path = path_override
	set_enabled(requested)


func set_enabled(value: bool) -> void:
	if value == enabled:
		return
	enabled = value
	if not enabled:
		close()


func begin_run(run_id_value: String) -> void:
	run_id = run_id_value
	written_events = 0
	if not enabled:
		return
	if _file != null:
		_file.close()
		_file = null
	# 이전 런의 기록을 지우지 않고 이어 쓴다(run_id로 구분).
	_file = FileAccess.open(path, FileAccess.READ_WRITE)
	if _file == null:
		_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		enabled = false
		return
	_file.seek_end()


func write(event_name: String, payload: Dictionary = {}) -> void:
	if not enabled or _file == null:
		return
	var record := payload.duplicate(true)
	record["event"] = event_name
	record["ts"] = Time.get_datetime_string_from_system(true, true)
	record["unix_ms"] = int(Time.get_unix_time_from_system() * 1000.0)
	record["run_id"] = run_id
	_file.store_line(JSON.stringify(record))
	_file.flush()
	written_events += 1


func close() -> void:
	if _file != null:
		_file.close()
		_file = null


static func read_events(path: String) -> Array:
	var events: Array = []
	if not FileAccess.file_exists(path):
		return events
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return events
	while not file.eof_reached():
		var line := file.get_line()
		if line.strip_edges().is_empty():
			continue
		var parsed = JSON.parse_string(line)
		if parsed is Dictionary:
			events.append(parsed)
	file.close()
	return events
