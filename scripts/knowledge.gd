class_name Knowledge
extends RefCounted

## R3 발견형 제작. 레시피는 세계에서 조각을 모아야 열린다.
##
## 조각 배정은 결정론적이다. 같은 월드 시드·같은 대상은 항상 같은 레시피의 조각을
## 주고, 같은 조각은 두 번 계상되지 않는다. 그래서 같은 잔해를 반복해서 파는 것으로
## 해금하는 우회가 성립하지 않는다.

## R13: 제작 패널이 "남은 조각을 어디서 얻는지" 한 줄로 알려준다. 목표 지시가 아니라
## 세계에서 이미 확인된 획득 경로의 나열이다.
const FRAGMENT_SOURCES_TEXT := "지식 조각 · 폐우주선 도킹 · 엑시움 신호 회수 · 표면 랜드마크 조사 · 성단·성운 관측"
const SOURCE_DERELICT := "derelict"
const SOURCE_CLUSTER := "cluster"
const SOURCE_SIGNAL := "signal"
const SOURCE_LANDMARK := "landmark"

## 정비 3종은 파일럿이 원래 아는 기본 지식이다. 나머지는 발견해야 한다.
## R11: 장비 등급 레시피는 `track`/`level`을 갖는다. 제작하면 그 트리가 해당 등급이 된다.
## `category`는 제작 패널의 묶음 표기(정비/탐험/추진)이며 목록 순서도 이 순서를 따른다.
const CATEGORY_MAINTENANCE := "정비"
const CATEGORY_EXPLORE := "탐험"
const CATEGORY_PROPULSION := "추진"

const RECIPES := [
	{
		"id": "oxygen", "display_name": "산소 정제", "stat": "oxygen", "stat_label": "산소",
		"category": CATEGORY_MAINTENANCE,
		"resource_id": "ice", "resource_amount": 1, "restore": 40.0,
		"feedback": "산소 +40", "base_known": true, "fragments": 0, "sources": [],
	},
	{
		"id": "fuel", "display_name": "연료 합성", "stat": "fuel", "stat_label": "연료",
		"category": CATEGORY_MAINTENANCE,
		"resource_id": "methane", "resource_amount": 1, "restore": 15.0,
		"feedback": "연료 +15", "base_known": true, "fragments": 0, "sources": [],
	},
	{
		"id": "hull", "display_name": "선체 보수", "stat": "hull", "stat_label": "선체",
		"category": CATEGORY_MAINTENANCE,
		"resource_id": "iron_ore", "resource_amount": 1, "restore": 12.0,
		"feedback": "선체 +12", "base_known": true, "fragments": 0, "sources": [],
	},
	{
		"id": "silicate_seal", "display_name": "규화물 실런트", "stat": "hull", "stat_label": "선체",
		"category": CATEGORY_MAINTENANCE,
		"resource_id": "silicate", "resource_amount": 1, "restore": 16.0,
		"feedback": "규화물 실런트 · 선체 +16", "base_known": false, "fragments": 2, "sources": [],
	},
	{
		"id": "sulfur_fuel", "display_name": "황 연료", "stat": "fuel", "stat_label": "연료",
		"category": CATEGORY_MAINTENANCE,
		"resource_id": "sulfur", "resource_amount": 1, "restore": 22.0,
		"feedback": "황 연료 · 연료 +22", "base_known": false, "fragments": 2, "sources": [],
	},
	{
		"id": "crystal_oxygen", "display_name": "수정 산소 정제", "stat": "oxygen", "stat_label": "산소",
		"category": CATEGORY_MAINTENANCE,
		"resource_id": "crystal", "resource_amount": 1, "restore": 55.0,
		"feedback": "수정 산소 정제 · 산소 +55", "base_known": false, "fragments": 2, "sources": [],
	},
	{
		"id": "drill_2", "display_name": "드릴 개량 I", "stat": "drill", "stat_label": "탐험 · 드릴 II",
		"category": CATEGORY_EXPLORE, "track": "drill", "level": 2,
		"resource_id": "iron_ore", "resource_amount": 3, "restore": 1.0,
		"feedback": "드릴 II · 희귀 자원 채굴 가능 · 채굴 0.7초", "base_known": true, "fragments": 0, "sources": [],
	},
	{
		"id": "drill_3", "display_name": "드릴 개량 II", "stat": "drill", "stat_label": "탐험 · 드릴 III",
		"category": CATEGORY_EXPLORE, "track": "drill", "level": 3,
		"resource_id": "silicate", "resource_amount": 2, "restore": 1.0,
		"feedback": "드릴 III · 채굴 0.5초 · 1회 2개", "base_known": false, "fragments": 2, "sources": [],
	},
	{
		"id": "drill_4", "display_name": "드릴 개량 III", "stat": "drill", "stat_label": "탐험 · 드릴 IV",
		"category": CATEGORY_EXPLORE, "track": "drill", "level": 4,
		"resource_id": "crystal", "resource_amount": 3, "restore": 1.0,
		"feedback": "드릴 IV · 채굴 0.35초 · 1회 2개", "base_known": false, "fragments": 3, "sources": [],
	},
	{
		"id": "long_scanner", "display_name": "장거리 스캐너", "stat": "scanner", "stat_label": "탐험 · 스캐너 II",
		"category": CATEGORY_EXPLORE, "track": "scanner", "level": 2,
		"resource_id": "iron_ore", "resource_amount": 3, "restore": 1.0,
		"feedback": "스캐너 II · 주변 우주를 한 겹 더 읽는다", "base_known": false, "fragments": 2, "sources": [],
	},
	{
		"id": "scanner_3", "display_name": "스캐너 개량 I", "stat": "scanner", "stat_label": "탐험 · 스캐너 III",
		"category": CATEGORY_EXPLORE, "track": "scanner", "level": 3,
		"resource_id": "crystal", "resource_amount": 2, "restore": 1.0,
		"feedback": "스캐너 III · 발견 거리 1.5배", "base_known": false, "fragments": 2, "sources": [],
	},
	{
		"id": "scanner_4", "display_name": "스캐너 개량 II", "stat": "scanner", "stat_label": "탐험 · 스캐너 IV",
		"category": CATEGORY_EXPLORE, "track": "scanner", "level": 4,
		"resource_id": "crystal", "resource_amount": 3, "restore": 1.0,
		"feedback": "스캐너 IV · 발견 거리 2배", "base_known": false, "fragments": 3, "sources": [],
	},
	{
		"id": "signal_amplifier", "display_name": "신호 증폭기", "stat": "signal_amplifier", "stat_label": "탐험 · 신호 증폭기",
		"category": CATEGORY_EXPLORE,
		"resource_id": "iron_ore", "resource_amount": 2, "restore": 1.0,
		"feedback": "신호 증폭기 완성 · 엑시움 신호를 더 멀리서 회수", "base_known": false, "fragments": 2, "sources": [],
	},
	{
		"id": "drive_mk1", "display_name": "경계 드라이브", "stat": "drive", "stat_label": "추진 · 드라이브 I",
		"category": CATEGORY_PROPULSION, "track": "drive", "level": 1,
		"resource_id": "exium", "resource_amount": 2, "restore": 1.0,
		"feedback": "경계 드라이브 제작 완료 · Q 키(모바일: 드라이브 버튼)로 켜기", "base_known": false, "fragments": 3, "sources": [],
	},
	{
		"id": "drive_mk2", "display_name": "드라이브 개량 I", "stat": "drive", "stat_label": "추진 · 드라이브 II",
		"category": CATEGORY_PROPULSION, "track": "drive", "level": 2,
		"resource_id": "exium", "resource_amount": 3, "restore": 1.0,
		"feedback": "드라이브 II · 최고 속도 5,300 · 연료 소모 -20%", "base_known": false, "fragments": 2, "sources": [],
	},
	{
		"id": "drive_mk3", "display_name": "드라이브 개량 II", "stat": "drive", "stat_label": "추진 · 드라이브 III",
		"category": CATEGORY_PROPULSION, "track": "drive", "level": 3,
		"resource_id": "exium", "resource_amount": 4, "restore": 1.0,
		"feedback": "드라이브 III · 최고 속도 6,500 · 경계 조향 이상 절반 상쇄", "base_known": false, "fragments": 3, "sources": [],
	},
	{
		"id": "drive_mk4", "display_name": "드라이브 개량 III", "stat": "drive", "stat_label": "추진 · 드라이브 IV",
		"category": CATEGORY_PROPULSION, "track": "drive", "level": 4,
		"resource_id": "exium", "resource_amount": 5, "restore": 1.0,
		"feedback": "드라이브 IV · 최고 속도 7,300 · 연료 소모 -45%", "base_known": false, "fragments": 4, "sources": [],
	},
	{
		"id": "tank_2", "display_name": "연료 탱크 개량 I", "stat": "tank", "stat_label": "추진 · 탱크 II",
		"category": CATEGORY_PROPULSION, "track": "tank", "level": 2,
		"resource_id": "iron_ore", "resource_amount": 4, "restore": 1.0,
		"feedback": "탱크 II · 연료 최대 140", "base_known": false, "fragments": 2, "sources": [],
	},
	{
		"id": "tank_3", "display_name": "연료 탱크 개량 II", "stat": "tank", "stat_label": "추진 · 탱크 III",
		"category": CATEGORY_PROPULSION, "track": "tank", "level": 3,
		"resource_id": "silicate", "resource_amount": 3, "restore": 1.0,
		"feedback": "탱크 III · 연료 최대 180", "base_known": false, "fragments": 3, "sources": [],
	},
]

## 획득 경로별로 나올 수 있는 레시피. 결정론적 해시로 하나를 고른다.
const SOURCE_POOLS := {
	SOURCE_DERELICT: ["signal_amplifier", "drive_mk1", "silicate_seal"],
	SOURCE_CLUSTER: ["long_scanner", "drive_mk1", "crystal_oxygen", "scanner_3"],
	SOURCE_SIGNAL: ["signal_amplifier", "drive_mk2", "sulfur_fuel", "tank_2"],
	SOURCE_LANDMARK: ["long_scanner", "drive_mk2", "drive_mk3", "silicate_seal", "drill_3", "scanner_4", "tank_3", "drive_mk4", "drill_4"],
}

const DRIVE_ID := "drive_mk1"
const DRIVE_UPGRADE_IDS := ["drive_mk2", "drive_mk3", "drive_mk4"]
const CATEGORIES := [CATEGORY_MAINTENANCE, CATEGORY_EXPLORE, CATEGORY_PROPULSION]

var _fragments: Dictionary = {}


static func recipe(recipe_id: String) -> Dictionary:
	for entry in RECIPES:
		if String(entry["id"]) == recipe_id:
			return entry
	return {}


static func index_of(recipe_id: String) -> int:
	for index in RECIPES.size():
		if String(RECIPES[index]["id"]) == recipe_id:
			return index
	return -1


static func drive_index() -> int:
	return index_of(DRIVE_ID)


## 등급 레시피인지. 등급 레시피는 `craft_recipe`가 장비 등급을 올린다.
static func is_equipment(recipe_id: String) -> bool:
	var entry := recipe(recipe_id)
	return entry.has("track")


static func category_label(entry: Dictionary) -> String:
	return String(entry.get("category", ""))


## 한 카테고리의 레시피 인덱스 목록(표 순서 유지).
static func indices_in_category(category: String) -> Array:
	var out: Array = []
	for index in RECIPES.size():
		if String(RECIPES[index].get("category", "")) == category:
			out.append(index)
	return out


func reset() -> void:
	_fragments.clear()


func known(recipe_id: String) -> bool:
	var entry := recipe(recipe_id)
	if entry.is_empty():
		return false
	if bool(entry["base_known"]):
		return true
	return fragments_of(recipe_id).size() >= int(entry["fragments"])


func fragments_of(recipe_id: String) -> Array:
	return _fragments.get(recipe_id, [])


func progress_text(recipe_id: String) -> String:
	var entry := recipe(recipe_id)
	if entry.is_empty():
		return ""
	if bool(entry["base_known"]):
		return "기본 지식"
	return "조각 %d/%d" % [fragments_of(recipe_id).size(), int(entry["fragments"])]


func known_count() -> int:
	var total := 0
	for entry in RECIPES:
		if known(String(entry["id"])):
			total += 1
	return total


func total_count() -> int:
	return RECIPES.size()


func summary_text() -> String:
	return "지식 · %d/%d" % [known_count(), total_count()]


## 낮은 수준 API. 조각을 직접 넣는다. 이미 가진 조각이면 false.
func add_fragment_for(recipe_id: String, fragment_id: String) -> bool:
	var entry := recipe(recipe_id)
	if entry.is_empty() or fragment_id.is_empty():
		return false
	var current := fragments_of(recipe_id)
	if current.has(fragment_id):
		return false
	var updated := current.duplicate()
	updated.append(fragment_id)
	_fragments[recipe_id] = updated
	return true


## 획득 경로 → 조각 배정. 결과: {"recipe_id", "fragment_id", "added"}
func collect(source_kind: String, source_id: String, world_seed: int = 0) -> Dictionary:
	var pool: Array = SOURCE_POOLS.get(source_kind, [])
	if pool.is_empty() or source_id.is_empty():
		return {}
	var pick := String(pool[_hash(source_id, world_seed) % pool.size()])
	var fragment_id := "%s:%s" % [pick, source_id]
	return {
		"recipe_id": pick,
		"fragment_id": fragment_id,
		"added": add_fragment_for(pick, fragment_id),
	}


## 저장/이어하기용 직렬화. 조각 ID만 있으면 복원된다.
func to_dict() -> Dictionary:
	var data := {}
	for recipe_id in _fragments:
		data[recipe_id] = (fragments_of(recipe_id) as Array).duplicate()
	return {"recipes": data}


func from_dict(data: Dictionary) -> void:
	reset()
	var recipes: Dictionary = data.get("recipes", {})
	for recipe_id in recipes:
		if recipe(String(recipe_id)).is_empty():
			continue
		var list: Array = []
		for fragment_id in recipes[recipe_id]:
			list.append(String(fragment_id))
		_fragments[String(recipe_id)] = list


static func _hash(text: String, world_seed: int) -> int:
	var value := absi(world_seed) % 2147483647
	for index in text.length():
		value = (value * 131 + text.unicode_at(index)) % 2147483647
	return value
