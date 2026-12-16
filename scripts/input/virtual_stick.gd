extends Control
# Left-hand virtual stick. Touch drag (mouse emulated) maps to a normalized
# 2D vector; zeroed on release.

var vector := Vector2.ZERO
var radius := 70.0
var center := Vector2.ZERO
var touch_id := -1
var base_color := Color(1, 1, 1, 0.18)
var knob_color := Color(1, 1, 1, 0.45)


func _ready() -> void:
	custom_minimum_size = Vector2(radius * 2.4, radius * 2.4)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and touch_id == -1:
			touch_id = event.index
			center = event.position
			_update_vector(event.position)
			accept_event()
		elif not event.pressed and event.index == touch_id:
			touch_id = -1
			vector = Vector2.ZERO
			queue_redraw()
			accept_event()
	elif event is InputEventScreenDrag and event.index == touch_id:
		_update_vector(event.position)
		accept_event()


func _update_vector(at: Vector2) -> void:
	var d := at - center
	if d.length() > radius:
		d = d.normalized() * radius
	vector = d / radius
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	if touch_id == -1:
		center = c
	draw_circle(center, radius, base_color)
	draw_circle(center + vector * radius, radius * 0.42, knob_color)
	draw_arc(center, radius, 0, TAU, 40, Color(1, 1, 1, 0.3), 2.0)
