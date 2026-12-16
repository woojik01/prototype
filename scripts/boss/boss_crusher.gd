extends "res://scripts/boss/boss_base.gd"
# The one boss finished for this prototype: "Slabbreaker".
# Patterns: floor sweep, pillar smash (spawns debris onto the plate),
# debris throw. Telegraphs are floor markers + color flashes + motion so
# they read on a small screen.

const ThrowProjectile := preload("res://scripts/boss/throw_projectile.gd")

var body_pivot: Node3D
var weakpoint_mesh: MeshInstance3D
var weakpoint_mat: StandardMaterial3D
var body_mat: StandardMaterial3D
var sweep_area: Area3D
var sweep_decals: Array = []
var goal_zone: Area3D
var telegraph_target := Vector3.ZERO
var target_locked := false
var telegraph_time_total := 0.0


func _ready() -> void:
	body_mat = StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.62, 0.2, 0.18)

	body_pivot = Node3D.new()
	add_child(body_pivot)

	var body := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.85
	cyl.bottom_radius = 1.15
	cyl.height = 2.8
	cyl.radial_segments = 12
	body.mesh = cyl
	body.material_override = body_mat
	body.position = Vector3(0, 1.4, 0)
	body_pivot.add_child(body)

	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.5
	head_mesh.height = 1.0
	head.mesh = head_mesh
	head.material_override = body_mat
	head.position = Vector3(0, 3.1, 0)
	body_pivot.add_child(head)

	for side in [-1, 1]:
		var arm := MeshInstance3D.new()
		var arm_box := BoxMesh.new()
		arm_box.size = Vector3(0.5, 1.9, 0.5)
		arm.mesh = arm_box
		arm.material_override = body_mat
		arm.position = Vector3(side * 1.35, 1.7, 0)
		body_pivot.add_child(arm)

	weakpoint_mesh = MeshInstance3D.new()
	var wp := SphereMesh.new()
	wp.radius = 0.42
	wp.height = 0.84
	weakpoint_mesh.mesh = wp
	weakpoint_mat = StandardMaterial3D.new()
	weakpoint_mat.albedo_color = Color(0.35, 0.35, 0.35)
	weakpoint_mat.emission_enabled = true
	weakpoint_mat.emission = Color(0.08, 0.08, 0.08)
	weakpoint_mesh.material_override = weakpoint_mat
	weakpoint_mesh.position = Vector3(0, 1.7, -1.05)
	body_pivot.add_child(weakpoint_mesh)

	sweep_area = Area3D.new()
	sweep_area.collision_layer = 0
	sweep_area.collision_mask = 2
	sweep_area.monitoring = false
	var sweep_shape := CollisionShape3D.new()
	var sweep_box := BoxShape3D.new()
	sweep_box.size = Vector3(6.0, 1.5, 2.8)
	sweep_shape.shape = sweep_box
	sweep_shape.position = Vector3(0, 0.75, -2.9)
	sweep_area.add_child(sweep_shape)
	add_child(sweep_area)

	goal_zone = Area3D.new()
	goal_zone.collision_layer = 0
	goal_zone.collision_mask = 8
	var goal_shape := CollisionShape3D.new()
	var goal_box := BoxShape3D.new()
	goal_box.size = Vector3(2.8, 1.6, 2.4)
	goal_shape.shape = goal_box
	goal_shape.position = Vector3(0, 0.5, -2.3)
	goal_zone.add_child(goal_shape)
	goal_zone.body_entered.connect(_on_goal_zone_body_entered)
	add_child(goal_zone)


func _weakpoint_scan(_delta: float) -> void:
	if state == BState.DEAD or state == BState.STAGGERED:
		return
	var front := global_position + Vector3(0, 0.4, -1.6)
	for d in get_tree().get_nodes_in_group("debris"):
		if d.state == d.DState.DEAD or d.state == d.DState.FLYING:
			continue
		var to_d: Vector3 = d.global_position - front
		var flat := Vector2(to_d.x, to_d.z)
		if flat.length() < 1.6 and absf(to_d.y) < 1.2:
			print("DBGS HIT")
			debris_hit_weakpoint(d)
			return


func _weakpoint_world_pos() -> Vector3:
	return weakpoint_mesh.global_position


func _pick_pattern() -> String:
	var options: Array = []
	if arena.plate.ready_debris_count() > 0:
		options = ["throw", "sweep", "sweep"]
	else:
		options = ["smash", "sweep", "smash", "throw"]
	var pick: String = options[randi() % options.size()]
	if pick == last_pattern and options.size() > 1:
		pick = options[(options.find(pick) + 1) % options.size()]
	return pick


func _start_telegraph(id: String) -> void:
	target_locked = false
	telegraph_time_total = dur(TELEGRAPH_TIME)
	match id:
		"sweep":
			_telegraph_sweep()
		"smash":
			_telegraph_smash()
		"throw":
			_telegraph_throw()


func _telegraph_tick(delta: float) -> void:
	if current_pattern == "throw" and not target_locked:
		var elapsed := dur(TELEGRAPH_TIME) - state_t
		if elapsed >= telegraph_time_total * 0.55:
			target_locked = true
			telegraph_target = player.global_position
			_spawn_decal(telegraph_target, Color(1.0, 0.25, 0.1, 0.5), 1.8)
		else:
			telegraph_target = player.global_position


func _telegraph_sweep() -> void:
	for i in 3:
		var angle := deg_to_rad(-40.0 + 40.0 * float(i))
		var decal := _spawn_sweep_strip(angle, Color(1.0, 0.15, 0.1, 0.0))
		sweep_decals.append(decal)
		var tw := create_tween()
		tw.tween_property(decal.material_override, "albedo_color:a", 0.55, dur(TELEGRAPH_TIME) * 0.8)
	_tw_boss_lean(Vector3(-12, 0, 0), dur(TELEGRAPH_TIME) * 0.8)


func _telegraph_smash() -> void:
	var pillar = arena.nearest_alive_pillar(global_position)
	if pillar:
		pillar.flash_telegraph(dur(TELEGRAPH_TIME))
	_tw_boss_lean(Vector3(0, 0, 25), dur(TELEGRAPH_TIME) * 0.8)


func _telegraph_throw() -> void:
	_tw_boss_lean(Vector3(0, 0, -18), dur(TELEGRAPH_TIME) * 0.8)


func _execute_pattern() -> void:
	match current_pattern:
		"sweep":
			_execute_sweep()
		"smash":
			_execute_smash()
		"throw":
			_execute_throw()
	state_t = dur(0.3)


func _execute_sweep() -> void:
	sweep_area.monitoring = true
	_tw_boss_spin()
	var tw := create_tween()
	for decal in sweep_decals:
		tw.parallel().tween_property(decal.material_override, "albedo_color:a", 0.95, 0.08)
	tw.tween_interval(dur(0.3))
	tw.tween_callback(func() -> void:
		sweep_area.monitoring = false
		for d in sweep_decals:
			d.queue_free()
		sweep_decals.clear())


func _execute_tick(_delta: float) -> void:
	if current_pattern == "sweep" and sweep_area.monitoring:
		if sweep_area.overlaps_body(player):
			player.take_damage()


func _execute_smash() -> void:
	var pillar = arena.nearest_alive_pillar(global_position)
	if pillar == null:
		arena.respawn_pillars()
		pillar = arena.nearest_alive_pillar(global_position)
		if pillar == null:
			return
	var pillar_pos: Vector3 = pillar.global_position
	pillar.explode()
	arena.spawn_debris_to_plate(pillar_pos, rule.debris_per_smash())
	_tw_boss_slam(pillar_pos)


func _execute_throw() -> void:
	var proj = ThrowProjectile.new()
	proj.player = player
	add_child(proj)
	proj.global_position = global_position + Vector3(0, 2.6, 0)
	proj.toss_to(telegraph_target, 0.7)
	_tw_boss_lean(Vector3(0, 0, 0), 0.2)


func _spawn_sweep_strip(angle: float, color: Color) -> MeshInstance3D:
	var decal := MeshInstance3D.new()
	var strip := BoxMesh.new()
	strip.size = Vector3(1.8, 0.04, 5.4)
	decal.mesh = strip
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	decal.material_override = mat
	add_child(decal)
	decal.position = Vector3(0, 0.03, -4.2)
	decal.rotation_degrees.y = rad_to_deg(angle)
	return decal


func _spawn_decal(at: Vector3, color: Color, radius: float) -> MeshInstance3D:
	var decal := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.03
	disc.radial_segments = 16
	decal.mesh = disc
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	decal.material_override = mat
	add_child(decal)
	decal.global_position = Vector3(at.x, 0.03, at.z)
	var tw := create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.9, 0.2)
	tw.tween_interval(dur(TELEGRAPH_TIME) * 0.6)
	tw.tween_callback(decal.queue_free)
	return decal


func _on_goal_zone_body_entered(body: Node) -> void:
	if body.is_in_group("debris"):
		debris_hit_weakpoint(body)


func _on_staggered() -> void:
	weakpoint_mat.albedo_color = Color(0.2, 1.0, 0.3)
	weakpoint_mat.emission = Color(0.1, 0.9, 0.2)
	weakpoint_mat.emission_energy_multiplier = 1.4
	body_pivot.scale = Vector3(1.06, 0.94, 1.06)


func _staggered_tick(delta: float) -> void:
	weakpoint_mat.emission_energy_multiplier = 1.0 + 0.6 * sin(state_t * 10.0)


func _on_weakpoint_closed() -> void:
	weakpoint_mat.albedo_color = Color(0.35, 0.35, 0.35)
	weakpoint_mat.emission = Color(0.08, 0.08, 0.08)
	weakpoint_mat.emission_energy_multiplier = 0.0
	body_pivot.scale = Vector3.ONE


func _on_took_hit() -> void:
	weakpoint_mat.emission = Color(1.0, 1.0, 0.4)
	weakpoint_mat.emission_energy_multiplier = 2.5
	var tw := create_tween()
	tw.tween_property(body_pivot, "scale", Vector3(1.1, 0.88, 1.1), 0.08)
	tw.tween_property(body_pivot, "scale", Vector3(1.06, 0.94, 1.06), 0.15)


func _die() -> void:
	var tw := create_tween()
	tw.tween_property(body_pivot, "rotation_degrees:x", -80.0, 0.9).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(body_pivot, "position:y", -0.6, 0.9)
	tw.tween_property(body_mat, "albedo_color", Color(0.3, 0.3, 0.3), 0.6)


func _tw_boss_lean(rot: Vector3, t: float) -> void:
	var tw := create_tween()
	tw.tween_property(body_pivot, "rotation_degrees", rot, t)


func _tw_boss_spin() -> void:
	var tw := create_tween()
	tw.tween_property(body_pivot, "rotation_degrees:y", -30.0, 0.12)
	tw.tween_property(body_pivot, "rotation_degrees:y", 30.0, 0.16)
	tw.tween_property(body_pivot, "rotation_degrees:y", 0.0, 0.16)


func _tw_boss_slam(pillar_pos: Vector3) -> void:
	var tw := create_tween()
	tw.tween_property(body_pivot, "position:y", 0.6, 0.12)
	tw.tween_property(body_pivot, "position:y", 0.0, 0.14)
	tw.parallel().tween_property(body_pivot, "rotation_degrees", Vector3(15, 0, 0), 0.14)
	tw.tween_property(body_pivot, "rotation_degrees", Vector3.ZERO, 0.3)
