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


# --- R12: 등급 효과를 실제 표에서 그대로 문장으로 만든다 -----------------------

const SCANNER_ACTIVE_TEXT := ["3×3", "5×5"]


## 한 등급의 실제 효과. UI와 테스트가 같은 문장을 쓴다(임의의 수치를 쓰지 않는다).
static func effect_text(track: String, track_level: int) -> String:
	match track:
		TRACK_DRILL:
			var level_index := clampi(track_level, 0, DRILL_HOLD.size() - 1)
			var parts := [
				"채굴 %.2f초" % float(DRILL_HOLD[level_index]),
				"1회 %d개" % int(DRILL_YIELD[level_index]),
			]
			if track_level >= DRILL_RARE_LEVEL:
				parts.append("희귀 자원 채굴 가능")
			return " · ".join(parts)
		TRACK_SCANNER:
			var index := clampi(track_level, 0, SCANNER_RADIUS_BONUS.size() - 1)
			return "활성 구역 %s · 발견 거리 ×%.1f" % [
				String(SCANNER_ACTIVE_TEXT[SCANNER_RADIUS_BONUS[index]]),
				float(SCANNER_REACH_SCALE[index]),
			]
		TRACK_DRIVE:
			if track_level <= 0:
				return "드라이브 없음 · 최고 속도 %d" % int(Tuning.SOFT_SPEED_CAP)
			var drive_index := clampi(track_level, 0, DRIVE_CAP.size() - 1)
			var fuel_save := int(round((1.0 - float(DRIVE_FUEL_SCALE[drive_index])) * 100.0))
			var fuel_text := "연료 소모 -%d%%" % fuel_save if fuel_save > 0 else "연료 소모 기본"
			var text := "최고 속도 %s · %s" % [_thousands(int(DRIVE_CAP[drive_index])), fuel_text]
			if float(DRIVE_TURN_RELIEF[drive_index]) > 0.0:
				text += " · 경계 조향 이상 %d%% 상쇄" % int(round(float(DRIVE_TURN_RELIEF[drive_index]) * 100.0))
			return text
		TRACK_TANK:
			return "연료 최대 %d" % int(TANK_MAX_FUEL[clampi(track_level, 0, TANK_MAX_FUEL.size() - 1)])
	return ""


## 등급 상승의 실제 차이. 바뀌는 항목만 "이전 → 이후"로 적는다.
static func delta_text(track: String, from_level: int, to_level: int) -> String:
	if to_level <= from_level:
		return ""
	var parts: Array = []
	match track:
		TRACK_DRILL:
			var before := clampi(from_level, 0, DRILL_HOLD.size() - 1)
			var after := clampi(to_level, 0, DRILL_HOLD.size() - 1)
			if not is_equal_approx(float(DRILL_HOLD[before]), float(DRILL_HOLD[after])):
				parts.append("채굴 %.2f초 → %.2f초" % [float(DRILL_HOLD[before]), float(DRILL_HOLD[after])])
			if int(DRILL_YIELD[before]) != int(DRILL_YIELD[after]):
				parts.append("1회 %d개 → %d개" % [int(DRILL_YIELD[before]), int(DRILL_YIELD[after])])
			if from_level < DRILL_RARE_LEVEL and to_level >= DRILL_RARE_LEVEL:
				parts.append("희귀 자원(규화물·황·수정) 채굴 가능")
		TRACK_SCANNER:
			var before_radius := clampi(from_level, 0, SCANNER_RADIUS_BONUS.size() - 1)
			var after_radius := clampi(to_level, 0, SCANNER_RADIUS_BONUS.size() - 1)
			if int(SCANNER_RADIUS_BONUS[before_radius]) != int(SCANNER_RADIUS_BONUS[after_radius]):
				parts.append("활성 구역 %s → %s" % [
					String(SCANNER_ACTIVE_TEXT[SCANNER_RADIUS_BONUS[before_radius]]),
					String(SCANNER_ACTIVE_TEXT[SCANNER_RADIUS_BONUS[after_radius]]),
				])
			if not is_equal_approx(float(SCANNER_REACH_SCALE[before_radius]), float(SCANNER_REACH_SCALE[after_radius])):
				parts.append("발견 거리 ×%.1f → ×%.1f" % [
					float(SCANNER_REACH_SCALE[before_radius]), float(SCANNER_REACH_SCALE[after_radius]),
				])
		TRACK_DRIVE:
			if from_level <= 0 and to_level >= 1:
				parts.append("드라이브 사용 가능")
			var before_drive := clampi(from_level, 0, DRIVE_CAP.size() - 1)
			var after_drive := clampi(to_level, 0, DRIVE_CAP.size() - 1)
			if not is_equal_approx(float(DRIVE_CAP[before_drive]), float(DRIVE_CAP[after_drive])):
				parts.append("최고 속도 %s → %s" % [_thousands(int(DRIVE_CAP[before_drive])), _thousands(int(DRIVE_CAP[after_drive]))])
			var before_save := int(round((1.0 - float(DRIVE_FUEL_SCALE[before_drive])) * 100.0))
			var after_save := int(round((1.0 - float(DRIVE_FUEL_SCALE[after_drive])) * 100.0))
			if before_save != after_save:
				parts.append("연료 소모 -%d%% → -%d%%" % [before_save, after_save])
			if not is_equal_approx(float(DRIVE_TURN_RELIEF[before_drive]), float(DRIVE_TURN_RELIEF[after_drive])):
				parts.append("경계 조향 이상 %d%% 상쇄" % int(round(float(DRIVE_TURN_RELIEF[after_drive]) * 100.0)))
		TRACK_TANK:
			var before_tank := clampi(from_level, 0, TANK_MAX_FUEL.size() - 1)
			var after_tank := clampi(to_level, 0, TANK_MAX_FUEL.size() - 1)
			if not is_equal_approx(float(TANK_MAX_FUEL[before_tank]), float(TANK_MAX_FUEL[after_tank])):
				parts.append("연료 최대 %d → %d" % [int(TANK_MAX_FUEL[before_tank]), int(TANK_MAX_FUEL[after_tank])])
	if parts.is_empty():
		return effect_text(track, to_level)
	return " · ".join(parts)


static func _thousands(value: int) -> String:
	var text := str(absi(value))
	var grouped := ""
	while text.length() > 3:
		grouped = "," + text.substr(text.length() - 3) + grouped
		text = text.substr(0, text.length() - 3)
	grouped = text + grouped
	return ("-" if value < 0 else "") + grouped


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
