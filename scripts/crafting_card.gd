class_name CraftingCard
extends Button

const UIStyle = preload("res://scripts/ui_style.gd")
const ResourceIcons = preload("res://scripts/resource_icons.gd")

var recipe_index := 0

var _font: Font
var _data: Dictionary = {}
var _hovered := false
var _feedback_time := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(760, 124)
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
	ResourceIcons.draw_resource(self, Vector2(66, 40), String(_data["resource_id"]), resource_color, 3.0)
	UIStyle.draw_text(self, _font, Vector2(96, 28), "%s ×%d" % [_data["resource_name"], int(_data["resource_amount"])], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, resource_color.lightened(0.15))
	var held_color := Color(1.0, 0.42, 0.42) if material_missing else UIStyle.MUTED_TEXT
	UIStyle.draw_text(self, _font, Vector2(96, 51), "보유 %d" % int(_data["resource_count"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, held_color)
	if material_missing:
		_draw_badge(Rect2(96, 62, 82, 18), "재료 부족", Color(0.42, 0.10, 0.15, 0.92), Color(1.0, 0.58, 0.58))
	_draw_arrow(result_color)
	ResourceIcons.draw_result(self, Vector2(292, 40), String(_data["stat_id"]), result_color, 1.15)
	UIStyle.draw_text(self, _font, Vector2(322, 27), String(_data["stat_label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, result_color.lightened(0.15))
	var requested := float(_data["requested"])
	var actual := float(_data["actual"])
	var recovery_text := "+%d" % int(round(requested))
	_draw_bold_text(Vector2(322, 57), recovery_text, 26, result_color.lightened(0.18))
	if actual + 0.001 < requested:
		var recovery_width := _font.get_string_size(recovery_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		var actual_text := "(실제 +%d)" % int(round(actual))
		UIStyle.draw_text(self, _font, Vector2(322 + recovery_width + 10, 57), actual_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UIStyle.MUTED_TEXT)
	if gauge_full:
		_draw_badge(Rect2(w - 112, 12, 96, 20), "가득 참", Color(0.30, 0.32, 0.38, 0.94), UIStyle.MUTED_TEXT)
	_draw_mini_gauge(w, result_color, material_missing)


func _draw_key_badge() -> void:
	var rect := Rect2(16, 16, 28, 28)
	UIStyle.draw_panel(self, rect, 8, Color(0.10, 0.17, 0.28, 0.96), Color(0.72, 0.82, 0.95, 0.38))
	UIStyle.draw_text(self, _font, rect.position + Vector2(0, 19), str(recipe_index + 1), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 14, UIStyle.TEXT_COLOR)


func _draw_arrow(color: Color) -> void:
	var start := Vector2(210, 40)
	var end := Vector2(250, 40)
	draw_line(start, end, color, 4.0)
	draw_colored_polygon(PackedVector2Array([
		end, end - Vector2(13, -8), end - Vector2(13, 8),
	]), color)


func _draw_mini_gauge(w: float, color: Color, material_missing: bool) -> void:
	var gauge := Rect2(96, 92, maxf(220.0, w - 286.0), 14)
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
	var after_text := "%d → %d" % [int(round(current)), int(round(after))]
	UIStyle.draw_text(self, _font, Vector2(gauge.end.x + 16, gauge.position.y + 12), after_text, HORIZONTAL_ALIGNMENT_LEFT, 170, 16, UIStyle.TEXT_COLOR if not material_missing else UIStyle.MUTED_TEXT)


func _draw_bold_text(at: Vector2, text_value: String, font_size: int, color: Color) -> void:
	UIStyle.draw_text(self, _font, at, text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	UIStyle.draw_text(self, _font, at + Vector2(0.8, 0), text_value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _draw_badge(rect: Rect2, text_value: String, fill: Color, text_color: Color) -> void:
	UIStyle.draw_panel(self, rect, 9, fill, Color(text_color, 0.38))
	UIStyle.draw_text(self, _font, rect.position + Vector2(0, 14), text_value, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 12, text_color)
