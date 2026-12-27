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
	{"stat": "drive", "stat_label": "경계 드라이브", "resource_id": "exium", "resource_amount": 2, "restore": 1.0, "feedback": "경계 드라이브 제작 · 초고속 항해 가능"},
]
const MAX_TURN_SPEED := PI
const THRUST_ACCEL := 160.0
const SOFT_SPEED_CAP := 460.0
const SOFT_CAP_PULL := 3.0
const BRAKE_ALIGN_COS := 0.94
const BRAKE_STOP_SPEED := 20.0
const FUEL_BURN_RATE := 1.2
const DRIVE_THRUST_ACCEL := 2200.0
const DRIVE_SPEED_CAP := 12000.0
const DRIVE_FUEL_BURN_RATE := 0.35
const DRIVE_CRUISE_SPEED := 900.0
const UNIVERSE_EDGE_DISTANCE := 300000.0
const EARTH_LINK_DELAY_DISTANCE := 1200.0
const EARTH_LINK_ONE_WAY_DISTANCE := 6000.0
const EARTH_LAUNCH_DURATION := 3.2
const EARTH_LAUNCH_DISTANCE := 520.0

const UNIVERSE_SEED := 0
const GALAXY_SYSTEM_COUNT := 16
const GALAXY_MAP_RADIUS := 110.0
const GALAXY_MIN_SYSTEM_DISTANCE := 20.0
const GALAXY_WARP_RANGE := 42.0
const GALAXY_START_DISTANCE_MIN := 70.0
const GALAXY_START_DISTANCE_MAX := 85.0
const GALAXY_SCAN_REVEAL_DISTANCE := 55.0
const GALAXY_NODE_DISTANCE_MID := 45.0
const GALAXY_NODE_DISTANCE_FAR := 90.0
const GALAXY_NODE_MULTIPLIER_MID := 1.25
const GALAXY_NODE_MULTIPLIER_FAR := 1.5
const GALAXY_WARP_FUEL_BASE := 8.0
const GALAXY_WARP_FUEL_PER_DISTANCE := 0.45
const GALAXY_WARP_DURATION := 1.5
const GALAXY_ARRIVAL_CLEARANCE := 250.0
const STORY_MAX_WARP_HOPS := 3
const STORY_BOUNDARY_OFFSET := 18.0
const STORY_ENDING_FADE_DURATION := 1.5
const STORY_ENDING_WHITEOUT_TIME := 1.5
const STORY_ENDING_FIRST_LINE_TIME := 1.8
const STORY_ENDING_LINE_INTERVAL := 0.65
const STORY_ENDING_TITLE_TIME := 4.0
const STORY_ENDING_RESTART_TIME := 5.5
const UNIVERSE_CENTER := Vector2.ZERO
const ORBIT_ZONES := {
	"inner": {"min_radius": 600.0, "max_radius": 950.0, "resource": "iron_ore", "planet_count": 4, "node_count": 9},
	"middle": {"min_radius": 1150.0, "max_radius": 1550.0, "resource": "methane", "planet_count": 5, "node_count": 11},
	"outer": {"min_radius": 1800.0, "max_radius": 2350.0, "resource": "ice", "planet_count": 6, "node_count": 13},
}
const PLANET_NAME_POOLS := {
	"ice": ["니벨", "프리야", "솔베", "하르나", "이셀"],
	"methane": ["가스텔", "메로", "베르단", "올렌", "루미아"],
	"iron_ore": ["페론", "테락", "고르단", "바르카", "두란"],
}
const MIN_PLANET_DISTANCE := 380.0
const PLANET_PLACEMENT_ATTEMPTS := 1600
const STAR_RADIUS := 150.0
const STAR_WARNING_DISTANCE := 260.0
const MOON_MIN_COUNT := 4
const MOON_MAX_COUNT := 6
const MOON_ORBIT_MIN := 180.0
const MOON_ORBIT_MAX := 320.0
const MOON_NODE_COUNT := 5
const COMET_COUNT := 2
const COMET_RADIUS := 42.0
const COMET_NODE_COUNT := 15
const COMET_ANGULAR_SPEED_MIN := 0.008
const COMET_ANGULAR_SPEED_MAX := 0.018
const COMET_OXYGEN_MULTIPLIER := 1.5
const DERELICT_COUNT := 2
const DERELICT_BAND := {"min_radius": 1550.0, "max_radius": 1800.0}
const NEBULA_COUNT := 2
const NEBULA_BAND := {"min_radius": 1550.0, "max_radius": 2100.0}
const NEBULA_RADIUS_MIN := 350.0
const NEBULA_RADIUS_MAX := 500.0
const ASTEROID_BELT := {"min_radius": 980.0, "max_radius": 1120.0}
const ASTEROID_MIN_COUNT := 60
const ASTEROID_MAX_COUNT := 90
const ASTEROID_START_HALF_ANGLE := PI / 12.0
const ASTEROID_START_ACCEPTANCE := 0.25
const DOCKING_RANGE := 150.0
const DOCKING_MAX_SPEED := 70.0
const COLLISION_INVULNERABILITY := 0.65
const ASTEROID_COLLISION_INVULNERABILITY := 1.0
const COLLISION_MIN_SPEED := 35.0
const COLLISION_DAMAGE_SCALE := 0.08
const OBSTACLE_COLLISION_DAMAGE_MAX := 22.0
const ASTEROID_COLLISION_DAMAGE_MAX := 8.0
const ZONE_NOTICE_DURATION := 2.5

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
