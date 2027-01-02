class_name ExplorationSite
extends Node2D

## R14 조사 지점의 표면 표현.
##
## 멀리서는 빛기둥과 실루엣만, 가까이 오면 세부 형상과 조사 링이 드러난다.
## 조사가 끝난 지점은 힘을 잃은 모습으로 남아, 지나온 길이 지도처럼 보인다.

const NEAR_DETAIL_DISTANCE := 620.0
const FAR_BEACON_DISTANCE := 2400.0

var data: PlanetData
var site_index := 0
var site_id := ""
var kind := SiteCatalog.SURVEY_BEACON
var angle := 0.0
var size_scale := 1.0
var investigated := false
var highlighted := false
var investigating := false
var progress := 0.0
var distance := 9999.0

var _height_query: Callable
var _surface_radius := Tuning.PLANET_SURFACE_RADIUS
var _time := 0.0
var _reveal := 0.0


func setup(planet_data: PlanetData, site: Dictionary, is_investigated: bool) -> void:
	data = planet_data
	site_index = int(site.get("index", 0))
	site_id = String(site.get("id", "%s:site:%d" % [planet_data.id, site_index]))
	kind = String(site.get("kind", SiteCatalog.SURVEY_BEACON))
	angle = fposmod(float(site.get("angle", 0.0)), TAU)
	size_scale = float(site.get("size", 1.0))
	investigated = is_investigated
	_surface_radius = planet_data.surface_radius
	_height_query = Callable(planet_data, "height_at")
	position = _surface_position()
	rotation = angle + PI * 0.5
	highlighted = false
	investigating = false
	progress = 0.0
	_reveal = 1.0 if investigated else 0.0
	queue_redraw()


func _surface_position() -> Vector2:
	var ground_height := 0.0
	if _height_query.is_valid():
		ground_height = float(_height_query.call(angle))
	return Vector2.from_angle(angle) * (_surface_radius + ground_height)


func set_distance(value: float) -> void:
	distance = value
	queue_redraw()


func set_highlighted(value: bool) -> void:
	if highlighted == value:
		return
	highlighted = value and not investigated
	queue_redraw()


func set_investigating(value: bool) -> void:
	if investigating == value:
		return
	investigating = value and not investigated
	queue_redraw()


func set_progress(value: float) -> void:
	progress = clampf(value, 0.0, 1.0)
	queue_redraw()


func set_investigated(value: bool) -> void:
	if investigated == value:
		return
	investigated = value
	if investigated:
		investigating = false
		highlighted = false
		progress = 0.0
	queue_redraw()


func get_top_position() -> Vector2:
	return position + Vector2.from_angle(angle) * 96.0 * size_scale


func is_near_detail() -> bool:
	return distance <= NEAR_DETAIL_DISTANCE


func _process(delta: float) -> void:
	_time += delta
	if investigated and _reveal > 0.0:
		_reveal = maxf(_reveal - delta * 0.8, 0.0)
	queue_redraw()


func _draw() -> void:
	var color := SiteCatalog.color(kind)
	var pulse := 0.5 + 0.5 * sin(_time * 2.1 + float(site_index))
	if investigated:
		color = color.darkened(0.45)
	_draw_ground_shadow(pulse)
	if not investigated and distance <= FAR_BEACON_DISTANCE:
		_draw_far_beacon(color, pulse)
	if is_near_detail() or investigated:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(size_scale, size_scale))
		_draw_body(color, pulse)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		# 중간 거리에서는 실루엣만 크게 그려 접근을 유도한다.
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(size_scale * 1.15, size_scale * 1.15))
		_draw_body(color.darkened(0.18), pulse)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if highlighted and not investigated:
		_draw_interact_ring(color, pulse)
	if investigating and not investigated:
		draw_arc(Vector2(0, -44), 44.0, -PI * 0.5, -PI * 0.5 + TAU * progress, 44, color.lightened(0.45), 3.0)


func _draw_ground_shadow(pulse: float) -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.24))
	draw_circle(Vector2.ZERO, 26.0, Color(0.015, 0.030, 0.055, 0.30))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 멀리서도 보이는 표식. 지평선 너머에서도 이 빛을 보고 걸어갈 수 있다.
func _draw_far_beacon(color: Color, pulse: float) -> void:
	var fade := clampf(1.0 - distance / FAR_BEACON_DISTANCE, 0.0, 1.0)
	var height := 210.0 + 90.0 * (1.0 - fade)
	var alpha := (0.10 + 0.10 * fade) * (0.7 + 0.3 * pulse)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-7.0, 0.0), Vector2(-2.0, -height), Vector2(2.0, -height), Vector2(7.0, 0.0),
	]), Color(color, alpha))
	draw_circle(Vector2(0, -8), 14.0 + pulse * 4.0, Color(color, 0.10 + 0.10 * fade))
	draw_circle(Vector2(0, -8), 3.6, Color(color.lightened(0.35), 0.55 + 0.35 * pulse))


func _draw_interact_ring(color: Color, pulse: float) -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.30))
	draw_arc(Vector2.ZERO, 40.0 + pulse * 3.0, 0.0, TAU, 36, Color(color, 0.55), 2.0)
	draw_arc(Vector2.ZERO, 27.0, 0.0, TAU, 28, Color(color.lightened(0.30), 0.35 + 0.25 * pulse), 1.4)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_body(color: Color, pulse: float) -> void:
	match kind:
		SiteCatalog.SURVEY_BEACON:
			_draw_survey_beacon(color, pulse)
		SiteCatalog.ALIEN_RUIN:
			_draw_alien_ruin(color, pulse)
		SiteCatalog.ANOMALY_RIFT:
			_draw_anomaly_rift(color, pulse)
		SiteCatalog.CRYSTAL_BLOOM:
			_draw_crystal_bloom(color, pulse)
		SiteCatalog.DERELICT_PROBE:
			_draw_derelict_probe(color, pulse)
		_:
			_draw_signal_trace(color, pulse)


## 오래된 탐사 장비: 쓰러진 삼각대와 남은 접시 안테나.
func _draw_survey_beacon(color: Color, pulse: float) -> void:
	var metal := Color(0.56, 0.60, 0.64)
	var dark := Color(0.24, 0.28, 0.32)
	draw_line(Vector2(-16, 0), Vector2(-4, -46), dark, 4.0)
	draw_line(Vector2(16, 0), Vector2(4, -46), dark, 4.0)
	draw_line(Vector2(0, 0), Vector2(0, -50), dark, 5.0)
	draw_rect(Rect2(-13, -58, 26, 10), metal)
	draw_line(Vector2(0, -58), Vector2(0, -74), metal, 2.0)
	# 접시 안테나
	draw_set_transform(Vector2(0, -76), -0.5, Vector2(1.0, 0.55))
	draw_arc(Vector2.ZERO, 15.0, 0.0, TAU, 24, metal, 2.4)
	draw_circle(Vector2.ZERO, 3.0, Color(color, 0.7))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_circle(Vector2(0, -92), 2.6 + pulse * 1.4, Color(color, 0.55 + 0.35 * pulse))
	# 부식된 배터리 상자
	draw_rect(Rect2(-24, -14, 12, 9), Color(0.34, 0.30, 0.26))
	draw_line(Vector2(-24, -10), Vector2(-12, -10), Color(color.darkened(0.3), 0.6), 1.0)


## 외계 구조물: 각인된 문양이 빛나는 일직선 모노리스.
func _draw_alien_ruin(color: Color, pulse: float) -> void:
	var stone := Color(0.30, 0.29, 0.36)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-26, 0), Vector2(-20, -96), Vector2(-2, -104), Vector2(10, -92),
		Vector2(22, -20), Vector2(26, 0),
	]), stone)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-20, -96), Vector2(-2, -104), Vector2(10, -92), Vector2(-6, -84),
	]), stone.lightened(0.16))
	# 문양
	for i in 3:
		var y := -84.0 + float(i) * 22.0
		var glow := 0.35 + 0.45 * pulse
		draw_line(Vector2(-14, y), Vector2(14, y + 4), Color(color, glow), 2.0)
		draw_circle(Vector2(0, y + 2), 2.2, Color(color.lightened(0.35), glow))
	# 부러진 옆 기둥
	draw_colored_polygon(PackedVector2Array([
		Vector2(-44, 0), Vector2(-40, -40), Vector2(-31, -44), Vector2(-30, 0),
	]), stone.darkened(0.2))
	draw_line(Vector2(-40, -40), Vector2(-33, -58), Color(color, 0.25 + 0.2 * pulse), 2.0)


## 지표 이상 현상: 허공에 걸린 갈라진 고리와 떠 있는 파편.
func _draw_anomaly_rift(color: Color, pulse: float) -> void:
	draw_set_transform(Vector2(0, -58), _time * 0.4, Vector2(1.0, 1.0))
	for i in 3:
		var radius := 30.0 - float(i) * 7.0
		var start := float(i) * 2.1 + _time * (0.6 + float(i) * 0.2)
		draw_arc(Vector2.ZERO, radius, start, start + PI * 1.25, 26, Color(color, 0.42 + 0.28 * pulse), 2.2)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 지면에서 올라오는 빛기둥
	draw_colored_polygon(PackedVector2Array([
		Vector2(-12, -2), Vector2(-4, -58), Vector2(4, -58), Vector2(12, -2),
	]), Color(color, 0.16 + 0.10 * pulse))
	# 떠 있는 파편
	for i in 4:
		var phase := _time * 0.8 + float(i) * 1.7
		var at := Vector2(cos(phase) * (26.0 + float(i) * 3.0), -44.0 + sin(phase * 1.3) * 16.0)
		draw_colored_polygon(PackedVector2Array([
			at + Vector2(-3, -3), at + Vector2(3, -1), at + Vector2(1, 4), at + Vector2(-2, 2),
		]), Color(color.lightened(0.2), 0.7))
	draw_circle(Vector2(0, -58), 6.0 + pulse * 3.0, Color(color.lightened(0.4), 0.35 + 0.25 * pulse))


## 희귀 광물 군락: 여러 크기의 결정이 모여 선 자리.
func _draw_crystal_bloom(color: Color, pulse: float) -> void:
	if investigated:
		# 채취된 자리: 부러진 뿌리만 남는다.
		for i in 3:
			draw_line(Vector2(-14 + float(i) * 13, 0), Vector2(-10 + float(i) * 13, -10), Color(color.darkened(0.4), 0.8), 2.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.24))
		draw_circle(Vector2.ZERO, 20.0, Color(0.02, 0.04, 0.06, 0.25))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var shards := [
		[-18.0, 44.0, 8.0], [-4.0, 76.0, 12.0], [12.0, 56.0, 9.0], [26.0, 34.0, 7.0],
	]
	for spec in shards:
		var x: float = spec[0]
		var height: float = spec[1]
		var width: float = spec[2]
		var tip := Vector2(x + width * 0.15, -height)
		var body := PackedVector2Array([
			Vector2(x - width, -2), Vector2(x - width * 0.55, -height * 0.52),
			tip, Vector2(x + width * 0.6, -height * 0.44), Vector2(x + width, -2),
		])
		draw_colored_polygon(body, Color(color.darkened(0.28), 0.92))
		draw_colored_polygon(PackedVector2Array([
			tip, Vector2(x + width * 0.6, -height * 0.44), Vector2(x + width, -2), Vector2(x + 1, -2),
		]), Color(color.lightened(0.35), 0.88))
		var closed := body.duplicate()
		closed.append(body[0])
		draw_polyline(closed, Color(color.lightened(0.6), 0.55), 1.6)
	draw_circle(Vector2(-2, -50), 24.0, Color(color, 0.05 + 0.05 * pulse))


## 버려진 탐사선: 기울어진 동체와 부러진 태양광 날개.
func _draw_derelict_probe(color: Color, pulse: float) -> void:
	var body := Color(0.62, 0.64, 0.68)
	var dark := Color(0.28, 0.30, 0.34)
	draw_set_transform(Vector2(0, -34), -0.28, Vector2(1.0, 1.0))
	draw_rect(Rect2(-22, -13, 44, 26), body)
	draw_rect(Rect2(-22, -13, 44, 26), dark, false, 2.0)
	draw_circle(Vector2(-16, 0), 13.0, dark)
	draw_arc(Vector2(-16, 0), 13.0, 0.0, TAU, 24, body.lightened(0.2), 2.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 꺾인 태양광 날개
	draw_colored_polygon(PackedVector2Array([
		Vector2(-22, -14), Vector2(-52, -34), Vector2(-44, -44), Vector2(-18, -24),
	]), Color(0.20, 0.34, 0.52, 0.85))
	draw_line(Vector2(-52, -34), Vector2(-44, -44), Color(0.55, 0.72, 0.92, 0.65), 1.4)
	# 남은 안테나와 신호
	draw_line(Vector2(6, -14), Vector2(14, -54), dark, 2.0)
	draw_circle(Vector2(14, -56), 2.6 + pulse * 1.6, Color(color, 0.5 + 0.35 * pulse))
	draw_arc(Vector2(14, -56), 12.0 + pulse * 5.0, -PI * 0.85, -PI * 0.15, 16, Color(color, 0.22 + 0.2 * pulse), 1.4)


## 특수 신호 추적: 위로 신호를 쏘는 송신 기둥.
func _draw_signal_trace(color: Color, pulse: float) -> void:
	var metal := Color(0.44, 0.52, 0.50)
	draw_line(Vector2(-10, 0), Vector2(-4, -70), metal, 4.0)
	draw_line(Vector2(10, 0), Vector2(4, -70), metal, 4.0)
	draw_line(Vector2(-16, -20), Vector2(16, -20), metal, 3.0)
	draw_rect(Rect2(-8, -84, 16, 14), metal.darkened(0.2))
	draw_circle(Vector2(0, -86), 3.0, Color(color, 0.7 + 0.3 * pulse))
	for i in 3:
		var t := fposmod(_time * 0.6 + float(i) * 0.33, 1.0)
		var radius := 8.0 + t * 46.0
		draw_arc(Vector2(0, -86), radius, -PI * 0.75, -PI * 0.25, 18, Color(color, (1.0 - t) * 0.5), 1.6)
