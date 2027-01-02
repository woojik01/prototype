class_name Biome
extends RefCounted

## R9 행성 표면 바이옴. 행성 하나는 2~4개의 바이옴 구간으로 나뉘고,
## 구간마다 지형 파형·색·자원·랜드마크 풀이 다르다.
##
## 모든 값은 행성 데이터에서 파생되므로 같은 시드·같은 행성은 늘 같은 바이옴을 갖는다.

const SHARED_IDS := ["regolith"]

const DEFS := {
	"ice_shelf": {
		"display_name": "빙판",
		"surface": Color(0.40, 0.70, 0.76), "surface2": Color(0.83, 0.96, 0.98),
		"accent": Color(0.88, 0.98, 1.0),
		"waves": [[2, 0.16], [3, 0.10], [5, 0.05]],
		"resources": ["ice"],
		"landmarks": ["ice_cliff", "frozen_crater"],
		"features": ["crystal", "rock"],
		"textures": ["ice_crack", "ice_shard", "ice_vein"],
	},
	"glacier_rift": {
		"display_name": "빙하 균열",
		"surface": Color(0.33, 0.58, 0.70), "surface2": Color(0.72, 0.90, 0.97),
		"accent": Color(0.80, 0.94, 1.0),
		"waves": [[3, 0.24], [7, 0.14], [11, 0.07]],
		"resources": ["ice"],
		"landmarks": ["ice_cliff", "ice_cluster"],
		"features": ["crystal", "vent"],
		"textures": ["ice_crack", "ice_shard", "ice_vein"],
	},
	"gas_marsh": {
		"display_name": "가스 늪",
		"surface": Color(0.30, 0.58, 0.40), "surface2": Color(0.60, 0.86, 0.66),
		"accent": Color(0.62, 0.94, 0.72),
		"waves": [[2, 0.30], [3, 0.22], [5, 0.12]],
		"resources": ["methane"],
		"landmarks": ["gas_pool", "vent"],
		"features": ["vent", "rock"],
		"textures": ["bubble", "vent_pattern", "marsh_ring"],
	},
	"crystal_grove": {
		"display_name": "수정 숲",
		"surface": Color(0.26, 0.52, 0.44), "surface2": Color(0.58, 0.94, 0.84),
		"accent": Color(0.72, 1.0, 0.94),
		"waves": [[4, 0.20], [9, 0.12], [13, 0.06]],
		"resources": ["crystal"],
		"landmarks": ["crystal_forest", "gas_pool"],
		"features": ["crystal", "shard"],
		"textures": ["crystal_facet", "ice_crack", "marsh_ring"],
	},
	"crater_plain": {
		"display_name": "분화구 평원",
		"surface": Color(0.58, 0.40, 0.28), "surface2": Color(0.80, 0.66, 0.48),
		"accent": Color(0.90, 0.72, 0.50),
		"waves": [[2, 0.26], [3, 0.22], [7, 0.12]],
		"resources": ["iron_ore"],
		"landmarks": ["crater_rim", "rock_spire"],
		"features": ["rock", "crater"],
		"textures": ["rock", "dust", "gravel_dot"],
	},
	"rock_ridge": {
		"display_name": "암릿지",
		"surface": Color(0.48, 0.34, 0.28), "surface2": Color(0.72, 0.58, 0.46),
		"accent": Color(0.86, 0.68, 0.46),
		"waves": [[5, 0.24], [11, 0.16], [17, 0.06]],
		"resources": ["iron_ore"],
		"landmarks": ["rock_spire", "ice_cliff"],
		"features": ["rock", "spike"],
		"textures": ["rock", "canyon_band", "dust"],
	},
	"shard_field": {
		"display_name": "수정 벌판",
		"surface": Color(0.34, 0.52, 0.56), "surface2": Color(0.72, 0.96, 0.94),
		"accent": Color(0.80, 1.0, 0.98),
		"waves": [[6, 0.18], [10, 0.12], [19, 0.05]],
		"resources": ["crystal"],
		"landmarks": ["crystal_forest", "ruin"],
		"features": ["shard", "crystal"],
		"textures": ["crystal_facet", "ice_shard", "gravel_dot"],
	},
	"glass_dune": {
		"display_name": "유리 사구",
		"surface": Color(0.52, 0.50, 0.44), "surface2": Color(0.86, 0.88, 0.80),
		"accent": Color(0.94, 0.96, 0.90),
		"waves": [[2, 0.14], [4, 0.10], [9, 0.04]],
		"resources": ["silicate"],
		"landmarks": ["glass_arch", "crystal_forest"],
		"features": ["rock", "crystal"],
		"textures": ["glass_shimmer", "dust", "dune_ripple"],
	},
	"lava_flow": {
		"display_name": "용암 지대",
		"surface": Color(0.34, 0.20, 0.18), "surface2": Color(0.86, 0.42, 0.22),
		"accent": Color(1.0, 0.62, 0.30),
		"waves": [[3, 0.26], [6, 0.16], [11, 0.08]],
		"resources": ["sulfur"],
		"landmarks": ["lava_fissure", "vent"],
		"features": ["vent", "basalt"],
		"textures": ["basalt_hex", "vent_pattern", "rock"],
	},
	"ash_basin": {
		"display_name": "재 분지",
		"surface": Color(0.30, 0.27, 0.26), "surface2": Color(0.62, 0.56, 0.50),
		"accent": Color(0.90, 0.80, 0.40),
		"waves": [[2, 0.12], [5, 0.08], [13, 0.04]],
		"resources": ["sulfur"],
		"landmarks": ["sulfur_vent", "crater_rim"],
		"features": ["vent", "basalt"],
		"textures": ["ash_layer", "dust", "gravel_dot"],
	},
	"shallow_sea": {
		"display_name": "얕은 바다",
		"surface": Color(0.18, 0.44, 0.58), "surface2": Color(0.48, 0.82, 0.92),
		"accent": Color(0.66, 0.94, 1.0),
		"waves": [[2, 0.10], [5, 0.06], [8, 0.03]],
		"resources": ["ice"],
		"landmarks": ["salt_spire", "wreck_field"],
		"features": ["rock", "crystal"],
		"textures": ["wave_line", "bubble", "ice_shard"],
	},
	"salt_flat": {
		"display_name": "염호 평야",
		"surface": Color(0.62, 0.62, 0.56), "surface2": Color(0.90, 0.92, 0.86),
		"accent": Color(0.96, 0.98, 0.94),
		"waves": [[2, 0.08], [6, 0.05], [14, 0.02]],
		"resources": ["silicate"],
		"landmarks": ["salt_spire", "crater_rim"],
		"features": ["rock", "mound"],
		"textures": ["salt_crack", "dust", "gravel_dot"],
	},
	"dune_sea": {
		"display_name": "사구",
		"surface": Color(0.64, 0.46, 0.30), "surface2": Color(0.88, 0.74, 0.52),
		"accent": Color(0.96, 0.86, 0.64),
		"waves": [[2, 0.14], [3, 0.10], [7, 0.05]],
		"resources": ["silicate"],
		"landmarks": ["glass_arch", "rock_spire"],
		"features": ["rock", "mound"],
		"textures": ["dune_ripple", "dust", "gravel_dot"],
	},
	"dry_canyon": {
		"display_name": "메마른 협곡",
		"surface": Color(0.46, 0.30, 0.24), "surface2": Color(0.74, 0.54, 0.38),
		"accent": Color(0.90, 0.70, 0.46),
		"waves": [[4, 0.28], [9, 0.18], [15, 0.08]],
		"resources": ["iron_ore"],
		"landmarks": ["rock_spire", "lava_fissure"],
		"features": ["rock", "spike"],
		"textures": ["canyon_band", "rock", "dust"],
	},
	"regolith": {
		"display_name": "표토 지대",
		"surface": Color(0.44, 0.42, 0.40), "surface2": Color(0.72, 0.70, 0.66),
		"accent": Color(0.86, 0.84, 0.80),
		"waves": [[2, 0.10], [5, 0.06], [9, 0.03]],
		"resources": [],
		"landmarks": ["crater_rim", "rock_spire", "anomaly"],
		"features": ["rock", "crater"],
		"textures": ["gravel_dot", "rock", "dust"],
	},
}

const RARE_LANDMARKS := ["ruin", "wreck_field", "anomaly"]

## 랜드마크 표시 이름. 일지와 안내 문구가 같은 이름을 쓴다.
const LANDMARK_LABELS := {
	"rock_spire": "거대 암주",
	"crater_rim": "분화구 능선",
	"ice_cliff": "빙벽",
	"ice_cluster": "빙하 군락",
	"glass_arch": "유리 아치",
	"lava_fissure": "용암 균열",
	"crystal_forest": "수정 숲",
	"frozen_crater": "얼어붙은 분화구",
	"gas_pool": "가스 웅덩이",
	"salt_spire": "염주",
	"sulfur_vent": "황 분출구",
	"vent": "열수 분출구",
	"ruin": "고대 유적",
	"wreck_field": "잔해 지대",
	"anomaly": "이상 현상",
	# R12: 얼음 행성 고유 발견. 얼음 아래에서 새어 나오는 빛과 신호.
	"underice_signal": "얼음 아래의 신호",
}

const PLANET_BIOMES := {
	0: ["ice_shelf", "glacier_rift", "regolith"],
	1: ["gas_marsh", "crystal_grove", "regolith"],
	2: ["crater_plain", "rock_ridge", "regolith"],
	3: ["shard_field", "glass_dune", "crystal_grove"],
	4: ["lava_flow", "ash_basin", "regolith"],
	5: ["shallow_sea", "salt_flat", "regolith"],
	6: ["dune_sea", "dry_canyon", "regolith"],
}

const KIND_WAVES := {
	0: [[2, 0.16], [3, 0.10], [5, 0.05], [9, 0.02]],
	1: [[2, 0.26], [3, 0.20], [5, 0.10], [7, 0.05]],
	2: [[2, 0.24], [3, 0.20], [5, 0.14], [7, 0.10], [11, 0.06]],
	3: [[4, 0.18], [8, 0.12], [13, 0.06]],
	4: [[3, 0.24], [6, 0.16], [11, 0.08]],
	5: [[2, 0.10], [4, 0.06], [7, 0.03]],
	6: [[2, 0.18], [3, 0.14], [7, 0.07], [11, 0.04]],
}

const BIOME_TRANSITION := 0.09


static func definition(biome_id: String) -> Dictionary:
	return DEFS.get(biome_id, DEFS["regolith"])


static func biome_ids_for_kind(kind: int) -> Array:
	return PLANET_BIOMES.get(kind, PLANET_BIOMES[2])


static func kind_waves(kind: int) -> Array:
	return KIND_WAVES.get(kind, KIND_WAVES[2])


## 알려진 랜드마크 종류인지. 표시 이름이 있는 종류를 모두 인정한다
## (R12의 얼음 신호처럼 바이옴 풀에 속하지 않고 행성 종류가 직접 넣는 랜드마크 포함).
static func landmark_kind(kind: String) -> bool:
	return LANDMARK_LABELS.has(kind)


static func landmark_label(kind: String) -> String:
	return String(LANDMARK_LABELS.get(kind, kind))


static func is_rare_landmark(kind: String) -> bool:
	return RARE_LANDMARKS.has(kind)


## 구간 안쪽은 1, 경계에서 BIOME_TRANSITION 폭으로 0까지 부드럽게 떨어진다.
## 호출부는 가중치 합으로 나눠 쓰므로 경계에서도 연속이다.
static func segment_weight(angle: float, start: float, span: float) -> float:
	var delta := fposmod(angle - start, TAU)
	if delta <= span:
		var edge := minf(delta, span - delta)
		return smoothstep(0.0, BIOME_TRANSITION, edge)
	var outside := minf(delta - span, TAU - delta)
	return 1.0 - smoothstep(0.0, BIOME_TRANSITION, outside)
