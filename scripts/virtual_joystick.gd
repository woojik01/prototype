extends Control

const BASE_RADIUS := 70.0
const KNOB_RADIUS := 30.0
const DEADZONE := 0.15

var direction := Vector2.ZERO

var _active := false
var _center := Vector2.ZERO
var _knob_offset := Vector2.ZERO
var _touch_index := -1


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and not _active:
			_touch_index = event.index
			_begin(event.position)
		elif not event.pressed and event.index == _touch_index:
			_end()
		accept_event()
	elif event is InputEventScreenDrag and event.index == _touch_index:
		_update(event.position)
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and not _active:
			_begin(event.position)
		elif not event.pressed and _active:
			_end()
		accept_event()
	elif event is InputEventMouseMotion and _active:
		_update(event.position)
		accept_event()


func _begin(at: Vector2) -> void:
	_active = true
	_center = at
	_knob_offset = Vector2.ZERO
	direction = Vector2.ZERO
	queue_redraw()


func _update(at: Vector2) -> void:
	_knob_offset = at - _center
	if _knob_offset.length() > BASE_RADIUS:
		_knob_offset = _knob_offset.normalized() * BASE_RADIUS
	var raw := _knob_offset / BASE_RADIUS
	direction = raw if raw.length() >= DEADZONE else Vector2.ZERO
	queue_redraw()


func _end() -> void:
	_active = false
	_touch_index = -1
	_knob_offset = Vector2.ZERO
	direction = Vector2.ZERO
	queue_redraw()


func _draw() -> void:
	var c := _center if _active else size * 0.5
	draw_circle(c, BASE_RADIUS, Color(0.025, 0.045, 0.10, 0.48))
	draw_arc(c, BASE_RADIUS, 0.0, TAU, 48, Color(0.72, 0.82, 0.95, 0.38), 2.0)
	draw_line(c - Vector2(BASE_RADIUS * 0.5, 0), c + Vector2(BASE_RADIUS * 0.5, 0), Color(0.72, 0.82, 0.95, 0.14), 1.0)
	draw_line(c - Vector2(0, BASE_RADIUS * 0.5), c + Vector2(0, BASE_RADIUS * 0.5), Color(0.72, 0.82, 0.95, 0.14), 1.0)
	var knob := c + _knob_offset
	draw_circle(knob, KNOB_RADIUS, Color(0.30, 0.45, 0.65, 0.48))
	draw_arc(knob, KNOB_RADIUS, 0.0, TAU, 32, Color(0.82, 0.90, 1.0, 0.68), 2.0)
