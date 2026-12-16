extends StaticBody3D
# Breakable arena pillar. Simple mesh + telegraph flash; no real physics,
# breaking just hides it and hands the position to the arena.

signal broken(world_pos: Vector3)

var alive := true
var mesh_instance: MeshInstance3D
var collision_shape: CollisionShape3D
var marker: MeshInstance3D
var mat: StandardMaterial3D


func _ready() -> void:
	mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.52, 0.48)

	mesh_instance = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.45
	cyl.bottom_radius = 0.55
	cyl.height = 3.0
	cyl.radial_segments = 10
	mesh_instance.mesh = cyl
	mesh_instance.material_override = mat
	mesh_instance.position = Vector3(0, 1.5, 0)
	add_child(mesh_instance)

	var cap := MeshInstance3D.new()
	var cap_mesh := CylinderMesh.new()
	cap_mesh.top_radius = 0.62
	cap_mesh.bottom_radius = 0.62
	cap_mesh.height = 0.3
	cap_mesh.radial_segments = 10
	cap.mesh = cap_mesh
	cap.position = Vector3(0, 3.15, 0)
	cap.material_override = mat
	add_child(cap)

	collision_shape = CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.55
	shape.height = 3.4
	collision_shape.shape = shape
	collision_shape.position = Vector3(0, 1.7, 0)
	add_child(collision_shape)

	marker = MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.4
	cone.height = 0.8
	cone.radial_segments = 8
	marker.mesh = cone
	marker.rotation_degrees = Vector3(180, 0, 0)
	marker.position = Vector3(0, 4.2, 0)
	marker.visible = false
	add_child(marker)


func flash_telegraph(duration: float) -> void:
	if not alive:
		return
	marker.visible = true
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.2, 0.1)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.material_override = m
	var tw := create_tween()
	tw.set_loops(int(duration / 0.25))
	tw.tween_property(m, "albedo_color:a", 0.15, 0.125)
	tw.tween_property(m, "albedo_color:a", 1.0, 0.125)


func explode() -> void:
	if not alive:
		return
	alive = false
	marker.visible = false
	mesh_instance.visible = false
	collision_shape.set_deferred("disabled", true)
	broken.emit(global_position)


func respawn() -> void:
	alive = true
	mesh_instance.visible = true
	collision_shape.set_deferred("disabled", false)
	mesh_instance.scale = Vector3(0.1, 0.1, 0.1)
	var tw := create_tween()
	tw.tween_property(mesh_instance, "scale", Vector3.ONE, 0.4)
