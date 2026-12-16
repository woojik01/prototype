extends Node3D
# Bootstrap: builds arena, player, boss, camera, HUD and the tilt controller,
# wires all signals, and provides desktop keyboard mirroring for testing.

const GameStateScript := preload("res://scripts/game/game_state.gd")
const RuleScript := preload("res://scripts/arena/rule_single_plate.gd")
const ArenaScript := preload("res://scripts/arena/arena.gd")
const PlayerScript := preload("res://scripts/player/player.gd")
const BossScript := preload("res://scripts/boss/boss_crusher.gd")
const CameraRigScript := preload("res://scripts/camera_rig.gd")
const HudScript := preload("res://scripts/ui/hud.gd")
const TiltControllerScript := preload("res://scripts/input/tilt_controller.gd")
const AutotestScript := preload("res://tests/autotest.gd")

var game_state
var arena
var player
var boss
var hud
var camera_rig
var tilt_controller
var fast := false
var hint_stage := 0


func _ready() -> void:
	fast = OS.get_cmdline_user_args().has("autotest")
	_setup_desktop_input_map()
	_random_seed()

	game_state = GameStateScript.new()
	add_child(game_state)

	var rule = RuleScript.new()
	arena = ArenaScript.new()
	arena.setup(rule)
	add_child(arena)

	player = PlayerScript.new()
	player.position = rule.player_spawn()
	add_child(player)
	player.game_state = game_state

	boss = BossScript.new()
	boss.position = rule.boss_position()
	add_child(boss)
	boss.setup(game_state, arena, player, rule)
	player.boss = boss
	if fast:
		boss.set_fast()

	camera_rig = CameraRigScript.new()
	camera_rig.setup(player)
	add_child(camera_rig)

	hud = HudScript.new()
	add_child(hud)
	hud.update_player_hp(player.hp, player.max_hp)
	hud.update_boss_hp(boss.hp, boss.max_hp)
	hud.show_menu()

	tilt_controller = TiltControllerScript.new()
	add_child(tilt_controller)
	tilt_controller.setup(arena.plate, player, hud, game_state)

	_wire_signals()

	if fast:
		var at = AutotestScript.new()
		at.main = self
		add_child(at)


func _random_seed() -> void:
	randomize()


func _wire_signals() -> void:
	hud.overlay_action.pressed.connect(func() -> void:
		if game_state.state == game_state.State.MENU:
			game_state.start_battle()
		elif game_state.state == game_state.State.WIN or game_state.state == game_state.State.LOSE:
			game_state.retry())
	hud.dodge_button.button_down.connect(func() -> void: player.try_dodge())
	hud.attack_button.button_down.connect(func() -> void: player.try_attack())

	player.hp_changed.connect(func(hp: int, max_hp: int) -> void:
		hud.update_player_hp(hp, max_hp))
	player.died.connect(func() -> void:
		if game_state.is_battle():
			game_state.lose())
	player.attack_landed.connect(func() -> void:
		hud.flash("약점 타격!", 0.8))

	boss.hp_changed.connect(func(hp: int, max_hp: int) -> void:
		hud.update_boss_hp(hp, max_hp))
	boss.died.connect(func() -> void:
		if game_state.is_battle():
			game_state.win())
	boss.telegraph_started.connect(_on_telegraph_started)
	boss.staggered.connect(func() -> void:
		hud.flash("약점 노출! 다가가서 공격!")
		if hint_stage < 3:
			hint_stage = 3
			hud.set_hint("약점이 열렸습니다! 다가가서 공격 버튼!"))

	arena.plate.debris_count_changed.connect(_on_debris_count_changed)

	game_state.state_changed.connect(_on_state_changed)


func _on_telegraph_started(_id: String) -> void:
	if hint_stage < 1:
		hint_stage = 1
		hud.set_hint("빨간 표시를 피하세요! (회피 버튼)")


func _on_debris_count_changed() -> void:
	if arena.plate.ready_debris_count() > 0 and hint_stage < 2:
		hint_stage = 2
		hud.set_hint("잔해가 경사판에 떨어졌다! 판에 가까이 가 [기울이기]를 누르세요")


func _on_state_changed(new_state: int, _old: int) -> void:
	match new_state:
		game_state.State.MENU:
			hud.show_menu()
		game_state.State.BATTLE:
			hud.hide_overlays()
			hint_stage = 0
			hud.set_hint("보스의 공격 전조(빨간 표시)를 읽고 회피하세요")
		game_state.State.WIN:
			hud.show_win()
		game_state.State.LOSE:
			hud.show_lose()


# --- desktop keyboard mirror (mobile uses touch UI) ------------------------

func _setup_desktop_input_map() -> void:
	_add_key_action("move_left", [KEY_A, KEY_LEFT])
	_add_key_action("move_right", [KEY_D, KEY_RIGHT])
	_add_key_action("move_up", [KEY_W, KEY_UP])
	_add_key_action("move_down", [KEY_S, KEY_DOWN])
	_add_key_action("dodge", [KEY_SPACE])
	_add_key_action("attack", [KEY_J])
	_add_key_action("tilt_hold", [KEY_K])
	_add_key_action("tilt_left", [KEY_Q])
	_add_key_action("tilt_right", [KEY_E])


func _add_key_action(action: String, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


func _process(_delta: float) -> void:
	if player == null or hud == null or tilt_controller == null:
		return
	var v: Vector2 = hud.get_move_vector()
	v += Input.get_vector("move_left", "move_right", "move_up", "move_down")
	player.move_input = v.limit_length(1.0)

	if Input.is_action_just_pressed("dodge"):
		player.try_dodge()
	if Input.is_action_just_pressed("attack"):
		player.try_attack()

	if Input.is_action_just_pressed("tilt_hold"):
		tilt_controller._on_tilt_pressed()
	elif Input.is_action_just_released("tilt_hold"):
		tilt_controller._on_tilt_released()
	if tilt_controller.holding and not tilt_controller.gyro.sensor_ok:
		var axis := 0.0
		if Input.is_action_pressed("tilt_left"):
			axis -= 1.0
		if Input.is_action_pressed("tilt_right"):
			axis += 1.0
		if axis != 0.0:
			hud.fb_axis = axis
