extends Control

const BAR_WIDTH := 240.0
const BAR_HEIGHT := 16.0
const GAUGE_WIDTH := 440.0
const GAUGE_HEIGHT := 22.0
const GAUGE_MAX := 320.0
const EDGE_MARGIN := 42.0

var ship: Ship
var planet: Planet

var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var system_font := SystemFont.new()
	system_font.font_names = PackedStringArray([
		"Noto Sans CJK KR", "Noto Sans KR", "Malgun Gothic",
		"Apple SD Gothic Neo", "NanumGothic", "sans-serif",
	])
	system_font.allow_system_fallback = true
	_font = system_font


func bind(ship_ref: Ship, planet_ref: Planet) -> void:
	ship = ship_ref
	planet = planet_ref


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if ship == null or planet == null:
		return
	var w := size.x
	var h := size.y
	_draw_stat_bar(Vector2(16, 14), "연료", ship.fuel / Ship.MAX_FUEL, int(ship.fuel), Color(0.35, 0.65, 1.0))
	_draw_stat_bar(Vector2(16, 72), "선체", ship.hull / Ship.MAX_HULL, int(ship.hull), Color(0.4, 0.85, 0.5))
	var dist := planet.position.distance_to(ship.position)
	draw_string(_font, Vector2(w - 316, 34), "행성까지 거리: %d m" % int(dist), HORIZONTAL_ALIGNMENT_RIGHT, 300, 20, Color(0.9, 0.9, 0.95))
	_draw_approach_gauge(w, h)
	var approach := planet.approach_speed(ship.velocity, ship.position)
	if dist < planet.GRAVITY_RADIUS and approach > planet.SAFE_MAX and not planet.landed:
		draw_string(_font, Vector2(0, 74), "경고: 행성 접근 속도가 위험합니다!", HORIZONTAL_ALIGNMENT_CENTER, w, 24, Color(1.0, 0.4, 0.35))
	_draw_offscreen_indicator(w, h, dist)


func _draw_stat_bar(pos: Vector2, title: String, ratio: float, value: int, color: Color) -> void:
	draw_string(_font, pos + Vector2(0, 16), "%s: %d" % [title, value], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.85, 0.87, 0.92))
	var bar_pos := pos + Vector2(0, 24)
	draw_rect(Rect2(bar_pos, Vector2(BAR_WIDTH, BAR_HEIGHT)), Color(1, 1, 1, 0.12), true)
	draw_rect(Rect2(bar_pos, Vector2(BAR_WIDTH * clampf(ratio, 0.0, 1.0), BAR_HEIGHT)), color, true)
	draw_rect(Rect2(bar_pos, Vector2(BAR_WIDTH, BAR_HEIGHT)), Color(1, 1, 1, 0.35), false, 1.0)


func _draw_approach_gauge(w: float, h: float) -> void:
	var gauge_pos := Vector2((w - GAUGE_WIDTH) * 0.5, h - 84.0)
	var approach := planet.approach_speed(ship.velocity, ship.position)
	_zone(gauge_pos, 0.0, planet.SAFE_MAX, Color(0.2, 0.8, 0.4))
	_zone(gauge_pos, planet.SAFE_MAX, planet.ROUGH_MAX, Color(0.95, 0.85, 0.2))
	_zone(gauge_pos, planet.ROUGH_MAX, planet.COLLISION_MAX, Color(0.95, 0.5, 0.15))
	_zone(gauge_pos, planet.COLLISION_MAX, GAUGE_MAX, Color(0.9, 0.2, 0.2))
	draw_rect(Rect2(gauge_pos, Vector2(GAUGE_WIDTH, GAUGE_HEIGHT)), Color(1, 1, 1, 0.5), false, 1.0)
	var t := clampf(approach / GAUGE_MAX, 0.0, 1.0)
	var nx := gauge_pos.x + GAUGE_WIDTH * t
	draw_line(Vector2(nx, gauge_pos.y - 4), Vector2(nx, gauge_pos.y + GAUGE_HEIGHT + 4), Color(1, 1, 1), 2.0)
	draw_string(_font, Vector2(gauge_pos.x, gauge_pos.y - 10), "접근 속도: %d" % int(maxf(approach, 0.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.9, 0.9, 0.95))
	var labels := [
		["안전", 0.0, planet.SAFE_MAX],
		["거친 착륙", planet.SAFE_MAX, planet.ROUGH_MAX],
		["충돌", planet.ROUGH_MAX, planet.COLLISION_MAX],
		["게임 오버", planet.COLLISION_MAX, GAUGE_MAX],
	]
	for l in labels:
		var x0: float = gauge_pos.x + GAUGE_WIDTH * (l[1] / GAUGE_MAX)
		var x1: float = gauge_pos.x + GAUGE_WIDTH * (l[2] / GAUGE_MAX)
		draw_string(_font, Vector2(x0, gauge_pos.y + GAUGE_HEIGHT + 22), l[0], HORIZONTAL_ALIGNMENT_CENTER, x1 - x0, 14, Color(0.85, 0.85, 0.9))


func _zone(pos: Vector2, from: float, to: float, color: Color) -> void:
	var x := pos.x + GAUGE_WIDTH * (from / GAUGE_MAX)
	var zone_width := GAUGE_WIDTH * ((to - from) / GAUGE_MAX)
	draw_rect(Rect2(Vector2(x, pos.y), Vector2(zone_width, GAUGE_HEIGHT)), color, true)


func _draw_offscreen_indicator(w: float, h: float, dist: float) -> void:
	var planet_screen := planet.position
	if planet_screen.x >= 0.0 and planet_screen.x <= w and planet_screen.y >= 0.0 and planet_screen.y <= h:
		return
	var center := Vector2(w, h) * 0.5
	var dir := (planet_screen - center).normalized()
	var half := Vector2(w, h) * 0.5 - Vector2(EDGE_MARGIN, EDGE_MARGIN)
	var tx := half.x / absf(dir.x) if absf(dir.x) > 0.001 else INF
	var ty := half.y / absf(dir.y) if absf(dir.y) > 0.001 else INF
	var tip := center + dir * minf(tx, ty)
	var perp := Vector2(-dir.y, dir.x)
	var color := Color(1.0, 0.85, 0.3)
	draw_colored_polygon(PackedVector2Array([
		tip,
		tip - dir * 22.0 + perp * 11.0,
		tip - dir * 22.0 - perp * 11.0,
	]), color)
	var text_center := tip - dir * 40.0
	draw_string(_font, Vector2(text_center.x - 60, text_center.y), "%d m" % int(dist), HORIZONTAL_ALIGNMENT_CENTER, 120, 18, color)
