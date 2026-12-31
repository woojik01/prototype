class_name GameSettings
extends RefCounted

## R7 설정 파일. 저장 슬롯과 분리해 `user://edgeward_settings.json` 하나만 쓴다.
## 값은 세 가지뿐이고, 무엇을 켜고 끄는지는 GameState.apply_settings()가 해석한다.

const PATH := "user://edgeward_settings.json"
const VERSION := 1

const TOUCH_AUTO := "auto"
const TOUCH_ON := "on"
const TOUCH_OFF := "off"
const TOUCH_MODES := [TOUCH_AUTO, TOUCH_ON, TOUCH_OFF]


static func defaults() -> Dictionary:
	return {
		"version": VERSION,
		"assisted_mode": false,
		"touch_mode": TOUCH_AUTO,
		"autosave": true,
		# R12: 첫 플레이 안내. 기본은 켜짐이고 숙련 플레이어는 끌 수 있다.
		"nav_guide": true,
		"hints": true,
	}


## 파일 내용을 항상 쓸 수 있는 형태로 만든다. 모르는 값은 기본값으로 되돌린다.
static func normalize(data: Dictionary) -> Dictionary:
	var settings := defaults()
	settings["assisted_mode"] = bool(data.get("assisted_mode", false))
	var mode := String(data.get("touch_mode", TOUCH_AUTO))
	settings["touch_mode"] = mode if TOUCH_MODES.has(mode) else TOUCH_AUTO
	settings["autosave"] = bool(data.get("autosave", true))
	settings["nav_guide"] = bool(data.get("nav_guide", true))
	settings["hints"] = bool(data.get("hints", true))
	return settings


static func read_file(path: String = PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return defaults()
	var text := FileAccess.get_file_as_string(path)
	if text.strip_edges().is_empty():
		return defaults()
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return defaults()
	return normalize(parsed)


static func write_file(data: Dictionary, path: String = PATH) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(normalize(data)))
	file.close()
	return true


static func delete_file(path: String = PATH) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func touch_mode_index(mode: String) -> int:
	return maxi(TOUCH_MODES.find(mode), 0)


static func next_touch_mode(mode: String) -> String:
	return String(TOUCH_MODES[(touch_mode_index(mode) + 1) % TOUCH_MODES.size()])
