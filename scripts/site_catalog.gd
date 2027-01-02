class_name SiteCatalog
extends RefCounted

## R14 조사 지점(Exploration Site).
##
## 랜드마크가 "지형"이라면, 조사 지점은 "왜 여기까지 걸어왔는가"에 대한 답이다.
## 여섯 종류는 접근 방식·조사 시간·보상의 종류가 모두 다르다.
##  - survey_beacon  : 오래된 탐사 장비 → 자원 + 지식 조각
##  - alien_ruin     : 외계 구조물     → 지식 조각 2 + 희귀 자원
##  - anomaly_rift   : 지표 이상 현상  → 엑시움 + 탐사 스캔 증폭
##  - crystal_bloom  : 희귀 광물 군락  → 희귀 자원 대량(드릴 II 필요)
##  - derelict_probe : 버려진 탐사선   → 연료 + 지식 조각
##  - signal_trace   : 특수 신호 추적  → 다음 조사 지점 방향 + 자원
##
## 배치는 행성 시드에서 결정론적으로 나오고, 조사 여부는 GameState가 저장한다.

const SURVEY_BEACON := "survey_beacon"
const ALIEN_RUIN := "alien_ruin"
const ANOMALY_RIFT := "anomaly_rift"
const CRYSTAL_BLOOM := "crystal_bloom"
const DERELICT_PROBE := "derelict_probe"
const SIGNAL_TRACE := "signal_trace"

const KINDS := [SURVEY_BEACON, ALIEN_RUIN, ANOMALY_RIFT, CRYSTAL_BLOOM, DERELICT_PROBE, SIGNAL_TRACE]

## 조사 지점 간 최소 호 간격(px). 표면 반지름이 커지면 개수도 함께 늘어난다.
const SITE_SPACING := 1250.0
const SITE_COUNT_MIN := 6
const SITE_COUNT_MAX := 14

const DEFS := {
	SURVEY_BEACON: {
		"label": "고대 탐사 장비",
		"detail": "부식된 계측기에서 기록을 복원한다",
		"hold": 1.2,
		"color": Color(0.66, 0.88, 1.0),
		"fragments": 1,
		"resources": {"iron_ore": 2},
		"exium": 0,
		"fuel": 0.0,
		"scan": 0.0,
		"reveals": false,
	},
	ALIEN_RUIN: {
		"label": "외계 구조물",
		"detail": "각인된 좌표를 해석한다",
		"hold": 1.6,
		"color": Color(0.86, 0.82, 0.98),
		"fragments": 2,
		"resources": {"crystal": 1},
		"exium": 0,
		"fuel": 0.0,
		"scan": 0.0,
		"reveals": false,
	},
	ANOMALY_RIFT: {
		"label": "지표 이상 현상",
		"detail": "지표가 갈라진 틈을 관측한다",
		"hold": 1.1,
		"color": Color(0.72, 0.52, 1.0),
		"fragments": 1,
		"resources": {},
		"exium": 1,
		"fuel": 0.0,
		"scan": 6.0,
		"reveals": false,
	},
	CRYSTAL_BLOOM: {
		"label": "희귀 광물 군락",
		"detail": "군락을 채취한다(드릴 II 필요)",
		"hold": 1.4,
		"color": Color(0.72, 1.0, 0.92),
		"fragments": 0,
		"resources": {},
		"exium": 0,
		"fuel": 0.0,
		"scan": 0.0,
		"reveals": false,
		"biome_resource_amount": 2,
		"requires_drill": true,
	},
	DERELICT_PROBE: {
		"label": "버려진 탐사선",
		"detail": "남은 연료와 항법 기록을 회수한다",
		"hold": 1.35,
		"color": Color(1.0, 0.86, 0.56),
		"fragments": 1,
		"resources": {},
		"exium": 0,
		"fuel": 12.0,
		"scan": 0.0,
		"reveals": false,
	},
	SIGNAL_TRACE: {
		"label": "특수 신호 추적",
		"detail": "신호 방향을 읽어 다음 지점을 찾는다",
		"hold": 1.5,
		"color": Color(0.60, 1.0, 0.86),
		"fragments": 1,
		"resources": {"silicate": 1},
		"exium": 0,
		"fuel": 0.0,
		"scan": 4.0,
		"reveals": true,
	},
}

## 행성 종류(PlanetData.Kind와 같은 정수)별 조사 지점 풀.
const KIND_POOLS := {
	0: [SURVEY_BEACON, ANOMALY_RIFT, DERELICT_PROBE, ALIEN_RUIN],      # 얼음
	1: [SURVEY_BEACON, ALIEN_RUIN, CRYSTAL_BLOOM, SIGNAL_TRACE],       # 메탄
	2: [SURVEY_BEACON, DERELICT_PROBE, SIGNAL_TRACE, ALIEN_RUIN],      # 철광석
	3: [CRYSTAL_BLOOM, ANOMALY_RIFT, ALIEN_RUIN, SIGNAL_TRACE],        # 수정
	4: [ANOMALY_RIFT, DERELICT_PROBE, SIGNAL_TRACE, CRYSTAL_BLOOM],    # 화산
	5: [DERELICT_PROBE, SURVEY_BEACON, ANOMALY_RIFT, SIGNAL_TRACE],    # 바다
	6: [ALIEN_RUIN, SURVEY_BEACON, CRYSTAL_BLOOM, ANOMALY_RIFT],       # 사막
}


static func definition(kind: String) -> Dictionary:
	return DEFS.get(kind, DEFS[SURVEY_BEACON])


static func label(kind: String) -> String:
	return String(definition(kind)["label"])


static func detail(kind: String) -> String:
	return String(definition(kind)["detail"])


static func color(kind: String) -> Color:
	return definition(kind)["color"]


static func hold_duration(kind: String) -> float:
	return float(definition(kind)["hold"])


static func requires_drill(kind: String) -> bool:
	return bool(definition(kind).get("requires_drill", false))


static func pool_for_planet(planet_kind: int) -> Array:
	return KIND_POOLS.get(planet_kind, KIND_POOLS[2])


static func site_count_for(surface_radius: float) -> int:
	var circumference := TAU * maxf(surface_radius, 1.0)
	return clampi(int(round(circumference / SITE_SPACING)), SITE_COUNT_MIN, SITE_COUNT_MAX)


## 조사 지점 배치. 같은 행성 시드는 언제나 같은 각도·같은 종류를 만든다.
## 종류는 풀을 섞어 순환하므로 개수가 6 이상이면 여섯 종류가 모두 한 번 이상 나온다.
static func sites_for(planet_id: String, seed_value: int, planet_kind: int, surface_radius: float) -> Array:
	var count := site_count_for(surface_radius)
	if count <= 0:
		return []
	var pool: Array = pool_for_planet(planet_kind).duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 313 + planet_id.hash()
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap = pool[i]
		pool[i] = pool[j]
		pool[j] = swap
	var slot := TAU / float(count)
	var jitter := slot * 0.22
	var out: Array = []
	for i in count:
		var kind := String(pool[i % pool.size()])
		var angle := fposmod((float(i) + 0.5) * slot + rng.randf_range(-jitter, jitter), TAU)
		out.append({
			"index": i,
			"id": "%s:site:%d" % [planet_id, i],
			"kind": kind,
			"angle": angle,
			"size": rng.randf_range(0.9, 1.35),
			"hold": hold_duration(kind),
			"label": label(kind),
		})
	return out


## 조사 보상. 종류마다 "무엇을 얻는가"가 다르다.
## biome_resource: 그 자리의 바이옴 자원(수정 군락이 캐는 자원).
static func reward(kind: String, biome_resource: String) -> Dictionary:
	var entry := definition(kind)
	var resources: Dictionary = {}
	for resource_id in entry["resources"]:
		resources[String(resource_id)] = int(entry["resources"][resource_id])
	var amount := int(entry.get("biome_resource_amount", 0))
	if amount > 0 and not biome_resource.is_empty():
		resources[biome_resource] = int(resources.get(biome_resource, 0)) + amount
	return {
		"kind": kind,
		"label": label(kind),
		"detail": detail(kind),
		"resources": resources,
		"fragments": int(entry["fragments"]),
		"exium": int(entry["exium"]),
		"fuel": float(entry["fuel"]),
		"scan": float(entry["scan"]),
		"reveals": bool(entry["reveals"]),
		"requires_drill": requires_drill(kind),
	}


## 보상 요약 문구. 표면 알림과 테스트가 같은 문자열을 쓴다.
static func reward_text(reward_value: Dictionary) -> String:
	var parts: Array[String] = []
	var resources: Dictionary = reward_value.get("resources", {})
	for resource_id in resources:
		parts.append("%s +%d" % [ResourceCatalog.display_name(String(resource_id)), int(resources[resource_id])])
	if int(reward_value.get("exium", 0)) > 0:
		parts.append("엑시움 +%d" % int(reward_value["exium"]))
	if float(reward_value.get("fuel", 0.0)) > 0.0:
		parts.append("연료 +%d" % int(round(float(reward_value["fuel"]))))
	if int(reward_value.get("fragments", 0)) > 0:
		parts.append("데이터 조각 +%d" % int(reward_value["fragments"]))
	if float(reward_value.get("scan", 0.0)) > 0.0:
		parts.append("탐사 스캔 증폭")
	if parts.is_empty():
		return String(reward_value.get("label", "조사 완료"))
	return ", ".join(PackedStringArray(parts))
