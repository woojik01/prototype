extends Control

var progress := 0.0
var _streaks: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 164201
	for i in 72:
		var angle := rng.randf() * TAU
		_streaks.append({
			"direction": Vector2.from_angle(angle),
			"offset": rng.randf_range(0.0, 1.0),
			"width": rng.randf_range(0.6, 1.8),
		})


func set_progress(value: float) -> void:
	progress = clampf(value, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	if progress <= 0.0:
		return
	var fade := sin(progress * PI)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.004, 0.008, 0.022, 0.88 * fade), true)
	var center := size * 0.5
	var max_length := size.length() * 0.72
	for streak in _streaks:
		var direction: Vector2 = streak.direction
		var offset: float = streak.offset
		var start_distance := lerpf(24.0, max_length * 0.72, offset)
		var length := lerpf(8.0, 150.0, progress) * (0.45 + offset)
		var start := center + direction * start_distance
		var finish := start + direction * length
		var alpha := fade * (0.16 + progress * 0.62) * (1.0 - offset * 0.45)
		draw_line(start, finish, Color(0.70, 0.84, 1.0, alpha), float(streak.width))
