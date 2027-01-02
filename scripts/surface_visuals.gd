class_name SurfaceVisuals
extends RefCounted

## R14 표면 시각 프로필.
##
## 바이옴마다 "지면 결", 배경 실루엣, 대기 입자, 중경 오브젝트, 원경 능선 높이가
## 모두 다르다. 색만 바꾸는 차별화를 피하기 위해 네 가지 축을 각각 따로 정의한다.
##
##  - pattern  : 지면에 그리는 결(균열·사구·현무암 육각·수정 면 ...)
##  - backdrop : 원경 실루엣 스타일(빙벽·화산 원뿔·메사·수정 첨탑 ...)
##  - ambient  : 화면에 흐르는 입자(눈·재·먼지·포자·불티·안개 ...)
##  - objects  : 지면 위에 서는 중경 오브젝트(얼음 첨탑·수정 군락·바위 ...)
##
## 모든 값은 순수 데이터이고, 배치는 행성 시드에서 결정론적으로 나온다.

const PATTERN_ICE_VEINS := "ice_veins"
const PATTERN_RIFT_LINES := "rift_lines"
const PATTERN_MARSH_POOLS := "marsh_pools"
const PATTERN_CRYSTAL_FACETS := "crystal_facets"
const PATTERN_CRATER_FIELD := "crater_field"
const PATTERN_STRATA_BANDS := "strata_bands"
const PATTERN_SHARD_GROUND := "shard_ground"
const PATTERN_GLASS_RIPPLE := "glass_ripple"
const PATTERN_LAVA_CRACKS := "lava_cracks"
const PATTERN_ASH_DRIFT := "ash_drift"
const PATTERN_WAVE_LINES := "wave_lines"
const PATTERN_SALT_CRACKS := "salt_cracks"
const PATTERN_DUNE_RIPPLE := "dune_ripple"
const PATTERN_CANYON_STRATA := "canyon_strata"
const PATTERN_GRAVEL := "gravel"

const BACKDROP_GLACIER_WALL := "glacier_wall"
const BACKDROP_RIFT_WALL := "rift_wall"
const BACKDROP_GAS_SPIRES := "gas_spires"
const BACKDROP_CRYSTAL_SPIRES := "crystal_spires"
const BACKDROP_CRATER_RIMS := "crater_rims"
const BACKDROP_RIDGE_SPIKES := "ridge_spikes"
const BACKDROP_SHARD_SPIRES := "shard_spires"
const BACKDROP_DUNE_CURVE := "dune_curve"
const BACKDROP_VOLCANO_CONE := "volcano_cone"
const BACKDROP_ASH_HILLS := "ash_hills"
const BACKDROP_SEA_STACK := "sea_stack"
const BACKDROP_SALT_MESA := "salt_mesa"
const BACKDROP_MESA_WALLS := "mesa_walls"
const BACKDROP_LOW_HILLS := "low_hills"

const AMBIENT_SNOW := "snow"
const AMBIENT_SPORES := "spores"
const AMBIENT_MOTES := "motes"
const AMBIENT_DUST := "dust"
const AMBIENT_GLITTER := "glitter"
const AMBIENT_EMBERS := "embers"
const AMBIENT_ASH := "ash"
const AMBIENT_MIST := "mist"
const AMBIENT_SAND := "sand"
const AMBIENT_HAZE := "haze"

## 중경 오브젝트 종류. 그리기는 planet_scene._draw_surface_objects()가 맡는다.
const OBJECT_ICE_SPIKE := "ice_spike"
const OBJECT_ICE_SLAB := "ice_slab"
const OBJECT_ICE_BOULDER := "ice_boulder"
const OBJECT_REED := "reed"
const OBJECT_GAS_VENT := "gas_vent"
const OBJECT_CRYSTAL_CLUSTER := "crystal_cluster"
const OBJECT_STONE := "stone"
const OBJECT_BOULDER := "boulder"
const OBJECT_ROCK_CHUNK := "rock_chunk"
const OBJECT_SHARD := "shard"
const OBJECT_GLASS_SHARD := "glass_shard"
const OBJECT_DUNE_MOUND := "dune_mound"
const OBJECT_BASALT_CHUNK := "basalt_chunk"
const OBJECT_LAVA_STONE := "lava_stone"
const OBJECT_ASH_HEAP := "ash_heap"
const OBJECT_SEA_STACK := "sea_stack"
const OBJECT_SALT_CRYSTAL := "salt_crystal"
const OBJECT_MESA_STONE := "mesa_stone"

## 프로필. 바이옴 15종 전부 서로 다른 조합을 갖는다.
const PROFILES := {
	"ice_shelf": {
		"pattern": PATTERN_ICE_VEINS, "backdrop": BACKDROP_GLACIER_WALL, "ambient": AMBIENT_SNOW,
		"objects": [OBJECT_ICE_SPIKE, OBJECT_ICE_SLAB, OBJECT_ICE_SPIKE, OBJECT_ICE_BOULDER],
		"object_density": 0.010, "ridge_height": 0.34, "ridge_layers": 3,
		"pattern_tint": Color(0.86, 0.96, 1.0, 0.22), "beacon": Color(0.72, 0.92, 1.0),
		"fog": Color(0.52, 0.74, 0.90), "fog_strength": 0.30,
	},
	"glacier_rift": {
		"pattern": PATTERN_RIFT_LINES, "backdrop": BACKDROP_RIFT_WALL, "ambient": AMBIENT_SNOW,
		"objects": [OBJECT_ICE_SPIKE, OBJECT_ICE_BOULDER, OBJECT_ICE_SLAB],
		"object_density": 0.012, "ridge_height": 0.42, "ridge_layers": 3,
		"pattern_tint": Color(0.60, 0.84, 0.96, 0.26), "beacon": Color(0.68, 0.88, 1.0),
		"fog": Color(0.40, 0.62, 0.82), "fog_strength": 0.34,
	},
	"gas_marsh": {
		"pattern": PATTERN_MARSH_POOLS, "backdrop": BACKDROP_GAS_SPIRES, "ambient": AMBIENT_SPORES,
		"objects": [OBJECT_REED, OBJECT_GAS_VENT, OBJECT_REED, OBJECT_STONE],
		"object_density": 0.014, "ridge_height": 0.22, "ridge_layers": 3,
		"pattern_tint": Color(0.62, 0.94, 0.72, 0.20), "beacon": Color(0.66, 1.0, 0.76),
		"fog": Color(0.36, 0.66, 0.48), "fog_strength": 0.40,
	},
	"crystal_grove": {
		"pattern": PATTERN_CRYSTAL_FACETS, "backdrop": BACKDROP_CRYSTAL_SPIRES, "ambient": AMBIENT_MOTES,
		"objects": [OBJECT_CRYSTAL_CLUSTER, OBJECT_SHARD, OBJECT_CRYSTAL_CLUSTER, OBJECT_STONE],
		"object_density": 0.013, "ridge_height": 0.30, "ridge_layers": 3,
		"pattern_tint": Color(0.72, 1.0, 0.94, 0.22), "beacon": Color(0.80, 1.0, 0.96),
		"fog": Color(0.34, 0.62, 0.56), "fog_strength": 0.32,
	},
	"crater_plain": {
		"pattern": PATTERN_CRATER_FIELD, "backdrop": BACKDROP_CRATER_RIMS, "ambient": AMBIENT_DUST,
		"objects": [OBJECT_BOULDER, OBJECT_ROCK_CHUNK, OBJECT_ROCK_CHUNK, OBJECT_STONE],
		"object_density": 0.011, "ridge_height": 0.20, "ridge_layers": 3,
		"pattern_tint": Color(0.90, 0.74, 0.52, 0.18), "beacon": Color(0.94, 0.78, 0.56),
		"fog": Color(0.60, 0.44, 0.30), "fog_strength": 0.26,
	},
	"rock_ridge": {
		"pattern": PATTERN_STRATA_BANDS, "backdrop": BACKDROP_RIDGE_SPIKES, "ambient": AMBIENT_DUST,
		"objects": [OBJECT_ROCK_CHUNK, OBJECT_MESA_STONE, OBJECT_BOULDER],
		"object_density": 0.012, "ridge_height": 0.46, "ridge_layers": 3,
		"pattern_tint": Color(0.84, 0.66, 0.46, 0.20), "beacon": Color(0.92, 0.72, 0.50),
		"fog": Color(0.50, 0.36, 0.28), "fog_strength": 0.30,
	},
	"shard_field": {
		"pattern": PATTERN_SHARD_GROUND, "backdrop": BACKDROP_SHARD_SPIRES, "ambient": AMBIENT_MOTES,
		"objects": [OBJECT_CRYSTAL_CLUSTER, OBJECT_SHARD, OBJECT_STONE, OBJECT_SHARD],
		"object_density": 0.014, "ridge_height": 0.38, "ridge_layers": 3,
		"pattern_tint": Color(0.78, 1.0, 0.98, 0.24), "beacon": Color(0.84, 1.0, 0.98),
		"fog": Color(0.36, 0.58, 0.62), "fog_strength": 0.30,
	},
	"glass_dune": {
		"pattern": PATTERN_GLASS_RIPPLE, "backdrop": BACKDROP_DUNE_CURVE, "ambient": AMBIENT_GLITTER,
		"objects": [OBJECT_GLASS_SHARD, OBJECT_DUNE_MOUND, OBJECT_GLASS_SHARD],
		"object_density": 0.010, "ridge_height": 0.24, "ridge_layers": 3,
		"pattern_tint": Color(0.96, 0.98, 0.92, 0.20), "beacon": Color(0.98, 1.0, 0.94),
		"fog": Color(0.60, 0.58, 0.50), "fog_strength": 0.34,
	},
	"lava_flow": {
		"pattern": PATTERN_LAVA_CRACKS, "backdrop": BACKDROP_VOLCANO_CONE, "ambient": AMBIENT_EMBERS,
		"objects": [OBJECT_BASALT_CHUNK, OBJECT_LAVA_STONE, OBJECT_BASALT_CHUNK, OBJECT_ROCK_CHUNK],
		"object_density": 0.012, "ridge_height": 0.50, "ridge_layers": 3,
		"pattern_tint": Color(1.0, 0.58, 0.26, 0.30), "beacon": Color(1.0, 0.66, 0.34),
		"fog": Color(0.48, 0.22, 0.16), "fog_strength": 0.38,
	},
	"ash_basin": {
		"pattern": PATTERN_ASH_DRIFT, "backdrop": BACKDROP_ASH_HILLS, "ambient": AMBIENT_ASH,
		"objects": [OBJECT_BASALT_CHUNK, OBJECT_ASH_HEAP, OBJECT_ROCK_CHUNK],
		"object_density": 0.009, "ridge_height": 0.26, "ridge_layers": 3,
		"pattern_tint": Color(0.74, 0.70, 0.64, 0.20), "beacon": Color(0.92, 0.82, 0.44),
		"fog": Color(0.36, 0.32, 0.30), "fog_strength": 0.42,
	},
	"shallow_sea": {
		"pattern": PATTERN_WAVE_LINES, "backdrop": BACKDROP_SEA_STACK, "ambient": AMBIENT_MIST,
		"objects": [OBJECT_SEA_STACK, OBJECT_STONE, OBJECT_SEA_STACK],
		"object_density": 0.008, "ridge_height": 0.18, "ridge_layers": 3,
		"pattern_tint": Color(0.56, 0.86, 0.96, 0.24), "beacon": Color(0.70, 0.94, 1.0),
		"fog": Color(0.24, 0.50, 0.66), "fog_strength": 0.44,
	},
	"salt_flat": {
		"pattern": PATTERN_SALT_CRACKS, "backdrop": BACKDROP_SALT_MESA, "ambient": AMBIENT_HAZE,
		"objects": [OBJECT_SALT_CRYSTAL, OBJECT_STONE, OBJECT_SALT_CRYSTAL],
		"object_density": 0.007, "ridge_height": 0.14, "ridge_layers": 2,
		"pattern_tint": Color(0.98, 1.0, 0.96, 0.22), "beacon": Color(0.98, 1.0, 0.96),
		"fog": Color(0.72, 0.74, 0.70), "fog_strength": 0.30,
	},
	"dune_sea": {
		"pattern": PATTERN_DUNE_RIPPLE, "backdrop": BACKDROP_DUNE_CURVE, "ambient": AMBIENT_SAND,
		"objects": [OBJECT_DUNE_MOUND, OBJECT_ROCK_CHUNK, OBJECT_DUNE_MOUND, OBJECT_STONE],
		"object_density": 0.009, "ridge_height": 0.30, "ridge_layers": 3,
		"pattern_tint": Color(0.94, 0.82, 0.60, 0.22), "beacon": Color(0.98, 0.88, 0.66),
		"fog": Color(0.64, 0.50, 0.34), "fog_strength": 0.36,
	},
	"dry_canyon": {
		"pattern": PATTERN_CANYON_STRATA, "backdrop": BACKDROP_MESA_WALLS, "ambient": AMBIENT_DUST,
		"objects": [OBJECT_MESA_STONE, OBJECT_ROCK_CHUNK, OBJECT_BOULDER],
		"object_density": 0.011, "ridge_height": 0.44, "ridge_layers": 3,
		"pattern_tint": Color(0.88, 0.66, 0.42, 0.22), "beacon": Color(0.94, 0.74, 0.50),
		"fog": Color(0.52, 0.36, 0.26), "fog_strength": 0.32,
	},
	"regolith": {
		"pattern": PATTERN_GRAVEL, "backdrop": BACKDROP_LOW_HILLS, "ambient": AMBIENT_DUST,
		"objects": [OBJECT_ROCK_CHUNK, OBJECT_STONE, OBJECT_BOULDER],
		"object_density": 0.008, "ridge_height": 0.16, "ridge_layers": 2,
		"pattern_tint": Color(0.86, 0.84, 0.80, 0.18), "beacon": Color(0.90, 0.90, 0.88),
		"fog": Color(0.46, 0.44, 0.42), "fog_strength": 0.24,
	},
}

## 바이옴별 대기 입자 파라미터.
## kind, 크기 범위, 낙하 속도, 흐름, 색, 밀도(화면 1,000x600 기준 개수).
const AMBIENT_DEFS := {
	AMBIENT_SNOW: {"size": [1.1, 2.4], "fall": [-26.0, -14.0], "drift": [-22.0, 16.0], "alpha": [0.35, 0.75], "count": 46, "shape": "flake"},
	AMBIENT_SPORES: {"size": [1.0, 2.2], "fall": [-9.0, 4.0], "drift": [-16.0, 18.0], "alpha": [0.22, 0.55], "count": 34, "shape": "dot"},
	AMBIENT_MOTES: {"size": [0.9, 2.6], "fall": [-7.0, 7.0], "drift": [-30.0, 30.0], "alpha": [0.20, 0.70], "count": 38, "shape": "spark"},
	AMBIENT_DUST: {"size": [0.8, 1.8], "fall": [-4.0, 6.0], "drift": [12.0, 34.0], "alpha": [0.14, 0.34], "count": 30, "shape": "dot"},
	AMBIENT_GLITTER: {"size": [0.7, 1.9], "fall": [-14.0, -2.0], "drift": [-12.0, 22.0], "alpha": [0.20, 0.65], "count": 32, "shape": "spark"},
	AMBIENT_EMBERS: {"size": [1.0, 2.8], "fall": [-34.0, -12.0], "drift": [-18.0, 26.0], "alpha": [0.30, 0.85], "count": 40, "shape": "spark"},
	AMBIENT_ASH: {"size": [0.9, 2.0], "fall": [8.0, 22.0], "drift": [-20.0, 6.0], "alpha": [0.18, 0.44], "count": 34, "shape": "flake"},
	AMBIENT_MIST: {"size": [6.0, 16.0], "fall": [-6.0, -1.0], "drift": [-10.0, 10.0], "alpha": [0.05, 0.14], "count": 20, "shape": "veil"},
	AMBIENT_SAND: {"size": [0.7, 1.6], "fall": [-3.0, 3.0], "drift": [26.0, 58.0], "alpha": [0.12, 0.30], "count": 34, "shape": "dot"},
	AMBIENT_HAZE: {"size": [8.0, 20.0], "fall": [-3.0, 3.0], "drift": [-6.0, 6.0], "alpha": [0.04, 0.10], "count": 16, "shape": "veil"},
}


static func profile(biome_id: String) -> Dictionary:
	return PROFILES.get(biome_id, PROFILES["regolith"])


static func pattern_of(biome_id: String) -> String:
	return String(profile(biome_id)["pattern"])


static func backdrop_of(biome_id: String) -> String:
	return String(profile(biome_id)["backdrop"])


static func ambient_of(biome_id: String) -> String:
	return String(profile(biome_id)["ambient"])


static func objects_of(biome_id: String) -> Array:
	return profile(biome_id)["objects"]


static func ambient_definition(kind: String) -> Dictionary:
	return AMBIENT_DEFS.get(kind, AMBIENT_DEFS[AMBIENT_DUST])


## 표면에서 그리는 결. 프리셋이 없는 바이옴은 기본 결로 떨어진다.
static func pattern_definition(biome_id: String) -> Dictionary:
	var entry := profile(biome_id)
	return {
		"kind": String(entry["pattern"]),
		"tint": entry["pattern_tint"],
		"density": 1.0,
	}


## 배경 능선 한 층의 정규화 높이(0..1). 시드와 층으로 결정된다.
## 같은 행성·같은 바이옴·같은 층은 언제나 같은 능선을 만든다.
static func ridge_points(backdrop: String, seed_value: int, layer: int, samples: int = 48) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 733 + layer * 197 + backdrop.hash()
	var points := PackedFloat32Array()
	var base := 0.42 + float(layer) * 0.06
	var amplitude := 0.30 - float(layer) * 0.05
	for i in samples:
		var t := float(i) / float(samples)
		var value := base
		match backdrop:
			BACKDROP_GLACIER_WALL, BACKDROP_RIFT_WALL:
				# 넓고 각진 빙벽. 낮은 주기 위에 뾰족한 고점을 얹는다.
				value += sin(t * TAU * 2.0 + float(layer)) * amplitude * 0.55
				value += pow(maxf(sin(t * TAU * 5.0 + float(layer) * 1.7), 0.0), 3.0) * amplitude * 1.35
			BACKDROP_GAS_SPIRES, BACKDROP_CRYSTAL_SPIRES, BACKDROP_SHARD_SPIRES:
				# 뾰족한 첨탑 군집.
				value += absf(sin(t * TAU * 7.0 + float(layer) * 2.3)) * amplitude * 1.25
				value += sin(t * TAU * 3.0 + float(layer)) * amplitude * 0.35
			BACKDROP_CRATER_RIMS:
				# 낮은 능선 위에 둥근 분화구 테두리.
				value += sin(t * TAU * 4.0 + float(layer) * 0.9) * amplitude * 0.45
				value += pow(absf(sin(t * TAU * 2.0 + float(layer) * 1.4)), 0.5) * amplitude * 0.45
			BACKDROP_RIDGE_SPIKES, BACKDROP_MESA_WALLS:
				# 계단형 메사와 날카로운 암릿지.
				var step := roundf(sin(t * TAU * 6.0 + float(layer) * 1.1) * 3.0) / 3.0
				value += (step * 0.65 + sin(t * TAU * 11.0 + float(layer)) * 0.25) * amplitude
			BACKDROP_VOLCANO_CONE, BACKDROP_ASH_HILLS:
				# 원뿔형 화산과 재 언덕.
				var cone := pow(maxf(1.0 - absf(fposmod(t * 2.0 + float(layer) * 0.21, 1.0) * 2.0 - 1.0), 0.0), 1.6)
				value += cone * amplitude * 1.7 + sin(t * TAU * 8.0 + float(layer)) * amplitude * 0.12
			BACKDROP_SEA_STACK:
				# 평평한 수면과 드문 해식 기둥.
				value = 0.30 + pow(maxf(sin(t * TAU * 3.0 + float(layer) * 2.1), 0.0), 6.0) * 0.42
			BACKDROP_SALT_MESA:
				# 아주 낮고 넓은 메사.
				value += sin(t * TAU * 2.0 + float(layer)) * amplitude * 0.35
			BACKDROP_DUNE_CURVE:
				# 완만한 사구 곡선.
				value += sin(t * TAU * 2.0 + float(layer) * 0.6) * amplitude * 0.85
				value += sin(t * TAU * 5.0 + float(layer) * 1.9) * amplitude * 0.14
			_:
				# 낮은 언덕.
				value += sin(t * TAU * 3.0 + float(layer) * 0.8) * amplitude * 0.6
		value += rng.randf_range(-0.02, 0.02)
		points.append(clampf(value, 0.06, 0.98))
	return points


## 지면 위에 세울 중경 오브젝트 배치. 행성 시드 + 바이옴으로 결정된다.
static func object_placements(biome_id: String, seed_value: int, circumference: float) -> Array:
	var entry := profile(biome_id)
	var pool: Array = entry["objects"]
	if pool.is_empty():
		return []
	var density := float(entry["object_density"])
	var count := clampi(int(round(circumference * density)), 3, 64)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 977 + biome_id.hash()
	var out: Array = []
	var slot := TAU / float(count) if count > 0 else TAU
	for i in count:
		var offset := rng.randf_range(-0.34, 0.34) * slot
		out.append({
			"angle": fposmod((float(i) + 0.5) * slot + offset, TAU),
			"kind": String(pool[rng.randi_range(0, pool.size() - 1)]),
			"size": rng.randf_range(0.72, 1.34),
			"flip": rng.randf() < 0.5,
		})
	return out


## 바이옴 하나의 시각 서명. 테스트가 "색만 다르지 않은지"를 이 문자열로 확인한다.
static func signature(biome_id: String) -> String:
	var entry := profile(biome_id)
	return "%s|%s|%s|%s" % [
		String(entry["pattern"]),
		String(entry["backdrop"]),
		String(entry["ambient"]),
		",".join(PackedStringArray(entry["objects"])),
	]
