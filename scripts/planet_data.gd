class_name PlanetData
extends RefCounted

const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")

enum Kind {
	ICE,
	METHANE,
	ROCKY,
	CRYSTAL,
	VOLCANIC,
	OCEAN,
	RUST,
}

const FEATURE_CRYSTAL := "crystal"
const FEATURE_CRATER := "crater"
const FEATURE_ROCK := "rock"
const FEATURE_VENT := "vent"
## R14: 바이옴별 소품. 지면 위에 서는 작은 지형물의 종류가 바이옴마다 다르다.
const FEATURE_SPIKE := "spike"
const FEATURE_SHARD := "shard"
const FEATURE_MOUND := "mound"
const FEATURE_BASALT := "basalt"

const NODE_MIN_GAP_RATIO := 0.55
const NODE_SPACING := 180.0
const NODE_COUNT_MIN := 6
const NODE_COUNT_MAX := 18
const SURFACE_RADIUS_MIN := 1400.0
const SURFACE_RADIUS_MAX := 3200.0
const SURFACE_RADIUS_SPACE_MIN := 58.0
const SURFACE_RADIUS_SPACE_MAX := 112.0
const LANDMARK_COUNT_MIN := 6
const LANDMARK_COUNT_MAX := 10
## R12: 얼음 행성 고유 발견. 얼음 아래에서 새어 나오는 빛과 미확인 신호.
const ICE_SIGNAL_KIND := "underice_signal"

const KIND_DEFS := {
	Kind.ICE: {
		"name": "얼음 행성", "surface": Color(0.43, 0.72, 0.73), "surface2": Color(0.84, 0.96, 0.97),
		"accent": Color(0.88, 0.98, 1.0), "atmo": Color(0.48, 0.76, 0.92),
		"sky_top": Color(0.012, 0.022, 0.055), "sky_bottom": Color(0.20, 0.38, 0.50),
		"radius": 70.0, "gravity": 0.8,
	},
	Kind.METHANE: {
		"name": "메탄 행성", "surface": Color(0.32, 0.62, 0.43), "surface2": Color(0.62, 0.88, 0.68),
		"accent": Color(0.62, 0.94, 0.72), "atmo": Color(0.42, 0.72, 0.55),
		"sky_top": Color(0.008, 0.025, 0.035), "sky_bottom": Color(0.18, 0.38, 0.29),
		"radius": 95.0, "gravity": 0.65,
	},
	Kind.ROCKY: {
		"name": "철광석 행성", "surface": Color(0.62, 0.39, 0.25), "surface2": Color(0.82, 0.67, 0.47),
		"accent": Color(0.90, 0.72, 0.50), "atmo": Color(0.82, 0.55, 0.38),
		"sky_top": Color(0.025, 0.014, 0.022), "sky_bottom": Color(0.42, 0.27, 0.22),
		"radius": 120.0, "gravity": 1.1,
	},
	Kind.CRYSTAL: {
		"name": "수정 행성", "surface": Color(0.34, 0.50, 0.56), "surface2": Color(0.76, 0.97, 0.96),
		"accent": Color(0.86, 1.0, 0.99), "atmo": Color(0.52, 0.86, 0.92),
		"sky_top": Color(0.014, 0.030, 0.040), "sky_bottom": Color(0.22, 0.44, 0.48),
		"radius": 105.0, "gravity": 0.55,
	},
	Kind.VOLCANIC: {
		"name": "화산 행성", "surface": Color(0.34, 0.21, 0.18), "surface2": Color(0.85, 0.44, 0.24),
		"accent": Color(1.0, 0.64, 0.32), "atmo": Color(0.92, 0.44, 0.26),
		"sky_top": Color(0.040, 0.012, 0.010), "sky_bottom": Color(0.48, 0.22, 0.16),
		"radius": 115.0, "gravity": 1.3,
	},
	Kind.OCEAN: {
		"name": "바다 행성", "surface": Color(0.18, 0.44, 0.58), "surface2": Color(0.52, 0.84, 0.92),
		"accent": Color(0.70, 0.95, 1.0), "atmo": Color(0.34, 0.66, 0.90),
		"sky_top": Color(0.010, 0.030, 0.048), "sky_bottom": Color(0.20, 0.46, 0.60),
		"radius": 100.0, "gravity": 0.9,
	},
	Kind.RUST: {
		"name": "사막 행성", "surface": Color(0.62, 0.45, 0.30), "surface2": Color(0.88, 0.74, 0.52),
		"accent": Color(0.96, 0.86, 0.64), "atmo": Color(0.86, 0.66, 0.42),
		"sky_top": Color(0.030, 0.018, 0.012), "sky_bottom": Color(0.46, 0.32, 0.22),
		"radius": 88.0, "gravity": 0.7,
	},
}

const DEFAULTS := [
	{
		"id": "kerban", "name": "케르반", "kind": Kind.ICE,
		"surface": Color(0.43, 0.72, 0.73), "surface2": Color(0.84, 0.96, 0.97),
		"accent": Color(0.88, 0.98, 1.0), "atmo": Color(0.48, 0.76, 0.92),
		"sky_top": Color(0.012, 0.022, 0.055), "sky_bottom": Color(0.20, 0.38, 0.50),
		"radius": 76.0, "gravity": 0.8, "seed": 11, "pos": Vector2(520, 340),
	},
	{
		"id": "metia", "name": "메티아", "kind": Kind.METHANE,
		"surface": Color(0.32, 0.62, 0.43), "surface2": Color(0.62, 0.88, 0.68),
		"accent": Color(0.62, 0.94, 0.72), "atmo": Color(0.42, 0.72, 0.55),
		"sky_top": Color(0.008, 0.025, 0.035), "sky_bottom": Color(0.18, 0.38, 0.29),
		"radius": 92.0, "gravity": 0.65, "seed": 23, "pos": Vector2(1500, 640),
	},
	{
		"id": "roca", "name": "로카", "kind": Kind.ROCKY,
		"surface": Color(0.62, 0.39, 0.25), "surface2": Color(0.82, 0.67, 0.47),
		"accent": Color(0.90, 0.72, 0.50), "atmo": Color(0.82, 0.55, 0.38),
		"sky_top": Color(0.025, 0.014, 0.022), "sky_bottom": Color(0.42, 0.27, 0.22),
		"radius": 110.0, "gravity": 1.1, "seed": 37, "pos": Vector2(2350, 260),
	},
]

var id: String
var display_name: String
var kind: int
var resource_id: String
var resource_display_name: String
var resource_color: Color
var surface_color: Color
var surface_color2: Color
var accent_color: Color
var atmosphere_color: Color
var sky_top_color: Color
var sky_bottom_color: Color
var radius: float
var surface_radius := Tuning.PLANET_SURFACE_RADIUS
var star_color := Color(1.0, 0.78, 0.42)
var gravity_scale: float
var terrain_seed: int
var space_position: Vector2
var body_type := "planet"
var zone := ""
var orbit_radius := 0.0
var orbit_angle := 0.0
## R11 공전. 위치는 "중심 + 각도(기준 각 + 각속도 x 경과)"의 순수 함수라
## 프레임레이트·시간 배속과 무관하게 같은 시각에는 같은 자리에 있다.
var orbit_center := Vector2.ZERO
var orbit_host_id := ""
var orbit_phase := 0.0
var orbit_speed := 0.0
var parent_id := ""
## R10: 소속 항성계 표시 이름(일지·HUD가 읽는다).
var system_name := ""
var landable := true
var dockable := false
var collidable := false
var node_count := 9
var node_angles: Array = []
var node_resource_ids: Array = []
var biomes: Array = []
var reward_claimed := false
var reward_amount := 2
var emergency := false
var story_role := ""
var angular_speed := 0.0
var velocity := Vector2.ZERO
var shape_seed := 0
var shape_points := PackedVector2Array()
var node_states: Dictionary = {}
var guaranteed := false
var height_samples := PackedFloat32Array()
var features: Array = []
## R14: 바이옴별 중경 오브젝트(얼음 첨탑·수정 군락·바위·사구 ...). 배치만 저장한다.
var surface_objects: Array = []
## R14: 조사 지점. 각도·종류·보상이 행성 시드에서 결정론적으로 나온다.
var sites: Array = []
var landmarks: Array = []
## R12: 우주 화면에서 신호 위치만 알기 위한 저비용 준비가 끝났는지(높이·질감·노드는 만들지 않는다).
var _signal_preview_ready := false
var textures: Array = []
var surface_patches: Array = []
var surface_specks: Array = []
var strata_offsets := PackedFloat32Array()
var _surface_ready := false


func _init(def: Dictionary = {}) -> void:
	display_name = def.get("name", "행성")
	id = str(def.get("id", display_name))
	body_type = str(def.get("body_type", "planet"))
	kind = int(def.get("kind", Kind.ROCKY))
	var template: Dictionary = KIND_DEFS.get(kind, KIND_DEFS[Kind.ROCKY])
	resource_id = str(def.get("resource", ResourceCatalogScript.for_planet_kind(kind)))
	if resource_id.is_empty():
		resource_display_name = ""
		resource_color = Color(0.62, 0.68, 0.76)
	else:
		var resource_info := ResourceCatalogScript.definition(resource_id)
		resource_display_name = String(resource_info["display_name"])
		resource_color = resource_info["color"]
	surface_color = def.get("surface", template["surface"])
	surface_color2 = def.get("surface2", template["surface2"])
	accent_color = def.get("accent", template["accent"])
	atmosphere_color = def.get("atmo", template["atmo"])
	sky_top_color = def.get("sky_top", template["sky_top"])
	sky_bottom_color = def.get("sky_bottom", template["sky_bottom"])
	radius = float(def.get("radius", template["radius"]))
	surface_radius = derive_surface_radius(radius)
	star_color = def.get("star_color", star_color)
	gravity_scale = float(def.get("gravity", template["gravity"]))
	terrain_seed = int(def.get("seed", 1))
	space_position = def.get("pos", Vector2.ZERO)
	zone = str(def.get("zone", ""))
	orbit_radius = float(def.get("orbit_radius", 0.0))
	orbit_angle = float(def.get("orbit_angle", space_position.angle()))
	orbit_center = def.get("orbit_center", space_position)
	orbit_host_id = str(def.get("orbit_host_id", ""))
	orbit_phase = float(def.get("orbit_phase", orbit_angle))
	orbit_speed = float(def.get("orbit_speed", 0.0))
	parent_id = str(def.get("parent_id", ""))
	landable = bool(def.get("landable", body_type == "planet" or body_type == "moon" or body_type == "comet"))
	dockable = bool(def.get("dockable", body_type == "derelict"))
	collidable = bool(def.get("collidable", body_type == "asteroid" or body_type == "derelict"))
	reward_claimed = bool(def.get("reward_claimed", false))
	reward_amount = int(def.get("reward_amount", 2))
	emergency = bool(def.get("emergency", false))
	story_role = str(def.get("story_role", ""))
	angular_speed = float(def.get("angular_speed", 0.0))
	velocity = def.get("velocity", Vector2.ZERO)
	shape_seed = int(def.get("shape_seed", terrain_seed))
	shape_points = def.get("shape_points", PackedVector2Array())
	guaranteed = bool(def.get("guaranteed", false))
	var initial_landmarks: Array = def.get("landmarks", [])
	landmarks = initial_landmarks.duplicate(true)
	if not landable:
		height_samples.resize(Tuning.SAMPLE_COUNT)
		height_samples.fill(0.5)
		node_count = 0


## R10: 표면 데이터(바이옴·높이·랜드마크·노드·질감)는 착륙하거나 가까이 볼 때 만든다.
## 우주 계층은 천체를 수십 개씩 만들기 때문에, 여기서 미리 만들면 셀 진입이 느려진다.
func ensure_surface() -> void:
	if _surface_ready:
		return
	_surface_ready = true
	if not landable:
		return
	_generate_biomes()
	if landmarks.is_empty():
		_generate_landmarks()
	_ensure_ice_signal()
	_generate_height_samples()
	_generate_features()
	_generate_textures()
	_generate_objects()
	_generate_sites()
	_generate_surface_details()
	_generate_nodes()
	node_count = node_angles.size()


static func derive_surface_radius(space_radius: float) -> float:
	var t := clampf(
		(space_radius - SURFACE_RADIUS_SPACE_MIN) / (SURFACE_RADIUS_SPACE_MAX - SURFACE_RADIUS_SPACE_MIN),
		0.0,
		1.0
	)
	return lerpf(SURFACE_RADIUS_MIN, SURFACE_RADIUS_MAX, t)


## 노드 각도는 월드 시드와 무관하게 행성 시드로만 결정된다.
## count가 바뀌어도 첫 번째 노드의 각도를 기준으로 정렬해 기존 배치와 이어지게 한다.
static func build_node_angles(terrain_seed: int, count: int) -> Array:
	if count <= 0:
		return []
	var angles := _node_angles_with_count(terrain_seed, count)
	if count != 9:
		var base := _node_angles_with_count(terrain_seed, 9)
		var shift: float = float(base[0]) - float(angles[0])
		for i in angles.size():
			angles[i] = fposmod(float(angles[i]) + shift, TAU)
	return angles


## 노드 사이 최소 간격. 노드 수가 늘어나도 채굴 반경 안에서 이웃이 겹치지 않게 비율로 둔다.
static func node_min_gap(count: int) -> float:
	if count <= 0:
		return 0.0
	return TAU / float(count) * NODE_MIN_GAP_RATIO


static func _node_angles_with_count(terrain_seed: int, count: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain_seed * 31 + 7
	var offset := rng.randf() * TAU
	var slot := TAU / float(count)
	var jitter_ratio := (1.0 - NODE_MIN_GAP_RATIO) * 0.5
	var angles: Array = []
	for i in count:
		var jitter := rng.randf_range(-jitter_ratio, jitter_ratio) * slot
		angles.append(fposmod(offset + (float(i) + 0.5) * slot + jitter, TAU))
	return angles


func kind_text() -> String:
	match body_type:
		"star":
			return "항성"
		"earth":
			return "지구 · 출발점"
		"cluster":
			return "성단"
		"exotic_matter":
			return "엑시움 신호"
		"meteor":
			return "자원 운석"
		"cache":
			return "긴급 구조 화물"
		"moon":
			return "위성"
		"comet":
			return "혜성"
		"derelict":
			return "폐우주선"
		"asteroid":
			return "소행성"
		"nebula":
			return "성운"
		_:
			return String(KIND_DEFS.get(kind, KIND_DEFS[Kind.ROCKY])["name"])


## HUD에 표시하는 "이름 · 종류" 문구. 이름에 종류가 이미 포함되어 있으면
## 중복 표기("소행성 · 소행성", "폐우주선 아르고 · 폐우주선")를 제거한다.
func label_text() -> String:
	var kind_text_value := kind_text()
	if kind_text_value.is_empty():
		return display_name
	if display_name.contains(kind_text_value) or kind_text_value.contains(display_name):
		return display_name
	for token in kind_text_value.replace(" · ", " ").split(" ", false):
		if token.length() >= 2 and display_name.contains(token):
			return display_name
	return "%s · %s" % [display_name, kind_text_value]


## R11 공전 위치. 중심이 움직이는 위성은 host 위치를 넘겨받는다.
func orbit_position_at(center_position: Vector2, elapsed: float) -> Vector2:
	if orbit_speed == 0.0 or orbit_radius <= 0.0:
		return space_position
	return center_position + Vector2.from_angle(orbit_phase + orbit_speed * elapsed) * orbit_radius


## 공전 결과를 데이터에 반영한다. 실제로 움직였으면 true.
## 속도는 접선 방향으로 두어 착륙 접근 속도 판정(approach_speed)이 상대 속도를 쓴다.
func apply_orbit(center_position: Vector2, elapsed: float) -> bool:
	if orbit_speed == 0.0 or orbit_radius <= 0.0:
		return false
	orbit_angle = fposmod(orbit_phase + orbit_speed * elapsed, TAU)
	velocity = Vector2.from_angle(orbit_angle + signf(orbit_speed) * PI * 0.5) * (orbit_radius * absf(orbit_speed))
	var target := center_position + Vector2.from_angle(orbit_angle) * orbit_radius
	if target.is_equal_approx(space_position):
		return false
	space_position = target
	return true


func advance_comet(delta: float) -> Vector2:
	var previous := space_position
	if body_type == "comet" and orbit_radius > 0.0:
		orbit_angle = fposmod(orbit_angle + angular_speed * delta, TAU)
		space_position = Tuning.UNIVERSE_CENTER + Vector2.from_angle(orbit_angle) * orbit_radius
		velocity = Vector2.from_angle(orbit_angle + signf(angular_speed) * PI * 0.5) * (orbit_radius * absf(angular_speed))
	return space_position - previous


func sample_height_at(angle: float) -> float:
	ensure_surface()
	if height_samples.is_empty():
		return 0.5
	var t := fposmod(angle, TAU) / TAU * float(Tuning.SAMPLE_COUNT)
	var i := int(t) % Tuning.SAMPLE_COUNT
	var j := (i + 1) % Tuning.SAMPLE_COUNT
	return lerpf(height_samples[i], height_samples[j], t - floor(t))


func height_at(angle: float) -> float:
	ensure_surface()
	return (sample_height_at(angle) - 0.5) * 2.0 * Tuning.HEIGHT_AMPLITUDE


func angle_delta(angle: float, center: float) -> float:
	return fposmod(angle - center + PI, TAU) - PI


func biome_at(angle: float) -> Dictionary:
	ensure_surface()
	if biomes.is_empty():
		return {}
	var best: Dictionary = biomes[0]
	var best_weight := -1.0
	for biome in biomes:
		var weight := Biome.segment_weight(angle, float(biome["start"]), float(biome["span"]))
		if weight > best_weight:
			best_weight = weight
			best = biome
	return best


func biome_weights(angle: float) -> Array:
	var out: Array = []
	var total := 0.0
	for biome in biomes:
		var weight := Biome.segment_weight(angle, float(biome["start"]), float(biome["span"]))
		out.append(weight)
		total += weight
	if total > 0.0001:
		for i in out.size():
			out[i] = float(out[i]) / total
	return out


## 바이옴 경계에서 색이 튀지 않도록 가중 평균한다.
func surface_color_at(angle: float) -> Color:
	ensure_surface()
	if biomes.is_empty():
		return surface_color
	var weights := biome_weights(angle)
	var mixed := Color(0.0, 0.0, 0.0, 0.0)
	for i in biomes.size():
		var def := Biome.definition(String(biomes[i]["id"]))
		mixed += Color(def["surface"]) * float(weights[i])
	mixed.a = 1.0
	return mixed


func biome_name_at(angle: float) -> String:
	var biome := biome_at(angle)
	if biome.is_empty():
		return ""
	return String(Biome.definition(String(biome["id"]))["display_name"])


func resource_at_angle(angle: float) -> String:
	ensure_surface()
	var biome := biome_at(angle)
	if biome.is_empty():
		return resource_id
	var pool: Array = Biome.definition(String(biome["id"]))["resources"]
	if pool.is_empty():
		return resource_id
	return String(pool[0])


func node_resource(node_index: int) -> String:
	ensure_surface()
	if node_index < 0 or node_index >= node_resource_ids.size():
		return resource_id
	return String(node_resource_ids[node_index])


func _generate_biomes() -> void:
	biomes.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain_seed * 17 + 3
	var available: Array = Biome.biome_ids_for_kind(kind).duplicate()
	for i in range(available.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap = available[i]
		available[i] = available[j]
		available[j] = swap
	var count := clampi(rng.randi_range(2, 4), 1, available.size())
	var ids: Array = available.slice(0, count)
	var weights: Array = []
	var total := 0.0
	for i in ids.size():
		var weight := rng.randf_range(0.7, 1.35)
		weights.append(weight)
		total += weight
	var start := rng.randf() * TAU
	for i in ids.size():
		var span := TAU * float(weights[i]) / total
		biomes.append({"id": String(ids[i]), "start": fposmod(start, TAU), "span": span})
		start += span


func _generate_landmarks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain_seed * 53 + 29
	var count := rng.randi_range(LANDMARK_COUNT_MIN, LANDMARK_COUNT_MAX)
	var distance := space_position.length()
	var rare_chance := clampf(0.08 + distance / Tuning.UNIVERSE_EDGE_DISTANCE * 0.42, 0.08, 0.5)
	var pool: Array = []
	for biome in biomes:
		for landmark_id in Biome.definition(String(biome["id"]))["landmarks"]:
			if not pool.has(landmark_id):
				pool.append(landmark_id)
	if pool.is_empty():
		pool = ["rock_spire"]
	for i in count:
		var angle := fposmod((float(i) + rng.randf_range(0.2, 0.8)) / float(count) * TAU, TAU)
		var landmark_id := String(pool[rng.randi_range(0, pool.size() - 1)])
		if rng.randf() < rare_chance:
			landmark_id = String(Biome.RARE_LANDMARKS[rng.randi_range(0, Biome.RARE_LANDMARKS.size() - 1)])
		landmarks.append({
			"angle": angle,
			"kind": landmark_id,
			# R14: 랜드마크를 배경 장식이 아니라 "멀리서도 보이는 구조물"로 키운다.
			"size": rng.randf_range(1.45, 2.25),
		})


## R12: 얼음 행성의 "얼음 아래의 신호"를 보장한다.
## 이미 있는 랜드마크 하나의 종류만 바꾸므로 개수·간격·결정성은 그대로다.
func _ensure_ice_signal() -> void:
	if kind != Kind.ICE or landmarks.is_empty():
		return
	for landmark in landmarks:
		if String(landmark["kind"]) == ICE_SIGNAL_KIND:
			return
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain_seed * 71 + 13
	landmarks[rng.randi_range(0, landmarks.size() - 1)]["kind"] = ICE_SIGNAL_KIND


## R12: 우주 화면에서 신호 위치를 그리기 위한 저비용 준비.
## 표면 높이 샘플(256개)·질감·노드는 만들지 않는다.
func ensure_ice_signal_preview() -> void:
	if kind != Kind.ICE or _signal_preview_ready:
		return
	_signal_preview_ready = true
	if biomes.is_empty():
		_generate_biomes()
	if landmarks.is_empty():
		_generate_landmarks()
	_ensure_ice_signal()


## 얼음 신호의 각도. 얼음 행성이 아니면 -1.
func ice_signal_angle() -> float:
	if kind != Kind.ICE:
		return -1.0
	ensure_ice_signal_preview()
	for landmark in landmarks:
		if String(landmark["kind"]) == ICE_SIGNAL_KIND:
			return float(landmark["angle"])
	return -1.0


func has_ice_signal() -> bool:
	return ice_signal_angle() >= 0.0


func _generate_nodes() -> void:
	var count := clampi(int(round(surface_radius / NODE_SPACING)), NODE_COUNT_MIN, NODE_COUNT_MAX)
	node_angles = build_node_angles(terrain_seed, count)
	node_resource_ids.clear()
	for angle in node_angles:
		node_resource_ids.append(resource_at_angle(float(angle)))


func _generate_height_samples() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain_seed
	var base_waves: Array = Biome.kind_waves(kind)
	var base_phases: Array = []
	for wave in base_waves:
		base_phases.append(rng.randf() * TAU)
	var biome_phases: Array = []
	for biome in biomes:
		var phases: Array = []
		for wave in Biome.definition(String(biome["id"]))["waves"]:
			phases.append(rng.randf() * TAU)
		biome_phases.append(phases)
	height_samples.resize(Tuning.SAMPLE_COUNT)
	for i in Tuning.SAMPLE_COUNT:
		var a := TAU * float(i) / float(Tuning.SAMPLE_COUNT)
		var h := 0.0
		for j in base_waves.size():
			h += float(base_waves[j][1]) * 0.55 * sin(float(base_waves[j][0]) * a + float(base_phases[j]))
		var total_weight := 0.0
		var local := 0.0
		for b in biomes.size():
			var biome: Dictionary = biomes[b]
			var weight := Biome.segment_weight(a, float(biome["start"]), float(biome["span"]))
			if weight <= 0.0001:
				continue
			var waves: Array = Biome.definition(String(biome["id"]))["waves"]
			var phases: Array = biome_phases[b]
			var height := 0.0
			for j in waves.size():
				height += float(waves[j][1]) * sin(float(waves[j][0]) * a + float(phases[j]))
			local += weight * height
			total_weight += weight
		if total_weight > 0.0001:
			h += 0.65 * local / total_weight
		height_samples[i] = clampf(h * 0.5 + 0.5, 0.0, 1.0)
	_apply_landmark_profiles()
	_limit_height_slopes()


func _apply_landmark_profiles() -> void:
	for landmark in landmarks:
		var angle: float = landmark["angle"]
		var landmark_size: float = landmark["size"]
		var landmark_kind: String = landmark["kind"]
		match landmark_kind:
			"ice_cliff":
				_add_cliff(angle, 0.14 * landmark_size, 0.09)
			"frozen_crater":
				_add_crater_profile(angle, 0.1 * landmark_size, 0.18 + landmark_size * 0.025)
			"crater_rim":
				_add_crater_profile(angle, 0.17 * landmark_size, 0.2 + landmark_size * 0.025)
			"rock_spire":
				_add_bump(angle, 0.12 * landmark_size, 0.065)
			"vent", "sulfur_vent":
				_add_bump(angle, 0.055 * landmark_size, 0.08)
			"gas_pool":
				_add_bump(angle, -0.045 * landmark_size, 0.12)
			"crystal_forest":
				_add_bump(angle, 0.04 * landmark_size, 0.09)
			"ice_cluster":
				_add_bump(angle, 0.05 * landmark_size, 0.06)
			"lava_fissure":
				_add_crater_profile(angle, 0.09 * landmark_size, 0.10)
			"glass_arch":
				_add_bump(angle, 0.10 * landmark_size, 0.06)
			"salt_spire":
				_add_bump(angle, 0.08 * landmark_size, 0.05)
			"wreck_field":
				_add_crater_profile(angle, 0.06 * landmark_size, 0.11)
			"ruin":
				_add_crater_profile(angle, 0.04 * landmark_size, 0.13)
			"anomaly":
				_add_bump(angle, 0.09 * landmark_size, 0.10)
			"underice_signal":
				# 얼음 아래 균열: 지표가 살짝 꺼지고 가장자리가 벌어진다.
				_add_crater_profile(angle, 0.05 * landmark_size, 0.06)


func _add_cliff(angle: float, amount: float, width: float) -> void:
	for i in Tuning.SAMPLE_COUNT:
		var a := TAU * float(i) / float(Tuning.SAMPLE_COUNT)
		var d := angle_delta(a, angle)
		height_samples[i] = clampf(height_samples[i] + amount * smoothstep(-width, width, d), 0.0, 1.0)


func _add_bump(angle: float, amount: float, width: float) -> void:
	for i in Tuning.SAMPLE_COUNT:
		var a := TAU * float(i) / float(Tuning.SAMPLE_COUNT)
		var d := angle_delta(a, angle)
		var falloff := exp(-(d * d) / (2.0 * width * width))
		height_samples[i] = clampf(height_samples[i] + amount * falloff, 0.0, 1.0)


func _add_crater_profile(angle: float, depth: float, width: float) -> void:
	for i in Tuning.SAMPLE_COUNT:
		var a := TAU * float(i) / float(Tuning.SAMPLE_COUNT)
		var d := absf(angle_delta(a, angle))
		var h := height_samples[i]
		if d < width:
			var q := d / width
			h -= depth * (1.0 - q * q)
		var rim_distance := absf(d - width)
		h += depth * 0.45 * exp(-(rim_distance * rim_distance) / (2.0 * 0.035 * 0.035))
		height_samples[i] = clampf(h, 0.0, 1.0)


func _limit_height_slopes() -> void:
	# 이웃 샘플 간 높이 차 상한(걷기 가능 경사). 앞/뒤 방향으로 한 번씩 훑으면
	# 클리프·분화구가 만든 급경사가 원주 전체로 퍼지며 수렴한다.
	var max_delta := Tuning.MAX_HEIGHT_SAMPLE_DELTA
	for round_index in 6:
		for i in Tuning.SAMPLE_COUNT:
			var previous: int = (i - 1 + Tuning.SAMPLE_COUNT) % Tuning.SAMPLE_COUNT
			height_samples[i] = clampf(height_samples[i], height_samples[previous] - max_delta, height_samples[previous] + max_delta)
			height_samples[i] = clampf(height_samples[i], 0.0, 1.0)
		for i in range(Tuning.SAMPLE_COUNT - 1, -1, -1):
			var next: int = (i + 1) % Tuning.SAMPLE_COUNT
			height_samples[i] = clampf(height_samples[i], height_samples[next] - max_delta, height_samples[next] + max_delta)
			height_samples[i] = clampf(height_samples[i], 0.0, 1.0)


func _biome_pool(key: String, fallback: Array) -> Array:
	var out: Array = []
	for biome in biomes:
		for entry in Biome.definition(String(biome["id"]))[key]:
			if not out.has(entry):
				out.append(entry)
	if out.is_empty():
		out = fallback.duplicate()
	return out


func _generate_features() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain_seed * 7 + 13
	features.clear()
	var pool: Array = _biome_pool("features", [FEATURE_ROCK])
	var count := clampi(int(round(surface_radius / 130.0)), 8, 26)
	for i in count:
		var angle := TAU * (float(i) + rng.randf_range(-0.25, 0.25)) / float(count)
		features.append({
			"angle": fposmod(angle, TAU),
			"kind": String(pool[rng.randi_range(0, pool.size() - 1)]),
			"size": rng.randf_range(0.45, 0.85),
		})


func _generate_textures() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain_seed * 11 + 5
	textures.clear()
	var pool: Array = _biome_pool("textures", ["rock", "dust"])
	var count := clampi(int(round(surface_radius / 90.0)), 18, 44)
	for i in count:
		textures.append({
			"angle": fposmod(TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / float(count), TAU),
			"kind": String(pool[i % pool.size()]),
			"size": rng.randf_range(0.55, 1.0),
		})


## R14 중경 오브젝트. 바이옴마다 오브젝트 풀과 밀도가 다르다.
func _generate_objects() -> void:
	surface_objects.clear()
	if biomes.is_empty():
		return
	var circumference := TAU * surface_radius
	for biome in biomes:
		var biome_id := String(biome["id"])
		var placements: Array = SurfaceVisuals.object_placements(biome_id, terrain_seed, circumference)
		for placement in placements:
			if not _biome_contains(biome_id, float(placement["angle"])):
				continue
			surface_objects.append(placement)
	surface_objects.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["angle"]) < float(b["angle"])
	)


## 바이옴 구간 안쪽인지(경계는 이웃 바이옴과 겹쳐도 된다).
func _biome_contains(biome_id: String, angle: float) -> bool:
	for biome in biomes:
		if String(biome["id"]) != biome_id:
			continue
		if Biome.segment_weight(angle, float(biome["start"]), float(biome["span"])) > 0.35:
			return true
	return false


## R14 조사 지점. 행성 종류별 풀에서 종류를 섞어 배치한다.
func _generate_sites() -> void:
	sites = SiteCatalog.sites_for(id, terrain_seed, kind, surface_radius)


## 각도에서 가장 가까운 조사 지점. 없으면 빈 사전.
func nearest_site(angle: float) -> Dictionary:
	if sites.is_empty():
		return {}
	var best := {}
	var best_arc := INF
	for site in sites:
		var arc := absf(angle_delta(float(site["angle"]), angle)) * surface_radius
		if arc < best_arc:
			best_arc = arc
			best = site
	if best.is_empty():
		return {}
	var copy := best.duplicate()
	copy["arc"] = best_arc
	return copy


## 조사 지점의 표시 이름. 일지·알림이 같은 문구를 쓴다.
func site_label(site: Dictionary) -> String:
	return SiteCatalog.label(String(site.get("kind", SiteCatalog.SURVEY_BEACON)))


func _generate_surface_details() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain_seed * 37 + 19
	surface_patches.clear()
	surface_specks.clear()
	strata_offsets.clear()
	for i in 14:
		surface_patches.append({
			"angle": rng.randf() * TAU,
			"radial": rng.randf_range(0.18, 0.76),
			"depth": rng.randf_range(8.0, 30.0),
			"size": rng.randf_range(12.0, 28.0),
			"tone": i % 2,
		})
	for i in 46:
		surface_specks.append({
			"angle": rng.randf() * TAU,
			"radial": rng.randf_range(0.12, 0.82),
			"depth": rng.randf_range(3.0, 24.0),
			"size": rng.randf_range(1.2, 3.8),
			"tone": i % 3,
		})
	for i in 5:
		strata_offsets.append(rng.randf_range(10.0, 34.0))
