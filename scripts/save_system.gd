class_name SaveSystem
extends RefCounted

## R4 자동 저장. 슬롯 3개, 슬롯마다 `.bak`을 둔다.
##
## 쓰기는 항상 임시 파일에 먼저 하고, 성공한 뒤에만 본 파일을 교체한다.
## 전원이 끊기거나 강제 종료되어도 반쪽짜리 JSON이 본 파일이 되지 않는다.

## v2(R10): 항성계 발견 상태와 항해 일지가 추가됐다.
## v3(R11): 장비 등급(`progress.equipment`)이 추가됐다.
## v4(R14): 표면 조사 지점(`progress.sites`)이 추가됐다.
## v1~v3 파일은 그대로 읽고, 없던 값은 기본값(빈 목록)으로 채운다.
const VERSION := 4
const SLOT_COUNT := 3
const SLOT_PREFIX := "user://edgeward_slot"
const SLOT_SUFFIX := ".json"


static func slot_path(slot: int) -> String:
	return "%s%d%s" % [SLOT_PREFIX, slot, SLOT_SUFFIX]


static func temp_path(slot: int) -> String:
	return "%s%d.tmp" % [SLOT_PREFIX, slot]


static func backup_path(slot: int) -> String:
	return "%s%d.bak" % [SLOT_PREFIX, slot]


static func is_valid_slot(slot: int) -> bool:
	return slot >= 1 and slot <= SLOT_COUNT


static func has_slot(slot: int) -> bool:
	if not is_valid_slot(slot):
		return false
	return FileAccess.file_exists(slot_path(slot)) or FileAccess.file_exists(backup_path(slot))


static func has_any_slot() -> bool:
	for slot in range(1, SLOT_COUNT + 1):
		if has_slot(slot):
			return true
	return false


## 원자적 쓰기. 성공하면 true.
static func write_slot(slot: int, data: Dictionary) -> bool:
	if not is_valid_slot(slot):
		return false
	var payload := data.duplicate(true)
	payload["version"] = VERSION
	var text := JSON.stringify(payload)
	var temp := temp_path(slot)
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	file.close()

	var main := slot_path(slot)
	var backup := backup_path(slot)
	var main_absolute := ProjectSettings.globalize_path(main)
	var backup_absolute := ProjectSettings.globalize_path(backup)
	var temp_absolute := ProjectSettings.globalize_path(temp)
	if FileAccess.file_exists(main):
		if FileAccess.file_exists(backup):
			DirAccess.remove_absolute(backup_absolute)
		if DirAccess.copy_absolute(main_absolute, backup_absolute) != OK:
			DirAccess.remove_absolute(temp_absolute)
			return false
		DirAccess.remove_absolute(main_absolute)
	if DirAccess.rename_absolute(temp_absolute, main_absolute) != OK:
		DirAccess.remove_absolute(temp_absolute)
		return false
	return true


## 읽기. 본 파일이 깨졌으면 `.bak`을 시도하고, 그것도 안 되면 빈 사전을 준다.
static func read_slot(slot: int) -> Dictionary:
	if not is_valid_slot(slot):
		return {}
	var data := _read_file(slot_path(slot))
	if not data.is_empty():
		return _migrate(data)
	data = _read_file(backup_path(slot))
	if not data.is_empty():
		return _migrate(data)
	return {}


static func delete_slot(slot: int) -> void:
	if not is_valid_slot(slot):
		return
	for path in [slot_path(slot), backup_path(slot), temp_path(slot)]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## 타이틀 목록용 요약. 파일을 통째로 복원하지 않고 필요한 값만 꺼낸다.
static func slot_summary(slot: int) -> Dictionary:
	var data := read_slot(slot)
	if data.is_empty():
		return {"slot": slot, "exists": false}
	var scene: Dictionary = data.get("scene", {})
	var progress: Dictionary = data.get("progress", {})
	return {
		"slot": slot,
		"exists": true,
		"saved_at": int(data.get("saved_at_unix", 0)),
		"play_seconds": float(data.get("play_seconds", 0.0)),
		"kind": String(scene.get("kind", "space")),
		"distance": int(progress.get("distance_from_earth", 0)),
		"knowledge": "%d/%d" % [int(progress.get("knowledge_known", 0)), int(progress.get("knowledge_total", 0))],
		"drive": bool(progress.get("drive_ready", false)) or int(progress.get("drive_level", 0)) > 0,
		"discoveries": _discovery_count(data),
	}


## 일지 항목 수. 타이틀이 "일지 N건"을 보여주고 일지 진입점을 노출할지 판단한다.
static func _discovery_count(data: Dictionary) -> int:
	var discovery: Dictionary = data.get("discovery", {})
	var total := 0
	for category in ["systems", "planets", "landmarks", "resources"]:
		var bucket = discovery.get(category, {})
		if typeof(bucket) == TYPE_DICTIONARY:
			total += (bucket as Dictionary).size()
	return total


static func _read_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var text := FileAccess.get_file_as_string(path)
	if text.strip_edges().is_empty():
		return {}
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed


## 버전이 낮은 저장은 기본값으로 채워 올린다. 미래 버전은 읽지 않는다.
static func _migrate(data: Dictionary) -> Dictionary:
	var version := int(data.get("version", 0))
	if version > VERSION:
		return {}
	var migrated := data.duplicate(true)
	migrated["version"] = VERSION
	if not migrated.has("world") or typeof(migrated["world"]) != TYPE_DICTIONARY:
		migrated["world"] = {"seed": 0, "mode": "procedural"}
	if not migrated.has("scene") or typeof(migrated["scene"]) != TYPE_DICTIONARY:
		migrated["scene"] = {"kind": "space", "planet_id": "", "ship_position": [0.0, 0.0], "ship_heading": 0.0}
	if not migrated.has("stats") or typeof(migrated["stats"]) != TYPE_DICTIONARY:
		migrated["stats"] = {"fuel": 100.0, "hull": 100.0, "oxygen": 100.0}
	if not migrated.has("inventory") or typeof(migrated["inventory"]) != TYPE_DICTIONARY:
		migrated["inventory"] = {}
	if not migrated.has("knowledge") or typeof(migrated["knowledge"]) != TYPE_DICTIONARY:
		migrated["knowledge"] = {"recipes": {}, "landmarks_investigated": []}
	if not migrated.has("progress") or typeof(migrated["progress"]) != TYPE_DICTIONARY:
		migrated["progress"] = {}
	if not migrated.has("bodies") or typeof(migrated["bodies"]) != TYPE_DICTIONARY:
		migrated["bodies"] = {"claimed": {}, "nodes": {}}
	if not migrated.has("flags") or typeof(migrated["flags"]) != TYPE_DICTIONARY:
		migrated["flags"] = {}
	# R5: Past(회상) 플래그가 없던 저장은 프롤로그를 이미 본 것으로 본다.
	if not migrated["flags"].has("past_seen"):
		migrated["flags"]["past_seen"] = bool(migrated["flags"].get("prologue_seen", true))
	# R10 v2: 항성계·항해 일지. v1에는 없으므로 빈 절로 채우고, 조사한 랜드마크는
	# 일지 쪽으로 옮긴다(진행 정보를 잃지 않는다).
	if not migrated.has("systems") or typeof(migrated["systems"]) != TYPE_DICTIONARY:
		migrated["systems"] = {}
	if not migrated.has("discovery") or typeof(migrated["discovery"]) != TYPE_DICTIONARY:
		migrated["discovery"] = _discovery_from_v1(migrated)
	# R11 v3: 장비 등급 절은 만들지 않는다. 없으면 `GameState.restore_from`이 당시의
	# 불리언 플래그에서 등급을 이관하므로, 여기서 빈 절을 넣으면 그 정보를 덮어쓴다.
	# R14 v4: 조사 지점 목록. v1~v3에는 없으므로 빈 목록으로 시작한다(진행 손실 없음).
	if not migrated["progress"].has("sites") or typeof(migrated["progress"]["sites"]) != TYPE_ARRAY:
		migrated["progress"]["sites"] = []
	return migrated


## v1의 조사 기록을 v2 일지 구조로 옮긴다. 이름·거리 정보는 없으므로 키만 살린다.
static func _discovery_from_v1(data: Dictionary) -> Dictionary:
	var out := {
		"order": 0,
		"systems": {},
		"planets": {},
		"landmarks": {},
		"resources": {},
	}
	var knowledge: Dictionary = data.get("knowledge", {})
	var keys: Array = knowledge.get("landmarks_investigated", [])
	var order := 0
	for key in keys:
		order += 1
		var text := String(key)
		var planet_part := text.get_slice(":", 0)
		out["landmarks"][text] = [order, "랜드마크", "%s에서 조사" % planet_part, "", int(data.get("progress", {}).get("max_distance_from_earth", 0))]
	out["order"] = order
	return out
