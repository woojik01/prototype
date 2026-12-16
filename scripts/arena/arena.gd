extends Node3D
# Small arena built procedurally: floor, low walls, pillars from the rule,
# and the tilt plate. Structures are static meshes; only debris gets physics.

var rule
var plate = null
var pillars: Array = []

const DebrisScript := preload("res://scripts/debris/debris.gd")
const PillarScript := preload("res://scripts/arena/pillar.gd")
const PlateScript := preload("res://scripts/arena/tilt_plate.gd")


func setup(p_rule) -> void:
	rule = p_rule


func _ready() -> void:
	_build_floor_and_walls()
	_build_lighting()
	_build_pillars()
	_build_plate()


func _build_floor_and_walls() -> void:
	var size: float = rule.arena_size()

	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var floor_mesh := MeshInstance3D.new()
	var floor_box := BoxMesh.new()
	floor_box.size = Vector3(size, 0.5, size)
	floor_mesh.mesh = floor_box
	floor_mesh.position = Vector3(0, -0.25, 0)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.24, 0.25, 0.3)
	floor_mesh.material_override = floor_mat
	floor_body.add_child(floor_mesh)
	var floor_shape := CollisionShape3D.new()
	var floor_col := BoxShape3D.new()
	floor_col.size = Vector3(size, 0.5, size)
	floor_shape.shape = floor_col
	floor_shape.position = Vector3(0, -0.25, 0)
	floor_body.add_child(floor_shape)
	add_child(floor_body)

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.18, 0.19, 0.24)
	for dir in [Vector3(0, 0, -1), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(1, 0, 0)]:
		var wall := StaticBody3D.new()
		wall.collision_layer = 1
		var wm := MeshInstance3D.new()
		var wb := BoxMesh.new()
		var horizontal := absf(dir.z) > 0.5
		wb.size = Vector3(size if horizontal else 0.6, 1.2, 0.6 if horizontal else size)
		wm.mesh = wb
		wm.material_override = wall_mat
		wm.position = Vector3(0, 0.6, 0) + dir * (size * 0.5 + 0.3)
		wall.add_child(wm)
		var ws := CollisionShape3D.new()
		var wcol := BoxShape3D.new()
		wcol.size = wb.size
		ws.shape = wcol
		ws.position = wm.position
		wall.add_child(ws)
		add_child(wall)


func _build_lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, 28, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	add_child(sun)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.09, 0.09, 0.13)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.85)
	env.ambient_light_energy = 0.7
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)


func _build_pillars() -> void:
	for pos in rule.pillar_positions():
		var p = PillarScript.new()
		p.position = pos
		add_child(p)
		pillars.append(p)


func _build_plate() -> void:
	plate = PlateScript.new()
	plate.angle_range_deg = rule.plate_angle_range_deg()
	plate.position = rule.plate_position()
	add_child(plate)


func respawn_pillars() -> void:
	for p in pillars:
		if not p.alive:
			p.respawn()


func alive_pillar_count() -> int:
	var n := 0
	for p in pillars:
		if p.alive:
			n += 1
	return n


func nearest_alive_pillar(from: Vector3):
	var best = null
	var best_d := INF
	for p in pillars:
		if not p.alive:
			continue
		var d := from.distance_to(p.global_position)
		if d < best_d:
			best_d = d
			best = p
	return best


func spawn_debris_to_plate(from_pos: Vector3, count: int) -> void:
	for i in count:
		var d = DebrisScript.new()
		d.set_plate(plate)
		add_child(d)
		d.global_position = from_pos + Vector3(randf_range(-0.15, 0.15), 2.6, randf_range(-0.15, 0.15))
		var slot_z: float = plate.global_position.z + 0.9 - float(i) * 1.2
		var target := Vector3(
			plate.global_position.x + randf_range(-0.15, 0.15),
			plate.global_position.y + 0.5,
			slot_z
		)
		d.launch_to(target, 1.4 + 0.15 * float(i))
