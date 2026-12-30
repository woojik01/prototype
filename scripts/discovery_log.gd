class_name DiscoveryLog
extends RefCounted

## R10 항해 일지. 플레이어가 **실제로 만난 것**만 남긴다.
##
## 규칙:
## - 발견하지 않은 항성계·행성은 목록에 없다(생성된 세계 전체를 나열하지 않는다).
## - 같은 대상을 다시 만나도 항목은 하나다. 첫 발견의 정보만 보존한다.
## - 발견 순서(`order`)를 남기므로 "최근 발견순" 정렬이 가능하다.
## - 저장은 각 항목을 배열로 압축한다. 키 이름을 반복하지 않아 v2 슬롯이 작게 유지된다.

const CATEGORY_SYSTEM := "systems"
const CATEGORY_PLANET := "planets"
const CATEGORY_LANDMARK := "landmarks"
const CATEGORY_RESOURCE := "resources"
const CATEGORIES := [CATEGORY_SYSTEM, CATEGORY_PLANET, CATEGORY_LANDMARK, CATEGORY_RESOURCE]

const SORT_RECENT := "recent"
const SORT_DISTANCE := "distance"

const LABELS := {
	CATEGORY_SYSTEM: "항성계",
	CATEGORY_PLANET: "행성",
	CATEGORY_LANDMARK: "랜드마크",
	CATEGORY_RESOURCE: "희귀 자원",
}

var _entries: Dictionary = {}
var _order := 0


func _init() -> void:
	reset()


func reset() -> void:
	_entries = {}
	for category in CATEGORIES:
		_entries[category] = {}
	_order = 0


func has(category: String, key: String) -> bool:
	if not _entries.has(category):
		return false
	return (_entries[category] as Dictionary).has(key)


## 공통 기록 경로. 이미 있으면 false(중복 계상 금지).
func record(category: String, key: String, name: String, detail: String, zone: String, distance: float) -> bool:
	if key.is_empty() or not _entries.has(category):
		return false
	var bucket: Dictionary = _entries[category]
	if bucket.has(key):
		return false
	_order += 1
	bucket[key] = {
		"key": key,
		"name": name,
		"detail": detail,
		"zone": zone,
		"distance": int(round(maxf(distance, 0.0))),
		"order": _order,
	}
	return true


func record_system(system: StarSystem, distance: float) -> bool:
	if system == null:
		return false
	var detail := "등급 %d · 행성 %d" % [system.grade, system.planet_count]
	if system.binary:
		detail += " · 쌍성"
	if system.has_belt:
		detail += " · 소행성대"
	return record(CATEGORY_SYSTEM, system.id, system.display_name, detail, system.zone, distance)


func record_planet(body: PlanetData, distance: float) -> bool:
	if body == null:
		return false
	var detail := String(PlanetData.KIND_DEFS.get(body.kind, {}).get("name", "")) if PlanetData.KIND_DEFS.has(body.kind) else ""
	if body.body_type == "moon":
		detail = "위성 · " + detail
	var zone := CosmicField.zone_of(body.space_position.length())
	return record(CATEGORY_PLANET, body.id, body.display_name, detail, zone, distance)


func record_landmark(key: String, label: String, planet_name: String, distance: float) -> bool:
	return record(CATEGORY_LANDMARK, key, label, "%s에서 조사" % planet_name, "", distance)


func record_resource(resource_id: String, distance: float) -> bool:
	var detail := "채집"
	return record(CATEGORY_RESOURCE, resource_id, ResourceCatalog.display_name(resource_id), detail, CosmicField.zone_of(distance), distance)


func entry(category: String, key: String) -> Dictionary:
	if not _entries.has(category):
		return {}
	return (_entries[category] as Dictionary).get(key, {})


## 정렬된 목록. recent는 최근 발견이 먼저, distance는 지구에서 가까운 순이다.
func entries(category: String, sort_mode: String = SORT_RECENT) -> Array:
	if not _entries.has(category):
		return []
	var out: Array = []
	for key in (_entries[category] as Dictionary):
		out.append((_entries[category] as Dictionary)[key])
	if sort_mode == SORT_DISTANCE:
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if int(a["distance"]) == int(b["distance"]):
				return int(a["order"]) > int(b["order"])
			return int(a["distance"]) < int(b["distance"])
		)
	else:
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["order"]) > int(b["order"])
		)
	return out


func count(category: String) -> int:
	if not _entries.has(category):
		return 0
	return (_entries[category] as Dictionary).size()


func total_count() -> int:
	var total := 0
	for category in CATEGORIES:
		total += count(category)
	return total


func category_label(category: String) -> String:
	return String(LABELS.get(category, category))


## 저장은 배열 압축형이다: [order, name, detail, zone, distance].
## R11: detail·zone은 항목마다 같은 문구가 반복되므로 문자열 풀에 한 번만 적고
## 인덱스로 가리킨다. 예전(v2 초기) 저장처럼 문자열이 그대로 들어 있는 배열도
## 그대로 읽으므로 마이그레이션에서 잃는 정보는 없다.
func to_dict() -> Dictionary:
	var detail_pool: Array = []
	var detail_slots: Dictionary = {}
	var zone_pool: Array = []
	var zone_slots: Dictionary = {}
	var out: Dictionary = {"order": _order}
	for category in CATEGORIES:
		var compacted: Dictionary = {}
		for key in (_entries[category] as Dictionary):
			var entry_data: Dictionary = (_entries[category] as Dictionary)[key]
			var detail := String(entry_data["detail"])
			var zone := String(entry_data["zone"])
			if not detail_slots.has(detail):
				detail_slots[detail] = detail_pool.size()
				detail_pool.append(detail)
			if not zone_slots.has(zone):
				zone_slots[zone] = zone_pool.size()
				zone_pool.append(zone)
			compacted[String(key)] = [
				int(entry_data["order"]),
				String(entry_data["name"]),
				int(detail_slots[detail]),
				int(zone_slots[zone]),
				int(entry_data["distance"]),
			]
		out[category] = compacted
	out["pool"] = {"detail": detail_pool, "zone": zone_pool}
	return out


## 풀 인덱스(v2 R11)와 문자열(v2 초기·v1 마이그레이션)을 모두 받아 문구로 되돌린다.
static func _resolve(pool: Array, value) -> String:
	match typeof(value):
		TYPE_INT, TYPE_FLOAT:
			var index := int(value)
			if index >= 0 and index < pool.size():
				return String(pool[index])
			return ""
		_:
			return String(value)


func from_dict(data: Dictionary) -> void:
	reset()
	if data.is_empty():
		return
	_order = int(data.get("order", 0))
	var pool: Dictionary = data.get("pool", {}) if typeof(data.get("pool", {})) == TYPE_DICTIONARY else {}
	var detail_pool: Array = pool.get("detail", []) if typeof(pool.get("detail", [])) == TYPE_ARRAY else []
	var zone_pool: Array = pool.get("zone", []) if typeof(pool.get("zone", [])) == TYPE_ARRAY else []
	for category in CATEGORIES:
		var source = data.get(category, {})
		if typeof(source) != TYPE_DICTIONARY:
			continue
		for key in source:
			var raw = source[key]
			if typeof(raw) != TYPE_ARRAY or (raw as Array).size() < 5:
				continue
			var bucket: Dictionary = _entries[category]
			var order := int(raw[0])
			bucket[String(key)] = {
				"key": String(key),
				"name": String(raw[1]),
				"detail": _resolve(detail_pool, raw[2]),
				"zone": _resolve(zone_pool, raw[3]),
				"distance": int(raw[4]),
				"order": order,
			}
			_order = maxi(_order, order)
