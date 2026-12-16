extends CanvasLayer
# All 2D UI: safe-area layout, virtual stick, dodge/attack buttons, the
# conditional tilt button with its gyro/touch fallback, prediction angle
# readout, hints, flashes, HP pips and the menu/win/lose overlays.

signal start_pressed
signal retry_pressed

const VirtualStick := preload("res://scripts/input/virtual_stick.gd")

var root: Control
var stick
var tilt_button: Button
var fb_left: Button
var fb_right: Button
var dodge_button: Button
var attack_button: Button
var hint_label: Label
var flash_label: Label
var angle_label: Label
var player_hp_box: HBoxContainer
var boss_hp_box: HBoxContainer
var overlay_panel: Control
var overlay_title: Label
var overlay_body: Label
var overlay_action: Button
var fb_axis := 0.0
var tilt_gyro_ok := true
var last_flash_tween: Tween

const BTN_COLOR := Color(0.15, 0.16, 0.22, 0.85)
const BTN_ACCENT := Color(0.95, 0.6, 0.1, 0.92)
const BTN_BLUE := Color(0.2, 0.45, 0.85, 0.9)
const BTN_RED := Color(0.85, 0.25, 0.2, 0.9)


func _make_button(text: String, color: Color, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(18)
	b.add_theme_stylebox_override("normal", sb)
	var sb_p := sb.duplicate()
	sb_p.bg_color = color.lightened(0.25)
	b.add_theme_stylebox_override("pressed", sb_p)
	var sb_h := sb.duplicate()
	sb_h.bg_color = color.lightened(0.1)
	b.add_theme_stylebox_override("hover", sb_h)
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", Color(1, 1, 1))
	b.focus_mode = Control.FOCUS_NONE
	return b


func _make_label(font_size: int, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 6)
	return l


func _ready() -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_apply_safe_area()

	stick = VirtualStick.new()
	stick.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	stick.position = Vector2(40, -220)
	stick.size = Vector2(180, 180)
	stick.grow_vertical = Control.GROW_DIRECTION_BEGIN
	stick.grow_horizontal = Control.GROW_DIRECTION_END
	root.add_child(stick)

	dodge_button = _make_button("회피", BTN_BLUE, 30)
	dodge_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	dodge_button.offset_left = -350
	dodge_button.offset_right = -230
	dodge_button.offset_top = -120
	dodge_button.offset_bottom = -30
	dodge_button.button_down.connect(func() -> void: pass)
	root.add_child(dodge_button)

	attack_button = _make_button("공격", BTN_RED, 34)
	attack_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	attack_button.offset_left = -200
	attack_button.offset_right = -40
	attack_button.offset_top = -170
	attack_button.offset_bottom = -30
	root.add_child(attack_button)

	tilt_button = _make_button("기울이기", BTN_ACCENT, 28)
	tilt_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	tilt_button.offset_left = -260
	tilt_button.offset_right = -120
	tilt_button.offset_top = -250
	tilt_button.offset_bottom = -185
	tilt_button.visible = false
	root.add_child(tilt_button)

	fb_left = _make_button("◀", BTN_COLOR, 30)
	fb_left.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	fb_left.offset_left = -370
	fb_left.offset_right = -300
	fb_left.offset_top = -250
	fb_left.offset_bottom = -185
	fb_left.visible = false
	fb_left.button_down.connect(func() -> void: fb_axis = -1.0)
	fb_left.button_up.connect(func() -> void: fb_axis = 0.0)
	root.add_child(fb_left)

	fb_right = _make_button("▶", BTN_COLOR, 30)
	fb_right.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	fb_right.offset_left = -80
	fb_right.offset_right = -10
	fb_right.offset_top = -250
	fb_right.offset_bottom = -185
	fb_right.visible = false
	fb_right.button_down.connect(func() -> void: fb_axis = 1.0)
	fb_right.button_up.connect(func() -> void: fb_axis = 0.0)
	root.add_child(fb_right)

	angle_label = _make_label(20, Color(1.0, 0.85, 0.4))
	angle_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	angle_label.offset_left = -430
	angle_label.offset_right = -10
	angle_label.offset_top = -290
	angle_label.offset_bottom = -258
	angle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	angle_label.visible = false
	root.add_child(angle_label)

	hint_label = _make_label(22, Color(1, 1, 1, 0.95))
	hint_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	hint_label.offset_left = -420
	hint_label.offset_right = 420
	hint_label.offset_top = 12
	hint_label.offset_bottom = 70
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(hint_label)

	flash_label = _make_label(44, Color(1.0, 0.9, 0.2))
	flash_label.set_anchors_preset(Control.PRESET_CENTER)
	flash_label.offset_left = -400
	flash_label.offset_right = 400
	flash_label.offset_top = -160
	flash_label.offset_bottom = -90
	flash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	flash_label.modulate.a = 0.0
	root.add_child(flash_label)

	player_hp_box = HBoxContainer.new()
	player_hp_box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	player_hp_box.position = Vector2(24, 20)
	player_hp_box.add_theme_constant_override("separation", 8)
	root.add_child(player_hp_box)

	var boss_tag := _make_label(18, Color(1, 0.6, 0.5))
	boss_tag.text = "약점"
	boss_tag.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	boss_tag.offset_left = -170
	boss_tag.offset_right = -110
	boss_tag.offset_top = 20
	root.add_child(boss_tag)

	boss_hp_box = HBoxContainer.new()
	boss_hp_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	boss_hp_box.offset_left = -100
	boss_hp_box.offset_right = -24
	boss_hp_box.offset_top = 20
	boss_hp_box.add_theme_constant_override("separation", 8)
	root.add_child(boss_hp_box)

	_build_overlay()


func _apply_safe_area() -> void:
	var sa := DisplayServer.get_display_safe_area()
	var win := Vector2(DisplayServer.window_get_size())
	if win.x <= 0 or win.y <= 0:
		return
	var left := float(sa.position.x)
	var top := float(sa.position.y)
	var right := float(win.x - sa.end.x)
	var bottom := float(win.y - sa.end.y)
	root.offset_left = left
	root.offset_top = top
	root.offset_right = -right
	root.offset_bottom = -bottom


func _build_overlay() -> void:
	overlay_panel = Control.new()
	overlay_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(overlay_panel)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay_panel.add_child(dim)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_left = -430
	box.offset_right = 430
	box.offset_top = -200
	box.offset_bottom = 200
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 22)
	overlay_panel.add_child(box)

	overlay_title = _make_label(56, Color(1.0, 0.85, 0.3))
	overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(overlay_title)

	overlay_body = _make_label(22, Color(1, 1, 1, 0.95))
	overlay_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(overlay_body)

	overlay_action = _make_button("전투 시작", BTN_ACCENT, 34)
	overlay_action.custom_minimum_size = Vector2(280, 72)
	overlay_action.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(overlay_action)


# --- public API ------------------------------------------------------------

func get_move_vector() -> Vector2:
	return stick.vector


func fallback_axis() -> float:
	return fb_axis


func set_tilt_available(v: bool) -> void:
	tilt_button.visible = v
	var show_fb: bool = v and not tilt_gyro_ok
	fb_left.visible = show_fb
	fb_right.visible = show_fb


func on_tilt_started(gyro_ok: bool) -> void:
	tilt_gyro_ok = gyro_ok
	angle_label.visible = true
	if not gyro_ok:
		fb_axis = 0.0


func on_tilt_ended() -> void:
	angle_label.visible = false


func update_angle_info(angle_deg: float, range_deg: float, debris_ready: bool) -> void:
	if angle_label == null:
		return
	if debris_ready and tilt_button.visible:
		angle_label.visible = true
		var dir_text := "보스 방향" if angle_deg > 1.5 else ("반대 방향" if angle_deg < -1.5 else "정지")
		angle_label.text = "판 각도 %+.0f° → 잔해: %s" % [angle_deg, dir_text]
	elif not tilt_gyro_ok and tilt_button.visible:
		angle_label.visible = true


func update_player_hp(hp: int, max_hp: int) -> void:
	_fill_pips(player_hp_box, hp, max_hp, Color(0.3, 0.8, 1.0))


func update_boss_hp(hp: int, max_hp: int) -> void:
	_fill_pips(boss_hp_box, hp, max_hp, Color(0.3, 1.0, 0.4))


func _fill_pips(box: HBoxContainer, hp: int, max_hp: int, color: Color) -> void:
	while box.get_child_count() < max_hp:
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(26, 26)
		box.add_child(pip)
	for i in box.get_child_count():
		var pip: ColorRect = box.get_child(i)
		pip.color = color if i < hp else Color(0.25, 0.25, 0.25, 0.6)


func set_hint(text: String) -> void:
	hint_label.text = text


func flash(text: String, dur := 1.4) -> void:
	flash_label.text = text
	if last_flash_tween and last_flash_tween.is_valid():
		last_flash_tween.kill()
	flash_label.modulate.a = 1.0
	last_flash_tween = create_tween()
	last_flash_tween.tween_interval(dur * 0.6)
	last_flash_tween.tween_property(flash_label, "modulate:a", 0.0, dur * 0.4)


func show_menu() -> void:
	overlay_panel.visible = true
	overlay_title.text = "기울어진 투기장"
	overlay_body.text = "스틱: 이동  /  회피·공격 버튼: 오른쪽\n보스가 기둥을 부수면 잔해가 경사판에 떨어집니다.\n판 근처에서 [기울이기]를 누른 채 폰을 좌우로 기울여\n잔해를 보스 약점으로 굴리세요 (자이로 없으면 ◀ ▶).\n약점이 열리면 다가가서 공격!"
	overlay_action.text = "전투 시작"
	overlay_action.visible = true


func show_win() -> void:
	overlay_panel.visible = true
	overlay_title.text = "승리!"
	overlay_body.text = "보스를 쓰러뜨렸습니다."
	overlay_action.text = "다시 도전"
	overlay_action.visible = true


func show_lose() -> void:
	overlay_panel.visible = true
	overlay_title.text = "패배"
	overlay_body.text = "보스의 공격을 견디지 못했습니다."
	overlay_action.text = "다시 도전"
	overlay_action.visible = true


func hide_overlays() -> void:
	overlay_panel.visible = false
