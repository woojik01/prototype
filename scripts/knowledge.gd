class_name Knowledge
extends RefCounted

## R3 발견형 제작. 레시피는 세계에서 조각을 모아야 열린다.
##
## 조각 배정은 결정론적이다. 같은 월드 시드·같은 대상은 항상 같은 레시피의 조각을
## 주고, 같은 조각은 두 번 계상되지 않는다. 그래서 같은 잔해를 반복해서 파는 것으로
## 해금하는 우회가 성립하지 않는다.

const SOURCE_DERELICT := "derelict"
const SOURCE_CLUSTER := "cluster"
const SOURCE_SIGNAL := "signal"
const SOURCE_LANDMARK := "landmark"

## 정비 3종은 파일럿이 원래 아는 기본 지식이다. 나머지는 발견해야 한다.
const RECIPES := [
	{
		"id": "oxygen", "display_name": "산소 정제", "stat": "oxygen", "stat_label": "산소",
		"resource_id": "ice", "resource_amount": 1, "restore": 40.0,
		"feedback": "산소 +40", "base_known": true, "fragments": 0, "sources": [],
	},
	{
		"id": "fuel", "display_name": "연료 합성", "stat": "fuel", "stat_label": "연료",
		"resource_id": "methane", "resource_amount": 1, "restore": 15.0,
		"feedback": "연료 +15", "base_known": true, "fragments": 0, "sources": [],
	},
	{
		"id": "hull", "display_name": "선체 보수", "stat": "hull", "stat_label": "선체",
		"resource_id": "iron_ore", "resource_amount": 1, "restore": 12.0,
		"feedback": "선체 +12", "base_known": true, "fragments": 0, "sources": [],
	},
	{
		"id": "signal_amplifier", "display_name": "신호 증폭기", "stat": "signal_amplifier", "stat_label": "신호 증폭기",
		"resource_id": "iron_ore", "resource_amount": 2, "restore": 1.0,
		"feedback": "신호 증폭기 완성 · 엑시움 신호를 더 멀리서 회수", "base_known": false, "fragments": 2, "sources": [],
	},
	{
		"id": "long_scanner", "display_name": "장거리 스캐너", "stat": "long_scanner", "stat_label": "장거리 스캐너",
		"resource_id": "iron_ore", "resource_amount": 3, "restore": 1.0,
		"feedback": "장거리 스캐너 완성 · 주변 우주를 한 겹 더 읽는다", "base_known": false, "fragments": 2, "sources": [],
	},
	{
		"id": "drive_mk1", "display_name": "경계 드라이브", "stat": "drive", "stat_label": "경계 드라이브",
		"resource_id": "exium", "resource_amount": 2, "restore": 1.0,
		"feedback": "경계 드라이브 제작 완료 · Q 키(모바일: 드라이브 버튼)로 켜기", "base_known": false, "fragments": 3, "sources": [],
	},
	{
		"id": "drive_mk2", "display_name": "드라이브 개량 I", "stat": "drive_upgrade_1", "stat_label": "드라이브 개량 I",
		"resource_id": "exium", "resource_amount": 3, "restore": 1.0,
		"feedback": "드라이브 개량 I · 최고 속도 +800 · 연료 소모 -20%", "base_known": false, "fragments": 2, "sources": [],
	},
	{
		"id": "drive_mk3", "display_name": "드라이브 개량 II", "stat": "drive_upgrade_2", "stat_label": "드라이브 개량 II",
		"resource_id": "exium", "resource_amount": 4, "restore": 1.0,
		"feedback": "드라이브 개량 II · 최고 속도 +1,200 · 경계 조향 이상 절반 상쇄", "base_known": false, "fragments": 3, "sources": [],
	},
	{
		"id": "silicate_seal", "display_name": "규화물 실런트", "stat": "hull", "stat_label": "선체",
		"resource_id": "silicate", "resource_amount": 1, "restore": 16.0,
		"feedback": "규화물 실런트 · 선체 +16", "base_known": false, "fragments": 2, "sources": [],
	},
	{
		"id": "sulfur_fuel", "display_name": "황 연료", "stat": "fuel", "stat_label": "연료",
		"resource_id": "sulfur", "resource_amount": 1, "restore": 22.0,
		"feedback": "황 연료 · 연료 +22", "base_known": false, "fragments": 2, "sources": [],
	},
	{
		"id": "crystal_oxygen", "display_name": "수정 산소 정제", "stat": "oxygen", "stat_label": "산소",
		"resource_id": "crystal", "resource_amount": 1, "restore": 55.0,
		"feedback": "수정 산소 정제 · 산소 +55", "base_known": false, "fragments": 2, "sources": [],
	},
]

## 획득 경로별로 나올 수 있는 레시피. 결정론적 해시로 하나를 고른다.
const SOURCE_POOLS := {
	SOURCE_DERELICT: ["signal_amplifier", "drive_mk1", "silicate_seal"],
	SOURCE_CLUSTER: ["long_scanner", "drive_mk1", "crystal_oxygen"],
	SOURCE_SIGNAL: ["signal_amplifier", "drive_mk2", "sulfur_fuel"],
	SOURCE_LANDMARK: ["long_scanner", "drive_mk2", "drive_mk3", "silicate_seal"],
}

const DRIVE_ID := "drive_mk1"
const DRIVE_UPGRADE_IDS := ["drive_mk2", "drive_mk3"]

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
