extends RefCounted
# ArenaRule base. Future arenas: subclass and return different layouts/rules.
# The prototype ships exactly one rule (RuleSinglePlate); boss patterns and
# arena rules are intentionally decoupled so 5 bosses / 3 rules can be added
# without touching the loop code.


func arena_size() -> float:
	return 18.0


func player_spawn() -> Vector3:
	return Vector3(0, 0.1, -6.5)


func boss_position() -> Vector3:
	return Vector3(0, 0, 6.4)


func plate_position() -> Vector3:
	return Vector3(0, 0.35, 2.4)


func pillar_positions() -> Array:
	return [
		Vector3(-4.6, 0, 4.6),
		Vector3(4.6, 0, 4.6),
		Vector3(-6.8, 0, -1.6),
		Vector3(6.8, 0, -1.6),
	]


func debris_per_smash() -> int:
	return 2


func plate_angle_range_deg() -> float:
	return 18.0


func weakpoint_hits_to_win() -> int:
	return 3
