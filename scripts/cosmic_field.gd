class_name CosmicField
extends RefCounted

## R2 환경 단서. 지구로부터의 거리 d = |position| 만으로 결정되는 순수 계산이다.
##
## 이 파일의 함수는 상태도 난수 스트림도 갖지 않는다. 같은 좌표·같은 월드 시드는
## 항상 같은 값을 돌려주므로, 청크 생성·배경 별·물리·계기가 모두 같은 단서를
## 공유한다. 플레이어에게 방향을 알려주는 UI는 여기서도 만들지 않는다.

const ZONE_HOME := "home"
const ZONE_OUTER := "outer"
const ZONE_FRINGE := "fringe"
const ZONE_ABYSS := "abyss"
const ZONE_EDGE := "edge"


## 별 밀도 0..1. 거리에 대해 단조 비증가이며 존 경계에서 값이 튀지 않는다.
static func star_density(distance: float) -> float:
	var d := maxf(distance, 0.0)
	if d <= Tuning.STAR_DENSITY_HOME:
		return 1.0
	if d <= Tuning.STAR_DENSITY_OUTER:
		return lerpf(1.0, 0.60, smoothstep(Tuning.STAR_DENSITY_HOME, Tuning.STAR_DENSITY_OUTER, d))
	if d <= Tuning.STAR_DENSITY_FRINGE:
		return lerpf(0.60, 0.30, smoothstep(Tuning.STAR_DENSITY_OUTER, Tuning.STAR_DENSITY_FRINGE, d))
	if d <= Tuning.STAR_DENSITY_ABYSS:
		return lerpf(0.30, 0.08, smoothstep(Tuning.STAR_DENSITY_FRINGE, Tuning.STAR_DENSITY_ABYSS, d))
	var beyond := lerpf(0.08, Tuning.STAR_DENSITY_EDGE_FLOOR, smoothstep(Tuning.STAR_DENSITY_ABYSS, Tuning.STAR_DENSITY_ABYSS + 12000.0, d))
	return maxf(beyond, Tuning.STAR_DENSITY_EDGE_FLOOR)


static func zone_of(distance: float) -> String:
	var d := maxf(distance, 0.0)
	if d <= Tuning.STAR_DENSITY_HOME:
		return ZONE_HOME
	if d <= Tuning.STAR_DENSITY_OUTER:
		return ZONE_OUTER
	if d <= Tuning.STAR_DENSITY_FRINGE:
		return ZONE_FRINGE
	if d <= Tuning.STAR_DENSITY_ABYSS:
		return ZONE_ABYSS
	return ZONE_EDGE


## 계기 잡음 0..1. 방향이 아니라 정밀도다. 정착권은 0, 우주 끝은 1에 가깝다.
static func nav_noise(distance: float) -> float:
	var d := maxf(distance, 0.0)
	return smoothstep(Tuning.NAV_NOISE_HOME, Tuning.STAR_DENSITY_ABYSS, d)


## 경계 지역 조향 관성 이상 계수. 1.0이면 평범한 조작, 0.82면 최대 회전이 18% 느려진다.
static func turn_scale(distance: float) -> float:
	var d := maxf(distance, 0.0)
	return lerpf(1.0, Tuning.TURN_ANOMALY_FLOOR, smoothstep(Tuning.STAR_DENSITY_OUTER, Tuning.STAR_DENSITY_ABYSS, d))


## R10: 항성계는 청크가 아니라 시스템 셀(11,000px)이 소유한다. 청크는 지나가는
## 풍경(성단·성운·소행성대·잔해·빈 구역)만 맡는다. 합은 1.0이다.
static func chunk_weights(density: float) -> Dictionary:
	var den := clampf(density, 0.0, 1.0)
	var weights := {
		"cluster": 0.12 * den,
		"nebula": 0.12 * (0.4 + 0.6 * den),
		"meteor": 0.20 * (1.3 - 0.3 * den),
		"rogue": 0.14 * (1.3 - 0.3 * den),
		"derelict": 0.12 * (1.2 - 0.2 * den),
	}
	var used := 0.0
	for key in weights:
		used += float(weights[key])
	weights["empty"] = maxf(1.0 - used, 0.0)
	return weights


## 시스템 셀 하나에 항성계가 존재할 확률. 별 밀도에 대해 단조 증가하며,
## 존 경계에서 값이 튀지 않는다(밀도 자체가 연속이므로).
static func system_chance(density: float) -> float:
	var den := clampf(density, 0.0, 1.0)
	return lerpf(0.28, 0.94, den)


## 청크 하나가 미지 물질(엑시움) 신호를 추가로 품을 확률. 별이 적은 곳일수록 높다.
static func exium_chance(density: float) -> float:
	var den := clampf(density, 0.0, 1.0)
	return clampf(0.24 * (0.6 + 0.8 * (1.0 - den)), 0.10, 0.45)


## 경계 지역 중력 이상 가속(px/s²). 매듭(tidal knot) 합성장이다.
## 위치와 월드 시드만으로 결정되며, d < 60000에서는 정확히 영벡터다.
static func gravity_at(position: Vector2, world_seed: int = 0) -> Vector2:
	var amplitude := smoothstep(Tuning.STAR_DENSITY_OUTER, Tuning.STAR_DENSITY_ABYSS, position.length()) * Tuning.GRAVITY_ANOMALY_MAX
	if amplitude <= 0.001:
		return Vector2.ZERO
	var cell := Tuning.GRAVITY_ANOMALY_CELL
	var radius := Tuning.GRAVITY_ANOMALY_RADIUS
	var base_x := floori(position.x / cell)
	var base_y := floori(position.y / cell)
	var total := Vector2.ZERO
	for ox in range(-1, 2):
		for oy in range(-1, 2):
			var gx := base_x + ox
			var gy := base_y + oy
			var jitter_x := float(_hash(gx, gy, world_seed + 1) % 6001) - 3000.0
			var jitter_y := float(_hash(gx, gy, world_seed + 7) % 6001) - 3000.0
			var center := Vector2(float(gx) + 0.5, float(gy) + 0.5) * cell + Vector2(jitter_x, jitter_y)
			var to_center := center - position
			var distance := to_center.length()
			if distance >= radius:
				continue
			var falloff := 1.0 - distance / radius
			var angle := float(_hash(gx, gy, world_seed + 13) % 628319) / 100000.0
			total += Vector2.from_angle(angle) * (falloff * falloff)
	return total.limit_length(1.0) * amplitude


static func _hash(x: int, y: int, salt: int) -> int:
	var mixed := x * 73856093
	mixed ^= y * 19349663
	mixed ^= salt * 83492791
	return absi(mixed) % 2147483647
