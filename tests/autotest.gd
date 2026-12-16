extends Node
# Headless autotest. Run with:
#   godot --headless --path . ++ autotest
# Exercises the full core loop plus the gyro math, then a lose+retry pass.

const GyroReader := preload("res://scripts/input/gyro_reader.gd")

static var phase := 1
static var failures := 0

var main


func _ready() -> void:
	Engine.time_scale = 3.0
	if phase == 1:
		_phase1()
	else:
		_phase2()


func _check(cond: bool, label: String) -> void:
	if cond:
		print("AUTOTEST PASS: " + label)
	else:
		failures += 1
		printerr("AUTOTEST FAIL: " + label)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _wait_until(pred: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if pred.call():
			return true
		await get_tree().process_frame
		t += get_process_delta_time()
	return pred.call()


func _force_smash(boss) -> void:
	boss.current_pattern = "smash"
	boss.state = boss.BState.TELEGRAPH
	boss.state_t = boss.dur(0.3)


func _phase1() -> void:
	await _wait(0.5)
	_check(main.arena != null and main.player != null and main.boss != null
		and main.hud != null and main.arena.plate != null, "scene built")

	_gyro_math_checks()

	main.game_state.start_battle()
	await _wait(0.1)
	var boss = main.boss
	boss.hold_idle = true
	await _wait(0.3)
	_check(main.game_state.is_battle(), "battle starts")

	_force_smash(boss)
	var got_debris: bool = await _wait_until(func() -> bool:
		return main.arena.plate.ready_debris_count() >= 1, 20.0)
	_check(got_debris, "pillar smash drops debris into plate groove")
	await _wait(0.3)
	_check(main.arena.plate.arrow_root.visible, "prediction arrow shows when debris ready")

	main.player.global_position = main.arena.plate.global_position + Vector3(0, 0.1, -2.8)
	await _wait(0.4)
	_check(main.hud.tilt_button.visible, "tilt button appears only near plate with debris")

	main.player.global_position = Vector3(0, 0.1, -6.5)
	await _wait(0.4)
	_check(not main.hud.tilt_button.visible, "tilt button hidden when away")

	var hits := 0
	for round_i in 3:
		await _wait_until(func() -> bool:
			return boss.state == boss.BState.IDLE_WAIT, 10.0)
		main.player.global_position = main.arena.plate.global_position + Vector3(0, 0.1, -2.8)
		boss.hold_idle = true
		main.arena.plate.set_target_angle(0.0)
		_force_smash(boss)
		var supplied: bool = await _wait_until(func() -> bool:
			return main.arena.plate.ready_debris_count() >= 1, 20.0)
		if not supplied:
			printerr("AUTOTEST BREAK: no debris supplied in round %d" % round_i)
			failures += 1
			break
		main.arena.plate.set_target_angle(15.0)
		var stag: bool = await _wait_until(func() -> bool:
			return boss.state == boss.BState.STAGGERED, 15.0)
		if not stag:
			printerr("AUTOTEST BREAK: no stagger in round %d" % round_i)
			failures += 1
			break
		if round_i == 0:
			_check(boss.weakpoint_open, "weak point opens after debris hit")
		boss.state_t = 999.0
		main.player.global_position = boss.global_position + Vector3(0, 0.1, -2.0)
		await _wait(0.1)
		for retry in 10:
			if main.player.try_attack():
				hits += 1
				break
			await _wait(0.05)
		boss.state_t = minf(boss.state_t, boss.dur(0.2))
	_check(hits == 3, "player lands 3 weak point hits (got %d)" % hits)
	var won: bool = await _wait_until(func() -> bool:
		return main.game_state.state == main.game_state.State.WIN, 8.0)
	_check(won, "victory state after 3 weak point hits")

	phase = 2
	main.game_state.retry()
	if failures == 0:
		print("AUTOTEST PHASE1 ALL PASS")
	set_process(false)


func _phase2() -> void:
	await _wait(0.5)
	var started: bool = await _wait_until(func() -> bool:
		return main.game_state.is_battle(), 10.0)
	_check(started, "retry auto-starts battle")
	_check(not main.hud.tilt_button.visible, "tilt button hidden with no debris")

	var player = main.player
	for i in 3:
		player.invuln_t = 0.0
		player.take_damage()
		await _wait(0.2)
	var lost: bool = await _wait_until(func() -> bool:
		return main.game_state.state == main.game_state.State.LOSE, 5.0)
	_check(lost, "defeat state when player hp reaches 0")

	if failures == 0:
		print("AUTOTEST ALL PASS")
		get_tree().quit(0)
	else:
		printerr("AUTOTEST FAILED: %d failures" % failures)
		get_tree().quit(1)


func _gyro_math_checks() -> void:
	var upright := GyroReader.sensor_roll_from_gravity(Vector3(0, -9.8, 0), DisplayServer.SCREEN_PORTRAIT)
	_check(absf(upright) < 0.01, "gyro: upright portrait reads 0 deg")
	var tilted_right := 9.8 * Vector3(sin(deg_to_rad(30)), -cos(deg_to_rad(30)), 0)
	var roll30 := GyroReader.sensor_roll_from_gravity(tilted_right, DisplayServer.SCREEN_PORTRAIT)
	_check(absf(roll30 - 30.0) < 0.5, "gyro: 30 deg right tilt reads ~30 deg")
	var landscape_roll := GyroReader.sensor_roll_from_gravity(
		9.8 * Vector3(-cos(deg_to_rad(20)), -sin(deg_to_rad(20)), 0),
		DisplayServer.SCREEN_LANDSCAPE)
	_check(absf(landscape_roll - 20.0) < 0.5, "gyro: landscape mapping reads roll")
	var no_sensor := GyroReader.sensor_roll_from_gravity(Vector3.ZERO, DisplayServer.SCREEN_PORTRAIT)
	_check(is_nan(no_sensor), "gyro: zero vector reported as unavailable")
	_check(GyroReader.apply_deadzone_clamp(1.0) == 0.0, "gyro: deadzone suppresses small roll")
	_check(absf(GyroReader.apply_deadzone_clamp(5.0) - 3.0) < 0.01, "gyro: deadzone shifts beyond threshold")
	_check(GyroReader.apply_deadzone_clamp(-30.0) == -15.0, "gyro: clamp limits max angle")
	_check(GyroReader.apply_deadzone_clamp(120.0) == 15.0, "gyro: clamp limits max angle positive")
