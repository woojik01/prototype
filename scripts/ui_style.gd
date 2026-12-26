class_name UIStyle
extends RefCounted

const PANEL_COLOR := Color(0.025, 0.045, 0.10, 0.88)
const PANEL_BORDER := Color(0.72, 0.82, 0.95, 0.28)
const TEXT_COLOR := Color(0.91, 0.95, 1.0)
const MUTED_TEXT := Color(0.68, 0.78, 0.90)
const SHADOW_COLOR := Color(0.005, 0.012, 0.035, 0.88)


static func panel_style(radius: int = 14, fill: Color = PANEL_COLOR, border: Color = PANEL_BORDER) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style


static func draw_panel(canvas: CanvasItem, rect: Rect2, radius: int = 14, fill: Color = PANEL_COLOR, border: Color = PANEL_BORDER) -> void:
	canvas.draw_style_box(panel_style(radius, fill, border), rect)


static func draw_text(canvas: CanvasItem, font: Font, at: Vector2, text: String, alignment: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, font_size: int = 18, color: Color = TEXT_COLOR) -> void:
	canvas.draw_string(font, at + Vector2(1.5, 2.0), text, alignment, width, font_size, SHADOW_COLOR)
	canvas.draw_string(font, at, text, alignment, width, font_size, color)


static func make_label(text_value: String, font: Font, font_size: int = 20) -> Label:
	var label := Label.new()
	label.text = text_value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", TEXT_COLOR)
	label.add_theme_color_override("font_outline_color", SHADOW_COLOR)
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_color_override("font_shadow_color", SHADOW_COLOR)
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.add_theme_constant_override("shadow_outline_size", 2)
	return label


static func style_button(button: Button, accent: Color = Color(0.35, 0.62, 0.88)) -> void:
	var normal := panel_style(16, Color(0.025, 0.045, 0.10, 0.90), Color(0.72, 0.82, 0.95, 0.32))
	var hover := panel_style(16, Color(0.07, 0.12, 0.22, 0.94), Color(0.82, 0.90, 1.0, 0.52))
	var pressed := panel_style(16, Color(accent.darkened(0.45), 0.96), Color(accent.lightened(0.25), 0.72))
	var disabled := panel_style(16, Color(0.025, 0.045, 0.10, 0.55), Color(0.72, 0.82, 0.95, 0.16))
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_color_override("font_color", TEXT_COLOR)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_disabled_color", MUTED_TEXT)
	button.add_theme_color_override("font_outline_color", SHADOW_COLOR)
	button.add_theme_constant_override("outline_size", 3)
