extends Node
# Gyro tilt reader. Reads the device gravity vector only while the tilt
# button is held (so platform sensor permission is requested at that moment),
# neutral-calibrates on press, then applies deadzone, clamping and smoothing.
# Provides a static mapping helper so autotests can exercise the math.

const DEADZONE_DEG := 2.0
const MAX_TILT_DEG := 15.0
const SMOOTH_RATE := 9.0

var active := false
var neutral_roll := 0.0
var roll_deg := 0.0
var sensor_ok := false
var became_unavailable := false


static func sensor_roll_from_gravity(g: Vector3, orientation: int) -> float:
	if g.length() < 1.0:
		return NAN
	var right: Vector3
	var up: Vector3
	match orientation:
		DisplayServer.SCREEN_LANDSCAPE:
			right = Vector3(0, -1, 0)
			up = Vector3(1, 0, 0)
		DisplayServer.SCREEN_REVERSE_LANDSCAPE:
			right = Vector3(0, 1, 0)
			up = Vector3(-1, 0, 0)
		DisplayServer.SCREEN_REVERSE_PORTRAIT:
			right = Vector3(-1, 0, 0)
			up = Vector3(0, -1, 0)
		_:
			right = Vector3(1, 0, 0)
			up = Vector3(0, 1, 0)
	var gx := g.dot(right)
	var gy := g.dot(up)
	return rad_to_deg(atan2(gx, -gy))


static func apply_deadzone_clamp(raw_deg: float) -> float:
	if absf(raw_deg) < DEADZONE_DEG:
		return 0.0
	var shifted := raw_deg - signf(raw_deg) * DEADZONE_DEG
	return clampf(shifted, -MAX_TILT_DEG, MAX_TILT_DEG)


func begin() -> void:
	active = true
	became_unavailable = false
	var raw := sensor_roll_from_gravity(Input.get_gravity(), DisplayServer.screen_get_orientation())
	if is_nan(raw):
		sensor_ok = false
	else:
		sensor_ok = true
		neutral_roll = raw
		roll_deg = 0.0


func end() -> void:
	active = false


func _process(delta: float) -> void:
	if not active or not sensor_ok:
		return
	var raw := sensor_roll_from_gravity(Input.get_gravity(), DisplayServer.screen_get_orientation())
	if is_nan(raw):
		sensor_ok = false
		became_unavailable = true
		roll_deg = 0.0
		return
	var rel := raw - neutral_roll
	if rel > 180.0:
		rel -= 360.0
	elif rel < -180.0:
		rel += 360.0
	var target := apply_deadzone_clamp(rel)
	roll_deg = lerpf(roll_deg, target, 1.0 - exp(-SMOOTH_RATE * delta))
