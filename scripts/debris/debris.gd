extends RigidBody3D
# A pillar fragment. One of the only real-physics objects in the prototype.
# Flies ballistically onto the tilt plate, settles into the groove, then
# registers itself as "ready" so the tilt button can appear.

signal became_ready(debris)
signal expired(debris)

enum DState { FLYING, SETTLING, READY, DEAD }

const GROOVE_HALF_WIDTH := 1.15
const SETTLE_SPEED := 0.6
const SETTLE_TIME := 0.25

var state: int = DState.FLYING
var settle_t := 0.0
var plate = null
var expire_t := 0.0
var mesh_instance: MeshInstance3D
var mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("debris")
	mass = 1.2
	collision_layer = 8
	collision_mask = 1
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 2
	body_entered.connect(_on_body_contact)
	var pm := PhysicsMaterial.new()
	pm.friction = 0.8
	pm.bounce = 0.05
	physics_material_override = pm

	mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.72, 0.42, 0.22)
	mat.roughness = 0.9

	mesh_instance = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.28
	cyl.bottom_radius = 0.28
	cyl.height = 0.55
	cyl.radial_segments = 8
	mesh_instance.mesh = cyl
	mesh_instance.material_override = mat
	mesh_instance.rotation_degrees = Vector3(0, 0, 90)
	add_child(mesh_instance)

	var shape := CollisionShape3D.new()
	var sph_shape := SphereShape3D.new()
	sph_shape.radius = 0.28
	shape.shape = sph_shape
	add_child(shape)

	angular_velocity = Vector3(3.0, 1.0, 1.5)


func _on_body_contact(body: Node) -> void:
	if body == plate and state == DState.FLYING:
		state = DState.SETTLING
		settle_t = 0.0
		var v := linear_velocity
		v.x *= 0.1
		v.z *= 0.1
		v.y = maxf(v.y * 0.2, -0.8)
		linear_velocity = v


func launch_to(target: Vector3, flight_time: float) -> void:
	var g := Vector3(0, -9.8, 0)
	var delta := target - global_position
	linear_velocity = delta / flight_time - g * 0.5 * flight_time


func set_plate(p) -> void:
	plate = p


func _physics_process(delta: float) -> void:
	if state == DState.DEAD:
		return
	_apply_roll_assist()
	if state == DState.FLYING or state == DState.SETTLING:
		if _in_groove():
			if linear_velocity.length() < SETTLE_SPEED:
				settle_t += delta
				if settle_t >= SETTLE_TIME:
					state = DState.READY
					mat.emission_enabled = true
					mat.emission = Color(1.0, 0.75, 0.2)
					mat.emission_energy_multiplier = 0.8
					mesh_instance.scale = Vector3(1.05, 1.05, 1.05)
					if plate:
						plate.register_debris(self)
					became_ready.emit(self)
					return
			else:
				settle_t = 0.0
				state = DState.SETTLING
		else:
			settle_t = 0.0
			if state == DState.SETTLING:
				expire_t += delta
				if expire_t > 0.8 or global_position.y < 0.2:
					_expire()
					return
			elif global_position.y < -4.0:
				_expire()
				return
	elif state == DState.READY:
		if not _in_groove():
			expire_t += delta
			if expire_t > 1.2 or global_position.y < -4.0:
				_expire()
		else:
			expire_t = 0.0


func _in_groove() -> bool:
	if plate == null:
		return false
	var local: Vector3 = plate.to_local(global_position)
	return absf(local.x) < GROOVE_HALF_WIDTH and absf(local.z) < plate.half_length()


func _on_plate() -> bool:
	if plate == null:
		return false
	var local: Vector3 = plate.to_local(global_position)
	return absf(local.x) < plate.half_width() and absf(local.z) < plate.half_length() \
		and local.y < 0.8 and local.y > -0.5


func _apply_roll_assist() -> void:
	if plate == null or (state != DState.SETTLING and state != DState.READY):
		return
	if not _on_plate():
		return
	var a := deg_to_rad(plate.angle_deg)
	if absf(a) < deg_to_rad(1.5):
		return
	var downhill := Vector3(0.0, -sin(a), cos(a)).normalized()
	var speed := 1.0 + 3.0 * absf(sin(a))
	var v := downhill * speed
	linear_velocity = Vector3(v.x, minf(linear_velocity.y, v.y), v.z)


func absorb() -> void:
	if state == DState.DEAD:
		return
	state = DState.DEAD
	if plate:
		plate.unregister_debris(self)
	collision_layer = 0
	collision_mask = 0
	freeze = true
	mat.emission = Color(1.0, 0.9, 0.4)
	mat.emission_energy_multiplier = 2.0
	var tw := create_tween()
	tw.tween_property(mesh_instance, "scale", Vector3(0.05, 0.05, 0.05), 0.25)
	tw.tween_callback(queue_free)


func _expire() -> void:
	if state == DState.DEAD:
		return
	state = DState.DEAD
	if plate:
		plate.unregister_debris(self)
	expired.emit(self)
	var tw := create_tween()
	tw.tween_property(mesh_instance, "scale", Vector3(0.05, 0.05, 0.05), 0.4)
	tw.tween_callback(queue_free)
