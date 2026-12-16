extends Area3D
# Boss debris throw: kinematic ballistic lob with a locked target marker.
# Simple arc + impact damage; no physics body needed.

var player = null
var velocity := Vector3.ZERO
var armed := false
var mesh_instance: MeshInstance3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	mesh_instance = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.3
	sph.height = 0.6
	mesh_instance.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.35, 0.15)
	mesh_instance.material_override = mat
	add_child(mesh_instance)


func toss_to(target: Vector3, flight_time: float) -> void:
	var g := Vector3(0, -9.8, 0)
	var delta := target - global_position
	velocity = delta / flight_time - g * 0.5 * flight_time
	armed = true


func _physics_process(delta: float) -> void:
	if not armed:
		return
	velocity += Vector3(0, -9.8, 0) * delta
	global_position += velocity * delta
	if global_position.y <= 0.15:
		_impact()


func _impact() -> void:
	armed = false
	set_physics_process(false)
	if player != null:
		var flat := Vector2(global_position.x - player.global_position.x, global_position.z - player.global_position.z)
		if flat.length() < 1.7:
			player.take_damage()
	var flash := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.4
	disc.bottom_radius = 1.4
	disc.height = 0.03
	disc.radial_segments = 12
	flash.mesh = disc
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.4, 0.1, 0.8)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash.material_override = mat
	get_parent().add_child(flash)
	flash.global_position = Vector3(global_position.x, 0.04, global_position.z)
	var tw := flash.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.4)
	tw.tween_callback(flash.queue_free)
	queue_free()
