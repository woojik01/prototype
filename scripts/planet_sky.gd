extends Control

var data: PlanetData
var horizon_y := 490.0
var atmosphere_strength := 0.0

var _atmosphere_rect: ColorRect
var _material: ShaderMaterial


func setup(planet_data: PlanetData) -> void:
	data = planet_data
	_update_material()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_atmosphere_rect = ColorRect.new()
	_atmosphere_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_atmosphere_rect)
	_atmosphere_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform vec4 atmosphere_color : source_color;
uniform float strength = 0.0;
uniform float horizon = 0.68;
void fragment() {
	float d = clamp((horizon - UV.y) / 0.65, 0.0, 1.0);
	float alpha = strength * pow(1.0 - d, 2.0) * 0.42;
	float noise = fract(sin(dot(UV, vec2(12.9898, 78.233))) * 43758.5453);
	alpha = max(alpha + (noise - 0.5) * 0.006 * strength, 0.0);
	COLOR = vec4(atmosphere_color.rgb, alpha);
}
"""
	_material = ShaderMaterial.new()
	_material.shader = shader
	_atmosphere_rect.material = _material
	_update_material()


func _process(_delta: float) -> void:
	_update_material()


func _update_material() -> void:
	if data == null or _material == null:
		return
	_material.set_shader_parameter("atmosphere_color", data.atmosphere_color)
	_material.set_shader_parameter("strength", atmosphere_strength)
	var height := maxf(size.y, 1.0)
	_material.set_shader_parameter("horizon", clampf(horizon_y / height, 0.0, 1.0))
