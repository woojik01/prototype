extends Control

const UIStyle = preload("res://scripts/ui_style.gd")

const BAR_WIDTH := 240.0
const BAR_HEIGHT := 16.0
const GAUGE_WIDTH := 440.0
const GAUGE_HEIGHT := 22.0
const GAUGE_MAX := 520.0
const EDGE_MARGIN := 42.0
const STAT_PANEL_HEIGHT := 174.0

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


func warning_active(approach: float, dist: float, gravity_radius: float) -> bool:
	return dist < gravity_radius and approach > Tuning.WARNING_SPEED


func display_approach(approach: float) -> float:
	return maxf(approach, 0.0)


func oxygen_warning_active() -> bool:
	return GameState.oxygen <= Tuning.OXYGEN_LOW_THRESHOLD


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if ship == null or camera == null or _font == null:
		return
	var viewport_size := get_viewport_rect().size
	var w := size.x if size.x > 0.0 else viewport_size.x
	var h := size.y if size.y > 0.0 else viewport_size.y
	UIStyle.draw_panel(self, Rect2(8, 8, BAR_WIDTH + 16, STAT_PANEL_HEIGHT), 14)
	_draw_stat_bar(Vector2(16, 14), "연료", ship.fuel / Ship.MAX_FUEL, int(ship.fuel), Color(0.35, 0.62, 0.88))
	_draw_stat_bar(Vector2(16, 72), "선체", ship.hull / Ship.MAX_HULL, int(ship.hull), Color(0.42, 0.76, 0.55))
	var oxygen_color := Color(0.90, 0.30, 0.32) if oxygen_warning_active() else Color(0.35, 0.75, 0.88)
	_draw_stat_bar(Vector2(16, 130), "산소", GameState.oxygen / Tuning.OXYGEN_MAX, int(GameState.oxygen), oxygen_color)
	if oxygen_warning_active():
		UIStyle.draw_text(self, _font, Vector2(BAR_WIDTH + 28, 154), "산소 부족", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1.0, 0.42, 0.40))
	if not show_navigation:
		return
	var nearest := nearest_planet()
	if nearest == null:
		return
	var dist := nearest.position.distance_to(ship.position)
	UIStyle.draw_text(self, _font, Vector2(w - 376, 34), "%s · %d m" % [nearest.data.display_name, int(dist)], HORIZONTAL_ALIGNMENT_RIGHT, 360, 20)
	var approach := nearest.approach_speed(ship.velocity, ship.position)
	var gauge_alpha := 1.0
	if dist > nearest.gravity_radius() * 1.35 and absf(approach) < 1.0:
		gauge_alpha = 0.22
	_draw_approach_gauge(w, h, approach, gauge_alpha)
	if ship.control_enabled and warning_active(approach, dist, nearest.gravity_radius()):
		UIStyle.draw_text(self, _font, Vector2(0, 74), "경고: 충돌 위험! 접근 속도를 줄이세요", HORIZONTAL_ALIGNMENT_CENTER, w, 24, Color(1.0, 0.48, 0.40))
	_draw_offscreen_indicator(w, h, nearest, dist)


func _draw_stat_bar(pos: Vector2, title: String, ratio: float, value: int, color: Color) -> void:
	UIStyle.draw_text(self, _font, pos + Vector2(0, 16), "%s: %d" % [title, value], HORIZONTAL_ALIGNMENT_LEFT, -1, 17)
	var bar_pos := pos + Vector2(0, 24)
	var bar_rect := Rect2(bar_pos, Vector2(BAR_WIDTH, BAR_HEIGHT))
	UIStyle.draw_panel(self, bar_rect, 7, Color(0.12, 0.18, 0.28, 0.72), Color(0.72, 0.82, 0.95, 0.20))
	var fill_rect := Rect2(bar_pos, Vector2(BAR_WIDTH * clampf(ratio, 0.0, 1.0), BAR_HEIGHT))
	if fill_rect.size.x > 0.5:
		UIStyle.draw_panel(self, fill_rect, 7, color, Color(color.lightened(0.25), 0.45))


func _draw_approach_gauge(w: float, h: float, approach: float, alpha: float = 1.0) -> void:
	if alpha <= 0.001:
		return
	var gauge_pos := Vector2((w - GAUGE_WIDTH) * 0.5, h - 62.0)
	var panel_rect := Rect2(gauge_pos - Vector2(14, 42), Vector2(GAUGE_WIDTH + 28, 94))
	UIStyle.draw_panel(self, panel_rect, 14, Color(UIStyle.PANEL_COLOR, UIStyle.PANEL_COLOR.a * alpha), _fade(UIStyle.PANEL_BORDER, alpha))
	_zone(gauge_pos, 0.0, Tuning.SAFE_MAX, _fade(Color(0.30, 0.66, 0.43), alpha))
	_zone(gauge_pos, Tuning.SAFE_MAX, Tuning.ROUGH_MAX, _fade(Color(0.76, 0.70, 0.34), alpha))
	_zone(gauge_pos, Tuning.ROUGH_MAX, Tuning.COLLISION_MAX, _fade(Color(0.80, 0.46, 0.25), alpha))
	_zone(gauge_pos, Tuning.COLLISION_MAX, GAUGE_MAX, _fade(Color(0.72, 0.25, 0.28), alpha))
	UIStyle.draw_panel(self, Rect2(gauge_pos, Vector2(GAUGE_WIDTH, GAUGE_HEIGHT)), 7, Color(0, 0, 0, 0), _fade(Color(0.82, 0.88, 0.96, 0.42), alpha))
	var shown := display_approach(approach)
	var t := clampf(shown / GAUGE_MAX, 0.0, 1.0)
	var nx := gauge_pos.x + GAUGE_WIDTH * t
	draw_line(Vector2(nx, gauge_pos.y - 5), Vector2(nx, gauge_pos.y + GAUGE_HEIGHT + 5), _fade(Color(1, 1, 1, 0.95), alpha), 2.0)
	draw_circle(Vector2(nx, gauge_pos.y + GAUGE_HEIGHT * 0.5), 3.5, _fade(Color.WHITE, alpha))
	UIStyle.draw_text(self, _font, Vector2(gauge_pos.x, gauge_pos.y - 12), "접근 속도: %d" % int(shown), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, _fade(UIStyle.TEXT_COLOR, alpha))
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
		var width := maxf(x1 - x0, 70.0)
		UIStyle.draw_text(self, _font, Vector2(minf(x0, w - 10.0 - width), label_y), l[0], HORIZONTAL_ALIGNMENT_CENTER, width, 13, _fade(UIStyle.MUTED_TEXT, alpha))


func _zone(pos: Vector2, from: float, to: float, color: Color) -> void:
	var x := pos.x + GAUGE_WIDTH * (from / GAUGE_MAX)
	var zone_width := GAUGE_WIDTH * ((to - from) / GAUGE_MAX)
	draw_rect(Rect2(Vector2(x, pos.y), Vector2(zone_width, GAUGE_HEIGHT)), color, true)


func _fade(color: Color, alpha: float) -> Color:
	return Color(color.r, color.g, color.b, color.a * alpha)


func _draw_offscreen_indicator(w: float, h: float, nearest: Planet, dist: float) -> void:
	var screen_pos: Vector2 = get_viewport().get_canvas_transform() * nearest.position
	var screen_radius := maxf(nearest.data.radius, 1.0) * absf(camera.zoom.x)
	if screen_pos.x >= -screen_radius and screen_pos.x <= w + screen_radius and screen_pos.y >= -screen_radius and screen_pos.y <= h + screen_radius:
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
	draw_colored_polygon(PackedVector2Array([
		tip,
		tip - dir * 15.0 + perp * 7.0,
		tip - dir * 15.0 - perp * 7.0,
	]), Color(0.90, 0.78, 0.42, 0.85))
	var label_center := tip - dir * 42.0
	label_center.x = clampf(label_center.x, 94.0, w - 94.0)
	label_center.y = clampf(label_center.y, 54.0, h - 142.0)
	var label_rect := Rect2(label_center - Vector2(88, 17), Vector2(176, 34))
	UIStyle.draw_panel(self, label_rect, 17, Color(0.025, 0.045, 0.10, 0.90), Color(0.82, 0.88, 0.96, 0.34))
	UIStyle.draw_text(self, _font, label_rect.position + Vector2(8, 23), "%s %d m" % [nearest.data.display_name, int(dist)], HORIZONTAL_ALIGNMENT_CENTER, 160, 16, Color(0.94, 0.86, 0.58))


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
