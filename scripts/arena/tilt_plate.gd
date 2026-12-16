extends AnimatableBody3D
# The single tiltable floor plate with a debris groove. Kinematic body so the
# rigid debris rides the tilt correctly; only this plate and the debris use
# real physics in the prototype.

signal debris_count_changed

const SIZE := Vector3(3.0, 0.3, 3.8)
const LIP_HEIGHT := 0.42

var angle_range_deg := 18.0
var angle_deg := 0.0
var target_angle_deg := 0.0
var ready_debris: Array = []
var arrow_root: Node3D
var arrow_shaft: MeshInstance3D
var arrow_head: MeshInstance3D
var arrow_mat: StandardMaterial3D
var surface_mat: StandardMaterial3D


func _ready() -> void:
	sync_to_physics = true
	collision_layer = 1
	collision_mask = 0

	var body := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = SIZE
	body.mesh = box
	body.position = Vector3(0, -SIZE.y * 0.5, 0)
	surface_mat = StandardMaterial3D.new()
	surface_mat.albedo_color = Color(0.35, 0.36, 0.42)
	body.material_override = surface_mat
	add_child(body)

	var groove := MeshInstance3D.new()
	var groove_mesh := BoxMesh.new()
	groove_mesh.size = Vector3(0.85, 0.04, SIZE.z - 0.3)
	groove.mesh = groove_mesh
	groove.position = Vector3(0, 0.01, 0)
	var groove_mat := StandardMaterial3D.new()
	groove_mat.albedo_color = Color(0.16, 0.15, 0.18)
	groove_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	groove.material_override = groove_mat
	add_child(groove)

	for side in [-1, 1]:
		var lip := MeshInstance3D.new()
		var lip_mesh := BoxMesh.new()
		lip_mesh.size = Vector3(0.22, LIP_HEIGHT, SIZE.z)
		lip.mesh = lip_mesh
		lip.position = Vector3(side * (SIZE.x * 0.5 - 0.11), LIP_HEIGHT * 0.5, 0)
		var lip_mat := StandardMaterial3D.new()
		lip_mat.albedo_color = Color(0.5, 0.48, 0.45)
		lip.material_override = lip_mat
		add_child(lip)

	var shape := CollisionShape3D.new()
	var plate_shape := BoxShape3D.new()
	plate_shape.size = Vector3(SIZE.x, SIZE.y, SIZE.z)
	shape.shape = plate_shape
	shape.position = Vector3(0, -SIZE.y * 0.5, 0)
	add_child(shape)

	_build_arrow()


func _build_arrow() -> void:
	arrow_root = Node3D.new()
	arrow_root.position = Vector3(0, 1.35, 0)
	arrow_root.visible = false
	add_child(arrow_root)

	arrow_mat = StandardMaterial3D.new()
	arrow_mat.albedo_color = Color(0.3, 1.0, 0.4)
	arrow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	arrow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	arrow_mat.albedo_color.a = 0.9

	arrow_shaft = MeshInstance3D.new()
	var shaft := BoxMesh.new()
	shaft.size = Vector3(0.16, 0.16, 1.5)
	arrow_shaft.mesh = shaft
	arrow_shaft.position = Vector3(0, 0, 0.45)
	arrow_shaft.material_override = arrow_mat
	arrow_root.add_child(arrow_shaft)

	arrow_head = MeshInstance3D.new()
	var head := CylinderMesh.new()
	head.top_radius = 0.0
	head.bottom_radius = 0.32
	head.height = 0.6
	head.radial_segments = 4
	arrow_head.mesh = head
	arrow_head.rotation_degrees = Vector3(-90, 0, 0)
	arrow_head.position = Vector3(0, 0, 1.35)
	arrow_head.material_override = arrow_mat
	arrow_root.add_child(arrow_head)


func _physics_process(delta: float) -> void:
	angle_deg = lerpf(angle_deg, target_angle_deg, 1.0 - exp(-9.0 * delta))
	rotation_degrees.x = angle_deg
	_update_arrow()


func half_length() -> float:
	return SIZE.z * 0.5


func half_width() -> float:
	return SIZE.x * 0.5


func set_target_angle(deg: float) -> void:
	target_angle_deg = clampf(deg, -angle_range_deg, angle_range_deg)


func lock_angle() -> void:
	target_angle_deg = angle_deg


func ready_debris_count() -> int:
	return ready_debris.size()


func register_debris(d) -> void:
	if not ready_debris.has(d):
		ready_debris.append(d)
		debris_count_changed.emit()


func unregister_debris(d) -> void:
	ready_debris.erase(d)
	debris_count_changed.emit()


func _update_arrow() -> void:
	if arrow_root == null:
		return
	var show := ready_debris_count() > 0
	arrow_root.visible = show
	if not show:
		return
	var t := absf(angle_deg) / angle_range_deg
	arrow_mat.albedo_color = Color(0.3, 1.0, 0.4).lerp(Color(1.0, 0.2, 0.15), clampf(t, 0.0, 1.0))
	arrow_mat.albedo_color.a = 0.9
	if angle_deg >= -1.5:
		arrow_root.rotation_degrees.y = 0
	else:
		arrow_root.rotation_degrees.y = 180
