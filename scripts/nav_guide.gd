class_name NavGuide
extends RefCounted

## R12 항로 안내. 목적지를 강제하지 않고, 지금 갈 수 있는 곳의 **방향과 거리**만 알려준다.
##
## 안내 대상은 착륙 가능한 천체를 먼저, 그다음 회수 가능한 천체를 가까운 순서로 놓는다.
## 화면 밖 대상은 화면 가장자리에 화살표로 고정하고, 화면 안 대상은 그 자리에 표시한다.
## 계산은 전부 순수 함수라 렌더 없이 검증할 수 있다(nav_guide는 그리지 않는다).

const CATEGORY_LANDABLE := "landable"
const CATEGORY_DOCKABLE := "dockable"
const EDGE_MARGIN := 78.0
const ARROW_TIP := 16.0
const ARROW_BACK := 10.0
const ARROW_HALF_WIDTH := 9.0


static func category_text(category: String) -> String:
	return "착륙" if category == CATEGORY_LANDABLE else "회수"


## 안내 후보. 착륙 가능 → 회수 가능, 각 묶음 안에서는 가까운 순서다.
static func candidates(bodies: Array, from: Vector2) -> Array:
	var entries: Array = []
	for body in bodies:
		if body == null or not is_instance_valid(body):
			continue
		var data = body.get("data")
		if data == null:
			continue
		var category := ""
		if bool(data.landable):
			category = CATEGORY_LANDABLE
		elif bool(data.dockable):
			category = CATEGORY_DOCKABLE
		if category.is_empty():
			continue
		entries.append({
			"id": String(data.id),
			"name": String(data.display_name),
			"kind": String(data.kind_text()),
			"category": category,
			"distance": from.distance_to(body.position),
			"position": body.position,
			"radius": float(data.radius),
		})
	entries.sort_custom(func(a, b) -> bool: return float(a["distance"]) < float(b["distance"]))
	var landable: Array = []
	var dockable: Array = []
	for entry in entries:
		if String(entry["category"]) == CATEGORY_LANDABLE:
			landable.append(entry)
		else:
			dockable.append(entry)
	return landable + dockable


## 후보 목록에서 id를 찾는다. 없으면 첫 후보(가장 가까운 착륙 가능 천체).
static func resolve(candidates_list: Array, target_id: String) -> Dictionary:
	if candidates_list.is_empty():
		return {}
	if not target_id.is_empty():
		for entry in candidates_list:
			if String(entry["id"]) == target_id:
				return entry
	return candidates_list[0]


## 다음 후보 id. 마지막이면 처음으로 돌아온다. 비어 있으면 "".
static func next_id(candidates_list: Array, current_id: String) -> String:
	if candidates_list.is_empty():
		return ""
	var index := 0
	for i in candidates_list.size():
		if String(candidates_list[i]["id"]) == current_id:
			index = (i + 1) % candidates_list.size()
			return String(candidates_list[index]["id"])
	return String(candidates_list[0]["id"])


## 화면 표시 위치. 화면 안이면 대상 자리, 밖이면 화면 가장자리에 붙인 자리다.
static func marker(ship_screen: Vector2, target_screen: Vector2, viewport_size: Vector2, margin: float = EDGE_MARGIN) -> Dictionary:
	var inner := Rect2(
		Vector2(margin, margin),
		Vector2(maxf(viewport_size.x - margin * 2.0, 1.0), maxf(viewport_size.y - margin * 2.0, 1.0))
	)
	var angle := (target_screen - ship_screen).angle()
	if inner.has_point(target_screen):
		return {"onscreen": true, "position": target_screen, "angle": angle}
	return {"onscreen": false, "position": _ray_rect_exit(ship_screen, target_screen - ship_screen, inner), "angle": angle}


## origin에서 direction 방향으로 나아갈 때 사각형 경계와 만나는 마지막 교점.
static func _ray_rect_exit(origin: Vector2, direction: Vector2, rect: Rect2) -> Vector2:
	if direction.length_squared() < 0.0001:
		return rect.get_center()
	var t_min := -INF
	var t_max := INF
	for axis in 2:
		var origin_axis: float = origin.x if axis == 0 else origin.y
		var dir_axis: float = direction.x if axis == 0 else direction.y
		var low: float = rect.position.x if axis == 0 else rect.position.y
		var high: float = rect.end.x if axis == 0 else rect.end.y
		if absf(dir_axis) < 0.000001:
			if origin_axis < low or origin_axis > high:
				return rect.get_center()
			continue
		var t1 := (low - origin_axis) / dir_axis
		var t2 := (high - origin_axis) / dir_axis
		if t1 > t2:
			var swap := t1
			t1 = t2
			t2 = swap
		t_min = maxf(t_min, t1)
		t_max = minf(t_max, t2)
	if t_max <= 0.0 or t_max < t_min:
		return rect.get_center()
	return origin + direction * t_max


## 가장자리 화살표 삼각형. 그리기와 테스트가 같은 정점을 쓴다.
static func arrow_points(position: Vector2, angle: float) -> PackedVector2Array:
	var direction := Vector2.from_angle(angle)
	var perpendicular := direction.orthogonal()
	var tip := position + direction * ARROW_TIP
	var back := position - direction * ARROW_BACK
	return PackedVector2Array([
		tip,
		back + perpendicular * ARROW_HALF_WIDTH,
		back - perpendicular * ARROW_HALF_WIDTH,
	])
