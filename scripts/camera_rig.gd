extends Node3D
# Near-fixed third-person camera: follows the player's position with a lerp,
# keeps a constant yaw/pitch toward the boss side. Gyro is never applied here.

var target = null
var cam: Camera3D
var offset := Vector3(0, 7.2, -6.2)


func setup(p_target) -> void:
	target = p_target


func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = 60.0
	cam.rotation_degrees = Vector3(-33, 180, 0)
	cam.position = offset
	cam.current = true
	add_child(cam)
	if target:
		global_position = target.global_position


func _physics_process(delta: float) -> void:
	if target == null:
		return
	var goal: Vector3 = target.global_position
	goal.x = clampf(goal.x, -5.5, 5.5)
	goal.z = clampf(goal.z, -7.0, 3.4)
	goal.y = 0.0
	global_position = global_position.lerp(goal, 1.0 - exp(-8.0 * delta))
