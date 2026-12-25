class_name PlanetData
extends RefCounted

enum Kind {
	ICE,
	METHANE,
	ROCKY,
}

const FEATURE_CRYSTAL := "crystal"
const FEATURE_CRATER := "crater"
const FEATURE_ROCK := "rock"
const FEATURE_VENT := "vent"

var display_name: String
var kind: int
var surface_color: Color
var surface_color2: Color
var surface_spot_color: Color
var silhouette_color: Color
var accent_color: Color
var atmosphere_color: Color
var sky_top_color: Color
var sky_bottom_color: Color
var radius: float
var gravity_scale: float
var terrain_seed: int
var space_position: Vector2
var height_samples := PackedFloat32Array()
var features: Array = []
var landmarks: Array = []
var blots: Array = []
var craters: Array = []
var _base_height_samples := PackedFloat32Array()

const DEFAULTS := [
	{
		"name": "케르반", "kind": Kind.ICE,
		"surface": Color(0.55, 0.8, 0.85), "surface2": Color(0.9, 0.97, 1.0),
		"spot": Color(0.9, 0.97, 1.0), "silhouette": Color(0.28, 0.48, 0.58),
		"accent": Color(0.75, 0.95, 1.0), "atmo": Color(0.6, 0.9, 1.0),
		"sky_top": Color(0.015, 0.025, 0.06), "sky_bottom": Color(0.3, 0.55, 0.68),
		"radius": 70.0, "gravity": 0.8, "seed": 11, "pos": Vector2(520, 340),
		"blots": [
			{"angle": 0.35, "size": 0.24, "aspect": 2.2, "alpha": 0.72, "color": Color(0.9, 0.97, 1.0)},
			{"angle": 2.55, "size": 0.18, "aspect": 1.8, "alpha": 0.65, "color": Color(0.75, 0.9, 1.0)},
			{"angle": 4.75, "size": 0.28, "aspect": 2.5, "alpha": 0.6, "color": Color(0.9, 0.97, 1.0)},
		],
		"landmarks": [
			{"angle": 0.15, "kind": "ice_cliff", "size": 1.2},
			{"angle": 1.85, "kind": "ice_cluster", "size": 1.1},
			{"angle": 3.65, "kind": "frozen_crater", "size": 1.3},
			{"angle": 5.35, "kind": "ice_cluster", "size": 0.9},
		],
	},
	{
		"name": "메티아", "kind": Kind.METHANE,
		"surface": Color(0.38, 0.68, 0.52), "surface2": Color(0.65, 0.85, 0.45),
		"spot": Color(0.65, 0.85, 0.45), "silhouette": Color(0.18, 0.38, 0.3),
		"accent": Color(0.7, 1.0, 0.72), "atmo": Color(0.45, 0.85, 0.6),
		"sky_top": Color(0.01, 0.03, 0.04), "sky_bottom": Color(0.25, 0.5, 0.36),
		"radius": 95.0, "gravity": 0.65, "seed": 23, "pos": Vector2(1500, 640),
		"blots": [
			{"angle": 0.9, "size": 0.22, "aspect": 2.4, "alpha": 0.62, "color": Color(0.65, 0.85, 0.45)},
			{"angle": 2.9, "size": 0.26, "aspect": 2.0, "alpha": 0.58, "color": Color(0.35, 0.65, 0.42)},
			{"angle": 5.1, "size": 0.2, "aspect": 2.8, "alpha": 0.62, "color": Color(0.65, 0.85, 0.45)},
		],
		"landmarks": [
			{"angle": 0.65, "kind": "vent", "size": 1.2},
			{"angle": 2.2, "kind": "crystal_forest", "size": 1.1},
			{"angle": 3.8, "kind": "gas_pool", "size": 1.3},
			{"angle": 5.35, "kind": "vent", "size": 0.9},
		],
	},
	{
		"name": "로카", "kind": Kind.ROCKY,
		"surface": Color(0.65, 0.4, 0.25), "surface2": Color(0.45, 0.28, 0.16),
		"spot": Color(0.45, 0.28, 0.16), "silhouette": Color(0.32, 0.2, 0.16),
		"accent": Color(1.0, 0.78, 0.5), "atmo": Color(1.0, 0.6, 0.35),
		"sky_top": Color(0.03, 0.015, 0.02), "sky_bottom": Color(0.55, 0.3, 0.2),
		"radius": 120.0, "gravity": 1.1, "seed": 37, "pos": Vector2(2350, 260),
		"blots": [
			{"angle": 0.5, "size": 0.25, "aspect": 2.1, "alpha": 0.62, "color": Color(0.28, 0.22, 0.2)},
			{"angle": 2.7, "size": 0.28, "aspect": 2.5, "alpha": 0.58, "color": Color(0.8, 0.35, 0.18)},
			{"angle": 4.9, "size": 0.22, "aspect": 1.9, "alpha": 0.62, "color": Color(0.28, 0.22, 0.2)},
		],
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
	kind = int(def.get("kind", Kind.ROCKY))
	surface_color = def.get("surface", Color(0.5, 0.5, 0.5))
	surface_color2 = def.get("surface2", Color(0.8, 0.8, 0.8))
	surface_spot_color = def.get("spot", surface_color2)
	silhouette_color = def.get("silhouette", surface_color.darkened(0.42))
	accent_color = def.get("accent", Color(1.0, 1.0, 1.0))
	atmosphere_color = def.get("atmo", Color(0.7, 0.8, 1.0))
	sky_top_color = def.get("sky_top", Color(0.01, 0.02, 0.05))
	sky_bottom_color = def.get("sky_bottom", atmosphere_color.darkened(0.25))
	radius = float(def.get("radius", 80.0))
	gravity_scale = float(def.get("gravity", 1.0))
	terrain_seed = int(def.get("seed", 1))
	space_position = def.get("pos", Vector2.ZERO)
	var initial_landmarks: Array = def.get("landmarks", [])
	var initial_blots: Array = def.get("blots", [])
	landmarks = initial_landmarks.duplicate(true)
	blots = initial_blots.duplicate(true)
	if landmarks.is_empty():
		_set_default_landmarks()
	if blots.is_empty():
		_set_default_blots()
	_generate_height_samples()
	_generate_features()
	_base_height_samples = height_samples.duplicate()


func map_width() -> float:
	return radius * TAU * Tuning.DETAIL_SCALE


func sample_height_at(angle: float) -> float:
	if height_samples.is_empty():
		return 0.5
	var t := fposmod(angle, TAU) / TAU * float(Tuning.SAMPLE_COUNT)
	var i := int(t) % Tuning.SAMPLE_COUNT
	var j := (i + 1) % Tuning.SAMPLE_COUNT
	return lerpf(height_samples[i], height_samples[j], t - floor(t))


func feature_x(angle: float) -> float:
	return fposmod(angle, TAU) / TAU * map_width()


func angle_delta(angle: float, center: float) -> float:
	return fposmod(angle - center + PI, TAU) - PI


func ground_color() -> Color:
	return surface_color.darkened(0.06)


func add_crater(angle: float, size: float = 1.0) -> void:
	craters.append({"angle": fposmod(angle, TAU), "size": size})
	_add_crater_profile(angle, 0.16 * size, 0.2 + size * 0.025)
	_limit_height_slopes()


func reset_craters() -> void:
	craters.clear()
	if not _base_height_samples.is_empty():
		height_samples = _base_height_samples.duplicate()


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


func _set_default_blots() -> void:
	match kind:
		Kind.ICE:
			blots = [
				{"angle": 0.35, "size": 0.24, "aspect": 2.2, "alpha": 0.72, "color": surface_spot_color},
				{"angle": 3.8, "size": 0.2, "aspect": 2.0, "alpha": 0.62, "color": surface_spot_color},
			]
		Kind.METHANE:
			blots = [
				{"angle": 0.9, "size": 0.22, "aspect": 2.4, "alpha": 0.62, "color": surface_spot_color},
				{"angle": 3.8, "size": 0.26, "aspect": 2.0, "alpha": 0.58, "color": surface_color.darkened(0.18)},
			]
		_:
			blots = [
				{"angle": 0.5, "size": 0.25, "aspect": 2.1, "alpha": 0.62, "color": surface_color.darkened(0.5)},
				{"angle": 2.7, "size": 0.28, "aspect": 2.5, "alpha": 0.58, "color": accent_color.darkened(0.35)},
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
