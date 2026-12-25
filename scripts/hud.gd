extends Control

## HUD. 카메라 회전/줌의 영향을 받지 않는 CanvasLayer 위에 그린다.

const BAR_WIDTH := 240.0
const BAR_HEIGHT := 16.0
const GAUGE_WIDTH := 440.0
const GAUGE_HEIGHT := 22.0
const GAUGE_MAX := 520.0
const EDGE_MARGIN := 42.0

var ship: Ship
var planets: Array = []
var camera: Camera2D
var show_navigation := true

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


func bind(ship_ref: Ship, planets_ref: Array, camera_ref: Camera2D) -> void:
	ship = ship_ref
	planets = planets_ref
	camera = camera_ref


func nearest_planet() -> Planet:
	var best: Planet = null
	var best_dist := INF
	for p in planets:
		var d: float = p.position.distance_to(ship.position)
		if d < best_dist:
			best_dist = d
			best = p
	return best


## 충돌 구간(260 초과)에서만 경고. 거친 착륙 구간에서는 겁주지 않는다.
func warning_active(approach: float, dist: float, gravity_radius: float) -> bool:
	return dist < gravity_radius and approach > Tuning.WARNING_SPEED


func display_approach(approach: float) -> float:
	return maxf(approach, 0.0)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if ship == null or planets.is_empty() or camera == null:
		return
	var w := size.x
	var h := size.y
	_draw_stat_bar(Vector2(16, 14), "연료", ship.fuel / Ship.MAX_FUEL, int(ship.fuel), Color(0.35, 0.65, 1.0))
	_draw_stat_bar(Vector2(16, 72), "선체", ship.hull / Ship.MAX_HULL, int(ship.hull), Color(0.4, 0.85, 0.5))
	if not show_navigation:
		return
	var nearest := nearest_planet()
	if nearest == null:
		return
	var dist := nearest.position.distance_to(ship.position)
	draw_string(_font, Vector2(w - 376, 34), "%s · %d m" % [nearest.data.display_name, int(dist)], HORIZONTAL_ALIGNMENT_RIGHT, 360, 20, Color(0.9, 0.9, 0.95))
	var approach := nearest.approach_speed(ship.velocity, ship.position)
	_draw_approach_gauge(w, h, approach)
	if ship.control_enabled and warning_active(approach, dist, nearest.gravity_radius()):
		draw_string(_font, Vector2(0, 74), "경고: 충돌 위험! 접근 속도를 줄이세요", HORIZONTAL_ALIGNMENT_CENTER, w, 24, Color(1.0, 0.4, 0.35))
	_draw_offscreen_indicator(w, h, nearest, dist)


func _draw_stat_bar(pos: Vector2, title: String, ratio: float, value: int, color: Color) -> void:
	draw_string(_font, pos + Vector2(0, 16), "%s: %d" % [title, value], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.85, 0.87, 0.92))
	var bar_pos := pos + Vector2(0, 24)
	draw_rect(Rect2(bar_pos, Vector2(BAR_WIDTH, BAR_HEIGHT)), Color(1, 1, 1, 0.12), true)
	draw_rect(Rect2(bar_pos, Vector2(BAR_WIDTH * clampf(ratio, 0.0, 1.0), BAR_HEIGHT)), color, true)
	draw_rect(Rect2(bar_pos, Vector2(BAR_WIDTH, BAR_HEIGHT)), Color(1, 1, 1, 0.35), false, 1.0)


func _draw_approach_gauge(w: float, h: float, approach: float) -> void:
	var gauge_pos := Vector2((w - GAUGE_WIDTH) * 0.5, h - 84.0)
	_zone(gauge_pos, 0.0, Tuning.SAFE_MAX, Color(0.2, 0.8, 0.4))
	_zone(gauge_pos, Tuning.SAFE_MAX, Tuning.ROUGH_MAX, Color(0.95, 0.85, 0.2))
	_zone(gauge_pos, Tuning.ROUGH_MAX, Tuning.COLLISION_MAX, Color(0.95, 0.5, 0.15))
	_zone(gauge_pos, Tuning.COLLISION_MAX, GAUGE_MAX, Color(0.9, 0.2, 0.2))
	draw_rect(Rect2(gauge_pos, Vector2(GAUGE_WIDTH, GAUGE_HEIGHT)), Color(1, 1, 1, 0.5), false, 1.0)
	var shown := display_approach(approach)
	var t := clampf(shown / GAUGE_MAX, 0.0, 1.0)
	var nx := gauge_pos.x + GAUGE_WIDTH * t
	draw_line(Vector2(nx, gauge_pos.y - 4), Vector2(nx, gauge_pos.y + GAUGE_HEIGHT + 4), Color(1, 1, 1), 2.0)
	draw_string(_font, Vector2(gauge_pos.x, gauge_pos.y - 10), "접근 속도: %d" % int(shown), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.9, 0.9, 0.95))
	var labels := [
		["안전", 0.0, Tuning.SAFE_MAX],
		["거친 착륙", Tuning.SAFE_MAX, Tuning.ROUGH_MAX],
		["충돌", Tuning.ROUGH_MAX, Tuning.COLLISION_MAX],
		["게임 오버", Tuning.COLLISION_MAX, GAUGE_MAX],
	]
	var label_y := gauge_pos.y + GAUGE_HEIGHT + 22.0
	for l in labels:
		var x0: float = gauge_pos.x + GAUGE_WIDTH * (l[1] / GAUGE_MAX)
		var x1: float = minf(gauge_pos.x + GAUGE_WIDTH * (l[2] / GAUGE_MAX), w - 10.0)
		# 게임 오버 라벨이 화면 밖으로 잘리지 않게 폭을 보장한다.
		var width := maxf(x1 - x0, 70.0)
		draw_string(_font, Vector2(minf(x0, w - 10.0 - width), label_y), l[0], HORIZONTAL_ALIGNMENT_CENTER, width, 14, Color(0.85, 0.85, 0.9))


func _zone(pos: Vector2, from: float, to: float, color: Color) -> void:
	var x := pos.x + GAUGE_WIDTH * (from / GAUGE_MAX)
	var zone_width := GAUGE_WIDTH * ((to - from) / GAUGE_MAX)
	draw_rect(Rect2(Vector2(x, pos.y), Vector2(zone_width, GAUGE_HEIGHT)), color, true)


func _draw_offscreen_indicator(w: float, h: float, nearest: Planet, dist: float) -> void:
	var screen_pos := (nearest.position - camera.position) * camera.zoom + Vector2(w, h) * 0.5
	if screen_pos.x >= 0.0 and screen_pos.x <= w and screen_pos.y >= 0.0 and screen_pos.y <= h:
		return
	var center := Vector2(w, h) * 0.5
	var dir := (screen_pos - center).normalized()
	if dir.length_squared() < 0.001:
		return
	var half := Vector2(w, h) * 0.5 - Vector2(EDGE_MARGIN, EDGE_MARGIN)
	var tx := half.x / absf(dir.x) if absf(dir.x) > 0.001 else INF
	var ty := half.y / absf(dir.y) if absf(dir.y) > 0.001 else INF
	var tip := center + dir * minf(tx, ty)
	tip = _clamp_indicator(tip, w, h)
	var perp := Vector2(-dir.y, dir.x)
	var color := Color(1.0, 0.85, 0.3)
	draw_colored_polygon(PackedVector2Array([
		tip,
		tip - dir * 22.0 + perp * 11.0,
		tip - dir * 22.0 - perp * 11.0,
	]), color)
	var text_center := tip - dir * 44.0
	text_center.x = clampf(text_center.x, 100.0, w - 100.0)
	text_center.y = clampf(text_center.y, 70.0, h - 150.0)
	draw_string(_font, Vector2(text_center.x - 90, text_center.y), "%s %d m" % [nearest.data.display_name, int(dist)], HORIZONTAL_ALIGNMENT_CENTER, 180, 18, color)


## 행성 표시가 접근 속도 게이지(하단 중앙)나 조이스틱(좌하단),
## 브레이크 버튼(우하단) 위에 겹쳐 그리지 않게 화면 가장자리 안쪽으로 클램프한다.
func _clamp_indicator(tip: Vector2, w: float, h: float) -> Vector2:
	var gauge_left := (w - GAUGE_WIDTH) * 0.5 - 30.0
	var gauge_right := (w + GAUGE_WIDTH) * 0.5 + 30.0
	var gauge_top := h - 130.0
	if tip.y > gauge_top and tip.x > gauge_left and tip.x < gauge_right:
		tip.y = gauge_top
	if tip.y > h - 300.0 and tip.x < 320.0:
		tip.x = 320.0
	if tip.y > h - 260.0 and tip.x > w - 220.0:
		tip.x = w - 220.0
	return tip
