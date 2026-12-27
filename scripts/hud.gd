extends Control

const UIStyle = preload("res://scripts/ui_style.gd")
const StoryStateScript = preload("res://scripts/story_state.gd")

const BAR_WIDTH := 240.0
const BAR_HEIGHT := 16.0
const GAUGE_WIDTH := 440.0
const GAUGE_HEIGHT := 22.0
const GAUGE_MAX := 520.0
const EDGE_MARGIN := 42.0
const STAT_PANEL_HEIGHT := 206.0

var ship: Ship
var planets: Array = []
var scan_bodies: Array = []
var camera: Camera2D
var show_navigation := true
var star_warning := false
var nebula_active := false
var notice_text := ""
var notice_time := 0.0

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


func bind(ship_ref: Ship, planets_ref: Array, camera_ref: Camera2D, bodies_ref: Array = []) -> void:
	ship = ship_ref
	planets = planets_ref
	camera = camera_ref
	scan_bodies = bodies_ref if not bodies_ref.is_empty() else planets_ref


func nearest_planet() -> Node2D:
	var best: Node2D = null
	var best_dist := INF
	var source: Array = scan_bodies if not scan_bodies.is_empty() else planets
	for p in source:
		if not p.data.landable and not p.data.dockable:
			continue
		var d: float = p.position.distance_to(ship.position)
		if d < best_dist:
			best_dist = d
			best = p
	return best


func nearest_dockable() -> Node2D:
	var best: Node2D = null
	var best_dist := INF
	for node in scan_bodies:
		if not node.data.dockable:
			continue
		var distance: float = node.position.distance_to(ship.position)
		if distance < best_dist:
			best_dist = distance
			best = node
	return best


func warning_active(approach: float, dist: float, gravity_radius: float) -> bool:
	return dist < gravity_radius and approach > Tuning.WARNING_SPEED


func display_approach(approach: float) -> float:
	return maxf(approach, 0.0)


func oxygen_warning_active() -> bool:
	return GameState.oxygen <= Tuning.OXYGEN_LOW_THRESHOLD


func show_notice(message: String) -> void:
	notice_text = message
	notice_time = Tuning.ZONE_NOTICE_DURATION


func _process(delta: float) -> void:
	notice_time = maxf(notice_time - delta, 0.0)
	queue_redraw()


func _draw() -> void:
	if ship == null or camera == null or _font == null:
		return
	var viewport_size := get_viewport_rect().size
	var w := size.x if size.x > 0.0 else viewport_size.x
	var h := size.y if size.y > 0.0 else viewport_size.y
	UIStyle.draw_panel(self, Rect2(8, 8, BAR_WIDTH + 16, STAT_PANEL_HEIGHT), 14)
	var link_color := UIStyle.MUTED_TEXT
	match GameState.story.earth_link:
		StoryStateScript.EarthLink.DELAYED:
			link_color = Color(0.90, 0.74, 0.38)
		StoryStateScript.EarthLink.ONE_WAY:
			link_color = Color(0.94, 0.56, 0.34)
		StoryStateScript.EarthLink.LOST:
			link_color = Color(1.0, 0.42, 0.40)
	UIStyle.draw_text(self, _font, Vector2(16, 194), "지구 통신: " + GameState.story.earth_link_text(), HORIZONTAL_ALIGNMENT_LEFT, 240, 14, link_color)
	_draw_stat_bar(Vector2(16, 14), "연료", ship.fuel / Ship.MAX_FUEL, int(ship.fuel), Color(0.35, 0.62, 0.88))
	_draw_stat_bar(Vector2(16, 72), "선체", ship.hull / Ship.MAX_HULL, int(ship.hull), Color(0.42, 0.76, 0.55))
	var oxygen_color := Color(0.90, 0.30, 0.32) if oxygen_warning_active() else Color(0.35, 0.75, 0.88)
	_draw_stat_bar(Vector2(16, 130), "산소", GameState.oxygen / Tuning.OXYGEN_MAX, int(GameState.oxygen), oxygen_color)
	if oxygen_warning_active():
		UIStyle.draw_text(self, _font, Vector2(BAR_WIDTH + 28, 154), "산소 부족", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1.0, 0.42, 0.40))
	if star_warning:
		UIStyle.draw_text(self, _font, Vector2(0, 122 if notice_time > 0.0 else 76), "항성에 너무 가까움", HORIZONTAL_ALIGNMENT_CENTER, w, 18, Color(1.0, 0.72, 0.42))
	if notice_time > 0.0 and not notice_text.is_empty():
		var notice_rect := Rect2((w - 520.0) * 0.5, 68, 520, 40)
		UIStyle.draw_panel(self, notice_rect, 14, Color(0.025, 0.045, 0.10, 0.90), Color(0.72, 0.82, 0.95, 0.30))
		UIStyle.draw_text(self, _font, notice_rect.position + Vector2(0, 26), notice_text, HORIZONTAL_ALIGNMENT_CENTER, notice_rect.size.x, 18)
	if GameState.procedural_mode:
		_draw_voyage_status(w)
	if not show_navigation:
		return
	_draw_world_labels(w, h)
	_draw_scan_indicators(w, h)
	var nearest := nearest_planet()
	if nearest == null:
		return
	var dist := nearest.position.distance_to(ship.position)
	var nearest_text := "신호 약함 · %d m" % int(dist) if nebula_active else "%s · %s · %d m" % [nearest.data.display_name, nearest.data.kind_text(), int(dist)]
	UIStyle.draw_text(self, _font, Vector2(w - 566, 34), nearest_text, HORIZONTAL_ALIGNMENT_RIGHT, 550, 19)
	if nearest is Planet:
		var landed_planet := nearest as Planet
		var approach: float = landed_planet.approach_speed(ship.velocity, ship.position)
		var gauge_alpha := 1.0
		if dist > landed_planet.gravity_radius() * 1.35 and absf(approach) < 1.0:
			gauge_alpha = 0.22
		_draw_approach_gauge(w, h, approach, gauge_alpha)
		if ship.control_enabled and warning_active(approach, dist, landed_planet.gravity_radius()):
			UIStyle.draw_text(self, _font, Vector2(0, 166), "경고: 충돌 위험! 접근 속도를 줄이세요", HORIZONTAL_ALIGNMENT_CENTER, w, 22, Color(1.0, 0.48, 0.40))
	var dock_target := nearest_dockable()
	if dock_target != null:
		_draw_docking_prompt(w, h, dock_target, dock_target.position.distance_to(ship.position))


func _draw_voyage_status(w: float) -> void:
	var distance_text := "지구 거리 · %d m" % int(GameState.distance_from_earth)
	UIStyle.draw_text(self, _font, Vector2(w - 390.0, 76.0), distance_text, HORIZONTAL_ALIGNMENT_RIGHT, 350.0, 16, UIStyle.MUTED_TEXT)
	if GameState.drive_ready:
		var speed_text := "경계 드라이브 · %d m/s" % int(ship.velocity.length())
		UIStyle.draw_text(self, _font, Vector2(w - 390.0, 100.0), speed_text, HORIZONTAL_ALIGNMENT_RIGHT, 350.0, 17, Color(0.72, 0.52, 1.0))
		var progress := clampf(GameState.distance_from_earth / Tuning.UNIVERSE_EDGE_DISTANCE, 0.0, 1.0)
		var bar := Rect2(w - 390.0, 110.0, 350.0, 5.0)
		draw_rect(bar, Color(0.16, 0.12, 0.24, 0.8), true)
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * progress, bar.size.y)), Color(0.72, 0.42, 1.0, 0.9), true)
	else:
		var hint := "엑시움 %d · C 키로 경계 드라이브 제작" % GameState.get_resource_count("exium")
		UIStyle.draw_text(self, _font, Vector2(w - 430.0, 100.0), hint, HORIZONTAL_ALIGNMENT_RIGHT, 390.0, 15, Color(0.72, 0.52, 1.0))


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


func _draw_docking_prompt(w: float, h: float, target: Node2D, dist: float) -> void:
	if dist > target.data.radius + Tuning.DOCKING_RANGE:
		return
	var can_dock := ship.velocity.length() <= Tuning.DOCKING_MAX_SPEED
	var text := "[F] 도킹" if can_dock else "감속 후 도킹"
	var rect := Rect2((w - 220.0) * 0.5, h - 166, 220, 42)
	UIStyle.draw_panel(self, rect, 18, Color(0.025, 0.045, 0.10, 0.92), Color(0.72, 0.82, 0.95, 0.38))
	UIStyle.draw_text(self, _font, rect.position + Vector2(0, 27), text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 19)


func _draw_world_labels(w: float, h: float) -> void:
	if nebula_active:
		return
	var candidates: Array = []
	var nearest := nearest_planet()
	for node in scan_bodies:
		if node == nearest:
			continue
		var dist: float = node.position.distance_to(ship.position)
		if dist > 350.0:
			continue
		var screen_pos: Vector2 = get_viewport().get_canvas_transform() * node.position
		var radius := maxf(node.data.radius, 1.0) * absf(camera.zoom.x)
		if screen_pos.x < -radius or screen_pos.x > w + radius or screen_pos.y < -radius or screen_pos.y > h + radius:
			continue
		candidates.append({"node": node, "screen": screen_pos, "radius": radius, "distance": dist})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["distance"]) < float(b["distance"]))
	var occupied: Array[Rect2] = []
	for candidate in candidates:
		var node: Node2D = candidate["node"]
		var at: Vector2 = candidate["screen"] + Vector2(float(candidate["radius"]) + 10.0, -float(candidate["radius"]) - 8.0)
		at.x = clampf(at.x, 120.0, w - 120.0)
		at.y = clampf(at.y, 198.0, h - 150.0)
		var rect := Rect2(at - Vector2(110.0, 20.0), Vector2(220.0, 28.0))
		var overlaps := false
		for existing in occupied:
			if existing.intersects(rect):
				overlaps = true
				break
		if overlaps:
			continue
		occupied.append(rect)
		var color: Color = Color(0.72, 0.76, 0.82) if node.data.body_type == "derelict" else node.data.resource_color
		UIStyle.draw_text(self, _font, at, "%s · %s" % [node.data.display_name, node.data.kind_text()], HORIZONTAL_ALIGNMENT_CENTER, 220, 14, color)


func _draw_scan_indicators(w: float, h: float) -> void:
	if nebula_active:
		return
	var center := Vector2(w, h) * 0.5
	var candidates: Array = []
	for node in scan_bodies:
		var dist: float = node.position.distance_to(ship.position)
		var screen_pos: Vector2 = get_viewport().get_canvas_transform() * node.position
		var radius := maxf(node.data.radius, 1.0) * absf(camera.zoom.x)
		if screen_pos.x >= -radius and screen_pos.x <= w + radius and screen_pos.y >= -radius and screen_pos.y <= h + radius:
			continue
		candidates.append({"node": node, "screen": screen_pos, "distance": dist})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["distance"]) < float(b["distance"]))
	var occupied: Array[Vector2] = []
	for candidate in candidates:
		if occupied.size() >= 5:
			break
		var node: Node2D = candidate["node"]
		var direction: Vector2 = (candidate["screen"] - center).normalized()
		var half := Vector2(w, h) * 0.5 - Vector2(EDGE_MARGIN, EDGE_MARGIN)
		var tx := half.x / absf(direction.x) if absf(direction.x) > 0.001 else INF
		var ty := half.y / absf(direction.y) if absf(direction.y) > 0.001 else INF
		var tip := _clamp_indicator(center + direction * minf(tx, ty), w, h)
		var crowded := false
		for existing in occupied:
			if existing.distance_to(tip) < 38.0:
				crowded = true
				break
		if crowded:
			continue
		occupied.append(tip)
		_draw_scan_indicator(node, float(candidate["distance"]), candidate["screen"], center, w, h, occupied.size() - 1)


func _draw_scan_indicator(node: Node2D, dist: float, screen_pos: Vector2, center: Vector2, w: float, h: float, index: int) -> void:
	var dir := (screen_pos - center).normalized()
	if dir.length_squared() < 0.001:
		return
	var half := Vector2(w, h) * 0.5 - Vector2(EDGE_MARGIN, EDGE_MARGIN)
	var tx := half.x / absf(dir.x) if absf(dir.x) > 0.001 else INF
	var ty := half.y / absf(dir.y) if absf(dir.y) > 0.001 else INF
	var tip := _clamp_indicator(center + dir * minf(tx, ty), w, h)
	var color: Color = Color(0.72, 0.76, 0.82) if node.data.body_type == "derelict" else node.data.resource_color
	match node.data.body_type:
		"planet":
			draw_circle(tip, 6.0, color)
		"moon":
			draw_circle(tip, 4.0, color)
		"comet":
			draw_line(tip - dir * 10.0, tip, Color(color, 0.45), 2.0)
			draw_circle(tip, 3.0, color)
		"derelict":
			draw_rect(Rect2(tip - Vector2(5, 4), Vector2(10, 8)), color)
		"exotic_matter", "cache", "meteor":
			draw_colored_polygon(PackedVector2Array([
				tip + Vector2(0, -7), tip + Vector2(6, 0),
				tip + Vector2(0, 7), tip + Vector2(-6, 0),
			]), color)
		"star", "cluster":
			draw_circle(tip, 5.0, color)
	var distance_at := tip - dir * 16.0 + Vector2(0.0, float(index % 2) * 14.0)
	distance_at.x = clampf(distance_at.x, 92.0, w - 92.0)
	distance_at.y = clampf(distance_at.y, 202.0, h - 150.0)
	UIStyle.draw_text(self, _font, distance_at, "%d m" % int(dist), HORIZONTAL_ALIGNMENT_CENTER, 72, 12, Color(color, 0.92))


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
	if tip.x < 280.0 and tip.y < 190.0:
		tip.x = 300.0
	if tip.x > w - 570.0 and tip.y < 76.0:
		tip.y = 88.0
	if notice_time > 0.0 and not notice_text.is_empty():
		var notice_rect := Rect2((w - 520.0) * 0.5, 68, 520, 40)
		if notice_rect.grow(8.0).has_point(tip):
			tip.y = notice_rect.end.y + 16.0
	return tip
