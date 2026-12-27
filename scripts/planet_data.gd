class_name PlanetData
extends RefCounted

const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")

enum Kind {
	ICE,
	METHANE,
	ROCKY,
}

const FEATURE_CRYSTAL := "crystal"
const FEATURE_CRATER := "crater"
const FEATURE_ROCK := "rock"
const FEATURE_VENT := "vent"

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
var star_color := Color(1.0, 0.78, 0.42)
var gravity_scale: float
var terrain_seed: int
var space_position: Vector2
var body_type := "planet"
var zone := ""
var orbit_radius := 0.0
var orbit_angle := 0.0
var parent_id := ""
var landable := true
var dockable := false
var collidable := false
var node_count := 9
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
var landmarks: Array = []
var textures: Array = []
var surface_patches: Array = []
var surface_specks: Array = []
var strata_offsets := PackedFloat32Array()

const DEFAULTS := [
	{
		"id": "kerban", "name": "케르반", "kind": Kind.ICE,
		"surface": Color(0.43, 0.72, 0.73), "surface2": Color(0.84, 0.96, 0.97),
		"accent": Color(0.88, 0.98, 1.0), "atmo": Color(0.48, 0.76, 0.92),
		"sky_top": Color(0.012, 0.022, 0.055), "sky_bottom": Color(0.20, 0.38, 0.50),
		"radius": 70.0, "gravity": 0.8, "seed": 11, "pos": Vector2(520, 340),
		"landmarks": [
			{"angle": 0.15, "kind": "ice_cliff", "size": 1.2},
			{"angle": 1.85, "kind": "ice_cluster", "size": 1.1},
			{"angle": 3.65, "kind": "frozen_crater", "size": 1.3},
			{"angle": 5.35, "kind": "ice_cluster", "size": 0.9},
		],
	},
	{
		"id": "metia", "name": "메티아", "kind": Kind.METHANE,
		"surface": Color(0.32, 0.62, 0.43), "surface2": Color(0.62, 0.88, 0.68),
		"accent": Color(0.62, 0.94, 0.72), "atmo": Color(0.42, 0.72, 0.55),
		"sky_top": Color(0.008, 0.025, 0.035), "sky_bottom": Color(0.18, 0.38, 0.29),
		"radius": 95.0, "gravity": 0.65, "seed": 23, "pos": Vector2(1500, 640),
		"landmarks": [
			{"angle": 0.65, "kind": "vent", "size": 1.2},
			{"angle": 2.2, "kind": "crystal_forest", "size": 1.1},
			{"angle": 3.8, "kind": "gas_pool", "size": 1.3},
			{"angle": 5.35, "kind": "vent", "size": 0.9},
		],
	},
	{
		"id": "roca", "name": "로카", "kind": Kind.ROCKY,
		"surface": Color(0.62, 0.39, 0.25), "surface2": Color(0.82, 0.67, 0.47),
		"accent": Color(0.90, 0.72, 0.50), "atmo": Color(0.82, 0.55, 0.38),
		"sky_top": Color(0.025, 0.014, 0.022), "sky_bottom": Color(0.42, 0.27, 0.22),
		"radius": 120.0, "gravity": 1.1, "seed": 37, "pos": Vector2(2350, 260),
		"landmarks": [
			{"angle": 0.35, "kind": "crater_rim", "size": 1.25},
			{"angle": 2.05, "kind": "rock_spire", "size": 1.15},
			{"angle": 3.75, "kind": "lava_fissure", "size": 1.2},
			{"angle": 5.35, "kind": "crater_rim", "size": 1.0},
		],
	},
]


func _init(def: Dictionary = {}) -> void:
	display_name = def.get("name", "행성")
	id = str(def.get("id", display_name))
	body_type = str(def.get("body_type", "planet"))
	kind = int(def.get("kind", Kind.ROCKY))
	resource_id = str(def.get("resource", ResourceCatalogScript.for_planet_kind(kind)))
	if resource_id.is_empty():
		resource_display_name = ""
		resource_color = Color(0.62, 0.68, 0.76)
	else:
		var resource_info := ResourceCatalogScript.definition(resource_id)
		resource_display_name = String(resource_info["display_name"])
		resource_color = resource_info["color"]
	surface_color = def.get("surface", Color(0.5, 0.5, 0.5))
	surface_color2 = def.get("surface2", Color(0.8, 0.8, 0.8))
	accent_color = def.get("accent", Color(1.0, 1.0, 1.0))
	atmosphere_color = def.get("atmo", Color(0.7, 0.8, 1.0))
	sky_top_color = def.get("sky_top", Color(0.01, 0.02, 0.05))
	sky_bottom_color = def.get("sky_bottom", atmosphere_color.darkened(0.25))
	radius = float(def.get("radius", 80.0))
	star_color = def.get("star_color", star_color)
	gravity_scale = float(def.get("gravity", 1.0))
	terrain_seed = int(def.get("seed", 1))
	space_position = def.get("pos", Vector2.ZERO)
	zone = str(def.get("zone", ""))
	orbit_radius = float(def.get("orbit_radius", 0.0))
	orbit_angle = float(def.get("orbit_angle", space_position.angle()))
	parent_id = str(def.get("parent_id", ""))
	landable = bool(def.get("landable", body_type == "planet" or body_type == "moon" or body_type == "comet"))
	dockable = bool(def.get("dockable", body_type == "derelict"))
	collidable = bool(def.get("collidable", body_type == "asteroid" or body_type == "derelict"))
	node_count = int(def.get("node_count", 9 if landable else 0))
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
	if landmarks.is_empty() and landable:
		_set_default_landmarks()
	if landable:
		_generate_height_samples()
		_generate_features()
		_generate_textures()
		_generate_surface_details()
	else:
		height_samples.resize(Tuning.SAMPLE_COUNT)
		height_samples.fill(0.5)


func kind_text() -> String:
	if story_role == "material_source":
		return "폐우주선 · 신호 반응"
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
			match resource_id:
				ResourceCatalogScript.ICE:
					return "얼음 행성"
				ResourceCatalogScript.METHANE:
					return "메탄 행성"
				_:
					return "철광석 행성"


## HUD에 표시하는 "이름 · 종류" 문구. 이름에 종류가 이미 포함되어 있으면
## 중복 표기("소행성 · 소행성", "폐우주선 아르고 · 폐우주선")를 제거한다.
func label_text() -> String:
	var kind := kind_text()
	if kind.is_empty():
		return display_name
	if display_name.contains(kind) or kind.contains(display_name):
		return display_name
	# 종류 문구의 단어 중 하나라도 이름에 포함되어 있으면(예: "엑시움 신호" ↔
	# "경계 신호 · 엑시움") 같은 대상을 두 번 설명하는 것이므로 종류를 생략한다.
	for token in kind.replace(" · ", " ").split(" ", false):
		if token.length() >= 2 and display_name.contains(token):
			return display_name
	return "%s · %s" % [display_name, kind]


func advance_comet(delta: float) -> Vector2:
	var previous := space_position
	if body_type == "comet" and orbit_radius > 0.0:
		orbit_angle = fposmod(orbit_angle + angular_speed * delta, TAU)
		space_position = Tuning.UNIVERSE_CENTER + Vector2.from_angle(orbit_angle) * orbit_radius
		velocity = Vector2.from_angle(orbit_angle + signf(angular_speed) * PI * 0.5) * (orbit_radius * absf(angular_speed))
	return space_position - previous


func sample_height_at(angle: float) -> float:
	if height_samples.is_empty():
		return 0.5
	var t := fposmod(angle, TAU) / TAU * float(Tuning.SAMPLE_COUNT)
	var i := int(t) % Tuning.SAMPLE_COUNT
	var j := (i + 1) % Tuning.SAMPLE_COUNT
	return lerpf(height_samples[i], height_samples[j], t - floor(t))


func height_at(angle: float) -> float:
	return (sample_height_at(angle) - 0.5) * 2.0 * Tuning.HEIGHT_AMPLITUDE


func angle_delta(angle: float, center: float) -> float:
	return fposmod(angle - center + PI, TAU) - PI


func _set_default_landmarks() -> void:
	match kind:
		Kind.ICE:
			landmarks = [
				{"angle": 0.15, "kind": "ice_cliff", "size": 1.2},
				{"angle": 1.85, "kind": "ice_cluster", "size": 1.1},
				{"angle": 3.65, "kind": "frozen_crater", "size": 1.3},
			]
		Kind.METHANE:
			landmarks = [
				{"angle": 0.65, "kind": "vent", "size": 1.2},
				{"angle": 2.2, "kind": "crystal_forest", "size": 1.1},
				{"angle": 3.8, "kind": "gas_pool", "size": 1.3},
			]
		_:
			landmarks = [
				{"angle": 0.35, "kind": "crater_rim", "size": 1.25},
				{"angle": 2.05, "kind": "rock_spire", "size": 1.15},
				{"angle": 3.75, "kind": "lava_fissure", "size": 1.2},
			]


func _generate_height_samples() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain_seed
	var waves: Array = []
	match kind:
		Kind.ICE:
			waves = [[2, 0.16], [3, 0.1], [5, 0.05], [9, 0.02]]
		Kind.METHANE:
			waves = [[2, 0.3], [3, 0.22], [5, 0.12], [7, 0.06]]
		_:
			waves = [[2, 0.28], [3, 0.24], [5, 0.18], [7, 0.14], [11, 0.1], [17, 0.06]]
	var phases := PackedFloat32Array()
	for wave in waves:
		phases.append(rng.randf() * TAU)
	height_samples.resize(Tuning.SAMPLE_COUNT)
	for i in Tuning.SAMPLE_COUNT:
		var a := TAU * float(i) / float(Tuning.SAMPLE_COUNT)
		var h := 0.0
		for j in waves.size():
			h += float(waves[j][1]) * sin(float(waves[j][0]) * a + phases[j])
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
			"vent":
				_add_bump(angle, 0.055 * landmark_size, 0.08)
			"gas_pool":
				_add_bump(angle, -0.045 * landmark_size, 0.12)
			"crystal_forest":
				_add_bump(angle, 0.04 * landmark_size, 0.09)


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
	for pass_index in 4:
		for i in Tuning.SAMPLE_COUNT:
			var next: int = (i + 1) % Tuning.SAMPLE_COUNT
			var difference: float = height_samples[next] - height_samples[i]
			if absf(difference) > Tuning.MAX_HEIGHT_SAMPLE_DELTA:
				var correction: float = (absf(difference) - Tuning.MAX_HEIGHT_SAMPLE_DELTA) * 0.5 * signf(difference)
				height_samples[i] += correction
				height_samples[next] -= correction
	for i in Tuning.SAMPLE_COUNT:
		height_samples[i] = clampf(height_samples[i], 0.0, 1.0)


func _generate_features() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain_seed * 7 + 13
	features.clear()
	var pool: Array = []
	match kind:
		Kind.ICE:
			pool = [FEATURE_CRYSTAL, FEATURE_ROCK, FEATURE_CRYSTAL]
		Kind.METHANE:
			pool = [FEATURE_VENT, FEATURE_ROCK, FEATURE_CRYSTAL]
		_:
			pool = [FEATURE_ROCK, FEATURE_VENT, FEATURE_CRYSTAL]
	for i in 8:
		var angle := TAU * (float(i) + rng.randf_range(-0.25, 0.25)) / 8.0
		features.append({
			"angle": fposmod(angle, TAU),
			"kind": pool[rng.randi() % pool.size()],
			"size": rng.randf_range(0.45, 0.85),
		})
	for i in 2:
		features.append({
			"angle": fposmod(0.7 + float(i) * PI, TAU),
			"kind": FEATURE_CRYSTAL,
			"size": rng.randf_range(0.65, 0.9),
		})


func _generate_textures() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = terrain_seed * 11 + 5
	textures.clear()
	var pool: Array = []
	match kind:
		Kind.ICE:
			pool = ["ice_crack", "ice_shard", "ice_crack"]
		Kind.METHANE:
			pool = ["bubble", "vent_pattern", "bubble"]
		_:
			pool = ["rock", "dust", "rock"]
	for i in 18:
		textures.append({
			"angle": fposmod(TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / 18.0, TAU),
			"kind": pool[i % pool.size()],
			"size": rng.randf_range(0.55, 1.0),
		})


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
