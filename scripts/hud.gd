extends Control

const UIStyle = preload("res://scripts/ui_style.gd")
const StoryStateScript = preload("res://scripts/story_state.gd")
const DamageReportScript = preload("res://scripts/damage_report.gd")

const BAR_WIDTH := 240.0
const BAR_HEIGHT := 16.0
const GAUGE_WIDTH := 440.0
const GAUGE_HEIGHT := 22.0
const GAUGE_MAX := 520.0
const STAT_PANEL_HEIGHT := 206.0

var ship: Ship
var planets: Array = []
var scan_bodies: Array = []
## R12 항로 안내. 선택한 대상 id가 비어 있으면 가장 가까운 착륙 가능 천체를 쓴다.
var nav_target_id := ""
var _nav_candidates: Array = []
var _nav_refresh := 0.0
var camera: Camera2D
var show_navigation := true
var star_warning := false
var nebula_active := false
var notice_text := ""
var notice_time := 0.0
## R12 피해 피드백. 최근 피해를 원인·량·회피 방법과 함께 잠시 보여준다.
var hint_text := ""
var hint_time := 0.0
const HINT_TIME := 7.0
var _damage_entry: Dictionary = {}
var _damage_time := 0.0
var _hull_flash := 0.0
const DAMAGE_NOTICE_TIME := 5.0
const NEAR_MISS_FEEDBACK_TIME := 1.15
const NEAR_MISS_FLASH_TIME := 0.32

var near_miss_text := ""
var near_miss_subtext := ""
var near_miss_time := 0.0
var near_miss_flash := 0.0
var near_miss_chain := 0
var near_miss_chain_remaining := 0.0
var near_miss_scan_boost := 0.0
var near_miss_scan_bonus := 0.0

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
	if not GameState.hull_damaged.is_connected(_on_hull_damaged):
		GameState.hull_damaged.connect(_on_hull_damaged)


func bind(ship_ref: Ship, planets_ref: Array, camera_ref: Camera2D, bodies_ref: Array = []) -> void:
	ship = ship_ref
	planets = planets_ref
	camera = camera_ref
	scan_bodies = bodies_ref if not bodies_ref.is_empty() else planets_ref
	_nav_candidates.clear()
	_nav_refresh = 0.0


## R12: 안내 후보를 다시 만든다. 매 프레임 정렬하지 않도록 0.5초마다 갱신한다.
func refresh_nav_candidates() -> Array:
	_nav_candidates = NavGuide.candidates(scan_bodies if not scan_bodies.is_empty() else planets, ship.position)
	return _nav_candidates


func nav_candidates() -> Array:
	return _nav_candidates


## 지금 안내 중인 대상. 없으면 빈 사전.
func current_nav_target() -> Dictionary:
	if _nav_candidates.is_empty():
		refresh_nav_candidates()
	return NavGuide.resolve(_nav_candidates, nav_target_id)


## T 키가 부르는 순환. 다음 대상 id를 돌려주고 HUD에 반영한다.
func cycle_nav_target() -> String:
	if _nav_candidates.is_empty():
		refresh_nav_candidates()
	nav_target_id = NavGuide.next_id(_nav_candidates, nav_target_id)
	return nav_target_id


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


## R8: 압박 문구 대신 남은 시간을 계기로 보여준다.
func oxygen_seconds_left() -> int:
	if Tuning.OXYGEN_DRAIN_RATE <= 0.0:
		return 0
	return int(ceil(GameState.oxygen / Tuning.OXYGEN_DRAIN_RATE))


func oxygen_seconds_text() -> String:
	return "산소 · 남은 %d초" % oxygen_seconds_left()


## R12: 짧은 한 줄 안내. 게임을 멈추지 않고 화면을 가리지 않는다.
func show_hint(message: String) -> void:
	if message.is_empty():
		return
	hint_text = message
	hint_time = HINT_TIME
	queue_redraw()


func _draw_hint(w: float, h: float) -> void:
	if hint_time <= 0.0 or hint_text.is_empty():
		return
	var alpha := clampf(hint_time, 0.0, 1.0)
	var text := "안내 · " + hint_text
	if GameState.touch_input_enabled():
		UIStyle.draw_text(self, _font, Vector2(0, h - 126.0), text, HORIZONTAL_ALIGNMENT_CENTER, w, 15, _fade(UIStyle.MUTED_TEXT, alpha))
	else:
		UIStyle.draw_text(self, _font, Vector2(18, h - 26.0), text, HORIZONTAL_ALIGNMENT_LEFT, minf(w - 36.0, 620.0), 15, _fade(UIStyle.MUTED_TEXT, alpha))


func show_notice(message: String) -> void:
	notice_text = message
	notice_time = Tuning.ZONE_NOTICE_DURATION


## 근접 통과 성공을 일반 공지와 분리해 짧고 강하게 보여준다.
func show_near_miss(event: Dictionary) -> void:
	var gap := int(roundf(float(event.get("gap", 0.0))))
	var chain_value := int(event.get("chain", 1))
	near_miss_text = "NEAR MISS · %d m" % gap
	near_miss_subtext = "연속 회피 x%d · 탐사 스캔 +%d%%" % [chain_value, int(roundf(GameState.near_miss_scan_bonus * 100.0))]
	near_miss_time = NEAR_MISS_FEEDBACK_TIME
	near_miss_flash = NEAR_MISS_FLASH_TIME
	near_miss_chain = chain_value
	near_miss_chain_remaining = float(event.get("chain_remaining", Tuning.NEAR_MISS_CHAIN_WINDOW))
	queue_redraw()


func set_near_miss_flow(chain_value: int, remaining: float, scan_boost: float, scan_bonus: float) -> void:
	near_miss_chain = chain_value
	near_miss_chain_remaining = remaining
	near_miss_scan_boost = scan_boost
	near_miss_scan_bonus = scan_bonus


func clear_near_miss() -> void:
	near_miss_text = ""
	near_miss_subtext = ""
	near_miss_time = 0.0
	near_miss_flash = 0.0
	near_miss_chain = 0
	near_miss_chain_remaining = 0.0
	near_miss_scan_boost = 0.0
	near_miss_scan_bonus = 0.0
	queue_redraw()


func _process(delta: float) -> void:
	hint_time = maxf(hint_time - delta, 0.0)
	_nav_refresh = maxf(_nav_refresh - delta, 0.0)
	if _nav_refresh <= 0.0 and ship != null:
		_nav_refresh = 0.5
		refresh_nav_candidates()
	notice_time = maxf(notice_time - delta, 0.0)
	_damage_time = maxf(_damage_time - delta, 0.0)
	_hull_flash = maxf(_hull_flash - delta, 0.0)
	near_miss_time = maxf(near_miss_time - delta, 0.0)
	near_miss_flash = maxf(near_miss_flash - delta, 0.0)
	queue_redraw()


## R12: 같은 피해를 반복해서 받아도 마지막 한 건만 보여주고 시간을 되돌린다.
func _on_hull_damaged(amount: int, cause_id: String) -> void:
	notify_damage(cause_id, amount)


## 피해(또는 보정으로 인한 무피해)를 한 블록으로 알린다. 실제 감소량은 호출부가 넘긴다.
func notify_damage(cause_id: String, amount: int) -> void:
	_damage_entry = {
		"headline": DamageReportScript.headline(cause_id, amount),
		"advice": DamageReportScript.advice(cause_id),
	}
	_damage_time = DAMAGE_NOTICE_TIME
	_hull_flash = 0.8 if amount > 0 else 0.0
	queue_redraw()


func damage_feedback_text() -> String:
	return String(_damage_entry.get("headline", ""))


func _draw() -> void:
	if ship == null or camera == null or _font == null:
		return
	var viewport_size := get_viewport_rect().size
	var w := size.x if size.x > 0.0 else viewport_size.x
	var h := size.y if size.y > 0.0 else viewport_size.y
	if near_miss_flash > 0.0:
		var flash_alpha := clampf(near_miss_flash / NEAR_MISS_FLASH_TIME, 0.0, 1.0) * 0.10
		draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), Color(0.40, 0.82, 1.0, flash_alpha), true)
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
	var fuel_capacity: float = maxf(ship.fuel_capacity, 1.0)
	_draw_stat_bar(Vector2(16, 14), "연료", ship.fuel / fuel_capacity, int(ship.fuel), Color(0.35, 0.62, 0.88), int(fuel_capacity))
	_draw_stat_bar(Vector2(16, 72), "선체", ship.hull / Ship.MAX_HULL, int(ship.hull), Color(0.42, 0.76, 0.55), int(Ship.MAX_HULL))
	if _hull_flash > 0.0:
		var flash_alpha := clampf(_hull_flash, 0.0, 1.0) * 0.9
		draw_rect(Rect2(Vector2(14, 94), Vector2(BAR_WIDTH + 4, BAR_HEIGHT + 4)), Color(1.0, 0.48, 0.42, flash_alpha * 0.55), true)
	var oxygen_color := Color(0.90, 0.30, 0.32) if oxygen_warning_active() else Color(0.35, 0.75, 0.88)
	_draw_stat_bar(Vector2(16, 130), "산소", GameState.oxygen / Tuning.OXYGEN_MAX, int(GameState.oxygen), oxygen_color, int(Tuning.OXYGEN_MAX))
	if oxygen_warning_active():
		UIStyle.draw_text(self, _font, Vector2(BAR_WIDTH + 28, 154), oxygen_seconds_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1.0, 0.42, 0.40))
	if star_warning:
		UIStyle.draw_text(self, _font, Vector2(0, 122 if notice_time > 0.0 else 76), "항성에 너무 가까움", HORIZONTAL_ALIGNMENT_CENTER, w, 18, Color(1.0, 0.72, 0.42))
	if notice_time > 0.0 and not notice_text.is_empty():
		# M8.2: 우측 목표 블록과 겹치지 않도록 폭을 440으로 줄인다.
		var notice_rect := Rect2((w - 440.0) * 0.5, 64, 440, 40)
		UIStyle.draw_panel(self, notice_rect, 14, Color(0.025, 0.045, 0.10, 0.90), Color(0.72, 0.82, 0.95, 0.30))
		UIStyle.draw_text(self, _font, notice_rect.position + Vector2(0, 26), notice_text, HORIZONTAL_ALIGNMENT_CENTER, notice_rect.size.x, 18)
	_draw_damage_feedback(w)
	_draw_near_miss_feedback(w)
	_draw_hint(w, h)
	_draw_voyage_status(w)
	if not show_navigation:
		return
	var target := current_nav_target()
	_draw_nav_summary(w, target)
	_draw_nav_bearing(w, h, target)
	var nearest := nearest_planet()
	if nearest == null:
		return
	var dist := nearest.position.distance_to(ship.position)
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


## R12: 피해의 원인·량·회피 방법을 한 블록으로 보여준다.
## 원인을 모르는 피해가 생기지 않게 하는 것이 목적이다.
func _draw_damage_feedback(w: float) -> void:
	if _damage_time <= 0.0 or _damage_entry.is_empty():
		return
	var alpha := clampf(_damage_time, 0.0, 1.0)
	var rect := Rect2((w - 470.0) * 0.5, 112.0, 470.0, 52.0)
	UIStyle.draw_panel(self, rect, 14, Color(0.10, 0.03, 0.05, 0.88 * alpha), Color(1.0, 0.48, 0.42, 0.38 * alpha))
	UIStyle.draw_text(self, _font, rect.position + Vector2(0, 22), String(_damage_entry.get("headline", "")), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 19, Color(1.0, 0.64, 0.58, alpha))
	var advice := String(_damage_entry.get("advice", ""))
	if not advice.is_empty():
		UIStyle.draw_text(self, _font, rect.position + Vector2(0, 43), advice, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 13, _fade(UIStyle.MUTED_TEXT, alpha))


func _draw_near_miss_feedback(w: float) -> void:
	if near_miss_time <= 0.0 or near_miss_text.is_empty():
		return
	var alpha := clampf(near_miss_time / NEAR_MISS_FEEDBACK_TIME, 0.0, 1.0)
	# 우측 항해 계기(최대 y=194)와 겹치지 않게 그 아래에 배치하고,
	# 좁은 모바일 화면에서는 좌우 여백 16px만 남긴다.
	var panel_width := minf(420.0, maxf(w - 32.0, 1.0))
	var rect := Rect2((w - panel_width) * 0.5, 214.0, panel_width, 58.0)
	UIStyle.draw_panel(self, rect, 14, Color(0.02, 0.10, 0.16, 0.90 * alpha), Color(0.40, 0.88, 1.0, 0.72 * alpha))
	UIStyle.draw_text(self, _font, rect.position + Vector2(0, 25), near_miss_text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 23, Color(0.70, 0.94, 1.0, alpha))
	UIStyle.draw_text(self, _font, rect.position + Vector2(0, 47), near_miss_subtext, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 14, Color(0.72, 0.86, 0.96, alpha))


func _draw_voyage_status(w: float) -> void:
	# 개방형 항해: 방향을 지시하는 목표/관문/진행도 표시는 두지 않는다.
	# 계기(지구 거리·속도)만 남겨 플레이어가 환경을 스스로 읽게 한다.
	var x := w - 400.0
	var block_width := 360.0
	UIStyle.draw_text(self, _font, Vector2(x, 76.0), "지구 거리 · %d m" % int(GameState.distance_from_earth), HORIZONTAL_ALIGNMENT_RIGHT, block_width, 17, Color(0.88, 0.92, 1.0))
	if GameState.drive_ready:
		if GameState.drive_active:
			UIStyle.draw_text(self, _font, Vector2(x, 98.0), "경계 드라이브 ON · Q로 끄기", HORIZONTAL_ALIGNMENT_RIGHT, block_width, UIStyle.FONT_SMALL + 1, Color(0.78, 0.58, 1.0))
		else:
			UIStyle.draw_text(self, _font, Vector2(x, 98.0), "경계 드라이브 OFF · Q로 켜기", HORIZONTAL_ALIGNMENT_RIGHT, block_width, UIStyle.FONT_SMALL + 1, Color(0.62, 0.52, 0.78))
	UIStyle.draw_text(self, _font, Vector2(x, 120.0), "속도 · %d m/s" % int(ship.velocity.length()), HORIZONTAL_ALIGNMENT_RIGHT, block_width, 15, UIStyle.MUTED_TEXT)
	# R2: 항법 잡음은 목적지가 아니라 계기의 정밀도다. 방향을 가리키지 않는다.
	var noise := CosmicField.nav_noise(GameState.distance_from_earth)
	var noise_color := UIStyle.MUTED_TEXT if noise < 0.25 else Color(0.94, 0.68, 0.42) if noise < 0.6 else Color(0.86, 0.56, 1.0)
	UIStyle.draw_text(self, _font, Vector2(x, 142.0), "항법 잡음 · %.2f" % noise, HORIZONTAL_ALIGNMENT_RIGHT, block_width, 15, noise_color)
	if near_miss_chain > 0:
		UIStyle.draw_text(self, _font, Vector2(x, 166.0), "항해 흐름 x%d · %.1fs" % [near_miss_chain, near_miss_chain_remaining], HORIZONTAL_ALIGNMENT_RIGHT, block_width, 16, Color(0.56, 0.90, 1.0))
		var flow_ratio := clampf(near_miss_chain_remaining / maxf(Tuning.NEAR_MISS_CHAIN_WINDOW, 0.01), 0.0, 1.0)
		draw_rect(Rect2(Vector2(x + block_width - 150.0, 173.0), Vector2(150.0 * flow_ratio, 3.0)), Color(0.40, 0.82, 1.0, 0.72), true)
	if near_miss_scan_boost > 0.0:
		UIStyle.draw_text(self, _font, Vector2(x, 194.0), "탐사 스캔 +%d%% · %.1fs" % [int(roundf(near_miss_scan_bonus * 100.0)), near_miss_scan_boost], HORIZONTAL_ALIGNMENT_RIGHT, block_width, 14, Color(0.62, 0.86, 0.78))


## R12: 현재값만 적으면 최대치를 알 수 없어 회복량 설명과 어긋난다. "현재 / 최대"로 적는다.
func _draw_stat_bar(pos: Vector2, title: String, ratio: float, value: int, color: Color, maximum: int = 0) -> void:
	var value_text := "%s: %d" % [title, value] if maximum <= 0 else "%s: %d / %d" % [title, value, maximum]
	UIStyle.draw_text(self, _font, pos + Vector2(0, 16), value_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17)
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
## R12 항로 안내: 선택한 대상의 분류·이름·거리. 목적지를 지시하지 않고 사실만 적는다.
func _draw_nav_summary(w: float, target: Dictionary) -> void:
	if target.is_empty():
		return
	var distance := int(float(target["distance"]))
	var text := "%s · %s · %d m" % [NavGuide.category_text(String(target["category"])), String(target["name"]), distance]
	if nebula_active and String(target["category"]) == NavGuide.CATEGORY_LANDABLE:
		text = "신호 약함 · %d m" % distance
	UIStyle.draw_text(self, _font, Vector2(w - 400, 34), text, HORIZONTAL_ALIGNMENT_RIGHT, 360, 19)
	if _nav_candidates.size() > 1:
		UIStyle.draw_text(self, _font, Vector2(w - 400, 54), "T · 다음 대상", HORIZONTAL_ALIGNMENT_RIGHT, 360, 12, UIStyle.MUTED_TEXT)


## R12: 화면 밖 대상은 가장자리 화살표로, 화면 안 대상은 그 자리에 링으로 표시한다.
## 설정에서 끌 수 있고, 기본값은 켜짐이다.
func _draw_nav_bearing(w: float, h: float, target: Dictionary) -> void:
	if target.is_empty() or camera == null or not GameState.nav_guide_enabled:
		return
	var canvas := get_viewport().get_canvas_transform()
	var ship_screen: Vector2 = canvas * ship.position
	var target_screen: Vector2 = canvas * Vector2(target["position"])
	var result := NavGuide.marker(ship_screen, target_screen, Vector2(w, h))
	var landable := String(target["category"]) == NavGuide.CATEGORY_LANDABLE
	var color := Color(0.55, 0.84, 1.0) if landable else Color(0.95, 0.78, 0.45)
	if bool(result["onscreen"]):
		var radius := clampf(float(target["radius"]) * camera.zoom.x * 1.6, 18.0, 160.0)
		draw_arc(result["position"], radius, 0.0, TAU, 40, Color(color, 0.5), 2.0)
		draw_arc(result["position"], radius + 6.0, -0.35, 0.35, 10, Color(color, 0.85), 2.0)
		return
	var marker_position: Vector2 = result["position"]
	var arrow := NavGuide.arrow_points(marker_position, float(result["angle"]))
	draw_colored_polygon(arrow, Color(color, 0.92))
	draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[0]]), Color(0.02, 0.04, 0.08, 0.85), 1.5)
	var label_offset := -Vector2.from_angle(float(result["angle"])) * 30.0
	UIStyle.draw_text(self, _font, marker_position + label_offset - Vector2(30, 8), "%d m" % int(float(target["distance"])), HORIZONTAL_ALIGNMENT_CENTER, 60, 12, Color(color, 0.9))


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
