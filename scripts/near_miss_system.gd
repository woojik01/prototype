class_name NearMissSystem
extends RefCounted

## 고속 근접 통과 판정기. 렌더링·충돌 응답·보상과 분리된 상태 기계다.
##
## 우주선과 장애물의 이전/현재 위치를 받아 같은 시간 구간의 상대 선분을 검사한다.
## 근접 구역에 진입했다는 사실만으로 보상하지 않고, 밖에서 접근한 뒤 이탈이
## 확인될 때 한 번만 이벤트를 만든다. 접촉한 프레임에는 어떤 보상도 커밋하지 않는다.

var chain := 0
var chain_remaining := 0.0
var best_chain := 0

var _states: Dictionary = {}
var _time := 0.0


func reset() -> void:
	_states.clear()
	chain = 0
	chain_remaining = 0.0
	best_chain = 0
	_time = 0.0


func get_chain() -> int:
	return chain


func get_chain_remaining() -> float:
	return chain_remaining


func get_best_chain() -> int:
	return best_chain


func state_count() -> int:
	return _states.size()


func has_state(body_id: String) -> bool:
	return _states.has(body_id)


## 기존 충돌 응답이 판정한 접촉을 알려 체인과 해당 통과 상태를 닫는다.
func register_collision(body_id: String) -> bool:
	var had_chain := chain > 0
	chain = 0
	chain_remaining = 0.0
	if not body_id.is_empty():
		var state: Dictionary = _states.get(body_id, _new_state())
		_mark_completed(state)
		state["last_seen"] = _time
		_states[body_id] = state
	return had_chain


## 한 물리 프레임의 상대 이동을 검사한다.
##
## bodies의 각 항목:
## - id: String (필수)
## - position: Vector2 (현재 장애물 위치, 필수)
## - previous_position: Vector2 (이전 장애물 위치, 기본값은 현재 위치)
## - hit_radius: float (우주선 반경을 포함한 충돌 반경, 필수)
## - velocity: Vector2 (장애물 속도, 선택)
## - display_name/body_type/zone: String (이벤트 설명, 선택)
##
## 반환값: events, collisions, chain, chain_remaining, chain_ended, chain_broken.
func update(delta: float, ship_from: Vector2, ship_to: Vector2, ship_velocity: Vector2, bodies: Array) -> Dictionary:
	var step := maxf(delta, 0.0)
	_time += step
	var chain_ended := false
	if chain > 0:
		chain_remaining = maxf(chain_remaining - step, 0.0)
		if chain_remaining <= 0.0:
			chain = 0
			chain_ended = true

	# 1단계에서 모든 상대 선분을 한 번만 계산한다. 충돌이 하나라도 있으면
	# 같은 프레임의 Near-Miss 이벤트를 모두 버려 보상과 충돌이 동시에 커밋되지 않게 한다.
	var records: Array = []
	var collisions: Array = []
	var seen: Dictionary = {}
	var ship_motion := ship_to - ship_from
	var ship_speed := ship_velocity.length()
	if ship_speed <= 0.001 and step > 0.0:
		ship_speed = ship_motion.length() / step
	for sample_value in bodies:
		if typeof(sample_value) != TYPE_DICTIONARY:
			continue
		var sample: Dictionary = sample_value
		var body_id := String(sample.get("id", ""))
		if body_id.is_empty() or seen.has(body_id):
			continue
		seen[body_id] = true
		var body_to: Vector2 = sample.get("position", ship_to)
		var body_from: Vector2 = sample.get("previous_position", body_to)
		var hit_radius := maxf(float(sample.get("hit_radius", 0.0)), 0.01)
		var relative_from := ship_from - body_from
		var relative_to := ship_to - body_to
		# 추적 중이 아닌 천체는 선분이 충돌 반경+Near-Miss gap 밖이면
		# swept Dictionary와 record를 만들지 않는다. 추적 중인 천체는 이탈·재무장
		# 상태까지 진행해야 하므로 원거리라도 검사에서 제외하지 않는다.
		var broad_radius := hit_radius + Tuning.NEAR_MISS_GAP
		if not _states.has(body_id) and segment_distance_squared(relative_from, relative_to, Vector2.ZERO) > broad_radius * broad_radius:
			continue
		var swept: Dictionary = segment_hits_circle(relative_from, relative_to, Vector2.ZERO, hit_radius)
		var start_distance := relative_from.length()
		var end_distance := relative_to.length()
		var minimum_distance := float(swept["distance"])
		var body_motion := body_to - body_from
		var relative_motion := ship_motion - body_motion
		var derived_relative_speed := relative_motion.length() / step if step > 0.0 else 0.0
		var body_velocity: Vector2 = sample.get("velocity", Vector2.ZERO)
		var relative_speed := maxf(derived_relative_speed, (ship_velocity - body_velocity).length())
		var closest_t := float(swept.get("closest_t", swept["t"]))
		var closest_world := body_from.lerp(body_to, closest_t) + Vector2(swept["point"])
		var contact_t := float(swept.get("contact_t", closest_t))
		var contact_world := body_from.lerp(body_to, contact_t) + Vector2(swept.get("contact_point", swept["point"]))
		var record := {
			"sample": sample,
			"id": body_id,
			"body_from": body_from,
			"body_to": body_to,
			"hit_radius": hit_radius,
			"swept": swept,
			"start_distance": start_distance,
			"end_distance": end_distance,
			"start_gap": start_distance - hit_radius,
			"end_gap": end_distance - hit_radius,
			"minimum_distance": minimum_distance,
			"minimum_gap": minimum_distance - hit_radius,
			"relative_motion": relative_motion,
			"ship_speed": ship_speed,
			"relative_speed": relative_speed,
			"qualified": step > 0.0 and ship_speed >= Tuning.NEAR_MISS_MIN_SPEED and relative_speed >= Tuning.NEAR_MISS_MIN_SPEED and relative_motion.length() > 0.001,
			"closest_world": closest_world,
			"contact_world": contact_world,
		}
		records.append(record)
		if bool(swept["hit"]):
			collisions.append(_collision_event(sample, body_id, contact_world, ship_speed, minimum_distance - hit_radius))

	if not collisions.is_empty():
		# 접촉한 천체만 완료 상태로 남기고, 멀리 있는 천체까지 매 프레임
		# 상태 객체를 만들지 않는다. 기존에 추적 중이던 상태의 관찰 시각만 갱신한다.
		for record_value in records:
			var record: Dictionary = record_value
			var body_id := String(record["id"])
			if bool(record["swept"]["hit"]):
				var hit_state: Dictionary = _states.get(body_id, _new_state())
				_mark_completed(hit_state)
				hit_state["last_seen"] = _time
				_states[body_id] = hit_state
			elif _states.has(body_id):
				var observed: Dictionary = _states[body_id]
				observed["last_seen"] = _time
		var chain_broken := chain > 0
		chain = 0
		chain_remaining = 0.0
		_expire_states(seen)
		return {
			"events": [],
			"collisions": collisions,
			"chain": chain,
			"chain_remaining": chain_remaining,
			"chain_ended": chain_ended,
			"chain_broken": chain_broken,
			"best_chain": best_chain,
		}

	# 2단계: 접촉이 없는 프레임만 접근·이탈 상태를 진행하고 보상을 커밋한다.
	var events: Array = []
	for record_value in records:
		var record: Dictionary = record_value
		var sample: Dictionary = record["sample"]
		var body_id := String(record["id"])
		var swept: Dictionary = record["swept"]
		var start_distance := float(record["start_distance"])
		var end_distance := float(record["end_distance"])
		var start_gap := float(record["start_gap"])
		var end_gap := float(record["end_gap"])
		var minimum_distance := float(record["minimum_distance"])
		var minimum_gap := float(record["minimum_gap"])
		var relative_motion: Vector2 = record["relative_motion"]
		var ship_speed_value := float(record["ship_speed"])
		var relative_speed := float(record["relative_speed"])
		var qualified := bool(record["qualified"])
		var closest_world: Vector2 = record["closest_world"]
		var state: Dictionary = _states.get(body_id, {})
		if not state.is_empty():
			state["last_seen"] = _time

		# 완료된 통과는 충분한 거리에서 두 프레임의 빈 관찰을 거친 뒤에만
		# 해제한다. 같은 프레임을 재생하거나 경계에서 왕복해도 중복 보상이 없다.
		if not state.is_empty() and bool(state.get("completed", false)):
			var far_observation := start_gap > Tuning.NEAR_MISS_RESET_GAP and end_gap > Tuning.NEAR_MISS_RESET_GAP and minimum_gap > Tuning.NEAR_MISS_GAP
			if far_observation:
				state["far_frames"] = int(state.get("far_frames", 0)) + 1
				if int(state["far_frames"]) >= 2:
					_states.erase(body_id)
			else:
				state["far_frames"] = 0
			continue

		# 저속으로 접근하거나 근접 구역에서 속도를 줄여 빠져나가는 꼼수를 막는다.
		if not qualified:
			if not state.is_empty() and bool(state.get("armed", false)):
				_mark_completed(state)
			elif end_gap > Tuning.NEAR_MISS_RESET_GAP:
				_states.erase(body_id)
			continue

		var armed := not state.is_empty() and bool(state.get("armed", false))
		if minimum_gap <= Tuning.NEAR_MISS_GAP:
			# 처음 근접 구역을 인식하는 선분은 반드시 바깥에서 안으로 향해야 한다.
			# 근접 구역 안에서 spawn한 뒤 나가는 이동은 절대 arm하지 않는다.
			var enters_from_outside := start_gap > Tuning.NEAR_MISS_GAP and start_distance > minimum_distance + 0.001
			if not armed:
				if not enters_from_outside:
					continue
				state = _new_state()
				_states[body_id] = state
				state["armed"] = true
				state["approached"] = true
				state["min_gap"] = minimum_gap
				state["min_speed"] = ship_speed_value
				state["min_relative_speed"] = relative_speed
				state["closest_position"] = closest_world
			elif minimum_gap < float(state.get("min_gap", INF)):
				state["min_gap"] = minimum_gap
				state["min_speed"] = ship_speed_value
				state["min_relative_speed"] = relative_speed
				state["closest_position"] = closest_world
		elif state.is_empty():
			# 멀리 떨어진 천체는 상태 객체를 할당하지 않는다.
			continue
		elif end_gap > Tuning.NEAR_MISS_RESET_GAP and not armed:
			_states.erase(body_id)
			continue

		if state.is_empty() or not bool(state.get("armed", false)):
			continue
		# 이탈은 현재 선분의 끝이 근접 구역 밖이고 거리가 증가할 때만 인정한다.
		var departure_closest_t := float(swept.get("closest_t", swept["t"]))
		var departing := end_distance > start_distance + 0.001 or (departure_closest_t < 0.999 and end_distance > minimum_distance + 0.001)
		if not bool(state.get("approached", false)) or not departing or end_gap <= Tuning.NEAR_MISS_GAP:
			continue
		var awarded_gap := float(state.get("min_gap", INF))
		var awarded_speed := float(state.get("min_speed", 0.0))
		var awarded_relative_speed := float(state.get("min_relative_speed", 0.0))
		if awarded_gap > Tuning.NEAR_MISS_GAP or awarded_speed < Tuning.NEAR_MISS_MIN_SPEED or awarded_relative_speed < Tuning.NEAR_MISS_MIN_SPEED:
			continue
		_mark_completed(state)
		chain += 1
		chain_remaining = Tuning.NEAR_MISS_CHAIN_WINDOW
		best_chain = maxi(best_chain, chain)
		var event := _event(sample, body_id, Vector2(state.get("closest_position", closest_world)), awarded_gap, awarded_speed, awarded_relative_speed)
		event["chain"] = chain
		event["chain_remaining"] = chain_remaining
		event["direction"] = relative_motion.normalized() if relative_motion.length_squared() > 0.000001 else ship_velocity.normalized()
		events.append(event)

	_expire_states(seen)
	return {
		"events": events,
		"collisions": collisions,
		"chain": chain,
		"chain_remaining": chain_remaining,
		"chain_ended": chain_ended,
		"chain_broken": false,
		"best_chain": best_chain,
	}


## 광역 단계에서만 쓰는 할당 없는 선분-원 중심 거리 계산.
static func segment_distance_squared(from: Vector2, to: Vector2, center: Vector2) -> float:
	var segment := to - from
	var length_squared := segment.length_squared()
	if length_squared <= 0.0001:
		return from.distance_squared_to(center)
	var closest_t := clampf((center - from).dot(segment) / length_squared, 0.0, 1.0)
	return (from + segment * closest_t).distance_squared_to(center)


## 이전→현재 선분과 원의 최소 거리. t는 선분 위의 최근접 지점이다.
## contact_t/contact_point는 실제 충돌 응답이 쓸 원 진입 지점이다.
static func segment_hits_circle(from: Vector2, to: Vector2, center: Vector2, radius: float) -> Dictionary:
	var segment := to - from
	var length_squared := segment.length_squared()
	var closest_t := 0.0
	if length_squared > 0.0001:
		closest_t = clampf((center - from).dot(segment) / length_squared, 0.0, 1.0)
	var closest := from + segment * closest_t
	var distance := closest.distance_to(center)
	var hit := distance <= radius
	var contact_t := closest_t
	var contact_point := closest
	if hit and length_squared > 0.0001:
		# |from + segment*t - center|^2 = radius^2의 첫 근을 구한다.
		# 시작점이 원 안이면 clamp로 t=0을 사용해 기존 이탈 예외를 보존한다.
		var offset := from - center
		var b := 2.0 * offset.dot(segment)
		var c := offset.length_squared() - radius * radius
		var discriminant := b * b - 4.0 * length_squared * c
		if discriminant >= 0.0:
			var root := sqrt(maxf(discriminant, 0.0))
			var entry := (-b - root) / (2.0 * length_squared)
			contact_t = clampf(entry, 0.0, 1.0)
			contact_point = from + segment * contact_t
	return {
		"hit": hit,
		"t": closest_t,
		"closest_t": closest_t,
		"point": closest,
		"distance": distance,
		"contact_t": contact_t,
		"contact_point": contact_point,
	}


func _expire_states(seen: Dictionary) -> void:
	# 스트리밍으로 사라진 천체의 상태는 오래 남기지 않는다.
	for body_id in _states.keys():
		if seen.has(body_id):
			continue
		var state: Dictionary = _states[body_id]
		if _time - float(state.get("last_seen", _time)) > Tuning.NEAR_MISS_STALE_TIME:
			_states.erase(body_id)


func _new_state() -> Dictionary:
	return {
		"armed": false,
		"completed": false,
		"far_frames": 0,
		"approached": false,
		"min_gap": INF,
		"min_speed": 0.0,
		"min_relative_speed": 0.0,
		"closest_position": Vector2.ZERO,
		"last_seen": _time,
	}


func _mark_completed(state: Dictionary) -> void:
	state["armed"] = false
	state["completed"] = true
	state["far_frames"] = 0
	state["approached"] = false


func _event(sample: Dictionary, body_id: String, position: Vector2, gap: float, speed: float, relative_speed: float) -> Dictionary:
	return {
		"body_id": body_id,
		"body_name": String(sample.get("display_name", sample.get("name", body_id))),
		"body_type": String(sample.get("body_type", "obstacle")),
		"zone": String(sample.get("zone", "")),
		"position": position,
		"distance": position.length(),
		"gap": maxf(gap, 0.0),
		"speed": speed,
		"relative_speed": relative_speed,
		"time": _time,
	}


func _collision_event(sample: Dictionary, body_id: String, position: Vector2, speed: float, gap: float) -> Dictionary:
	var event := _event(sample, body_id, position, gap, speed, speed)
	event["hit_radius"] = float(sample.get("hit_radius", 0.0))
	return event
