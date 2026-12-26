class_name Tuning
extends RefCounted

const INPUT_DEADZONE := 0.15
const SHIP_INTERACT_RANGE := 110.0
const OXYGEN_MAX := 100.0
const OXYGEN_START := 100.0
const OXYGEN_DRAIN_RATE := 0.6
const OXYGEN_LOW_THRESHOLD := 30.0
const OXYGEN_EMERGENCY := 25.0
const CRAFTING_RECIPES := [
	{"stat": "oxygen", "stat_label": "산소", "resource_id": "ice", "resource_amount": 1, "restore": 40.0, "feedback": "산소 +40"},
	{"stat": "fuel", "stat_label": "연료", "resource_id": "methane", "resource_amount": 1, "restore": 15.0, "feedback": "연료 +15"},
	{"stat": "hull", "stat_label": "선체", "resource_id": "iron_ore", "resource_amount": 1, "restore": 12.0, "feedback": "선체 +12"},
]
const MAX_TURN_SPEED := PI
const THRUST_ACCEL := 160.0
const SOFT_SPEED_CAP := 460.0
const SOFT_CAP_PULL := 3.0
const BRAKE_ALIGN_COS := 0.94
const BRAKE_STOP_SPEED := 20.0
const FUEL_BURN_RATE := 1.2

const SAFE_MAX := 150.0
const ROUGH_MAX := 260.0
const COLLISION_MAX := 400.0
const ROUGH_DAMAGE_MIN := 4.0
const ROUGH_DAMAGE_MAX := 10.0
const COLLISION_DAMAGE_MIN := 12.0
const COLLISION_DAMAGE_MAX := 28.0
const WARNING_SPEED := 260.0

const ATMOSPHERE_HEIGHT_FACTOR := 1.8
const MAX_DRAG_K := 0.25

const GRAVITY_STRENGTH := 60.0
const BASE_GRAVITY := 900.0

const SAMPLE_COUNT := 256
const PLANET_SURFACE_RADIUS := 2000.0
const HEIGHT_AMPLITUDE := 55.0
const MAX_HEIGHT_SAMPLE_DELTA := 0.035
const WALK_SPEED := 150.0
const JUMP_SPEED := 340.0
const ASTRO_TANGENT_OFFSET := 60.0

const TRANSITION_DURATION := 1.8
const TAKEOFF_DURATION := 1.8
const LANDING_BOUNCE_DURATION := 0.2
const HANDOFF_ZOOM := 1.0
const CONTACT_SCREEN_Y := 0.68
const SHIP_TAIL_DROP := 29.0
const TAKEOFF_SHIP_OFFSET := 60.0
