class_name PlanetData
extends RefCounted

enum Kind {
	ICE,
	METHANE,
	ROCKY,
}

var display_name: String
var kind: Kind
var surface_color: Color
var surface_color2: Color
var atmosphere_color: Color
var sky_top_color: Color
var sky_bottom_color: Color
var radius: float
var gravity_scale: float
var terrain_seed: int
var space_position: Vector2

const DEFAULTS := [
	{
		"name": "케르반", "kind": Kind.ICE,
		"surface": Color(0.55, 0.8, 0.85), "surface2": Color(0.9, 0.97, 1.0), "atmo": Color(0.6, 0.9, 1.0),
		"sky_top": Color(0.16, 0.28, 0.42), "sky_bottom": Color(0.55, 0.75, 0.85),
		"radius": 70.0, "gravity": 0.8, "seed": 11, "pos": Vector2(520, 340),
	},
	{
		"name": "메티아", "kind": Kind.METHANE,
		"surface": Color(0.2, 0.55, 0.45), "surface2": Color(0.35, 0.75, 0.4), "atmo": Color(0.4, 0.9, 0.6),
		"sky_top": Color(0.08, 0.22, 0.2), "sky_bottom": Color(0.35, 0.6, 0.45),
		"radius": 95.0, "gravity": 0.65, "seed": 23, "pos": Vector2(1500, 640),
	},
	{
		"name": "로카", "kind": Kind.ROCKY,
		"surface": Color(0.65, 0.4, 0.25), "surface2": Color(0.45, 0.28, 0.16), "atmo": Color(1.0, 0.6, 0.35),
		"sky_top": Color(0.25, 0.14, 0.12), "sky_bottom": Color(0.75, 0.45, 0.28),
		"radius": 120.0, "gravity": 1.1, "seed": 37, "pos": Vector2(2350, 260),
	},
]


func _init(p_name: String, p_kind: Kind, p_surface: Color, p_surface2: Color, p_atmo: Color, p_sky_top: Color, p_sky_bottom: Color, p_radius: float, p_gravity: float, p_seed: int, p_pos: Vector2) -> void:
	display_name = p_name
	kind = p_kind
	surface_color = p_surface
	surface_color2 = p_surface2
	atmosphere_color = p_atmo
	sky_top_color = p_sky_top
	sky_bottom_color = p_sky_bottom
	radius = p_radius
	gravity_scale = p_gravity
	terrain_seed = p_seed
	space_position = p_pos
