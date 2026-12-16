extends CharacterBody3D
# Player: stick movement, dodge with i-frames, close-range attack that only
# matters against the boss's open weak point.

signal hp_changed(hp: int, max_hp: int)
signal died
signal attack_landed

const SPEED := 5.0
const DODGE_SPEED := 13.0
const DODGE_TIME := 0.22
const DODGE_IFRAMES := 0.45
const DODGE_COOLDOWN := 0.9
const ATTACK_COOLDOWN := 0.45
const ATTACK_RANGE := 2.3

var game_state = null
var boss = null
var move_input := Vector2.ZERO

var max_hp := 3
var hp := 3
var dodge_t := 0.0
var dodge_cd := 0.0
var attack_cd := 0.0
var invuln_t := 0.0
var dodge_dir := Vector3.ZERO

var body_pivot: Node3D
var body_mat: StandardMaterial3D
var fist: MeshInstance3D


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4

	body_pivot = Node3D.new()
	add_child(body_pivot)

	body_mat = StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.25, 0.55, 0.95)

	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.32
	cap.height = 1.3
	body.mesh = cap
	body.material_override = body_mat
	body.position = Vector3(0, 0.75, 0)
	body_pivot.add_child(body)

	var visor := MeshInstance3D.new()
	var visor_box := BoxMesh.new()
	visor_box.size = Vector3(0.34, 0.12, 0.2)
	visor.mesh = visor_box
	var visor_mat := StandardMaterial3D.new()
	visor_mat.albedo_color = Color(0.9, 0.95, 1.0)
	visor_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	visor.material_override = visor_mat
	visor.position = Vector3(0, 1.05, 0.28)
	body_pivot.add_child(visor)

	fist = MeshInstance3D.new()
	var fist_mesh := SphereMesh.new()
	fist_mesh.radius = 0.22
	fist_mesh.height = 0.44
	fist.mesh = fist_mesh
	var fist_mat := StandardMaterial3D.new()
	fist_mat.albedo_color = Color(1.0, 0.85, 0.3)
	fist.material_override = fist_mat
	fist.position = Vector3(0.4, 0.9, 0.35)
	fist.visible = false
	body_pivot.add_child(fist)

	var shape := CollisionShape3D.new()
	var col := CapsuleShape3D.new()
	col.radius = 0.32
	col.height = 1.3
	shape.shape = col
	shape.position = Vector3(0, 0.75, 0)
	add_child(shape)


func setup(p_game_state, p_boss) -> void:
	game_state = p_game_state
	boss = p_boss


func _physics_process(delta: float) -> void:
	if game_state and not game_state.is_battle():
		velocity = Vector3.ZERO
		return

	dodge_cd = maxf(dodge_cd - delta, 0.0)
	attack_cd = maxf(attack_cd - delta, 0.0)
	invuln_t = maxf(invuln_t - delta, 0.0)

	if dodge_t > 0.0:
		dodge_t -= delta
		velocity = dodge_dir * DODGE_SPEED
		move_and_slide()
		return

	var dir := Vector3(move_input.x, 0, move_input.y)
	if dir.length() > 1.0:
		dir = dir.normalized()
	velocity = dir * SPEED
	move_and_slide()

	if dir.length() > 0.1:
		var target_yaw := atan2(dir.x, dir.z)
		body_pivot.rotation.y = lerp_angle(body_pivot.rotation.y, target_yaw, 1.0 - exp(-14.0 * delta))

	body_mat.albedo_color.a = 1.0 if invuln_t <= 0.0 else 0.45
	body_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if invuln_t > 0.0 else BaseMaterial3D.TRANSPARENCY_DISABLED


func try_dodge() -> bool:
	if not game_state.is_battle() or dodge_cd > 0.0 or dodge_t > 0.0:
		return false
	var dir := Vector3(move_input.x, 0, move_input.y)
	if dir.length() < 0.1:
		dir = Vector3(0, 0, 1)
	dodge_dir = dir.normalized()
	dodge_t = DODGE_TIME
	dodge_cd = DODGE_COOLDOWN
	invuln_t = DODGE_IFRAMES
	return true


func try_attack() -> bool:
	if not game_state.is_battle() or attack_cd > 0.0:
		return false
	attack_cd = ATTACK_COOLDOWN
	_show_swing()
	if boss != null and boss.take_player_hit(global_position):
		attack_landed.emit()
		return true
	return false


func _show_swing() -> void:
	fist.visible = true
	var tw := create_tween()
	tw.tween_property(fist, "position:z", 1.0, 0.1).from(0.35)
	tw.tween_property(fist, "position:z", 0.35, 0.12)
	tw.tween_callback(func() -> void: fist.visible = false)


func take_damage() -> void:
	if invuln_t > 0.0 or dodge_t > 0.0:
		return
	invuln_t = 0.8
	hp -= 1
	hp_changed.emit(hp, max_hp)
	if hp <= 0:
		died.emit()
