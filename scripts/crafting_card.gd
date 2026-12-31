class_name CraftingCard
extends Button

const UIStyle = preload("res://scripts/ui_style.gd")
const ResourceIcons = preload("res://scripts/resource_icons.gd")

var recipe_index := 0
var shortcut_number := 0

var _font: Font
var _data: Dictionary = {}
var _hovered := false
var _feedback_time := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(760, 98)
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_STOP
	flat = true
	text = ""
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)


func configure(index_value: int, font: Font) -> void:
	recipe_index = index_value
	_font = font
	queue_redraw()


func update_data(data: Dictionary) -> void:
	_data = data.duplicate(true)
	queue_redraw()


func pulse() -> void:
	_feedback_time = 0.7
	queue_redraw()


func _process(delta: float) -> void:
	if _feedback_time > 0.0:
		_feedback_time = maxf(_feedback_time - delta, 0.0)
		queue_redraw()


func _on_mouse_entered() -> void:
	_hovered = true
	queue_redraw()


func _on_mouse_exited() -> void:
	_hovered = false
	queue_redraw()


func _draw() -> void:
	if _font == null or _data.is_empty() or size.x <= 0.0 or size.y <= 0.0:
		return
	var w := size.x
	var material_missing := bool(_data.get("material_missing", false))
	var gauge_full := bool(_data.get("gauge_full", false))
	var resource_color: Color = _data["resource_color"]
	var result_color: Color = _data["result_color"]
	if material_missing:
		resource_color = resource_color.darkened(0.48)
	if gauge_full:
		result_color = result_color.darkened(0.48)
	var fill := Color(0.025, 0.045, 0.10, 0.58 if material_missing else 0.90)
	var border := UIStyle.PANEL_BORDER
	if _hovered:
		border = result_color.lightened(0.20)
	var card_style := UIStyle.panel_style(14, fill, border)
	if _hovered:
		card_style.set_border_width_all(2)
	draw_style_box(card_style, Rect2(Vector2.ZERO, size))
	_draw_key_badge()
	ResourceIcons.draw_resource(self, Vector2(64, 32), String(_data["resource_id"]), resource_color, 2.8)
	UIStyle.draw_text(self, _font, Vector2(94, 23), "%s ×%d" % [_data["resource_name"], int(_data["resource_amount"])], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, resource_color.lightened(0.15))
	var held_color := Color(1.0, 0.42, 0.42) if material_missing else UIStyle.MUTED_TEXT
	UIStyle.draw_text(self, _font, Vector2(94, 44), "보유 %d" % int(_data["resource_count"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, held_color)
	if material_missing:
		# R12: 부족한 재료를 어디서 얻는지 같은 줄에 적는다. 열어 봐야 쓸 수 없는 카드를 남기지 않는다.
		var source_hint := String(_data.get("source_hint", ""))
		var missing_text := "재료 부족" if source_hint.is_empty() else "재료 부족 · " + source_hint
		_draw_badge(Rect2(94, 52, 236, 18), missing_text, Color(0.42, 0.10, 0.15, 0.92), Color(1.0, 0.58, 0.58))
	_draw_arrow(result_color)
	ResourceIcons.draw_result(self, Vector2(288, 34), String(_data["stat_id"]), result_color, 1.05)
	UIStyle.draw_text(self, _font, Vector2(318, 21), String(_data["stat_label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, result_color.lightened(0.15))
	var effect_text := String(_data.get("effect_text", ""))
	if not effect_text.is_empty():
		_draw_effect_lines(effect_text, w, result_color, material_missing)
	else:
		_draw_supply_gain(w, result_color)
	if gauge_full:
		_draw_badge(Rect2(w - 108, 10, 92, 18), "가득 참", Color(0.30, 0.32, 0.38, 0.94), UIStyle.MUTED_TEXT)
	_draw_reason_badge(w)
	_draw_mini_gauge(w, result_color, material_missing)


## 카드에 보이는 글자는 실제로 눌러야 하는 키다. 패널이 입력 키 문자열을 그대로 넘긴다.
func shortcut_label() -> String:
	return String(_data.get("shortcut_label", ""))


## R12 등급 장비: 실제로 바뀌는 수치를 두 줄까지 적는다(최대 폭 안에서 자동 줄바꿈).
func _draw_effect_lines(text_value: String, w: float, color: Color, dimmed: bool) -> void:
	var text_color := color.lightened(0.20) if not dimmed else UIStyle.MUTED_TEXT
	var available := maxf(w - 330.0, 200.0)
	var segments: Array = text_value.split(" · ", false)
	var lines: Array = []
	var current := ""
	for segment in segments:
		var candidate := String(segment) if current.is_empty() else current + " · " + String(segment)
		var width := _font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		if width > available and not current.is_empty():
			lines.append(current)
			current = String(segment)
		else:
			current = candidate
	if not current.is_empty():
		lines.append(current)
	for index in mini(lines.size(), 2):
		var line: String = lines[index]
		if index == 1 and lines.size() > 2:
			line = line + " …"
		UIStyle.draw_text(self, _font, Vector2(318, 40 + index * 18), line, HORIZONTAL_ALIGNMENT_LEFT, available, 13, text_color)


## R12 소모품: 실제 회복량과 최대치 초과분 낭비를 그대로 적는다.
func _draw_supply_gain(w: float, result_color: Color) -> void:
	var requested := float(_data["requested"])
	var actual := float(_data["actual"])
	var recovery_text := "+%d" % int(round(requested))
	_draw_bold_text(Vector2(318, 50), recovery_text, 24, result_color.lightened(0.18))
	if actual + 0.001 < requested:
		var recovery_width := _font.get_string_size(recovery_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		var wasted := int(round(requested - actual))
		var actual_text := "(실제 +%d · %d 낭비)" % [int(round(actual)), wasted]
		UIStyle.draw_text(self, _font, Vector2(318 + recovery_width + 10, 50), actual_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.78, 0.46))


func _draw_key_badge() -> void:
	var rect := Rect2(16, 12, 26, 26)
	UIStyle.draw_panel(self, rect, 8, Color(0.10, 0.17, 0.28, 0.96), Color(0.72, 0.82, 0.95, 0.38))
	UIStyle.draw_text(self, _font, rect.position + Vector2(0, 18), shortcut_label(), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 13, UIStyle.TEXT_COLOR)


func _draw_arrow(color: Color) -> void:
	var start := Vector2(208, 34)
	var end := Vector2(246, 34)
	draw_line(start, end, color, 4.0)
	draw_colored_polygon(PackedVector2Array([
		end, end - Vector2(13, -8), end - Vector2(13, 8),
	]), color)


## 재료 부족·가득 참과 구분되는 진행 조건 안내(아르고 조사·해독기·착륙·채굴 등).
func _draw_reason_badge(w: float) -> void:
	var reason := String(_data.get("reason", ""))
	if reason.is_empty():
		return
	if reason == "재료 부족" or reason == "게이지 가득 참":
		return
	var badge_rect := Rect2(w - 336.0, 58.0, 320.0, 18.0)
	_draw_badge(badge_rect, reason, Color(0.24, 0.13, 0.06, 0.92), Color(1.0, 0.78, 0.46))


func _draw_mini_gauge(w: float, color: Color, material_missing: bool) -> void:
	var gauge := Rect2(94, 80, maxf(220.0, w - 286.0), 12)
	UIStyle.draw_panel(self, gauge, 7, Color(0.07, 0.11, 0.18, 0.94), Color(0.72, 0.82, 0.95, 0.20))
	var current := float(_data["current"])
	var maximum := maxf(float(_data["maximum"]), 0.001)
	var after := float(_data["after"])
	var current_ratio := clampf(current / maximum, 0.0, 1.0)
	var after_ratio := clampf(after / maximum, 0.0, 1.0)
	var current_width := gauge.size.x * current_ratio
	var current_color := color.darkened(0.15) if not material_missing else color.darkened(0.48)
	if current_width > 0.5:
		UIStyle.draw_panel(self, Rect2(gauge.position, Vector2(current_width, gauge.size.y)), 7, current_color, Color(current_color.lightened(0.20), 0.45))
	var preview_width := gauge.size.x * maxf(after_ratio - current_ratio, 0.0)
	if preview_width > 0.5:
		var pulse := 0.0
		if _feedback_time > 0.0:
			pulse = sin((0.7 - _feedback_time) * 18.0) * 0.5 + 0.5
		var preview_color := Color(color.lightened(0.38), 0.52 + pulse * 0.30)
		var preview_rect := Rect2(gauge.position + Vector2(current_width, 0), Vector2(preview_width, gauge.size.y))
		UIStyle.draw_panel(self, preview_rect, 7, preview_color, Color(color.lightened(0.50), 0.35 + pulse * 0.45))
	var after_text := "%s%d → %d" % [String(_data.get("gauge_prefix", "")), int(round(current)), int(round(after))]
	UIStyle.draw_text(self, _font, Vector2(gauge.end.x + 16, gauge.position.y + 11), after_text, HORIZONTAL_ALIGNMENT_LEFT, 170, 15, UIStyle.TEXT_COLOR if not material_missing else UIStyle.MUTED_TEXT)


func _draw_bold_text(at: Vector2, text_value: String, font_size: int, color: Color) -> void:
	UIStyle.draw_text(self, _font, at, text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	UIStyle.draw_text(self, _font, at + Vector2(0.8, 0), text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_badge(rect: Rect2, text_value: String, fill: Color, text_color: Color) -> void:
	UIStyle.draw_panel(self, rect, 9, fill, Color(text_color, 0.38))
	UIStyle.draw_text(self, _font, rect.position + Vector2(0, 14), text_value, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 12, text_color)
