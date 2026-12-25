class_name PlanetData
extends RefCounted

## 행성 하나의 데이터 정의.
## 우주에서 보이는 축소판과 상세 행성 맵이 같은 데이터(높이 샘플, 특징)를 쓴다.
## 높이 샘플과 특징 배치는 행성마다 고정된 시드로 생성되어 매번 바뀌지 않는다.

enum Kind {
	ICE,
	METHANE,
	ROCKY,
}

const FEATURE_CRYSTAL := "crystal"   # 자원 결정 군집
const FEATURE_CRATER := "crater"
const FEATURE_ICE_SPIRE := "ice_spire"
const FEATURE_ROCK := "rock"
const FEATURE_VENT := "vent"

var display_name: String
var kind: int
var surface_color: Color
var surface_color2: Color
var accent_color: Color
var atmosphere_color: Color
var sky_top_color: Color
var sky_bottom_color: Color
var radius: float
var gravity_scale: float
var terrain_seed: int
var space_position: Vector2
var height_samples := PackedFloat32Array()   # 0..1, 360도 등분 샘플
var features: Array = []                     # {angle, kind, size}

const DEFAULTS := [
	{
		"name": "케르반", "kind": Kind.ICE,
		"surface": Color(0.55, 0.8, 0.85), "surface2": Color(0.9, 0.97, 1.0), "accent": Color(0.75, 0.95, 1.0),
		"atmo": Color(0.6, 0.9, 1.0),
		"sky_top": Color(0.16, 0.28, 0.42), "sky_bottom": Color(0.55, 0.75, 0.85),
		"radius": 70.0, "gravity": 0.8, "seed": 11, "pos": Vector2(520, 340),
	},
	{
		"name": "메티아", "kind": Kind.METHANE,
		"surface": Color(0.2, 0.55, 0.45), "surface2": Color(0.35, 0.75, 0.4), "accent": Color(0.65, 1.0, 0.72),
		"atmo": Color(0.4, 0.9, 0.6),
		"sky_top": Color(0.08, 0.22, 0.2), "sky_bottom": Color(0.35, 0.6, 0.45),
		"radius": 95.0, "gravity": 0.65, "seed": 23, "pos": Vector2(1500, 640),
	},
	{
		"name": "로카", "kind": Kind.ROCKY,
		"surface": Color(0.65, 0.4, 0.25), "surface2": Color(0.45, 0.28, 0.16), "accent": Color(1.0, 0.78, 0.5),
		"atmo": Color(1.0, 0.6, 0.35),
		"sky_top": Color(0.25, 0.14, 0.12), "sky_bottom": Color(0.75, 0.45, 0.28),
		"radius": 120.0, "gravity": 1.1, "seed": 37, "pos": Vector2(2350, 260),
	},
]


func _init(def: Dictionary = {}) -> void:
	display_name = def.get("name", "행성")
	kind = int(def.get("kind", Kind.ROCKY))
	surface_color = def.get("surface", Color(0.5, 0.5, 0.5))
	surface_color2 = def.get("surface2", Color(0.8, 0.8, 0.8))
	accent_color = def.get("accent", Color(1.0, 1.0, 1.0))
	atmosphere_color = def.get("atmo", Color(0.7, 0.8, 1.0))
	sky_top_color = def.get("sky_top", Color(0.1, 0.15, 0.3))
	sky_bottom_color = def.get("sky_bottom", Color(0.4, 0.5, 0.6))
	radius = float(def.get("radius", 80.0))
	gravity_scale = float(def.get("gravity", 1.0))
	terrain_seed = int(def.get("seed", 1))
	space_position = def.get("pos", Vector2.ZERO)
	_generate_height_samples()
	_generate_features()


## 상세 맵 가로 폭 (행성 둘레를 펼친 길이).
func map_width() -> float:
	return radius * TAU * Tuning.DETAIL_SCALE


## 360도 어느 각도의 지형 높이 샘플 (0..1). 샘플 경계에서 둘레 방향으로 이어진다.
func sample_height_at(angle: float) -> float:
	if height_samples.is_empty():
		return 0.5
	var t := fposmod(angle, TAU) / TAU * float(Tuning.SAMPLE_COUNT)
	var i := int(t) % Tuning.SAMPLE_COUNT
	var j := (i + 1) % Tuning.SAMPLE_COUNT
	return lerpf(height_samples[i], height_samples[j], t - floor(t))


## 행성 둘레 위의 각도를 상세 맵 x좌표로 변환.
func feature_x(angle: float) -> float:
	return fposmod(angle, TAU) / TAU * map_width()


# 정수 배파 정현파 합이라 0도와 360도 높이가 정확히 이어진다 (랩어라운드 안전).
func _generate_height_samples() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain_seed
	var waves := [[2, 0.42], [3, 0.26], [5, 0.16], [7, 0.1], [11, 0.06]]
	var phases := PackedFloat32Array()
	for w in waves:
		phases.append(rng.randf() * TAU)
	height_samples.resize(Tuning.SAMPLE_COUNT)
	for i in Tuning.SAMPLE_COUNT:
		var a := TAU * float(i) / float(Tuning.SAMPLE_COUNT)
		var h := 0.0
		for j in waves.size():
			h += float(waves[j][1]) * sin(float(waves[j][0]) * a + phases[j])
		height_samples[i] = clampf(h * 0.5 + 0.5, 0.0, 1.0)


func _generate_features() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain_seed * 7 + 13
	features.clear()
	var pool: Array = []
	match kind:
		Kind.ICE:
			pool = [FEATURE_CRYSTAL, FEATURE_ICE_SPIRE, FEATURE_ROCK, FEATURE_CRYSTAL, FEATURE_ICE_SPIRE]
		Kind.METHANE:
			pool = [FEATURE_VENT, FEATURE_ROCK, FEATURE_CRYSTAL, FEATURE_VENT, FEATURE_ROCK]
		_:
			pool = [FEATURE_CRATER, FEATURE_ROCK, FEATURE_VENT, FEATURE_CRYSTAL, FEATURE_ROCK]
	var count := 14
	for i in count:
		var angle := TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / float(count)
		features.append({
			"angle": fposmod(angle, TAU),
			"kind": pool[rng.randi() % pool.size()],
			"size": rng.randf_range(0.6, 1.5),
		})
	# 중거리 LOD에서 눈에 띄는 큰 크레이터 3개.
	for i in 3:
		features.append({
			"angle": fposmod(rng.randf() * TAU, TAU),
			"kind": FEATURE_CRATER,
			"size": rng.randf_range(1.6, 2.4),
		})
	# 자원 결정은 최소 2곳 보장 (축소판과 상세 맵 모두 같은 각도에 표시).
	for i in 2:
		features.append({
			"angle": fposmod(rng.randf() * TAU, TAU),
			"kind": FEATURE_CRYSTAL,
			"size": rng.randf_range(0.9, 1.4),
		})
