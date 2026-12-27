class_name NavGateLane
extends RefCounted

## M8 경계 항법 관문.
##
## 경계 드라이브로 고속 항해를 시작하면 지구에서 바깥으로 뻗은 항로에 관문이
## 결정론적으로 놓인다. 관문은 장애물이 아니라 "통과해야 안정화되는 링"이며,
## 링을 벗어난 채 관문면을 지나면 감속·연료·선체 페널티를 받는다.
## 배치와 판정은 모두 순수 계산이라 헤드리스 테스트에서 그대로 검증한다.

var active := false
## M8.1: 한 번이라도 항로가 시작됐는지. 드라이브를 껐다 켜도(true 유지)
## 관문 배치·통과 판정·보상이 초기화되지 않게 한다. reset()에서만 false가 된다.
var begun := false
var lane_angle := -PI * 0.5
var start_radius := 0.0
var spacing := Tuning.NAV_GATE_SPACING
var cleared := 0
var missed := 0
var seed_value := 0

var _gates: Array[Dictionary] = []
var _highest_index := -1


func begin(world_seed: int, ship_position: Vector2, heading: Vector2) -> void:
	seed_value = world_seed
	if ship_position.length_squared() > 1.0:
		lane_angle = ship_position.angle()
	elif heading.length_squared() > 0.0001:
		lane_angle = heading.angle()
	else:
		lane_angle = -PI * 0.5
	start_radius = ship_position.length() + Tuning.NAV_GATE_FIRST_DISTANCE
	_gates.clear()
	_highest_index = -1
	cleared = 0
	missed = 0
	active = true
	begun = true
	extend_to(start_radius + Tuning.NAV_GATE_LOOKAHEAD)


func stop() -> void:
	active = false


func reset() -> void:
	active = false
	begun = false
	_gates.clear()
	_highest_index = -1
	cleared = 0
	missed = 0
	start_radius = 0.0


func lane_direction() -> Vector2:
	return Vector2.from_angle(lane_angle)


func gate_radius(index: int) -> float:
	return start_radius + float(index) * spacing


## 관문 중심의 항로 수직 오프셋.
## 시드에 따라 위상이 정해지는 완만한 곡선이라 매 관문마다 조향이 필요하지만,
## 한 구간에서 요구되는 횡이동은 추력으로 충분히 감당할 수 있는 범위에 머문다.
func gate_offset(index: int) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(seed_value + 4211) % 2147483647
	var phase := rng.randf_range(0.0, TAU)
	var jitter_rng := RandomNumberGenerator.new()
	jitter_rng.seed = absi(seed_value + index * 7919 + 104729) % 2147483647
	var amplitude := (Tuning.NAV_GATE_OFFSET_MIN + Tuning.NAV_GATE_OFFSET_MAX) * 0.5
	var wave := sin(float(index) * 1.05 + phase) * (amplitude - Tuning.NAV_GATE_OFFSET_MIN * 0.5)
	var jitter := jitter_rng.randf_range(-0.12, 0.12) * amplitude
	return wave + jitter


func gate_center(index: int) -> Vector2:
	var direction := lane_direction()
	var lateral := Vector2(-direction.y, direction.x)
	return direction * gate_radius(index) + lateral * gate_offset(index)


## 항로 방향에 수직인 좌표(횡방향 오프셋).
func lane_lateral_of(point: Vector2) -> float:
	var direction := lane_direction()
	return point.dot(Vector2(-direction.y, direction.x))


func extend_to(radius: float) -> void:
	var guard := 0
	while gate_radius(_highest_index + 1) <= radius and guard < 256:
		guard += 1
		_highest_index += 1
		_gates.append({
			"index": _highest_index,
			"center": gate_center(_highest_index),
			"resolved": false,
		})


## 다음에 통과해야 할(아직 판정되지 않은) 관문 인덱스. 없으면 -1.
## 이미 지나친 관문은 후보에서 제외해 항로가 뒤로 꺾이지 않게 한다.
func next_gate_index(ship_position: Vector2) -> int:
	extend_to(ship_position.length() + Tuning.NAV_GATE_LOOKAHEAD)
	var direction := lane_direction()
	var current_radius := ship_position.dot(direction)
	var best := -1
	var best_distance := INF
	var fallback := -1
	var fallback_distance := INF
	for gate in _gates:
		if bool(gate["resolved"]):
			continue
		var index := int(gate["index"])
		var center: Vector2 = gate["center"]
		var distance := center.distance_squared_to(ship_position)
		if gate_radius(index) < current_radius - spacing * 0.2:
			if distance < fallback_distance:
				fallback_distance = distance
				fallback = index
			continue
		if distance < best_distance:
			best_distance = distance
			best = index
	if best >= 0:
		return best
	return fallback


## 이전 프레임 위치에서 현재 위치로 이동하는 동안 관문면을 지났는지 판정한다.
## 반환값: {"cleared": n, "missed": n, "last_index": i, "last_result": "cleared"/"missed"/""}
func update(previous_position: Vector2, position: Vector2) -> Dictionary:
	var result := {"cleared": 0, "missed": 0, "last_index": -1, "last_result": ""}
	if not active:
		return result
	extend_to(position.length() + Tuning.NAV_GATE_LOOKAHEAD)
	var direction := lane_direction()
	var previous_side := previous_position.dot(direction)
	var current_side := position.dot(direction)
	if current_side <= previous_side:
		return result
	for gate in _gates:
		if bool(gate["resolved"]):
			continue
		var index := int(gate["index"])
		var plane := gate_radius(index)
		if previous_side >= plane or current_side < plane:
			continue
		var span := current_side - previous_side
		var t := 0.0 if absf(span) < 0.0001 else clampf((plane - previous_side) / span, 0.0, 1.0)
		var crossing := previous_position.lerp(position, t)
		var center: Vector2 = gate["center"]
		var lateral := absf(lane_lateral_of(crossing) - lane_lateral_of(center))
		gate["resolved"] = true
		result["last_index"] = index
		if lateral <= Tuning.NAV_GATE_CAPTURE_RADIUS:
			cleared += 1
			result["cleared"] = int(result["cleared"]) + 1
			result["last_result"] = "cleared"
		else:
			missed += 1
			result["missed"] = int(result["missed"]) + 1
			result["last_result"] = "missed"
	return result


## 주어진 속도에서 다음 관문을 "반드시 통과할 수 있는" 배치인지 검사한다.
## 우주선은 추력(DRIVE_THRUST_ACCEL)으로만 속도 방향을 바꿀 수 있으므로,
## 관문 간 이동 시간 동안 얻을 수 있는 최대 횡방향 이동량을 예산으로 계산한다.
func gate_is_reachable(index: int, speed: float) -> bool:
	var previous_offset := gate_offset(index - 1) if index > 0 else 0.0
	var lateral := absf(gate_offset(index) - previous_offset)
	var required := maxf(lateral - 2.0 * Tuning.NAV_GATE_CAPTURE_RADIUS, 0.0)
	if required <= 0.001:
		return true
	var travel_time := spacing / maxf(speed, 1.0)
	var budget := Tuning.DRIVE_THRUST_ACCEL * travel_time * travel_time * 0.25
	return required <= budget * Tuning.NAV_GATE_FAIRNESS_MARGIN


func all_reachable(speed: float, count: int = 8) -> bool:
	extend_to(start_radius + spacing * float(count))
	for index in count:
		if not gate_is_reachable(index, speed):
			return false
	return true
