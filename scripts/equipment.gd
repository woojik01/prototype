class_name Equipment
extends RefCounted

## R11 장비 트리.
##
## 원칙(기획서 §4.4): 등급은 **탐험 범위만** 넓힌다. 소모·위험을 늘리는 효과는 넣지 않는다.
## 등급은 저장에 그대로 남기고, R10 이전의 불리언 플래그
## (`drive_ready`·`drive_upgrade_1/2`·`has_long_scanner`·`has_signal_amplifier`)는
## `migrate_from_flags()`로 등급에 흡수한다(진행 손실 없음).

const TRACK_DRILL := "drill"
const TRACK_SCANNER := "scanner"
const TRACK_DRIVE := "drive"
const TRACK_TANK := "tank"
const TRACKS := [TRACK_DRILL, TRACK_SCANNER, TRACK_DRIVE, TRACK_TANK]

const LABELS := {
	TRACK_DRILL: "드릴",
	TRACK_SCANNER: "스캐너",
	TRACK_DRIVE: "드라이브",
	TRACK_TANK: "연료 탱크",
}

const MIN_LEVEL := {
	TRACK_DRILL: 1,
	TRACK_SCANNER: 1,
	TRACK_DRIVE: 0,
	TRACK_TANK: 1,
}

const MAX_LEVEL := {
	TRACK_DRILL: 4,
	TRACK_SCANNER: 4,
	TRACK_DRIVE: 4,
	TRACK_TANK: 3,
}

const ROMAN := ["0", "I", "II", "III", "IV"]

## 드릴: 채굴 유지 시간(초), 한 번에 캐는 양, 희귀 노드 요구 등급.
const DRILL_HOLD := [0.9, 0.9, 0.7, 0.5, 0.35]
const DRILL_YIELD := [1, 1, 1, 2, 2]
const DRILL_RARE_LEVEL := 2

## 스캐너: 활성 청크 반경 보너스(3x3 → 최대 5x5). 7x7부터는 활성 천체가 250개를
## 넘어(실측 394개) 기획서 §7 상한을 깨므로, 더 넓히는 대신 III·IV는 발견 판정 거리를 늘린다.
const SCANNER_RADIUS_BONUS := [0, 0, 1, 1, 1]
## 스캐너: 발견 판정 거리 배율(기준 4,500px / 행성 1,400px).
const SCANNER_REACH_SCALE := [1.0, 1.0, 1.2, 1.5, 2.0]

## 드라이브: 최고 속도, 연료 소모 계수, 경계 조향 이상 상쇄 비율.
## R10의 개량 보정(기본 4,500 + 800 + 1,200)을 그대로 이어받고, IV가 한 단계 더 올린다.
const DRIVE_CAP := [4500.0, 4500.0, 5300.0, 6500.0, 7300.0]
const DRIVE_FUEL_SCALE := [1.0, 1.0, 0.8, 0.7, 0.55]
const DRIVE_TURN_RELIEF := [0.0, 0.0, 0.0, 0.5, 0.5]

## 탱크: 연료 최대치.
const TANK_MAX_FUEL := [100.0, 100.0, 140.0, 180.0]

var levels: Dictionary = {
	TRACK_DRILL: 1,
	TRACK_SCANNER: 1,
	TRACK_DRIVE: 0,
	TRACK_TANK: 1,
}


static func max_level(track: String) -> int:
	return int(MAX_LEVEL.get(track, 0))


static func grade_name(track: String, level: int) -> String:
	var label := String(LABELS.get(track, track))
	if level <= 0:
		return "%s 없음" % label
	return "%s %s" % [label, ROMAN[clampi(level, 0, ROMAN.size() - 1)]]


func reset() -> void:
	for track in TRACKS:
		levels[track] = int(MIN_LEVEL[track])


func level(track: String) -> int:
	return int(levels.get(track, 0))


func set_level(track: String, value: int) -> void:
	if not MAX_LEVEL.has(track):
		return
	levels[track] = clampi(value, int(MIN_LEVEL[track]), int(MAX_LEVEL[track]))


## 다음 등급이 있으면 올리고 true. 이미 최대면 false.
func upgrade(track: String, target_level: int = -1) -> bool:
	if not MAX_LEVEL.has(track):
		return false
	var target := target_level if target_level > 0 else level(track) + 1
	target = clampi(target, int(MIN_LEVEL[track]), int(MAX_LEVEL[track]))
	if target <= level(track):
		return false
	levels[track] = target
	return true


func grade_text(track: String) -> String:
	return grade_name(track, level(track))


func summary_text() -> String:
	var parts: Array = []
	for track in TRACKS:
		if track == TRACK_DRIVE and level(track) <= 0:
			continue
		parts.append(grade_text(track))
	return " · ".join(parts)


func hold_duration() -> float:
	return float(DRILL_HOLD[clampi(level(TRACK_DRILL), 0, DRILL_HOLD.size() - 1)])


func yield_per_hold() -> int:
	return int(DRILL_YIELD[clampi(level(TRACK_DRILL), 0, DRILL_YIELD.size() - 1)])


## 희귀 자원은 드릴 II부터 캘 수 있다. 드릴 II는 기본 지식이라 막히지 않는다.
func can_mine(resource_id: String) -> bool:
	if not ResourceCatalog.is_rare(resource_id):
		return true
	return level(TRACK_DRILL) >= DRILL_RARE_LEVEL


func required_drill_grade(resource_id: String) -> int:
	return DRILL_RARE_LEVEL if ResourceCatalog.is_rare(resource_id) else int(MIN_LEVEL[TRACK_DRILL])


func scanner_radius_bonus() -> int:
	return int(SCANNER_RADIUS_BONUS[clampi(level(TRACK_SCANNER), 0, SCANNER_RADIUS_BONUS.size() - 1)])


## 더 멀리서 발견한다. 스캐너 등급이 오를수록 항성계·행성을 일찍 일지에 남긴다.
func discovery_reach_scale() -> float:
	return float(SCANNER_REACH_SCALE[clampi(level(TRACK_SCANNER), 0, SCANNER_REACH_SCALE.size() - 1)])


func drive_cap() -> float:
	return float(DRIVE_CAP[clampi(level(TRACK_DRIVE), 0, DRIVE_CAP.size() - 1)])


func drive_fuel_scale() -> float:
	return float(DRIVE_FUEL_SCALE[clampi(level(TRACK_DRIVE), 0, DRIVE_FUEL_SCALE.size() - 1)])


func turn_relief() -> float:
	return float(DRIVE_TURN_RELIEF[clampi(level(TRACK_DRIVE), 0, DRIVE_TURN_RELIEF.size() - 1)])


func fuel_max() -> float:
	return float(TANK_MAX_FUEL[clampi(level(TRACK_TANK), 0, TANK_MAX_FUEL.size() - 1)])


func to_dict() -> Dictionary:
	var out := {}
	for track in TRACKS:
		out[track] = level(track)
	return out


func from_dict(data: Dictionary) -> void:
	reset()
	if data.is_empty():
		return
	for track in TRACKS:
		if data.has(track):
			set_level(track, int(data[track]))


## R10 이전 저장의 불리언 플래그를 등급으로 흡수한다.
## 드라이브: 제작 + 개량 수만큼, 스캐너: 장거리 스캐너/신호 증폭기 → II.
func migrate_from_flags(drive_ready: bool, drive_upgrade_1: bool, drive_upgrade_2: bool, has_long_scanner: bool, has_signal_amplifier: bool) -> void:
	reset()
	var drive_level := 0
	if drive_ready:
		drive_level += 1
	if drive_upgrade_1:
		drive_level += 1
	if drive_upgrade_2:
		drive_level += 1
	set_level(TRACK_DRIVE, drive_level)
	var scanner_level := 1
	if has_long_scanner or has_signal_amplifier:
		scanner_level = 2
	set_level(TRACK_SCANNER, scanner_level)
