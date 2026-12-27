class_name UIStyle
extends RefCounted

## M8.1 화면 공통 스타일 규칙(우주 항해·행성 표면·제작 패널에 공통 적용).
## - 글자 크기: 제목 22~24 / 본문 17~19 / 보조 14~15 / 캡션 12~13
## - 패널: 모서리 반경 14, 테두리 1px, 내용 여백 10~14px
## - 그림자: 오프셋 (1.5, 2.0), 색 SHADOW_COLOR — 빛은 좌상단에서 온다
##   (하이라이트는 도형의 좌상단, 그림자는 우하단으로 떨어진다)
## - 선 굵기: 외곽선 2.0 / 강조 링 4.0 / 보조선 1.0~1.5
## - 글로우: 보라색은 미지 물질(엑시움)·경계 현상(드라이브·관문)에만 예약하고
##   강한 글로우도 그 곳에만 사용한다. 일반 UI·자원색에는 글로우를 두지 않는다.
## - 화면 여백: 가장자리 42px 기준
const FONT_TITLE := 22
const FONT_BODY := 17
const FONT_SMALL := 14
const FONT_CAPTION := 12
const LINE_OUTLINE := 2.0
const LINE_EMPHASIS := 4.0
const LINE_THIN := 1.2
const PANEL_RADIUS := 14
const SCREEN_MARGIN := 42.0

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
	# M8.2: 두꺼운 외곽선(4px)+이중 그림자가 작은 글자에서 "이중 인쇄"처럼
	# 보여 대사 가독성을 해쳐 외곽선을 얇게 통일한다.
	label.add_theme_color_override("font_outline_color", SHADOW_COLOR)
	label.add_theme_constant_override("outline_size", 2)
	label.add_theme_color_override("font_shadow_color", SHADOW_COLOR)
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	label.add_theme_constant_override("shadow_outline_size", 1)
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
