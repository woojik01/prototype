extends Control

signal warp_requested(system_id: String)

const UIStyle = preload("res://scripts/ui_style.gd")
const ResourceIconsScript = preload("res://scripts/resource_icons.gd")
const ResourceCatalogScript = preload("res://scripts/resource_catalog.gd")
const GalaxyGeneratorScript = preload("res://scripts/galaxy_generator.gd")
const StoryStateScript = preload("res://scripts/story_state.gd")
const WARP_BUTTON_SIZE := Vector2(220.0, 48.0)
const MAP_MARGIN := 42.0

var selected_system_id := ""
var _font: Font
var _map_rect := Rect2()
var _info_rect := Rect2()
var _warp_rect := Rect2()
var _star_points: Array[Vector2] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var system_font := SystemFont.new()
	system_font.font_names = PackedStringArray(["Noto Sans CJK KR", "Noto Sans KR", "Malgun Gothic", "sans-serif"])
	system_font.allow_system_fallback = true
	_font = system_font
	var rng := RandomNumberGenerator.new()
	rng.seed = 80551
	for i in 180:
		_star_points.append(Vector2(rng.randf(), rng.randf()))
	set_process(true)


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	if not visible or _font == null:
		return
	var w := size.x
	var h := size.y
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.006, 0.012, 0.032, 0.96))
	for point in _star_points:
		draw_circle(Vector2(point.x * w, point.y * h), 0.7 + point.x * 0.8, Color(0.72, 0.82, 1.0, 0.22))
	_map_rect = Rect2(34, 58, maxf(w - 390.0, 400.0), h - 104.0)
	_info_rect = Rect2(w - 330.0, 34.0, 296.0, h - 68.0)
	UIStyle.draw_panel(self, _map_rect, 18, Color(0.018, 0.035, 0.075, 0.62), Color(0.46, 0.62, 0.82, 0.20))
	UIStyle.draw_panel(self, _info_rect, 18, Color(0.025, 0.045, 0.09, 0.96), Color(0.62, 0.74, 0.92, 0.26))
	UIStyle.draw_text(self, _font, Vector2(52, 38), "은하 지도", HORIZONTAL_ALIGNMENT_LEFT, -1, 24)
	UIStyle.draw_text(self, _font, Vector2(52, h - 22), "M / Esc 닫기  ·  항성계 선택 후 Enter 또는 워프", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UIStyle.MUTED_TEXT)
	var center := _map_point(Vector2.ZERO)
	_draw_ellipse(_map_rect.grow(-30.0), center, Color(0.22, 0.34, 0.56, 0.10))
	draw_arc(center, _map_rect.size.x * 0.28, 0.0, TAU, 96, Color(0.42, 0.56, 0.78, 0.08), 1.0)
	draw_arc(center, _map_rect.size.x * 0.42, 0.0, TAU, 96, Color(0.42, 0.56, 0.78, 0.06), 1.0)
	var current: Dictionary = GameState.get_system_by_id(GameState.current_system_id)
	if current.is_empty():
		return
	for system in GameState.galaxy_systems:
		if system.id == current.id:
			continue
		var distance: float = current.position.distance_to(system.position)
		if distance <= GalaxyGeneratorScript.WARP_RANGE:
			draw_line(_map_point(current.position), _map_point(system.position), Color(0.48, 0.70, 0.92, 0.22), 1.2)
	for system in GameState.galaxy_systems:
		_draw_system(system, current)
	if GameState.story.boundary_signal_visible():
		_draw_boundary_signal(current)
	_draw_info_panel(current)


func _draw_ellipse(rect: Rect2, center: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 65:
		var angle := TAU * float(i) / 64.0
		points.append(center + Vector2(cos(angle) * rect.size.x * 0.5, sin(angle) * rect.size.y * 0.22))
	draw_colored_polygon(points, color)


func _map_point(point: Vector2) -> Vector2:
	var map_radius := GalaxyGeneratorScript.MAP_RADIUS
	if GameState.story.boundary_signal_visible():
		map_radius += Tuning.STORY_BOUNDARY_OFFSET
	var normalized := (point + Vector2.ONE * map_radius) / (map_radius * 2.0)
	return _map_rect.position + Vector2(normalized.x * _map_rect.size.x, normalized.y * _map_rect.size.y)


func _draw_system(system: Dictionary, current: Dictionary) -> void:
	var at := _map_point(system.position)
	var is_current: bool = system.id == current.id
	var is_selected: bool = system.id == selected_system_id
	var known: bool = GalaxyGeneratorScript.is_system_known(system, current)
	var color: Color = system.star_color if known else Color(0.48, 0.56, 0.68)
	if is_current:
		draw_arc(at, 15.0, 0.0, TAU, 48, Color(0.52, 0.82, 1.0, 0.95), 2.0)
	if is_selected:
		draw_arc(at, 20.0, 0.0, TAU, 48, Color(1.0, 0.82, 0.44, 0.95), 2.0)
	draw_circle(at, 5.0 if not is_current else 7.0, color)
	if system.visited:
		draw_circle(at + Vector2(9, -8), 2.2, Color(0.44, 0.88, 0.68))
	var label := String(system.name) + " 항성계" if known else "미탐사 항성계"
	var label_offset := Vector2(26, 5) if is_selected else Vector2(10, 19)
	UIStyle.draw_text(self, _font, at + label_offset, label, HORIZONTAL_ALIGNMENT_LEFT, 150, 12, Color(0.82, 0.87, 0.95, 0.85))


func _draw_boundary_signal(current: Dictionary) -> void:
	var at := _map_point(GameState.story.boundary_position)
	var story_system := GameState.get_system_by_id(GameState.story.story_system_id)
	if not story_system.is_empty():
		draw_line(_map_point(story_system.position), at, Color(0.82, 0.90, 1.0, 0.42), 1.4)
	var selected := selected_system_id == StoryStateScript.BOUNDARY_ID
	draw_circle(at, 6.0, Color(0.90, 0.95, 1.0, 0.95))
	draw_arc(at, 14.0 if not selected else 20.0, 0.0, TAU, 48, Color(0.82, 0.90, 1.0, 0.90), 2.0)
	UIStyle.draw_text(self, _font, at + Vector2(12, -12), "경계 신호", HORIZONTAL_ALIGNMENT_LEFT, 120, 13, Color(0.88, 0.93, 1.0))


func _draw_info_panel(current: Dictionary) -> void:
	if selected_system_id == StoryStateScript.BOUNDARY_ID and GameState.story.boundary_signal_visible():
		_draw_boundary_info(current)
		return
	var selected := GameState.get_system_by_id(selected_system_id)
	if selected.is_empty():
		selected = current
	var distance: float = current.position.distance_to(selected.position)
	var known: bool = GalaxyGeneratorScript.is_system_known(selected, current)
	var kind_names := {
		"start": "시작계", "ice": "얼음계", "methane": "메탄계",
		"metal": "금속계", "mixed": "혼합계", "ruin": "폐허계", "nebula": "성운계",
	}
	var y := _info_rect.position.y + 42.0
	UIStyle.draw_text(self, _font, _info_rect.position + Vector2(18, 28), "항성계 정보", HORIZONTAL_ALIGNMENT_LEFT, 250, 18)
	var title := String(selected.name) + " 항성계" if known else "미탐사 항성계"
	UIStyle.draw_text(self, _font, Vector2(_info_rect.position.x + 18, y + 34), title, HORIZONTAL_ALIGNMENT_LEFT, 260, 20)
	y += 58.0
	if known:
		UIStyle.draw_text(self, _font, Vector2(_info_rect.position.x + 18, y), String(kind_names.get(selected.type, "미확인")), HORIZONTAL_ALIGNMENT_LEFT, 260, 15)
		y += 30.0
	UIStyle.draw_text(self, _font, Vector2(_info_rect.position.x + 18, y), "지도 거리  %.1f" % distance, HORIZONTAL_ALIGNMENT_LEFT, 260, 15)
	y += 28.0
	var cost := GalaxyGeneratorScript.warp_fuel_cost(distance)
	UIStyle.draw_text(self, _font, Vector2(_info_rect.position.x + 18, y), "워프 연료  %d" % cost, HORIZONTAL_ALIGNMENT_LEFT, 260, 15)
	y += 34.0
	if known:
		var counts: Dictionary = selected.config.get("planet_counts", {})
		UIStyle.draw_text(self, _font, Vector2(_info_rect.position.x + 18, y), "주요 자원", HORIZONTAL_ALIGNMENT_LEFT, 250, 14, UIStyle.MUTED_TEXT)
		y += 22.0
		_draw_resource_row(Vector2(_info_rect.position.x + 22, y), "iron_ore", "철광석", int(counts.get("iron_ore", 0)), ResourceCatalogScript.color("iron_ore"))
		_draw_resource_row(Vector2(_info_rect.position.x + 22, y + 26), "methane", "메탄", int(counts.get("methane", 0)), ResourceCatalogScript.color("methane"))
		_draw_resource_row(Vector2(_info_rect.position.x + 22, y + 52), "ice", "얼음", int(counts.get("ice", 0)), ResourceCatalogScript.color("ice"))
		y += 88.0
		var risk := _risk_label(selected)
		var risk_color := Color("#e46d61") if risk == "높음" else (Color("#d8b66d") if risk == "보통" else Color("#72bd91"))
		draw_circle(Vector2(_info_rect.position.x + 24, y - 5), 5.0, risk_color)
		UIStyle.draw_text(self, _font, Vector2(_info_rect.position.x + 38, y), "위험도  " + risk, HORIZONTAL_ALIGNMENT_LEFT, 230, 15, risk_color)
		y += 28.0
	else:
		UIStyle.draw_text(self, _font, Vector2(_info_rect.position.x + 18, y), "종류와 자원 정보 범위 밖", HORIZONTAL_ALIGNMENT_LEFT, 260, 13, UIStyle.MUTED_TEXT)
		y += 30.0
	UIStyle.draw_text(self, _font, Vector2(_info_rect.position.x + 18, y), "방문 여부  " + ("방문함" if selected.visited else "미방문"), HORIZONTAL_ALIGNMENT_LEFT, 250, 14)
	_warp_rect = Rect2(Vector2(_info_rect.position.x + 38, _info_rect.end.y - 82.0), WARP_BUTTON_SIZE)
	var can_warp: bool = selected.id != current.id and distance <= GalaxyGeneratorScript.WARP_RANGE and GameState.fuel >= cost
	var button_color := Color(0.20, 0.43, 0.64, 0.95) if can_warp else Color(0.15, 0.19, 0.27, 0.9)
	UIStyle.draw_panel(self, _warp_rect, 12, button_color, Color(0.64, 0.78, 0.94, 0.36))
	var button_text := "현재 항성계" if selected.id == current.id else ("워프" if can_warp else ("연료 부족" if GameState.fuel < cost else "워프 범위 밖"))
	UIStyle.draw_text(self, _font, _warp_rect.position + Vector2(0, 30), button_text, HORIZONTAL_ALIGNMENT_CENTER, _warp_rect.size.x, 17)
	if GameState.fuel < cost:
		UIStyle.draw_text(self, _font, Vector2(_info_rect.position.x + 18, _warp_rect.position.y - 16), "연료 %d 부족" % int(ceil(float(cost) - GameState.fuel)), HORIZONTAL_ALIGNMENT_CENTER, 260, 12, Color(1.0, 0.56, 0.46))
	if selected.id != current.id and distance <= GalaxyGeneratorScript.WARP_RANGE and GalaxyGeneratorScript.warp_return_risky(GameState.fuel, cost):
		UIStyle.draw_text(self, _font, Vector2(_info_rect.position.x + 18, _warp_rect.position.y - 34), "귀환 연료 부족 가능", HORIZONTAL_ALIGNMENT_CENTER, 260, 12, Color(1.0, 0.66, 0.42))


func _draw_boundary_info(current: Dictionary) -> void:
	var y := _info_rect.position.y + 42.0
	UIStyle.draw_text(self, _font, _info_rect.position + Vector2(18, 28), "경계 신호", HORIZONTAL_ALIGNMENT_LEFT, 250, 18)
	UIStyle.draw_text(self, _font, Vector2(_info_rect.position.x + 18, y + 34), "항법 좌표계 밖", HORIZONTAL_ALIGNMENT_LEFT, 260, 20)
	y += 72.0
	for line in ["지구 통신: 단절", "경계 드라이브: 1회", "왕복 항로: 없음"]:
		UIStyle.draw_text(self, _font, Vector2(_info_rect.position.x + 18, y), line, HORIZONTAL_ALIGNMENT_LEFT, 260, 15, UIStyle.MUTED_TEXT)
		y += 30.0
	_warp_rect = Rect2(Vector2(_info_rect.position.x + 38, _info_rect.end.y - 82.0), WARP_BUTTON_SIZE)
	var in_position: bool = String(current.id) == GameState.story.story_system_id
	var can_cross: bool = GameState.story.can_cross_boundary(GameState.current_system_id)
	var button_color := Color(0.20, 0.43, 0.64, 0.95) if can_cross else Color(0.15, 0.19, 0.27, 0.9)
	UIStyle.draw_panel(self, _warp_rect, 12, button_color, Color(0.64, 0.78, 0.94, 0.36))
	var button_text := "경계 워프" if can_cross else ("경계 접근계 필요" if not in_position else "경계 워프 불가")
	UIStyle.draw_text(self, _font, _warp_rect.position + Vector2(0, 30), button_text, HORIZONTAL_ALIGNMENT_CENTER, _warp_rect.size.x, 17)


func _draw_resource_row(at: Vector2, resource_id: String, label: String, count: int, color: Color) -> void:
	ResourceIconsScript.draw_resource(self, at, resource_id, color, 0.8)
	UIStyle.draw_text(self, _font, at + Vector2(12, 5), "%s  행성 %d" % [label, count], HORIZONTAL_ALIGNMENT_LEFT, 200, 13)


func _risk_label(system: Dictionary) -> String:
	var config: Dictionary = system.config
	var asteroid_factor := float(config.get("asteroid_multiplier", 1.0))
	var nebula_count := int(config.get("nebula_count", 0))
	var comet_count := int(config.get("comet_count", 0))
	if asteroid_factor >= 1.6 or nebula_count >= 3 or comet_count >= 4:
		return "높음"
	if asteroid_factor > 1.0 or nebula_count >= 2 or comet_count >= 2:
		return "보통"
	return "낮음"


func _gui_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _warp_rect.has_point(event.position):
			if not selected_system_id.is_empty():
				warp_requested.emit(selected_system_id)
			accept_event()
			return
		if GameState.story.boundary_signal_visible() and event.position.distance_to(_map_point(GameState.story.boundary_position)) <= 22.0:
			selected_system_id = StoryStateScript.BOUNDARY_ID
			queue_redraw()
			accept_event()
			return
		if _map_rect.has_point(event.position):
			var closest_id := ""
			var closest_distance := 22.0
			for system in GameState.galaxy_systems:
				var d: float = event.position.distance_to(_map_point(system.position))
				if d < closest_distance:
					closest_distance = d
					closest_id = String(system.id)
			if not closest_id.is_empty():
				selected_system_id = closest_id
				queue_redraw()
			accept_event()
