extends Node
# Wires the tilt button, gyro reader and touch fallback to the plate.
# The tilt button is visible only when the player is near the plate AND at
# least one debris is settled ready in the groove. Holding the button maps
# gyro left/right roll to the plate angle; releasing locks the angle. When
# the gyro is unavailable, on-screen left/right touch buttons ramp the same
# range instead. Gyro never affects camera or player movement.

var plate = null
var player = null
var hud = null
var game_state = null

var gyro
var holding := false


func setup(p_plate, p_player, p_hud, p_game_state) -> void:
	plate = p_plate
	player = p_player
	hud = p_hud
	game_state = p_game_state
	gyro = preload("res://scripts/input/gyro_reader.gd").new()
	add_child(gyro)
	hud.tilt_button.button_down.connect(_on_tilt_pressed)
	hud.tilt_button.button_up.connect(_on_tilt_released)


func _on_tilt_pressed() -> void:
	if plate.ready_debris_count() == 0:
		return
	holding = true
	gyro.begin()
	hud.on_tilt_started(gyro.sensor_ok)


func _on_tilt_released() -> void:
	holding = false
	gyro.end()
	plate.lock_angle()
	hud.on_tilt_ended()


func _process(delta: float) -> void:
	if plate == null or player == null or hud == null or game_state == null:
		return
	var battle: bool = game_state.is_battle()
	var ready: bool = plate.ready_debris_count() > 0
	var near: bool = player.global_position.distance_to(plate.global_position) < 3.8
	hud.set_tilt_available(battle and ready and near)

	if holding:
		if gyro.sensor_ok:
			plate.set_target_angle(gyro.roll_deg)
		else:
			var axis: float = hud.fallback_axis()
			if axis != 0.0:
				plate.set_target_angle(plate.target_angle_deg + axis * 26.0 * delta)
	hud.update_angle_info(plate.angle_deg, plate.angle_range_deg, ready)
