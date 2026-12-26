extends Control

const TILE := Vector2(1600, 900)
const SYSTEM_TINT_STRENGTH := 0.09
const DEFAULT_TINT := Color(0.055, 0.035, 0.075)
const LAYER_SPECS := [
	{"count": 150, "parallax": 0.08, "min_size": 0.45, "max_size": 1.15, "alpha": 0.42},
	{"count": 70, "parallax": 0.2, "min_size": 0.7, "max_size": 1.65, "alpha": 0.68},
	{"count": 35, "parallax": 0.45, "min_size": 1.1, "max_size": 2.5, "alpha": 0.95},
]

var focus := Vector2.ZERO
var system_tint := DEFAULT_TINT

var _layers: Array = []
var _nebula_rect: ColorRect
var _nebula_material: ShaderMaterial


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240917
	_layers.clear()
	for spec in LAYER_SPECS:
		var stars: Array = []
		for i in spec.count:
			stars.append({
				"pos": Vector2(rng.randf() * TILE.x, rng.randf() * TILE.y),
				"radius": rng.randf_range(spec.min_size, spec.max_size),
				"alpha": rng.randf_range(spec.alpha * 0.35, spec.alpha),
			})
		_layers.append({"parallax": spec.parallax, "stars": stars})
	_build_nebula()


func _build_nebula() -> void:
	_nebula_rect = ColorRect.new()
	_nebula_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nebula_rect.show_behind_parent = true
	_nebula_rect.z_index = -1
	_nebula_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform vec2 focus = vec2(0.0);
uniform vec3 system_tint = vec3(0.055, 0.035, 0.075);

vec3 soft_blob(vec2 uv, vec2 center, vec2 radius, vec3 tint) {
	vec2 q = (uv - center) / radius;
	float falloff = exp(-dot(q, q) * 2.4);
	return tint * falloff;
}

void fragment() {
	vec2 uv = UV;
	vec2 drift = focus * 0.000012;
	vec3 color = vec3(0.008, 0.012, 0.032);
	color += soft_blob(uv, vec2(0.18, 0.28) + drift, vec2(0.34, 0.42), vec3(0.055, 0.035, 0.09));
	color += soft_blob(uv, vec2(0.76, 0.22) - drift * 0.7, vec2(0.38, 0.34), vec3(0.03, 0.06, 0.09));
	color += soft_blob(uv, vec2(0.58, 0.82) + drift * 0.4, vec2(0.42, 0.30), vec3(0.07, 0.035, 0.06));
	color += soft_blob(uv, vec2(0.06, 0.88) - drift * 0.5, vec2(0.30, 0.36), vec3(0.025, 0.065, 0.075));
	color += system_tint * 0.18;
	float grain = fract(sin(dot(uv, vec2(12.9898, 78.233))) * 43758.5453);
	color += (grain - 0.5) * 0.006;
	COLOR = vec4(color, 1.0);
}
"""
	_nebula_material = ShaderMaterial.new()
	_nebula_material.shader = shader
	_nebula_rect.material = _nebula_material
	add_child(_nebula_rect)


func _process(_delta: float) -> void:
	if _nebula_material != null:
		_nebula_material.set_shader_parameter("focus", focus)
		_nebula_material.set_shader_parameter("system_tint", Vector3(system_tint.r, system_tint.g, system_tint.b))
	queue_redraw()


func set_system_tint(color: Color) -> void:
	# 항성 색의 색상만 아주 옅게 배경에 반영한다 (밝기 정규화 후 강도 제한).
	var brightest := maxf(color.r, maxf(color.g, color.b))
	if brightest > 0.001:
		system_tint = Color(color.r / brightest, color.g / brightest, color.b / brightest) * SYSTEM_TINT_STRENGTH
	else:
		system_tint = DEFAULT_TINT
	if _nebula_material != null:
		_nebula_material.set_shader_parameter("system_tint", Vector3(system_tint.r, system_tint.g, system_tint.b))
	queue_redraw()


func _wrap(v: Vector2) -> Vector2:
	return Vector2(fposmod(v.x, TILE.x), fposmod(v.y, TILE.y))


func _draw() -> void:
	var vp := size
	for layer in _layers:
		var parallax: float = layer.parallax
		for s in layer.stars:
			var sp := _wrap(s.pos - focus * parallax)
			for ox in [-TILE.x, 0.0, TILE.x]:
				for oy in [-TILE.y, 0.0, TILE.y]:
					var p: Vector2 = sp + Vector2(ox, oy)
					if p.x >= -4.0 and p.y >= -4.0 and p.x <= vp.x + 4.0 and p.y <= vp.y + 4.0:
						var star_color := Color(0.82, 0.88, 1.0, s.alpha)
						draw_circle(p, s.radius, star_color)
