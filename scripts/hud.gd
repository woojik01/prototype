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
## M8.2: 우주 씬이 매 프레임 갱신하는 현재 목표 월드 대상 {"pos": Vector2, "label": String}.
var objective_marker: Dictionary = {}
## M8.2: 경계 항해 정보 {"active": bool, "gate_distance": float, "lateral": float}.
var cruise_info: Dictionary = {}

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
		# M8.2: 우측 목표 블록과 겹치지 않도록 폭을 440으로 줄인다.
		var notice_rect := Rect2((w - 440.0) * 0.5, 64, 440, 40)
		UIStyle.draw_panel(self, notice_rect, 14, Color(0.025, 0.045, 0.10, 0.90), Color(0.72, 0.82, 0.95, 0.30))
		UIStyle.draw_text(self, _font, notice_rect.position + Vector2(0, 26), notice_text, HORIZONTAL_ALIGNMENT_CENTER, notice_rect.size.x, 18)
	if GameState.procedural_mode:
		_draw_voyage_status(w)
	if not show_navigation:
		return
	# M8.2: 천체마다 붙던 이름 라벨과 거리 숫자 도배를 제거하고,
	# 목표·최근접 도킹 대상 최대 2개의 방향 표시만 남긴다.
	_draw_objective_indicators(w, h)
	var nearest := nearest_planet()
	if nearest == null:
		return
	var dist := nearest.position.distance_to(ship.position)
	var nearest_text := "신호 약함 · %d m" % int(dist) if nebula_active else "%s · %d m" % [nearest.data.label_text(), int(dist)]
	UIStyle.draw_text(self, _font, Vector2(w - 400, 34), nearest_text, HORIZONTAL_ALIGNMENT_RIGHT, 360, 19)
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
		_draw_docking_prompt(w, h, dock_target)


func _draw_voyage_status(w: float) -> void:
	# M8.2: 우측 블록을 오른쪽으로 밀어 상단 중앙 알림과 겹치지 않게 한다.
	var x := w - 400.0
	var block_width := 360.0
	UIStyle.draw_text(self, _font, Vector2(x, 76.0), "다음 목표 · " + GameState.next_objective(), HORIZONTAL_ALIGNMENT_RIGHT, block_width, 17, Color(0.88, 0.92, 1.0))
	if GameState.drive_ready:
		# 제작 여부와 현재 가동 여부를 혼동하지 않게 ON/OFF를 명확히 표시한다.
		if GameState.drive_active:
			UIStyle.draw_text(self, _font, Vector2(x, 96.0), "경계 드라이브 ON · Q로 끄기", HORIZONTAL_ALIGNMENT_RIGHT, block_width, UIStyle.FONT_SMALL + 1, Color(0.78, 0.58, 1.0))
		else:
			UIStyle.draw_text(self, _font, Vector2(x, 96.0), "경계 드라이브 OFF · Q로 켜기", HORIZONTAL_ALIGNMENT_RIGHT, block_width, UIStyle.FONT_SMALL + 1, Color(0.62, 0.52, 0.78))
	else:
		# 항상 보이는 HUD에는 현재 막힌 조건 하나만 표시한다(한꺼번에 설명하지 않음).
		var blocked := GameState.current_blocker_text()
		if not blocked.is_empty():
			UIStyle.draw_text(self, _font, Vector2(x, 96.0), "미충족 · " + blocked, HORIZONTAL_ALIGNMENT_RIGHT, block_width, UIStyle.FONT_SMALL, Color(0.94, 0.68, 0.42))
	UIStyle.draw_text(self, _font, Vector2(x, 116.0), "지구 거리 · %d m" % int(GameState.distance_from_earth), HORIZONTAL_ALIGNMENT_RIGHT, block_width, 15, UIStyle.MUTED_TEXT)
	# M8.2: 총 속도는 드라이브 여부와 무관하게 항상 표시한다.
	var speed_line := "속도 · %d m/s" % int(ship.velocity.length())
	if GameState.drive_ready:
		speed_line += " · 관문 %d/%d" % [GameState.nav_gates_cleared, Tuning.NAV_GATE_MIN_CLEARED]
	var speed_color := Color(0.72, 0.52, 1.0) if GameState.drive_ready else UIStyle.TEXT_COLOR
	UIStyle.draw_text(self, _font, Vector2(x, 138.0), speed_line, HORIZONTAL_ALIGNMENT_RIGHT, block_width, 15, speed_color)
	if GameState.drive_ready:
		var progress := clampf(GameState.distance_from_earth / Tuning.UNIVERSE_EDGE_DISTANCE, 0.0, 1.0)
		var bar := Rect2(x, 148.0, block_width, 5.0)
		draw_rect(bar, Color(0.16, 0.12, 0.24, 0.8), true)
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * progress, bar.size.y)), Color(0.72, 0.42, 1.0, 0.9), true)
	# M8.2: 경계 항해 중 다음 관문 거리와 항로 이탈량을 보여 이탈 기준을 눈에 보이게 한다.
	if bool(cruise_info.get("active", false)):
		var cruise_text := "다음 관문 · %d m · 항로 이탈 %d m" % [
			int(cruise_info.get("gate_distance", 0.0)), int(cruise_info.get("lateral", 0.0)),
		]
		UIStyle.draw_text(self, _font, Vector2(x, 166.0), cruise_text, HORIZONTAL_ALIGNMENT_RIGHT, block_width, UIStyle.FONT_SMALL, Color(0.78, 0.58, 1.0))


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
	# M8.2: 접근 속도 숫자를 판정 구역 색으로 칠해 150 기준 혼동을 없앤다.
	var zone_color := Color(0.42, 0.88, 0.58)
	if shown > Tuning.COLLISION_MAX:
		zone_color = Color(1.0, 0.42, 0.40)
	elif shown > Tuning.ROUGH_MAX:
		zone_color = Color(1.0, 0.62, 0.36)
	elif shown > Tuning.SAFE_MAX:
		zone_color = Color(0.98, 0.86, 0.42)
	UIStyle.draw_text(self, _font, Vector2(gauge_pos.x, gauge_pos.y - 12), "착륙 접근 속도: %d" % int(shown), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, _fade(zone_color, alpha))
	# M8.2: 행성 방향 성분만 보는 접근 속도와 실제 총 속도를 나란히 보여
	# "속도계가 고장 난 것처럼" 보이는 오해를 없앤다.
	UIStyle.draw_text(self, _font, Vector2(gauge_pos.x + GAUGE_WIDTH - 190, gauge_pos.y - 12), "총 속도 %d m/s" % int(ship.velocity.length()), HORIZONTAL_ALIGNMENT_RIGHT, 190, 15, _fade(UIStyle.MUTED_TEXT, alpha))
	var labels := [
		["안전 ≤%d" % int(Tuning.SAFE_MAX), 0.0, Tuning.SAFE_MAX],
		["거친 %d~%d" % [int(Tuning.SAFE_MAX) + 1, int(Tuning.ROUGH_MAX)], Tuning.SAFE_MAX, Tuning.ROUGH_MAX],
		["충돌 %d~%d" % [int(Tuning.ROUGH_MAX) + 1, int(Tuning.COLLISION_MAX)], Tuning.ROUGH_MAX, Tuning.COLLISION_MAX],
		["위험 %d+" % (int(Tuning.COLLISION_MAX) + 1), Tuning.COLLISION_MAX, GAUGE_MAX],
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


## M8.2: 도킹 안내에 대상 이름·거리·현재 속도·필요 속도를 함께 보여
## "얼마나 줄여야 하는지"를 한눈에 알 수 있게 한다.
func _draw_docking_prompt(w: float, h: float, target: Node2D) -> void:
	var dist := ship.position.distance_to(target.position)
	if dist > target.data.radius + Tuning.DOCKING_RANGE:
		return
	var speed := ship.velocity.length()
	var can_dock := speed <= Tuning.DOCKING_MAX_SPEED
	var surface_dist := maxf(dist - target.data.radius, 0.0)
	var action_text := "[F] 도킹" if can_dock else "감속 후 도킹 · %d m/s (%.0f 이하)" % [int(speed), Tuning.DOCKING_MAX_SPEED]
	var action_color := Color(0.62, 0.92, 0.72) if can_dock else Color(1.0, 0.78, 0.46)
	var rect := Rect2((w - 300.0) * 0.5, h - 188, 300, 66)
	UIStyle.draw_panel(self, rect, 18, Color(0.025, 0.045, 0.10, 0.92), Color(0.72, 0.82, 0.95, 0.38))
	UIStyle.draw_text(self, _font, rect.position + Vector2(0, 22), "%s · %d m" % [target.data.label_text(), int(surface_dist)], HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 15, UIStyle.MUTED_TEXT)
	UIStyle.draw_text(self, _font, rect.position + Vector2(0, 48), action_text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 19, action_color)


## M8.2: 화면 가장자리 표시는 "현재 목표"와 "최근접 도킹 대상" 최대 2개로
## 줄여 거리 숫자 도배를 없앤다. 화면 안에 보이는 대상에는 화살표를 그리지 않는다.
func _draw_objective_indicators(w: float, h: float) -> void:
	if nebula_active:
		return
	var center := Vector2(w, h) * 0.5
	var occupied: Array[Vector2] = []
	if not objective_marker.is_empty():
		var target_pos: Vector2 = objective_marker["pos"]
		var screen_pos: Vector2 = get_viewport().get_canvas_transform() * target_pos
		_draw_edge_marker(screen_pos, center, w, h, String(objective_marker["label"]), ship.position.distance_to(target_pos), Color(0.95, 0.82, 0.45), occupied)
	var dock_target := nearest_dockable()
	if dock_target != null:
		var dock_pos: Vector2 = dock_target.position
		var dist: float = ship.position.distance_to(dock_pos)
		var in_range: bool = dist <= dock_target.data.radius + Tuning.DOCKING_RANGE
		var is_objective := not objective_marker.is_empty() and dock_pos.distance_to(Vector2(objective_marker["pos"])) < 1.0
		if not in_range and not is_objective:
			var screen_pos2: Vector2 = get_viewport().get_canvas_transform() * dock_pos
			_draw_edge_marker(screen_pos2, center, w, h, dock_target.data.label_text(), dist, Color(0.72, 0.86, 1.0), occupied)


func _draw_edge_marker(screen_pos: Vector2, center: Vector2, w: float, h: float, label: String, dist: float, color: Color, occupied: Array[Vector2]) -> void:
	var margin := 46.0
	if screen_pos.x >= margin and screen_pos.x <= w - margin and screen_pos.y >= margin and screen_pos.y <= h - margin:
		return  # 화면 안에 보이면 화살표가 필요 없다.
	var dir := (screen_pos - center).normalized()
	if dir.length_squared() < 0.001:
		return
	var half := Vector2(w, h) * 0.5 - Vector2(EDGE_MARGIN, EDGE_MARGIN)
	var tx := half.x / absf(dir.x) if absf(dir.x) > 0.001 else INF
	var ty := half.y / absf(dir.y) if absf(dir.y) > 0.001 else INF
	var tip := _clamp_indicator(center + dir * minf(tx, ty), w, h)
	for existing in occupied:
		if existing.distance_to(tip) < 44.0:
			return
	occupied.append(tip)
	var side := Vector2(-dir.y, dir.x)
	draw_colored_polygon(PackedVector2Array([
		tip + dir * 10.0, tip - dir * 6.0 + side * 7.0, tip - dir * 6.0 - side * 7.0,
	]), color)
	var text_pos := tip - dir * 26.0
	text_pos.x = clampf(text_pos.x, 90.0, w - 90.0)
	text_pos.y = clampf(text_pos.y, 200.0, h - 150.0)
	UIStyle.draw_text(self, _font, text_pos, "%s · %d m" % [label, int(dist)], HORIZONTAL_ALIGNMENT_CENTER, 180, 13, color)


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
