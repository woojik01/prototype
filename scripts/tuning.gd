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
	{"stat": "drive", "stat_label": "경계 드라이브", "resource_id": "exium", "resource_amount": 2, "restore": 1.0, "feedback": "경계 드라이브 제작 완료 · Q 키(모바일: 드라이브 버튼)로 켜기"},
]
# 개방형 루프: 어떤 레시피도 다른 레시피의 선행 조건이 아니다.
const DRIVE_RECIPE_INDEX := 3
const MAX_TURN_SPEED := PI
const THRUST_ACCEL := 160.0
const SOFT_SPEED_CAP := 460.0
const SOFT_CAP_PULL := 3.0
const BRAKE_ALIGN_COS := 0.94
const BRAKE_STOP_SPEED := 20.0
const FUEL_BURN_RATE := 1.2
const DRIVE_THRUST_ACCEL := 1400.0
# M8: 300,000을 "25초 직선 가속"이 아니라 약 60초 이상의 조향·통과 구간으로 만들기 위해
# 최고 속도를 4,500으로 낮췄다(기본 460의 약 9.8배). 거리를 늘려 시간을 채우지 않는다.
const DRIVE_SPEED_CAP := 4500.0
const DRIVE_FUEL_BURN_RATE := 0.35
const DRIVE_CRUISE_SPEED := 900.0
const UNIVERSE_EDGE_DISTANCE := 300000.0

# --- R2 환경 단서 ---------------------------------------------------------
# 별 밀도·존 경계. 지구로부터의 거리만으로 결정된다(cosmic_field.gd).
const STAR_DENSITY_HOME := 12000.0
const STAR_DENSITY_OUTER := 60000.0
const STAR_DENSITY_FRINGE := 150000.0
const STAR_DENSITY_ABYSS := 300000.0
const STAR_DENSITY_EDGE_FLOOR := 0.05
# 경계 지역 중력 이상: 16,000px 격자의 매듭 하나가 반경 9,000px를 최대 55px/s²로 당긴다.
const GRAVITY_ANOMALY_CELL := 16000.0
const GRAVITY_ANOMALY_RADIUS := 9000.0
const GRAVITY_ANOMALY_MAX := 55.0
# 경계 지역 조향 관성 이상: 최대 회전 속도에 곱하는 계수의 하한.
const TURN_ANOMALY_FLOOR := 0.82
# 계기 잡음이 0에서 시작하는 거리. 우주 끝에서 1에 가까워진다.
const NAV_NOISE_HOME := 12000.0

# 경계 관문은 목표가 아니라 항해 중 만나는 현상이다. 통과는 보상, 이탈은 가벼운 손실이다.
# M8.2: 첫 관문을 24,000→8,000으로 당겨 "관문을 통과하라"는 안내 직후에도
# 관문이 보이지 않는 구간을 줄였다. 항로 유도 화살표·거리 표시와 함께 사용한다.
const NAV_GATE_FIRST_DISTANCE := 8000.0
const NAV_GATE_SPACING := 16500.0
const NAV_GATE_CAPTURE_RADIUS := 620.0
const NAV_GATE_OFFSET_MIN := 420.0
const NAV_GATE_OFFSET_MAX := 980.0
const NAV_GATE_LOOKAHEAD := 70000.0
const NAV_GATE_VISUAL_RADIUS := 620.0
const NAV_GATE_CLEAR_FUEL := 4.0
const NAV_GATE_MISS_SLOW := 0.7
const NAV_GATE_MISS_FUEL := 3.0
const NAV_GATE_FAIRNESS_MARGIN := 0.6
const HIGH_SPEED_SURFACE_DAMAGE := 30.0
const HIGH_SPEED_SURFACE_SLOW := 0.35

# --- M8.1 조작 신뢰성·카메라·온보딩 ---------------------------------------
# 경계 드라이브 실시간 토글. 제작(drive_ready)과 가동(drive_active)은 분리된다.
const DRIVE_TOGGLE_COOLDOWN := 0.25
# 고속에서 OFF로 전환할 때 적용하는 완만한 감속률. 기존 SOFT_CAP_PULL(3.0)은
# 4,500→460을 1.5초 만에 끝내 불공정한 충돌을 만들 수 있어, 전환 구간에만
# 이 값을 사용해 약 4~5초에 걸쳐 자연스럽게 일반 속도 범위로 돌아오게 한다.
const DRIVE_OFF_CAP_PULL := 0.9
const DRIVE_OFF_CAP_PULL_EXIT := 1.05  # 캡의 이 배수 아래로 내려오면 기본 감쇠로 복귀

# 속도 비례 자동 카메라 줌. Godot Camera2D는 zoom이 작을수록 멀리 보인다.
const CAMERA_ZOOM_CLOSE := 1.0
const CAMERA_ZOOM_FAR := 0.52
const CAMERA_ZOOM_SPEED_START := 300.0
const CAMERA_ZOOM_SPEED_END := 4200.0
const CAMERA_ZOOM_SMOOTH := 2.2
# 카메라 추적. smoothing lag이 화면 밖으로 우주선을 밀어내지 않도록
# 강한 추적 + 전방 look-ahead + 화면 안전 영역 하드 클램프를 함께 사용한다.
const CAMERA_FOLLOW_STIFFNESS := 9.0
const CAMERA_LOOKAHEAD_TIME := 0.35
const CAMERA_LOOKAHEAD_MAX := 260.0
const CAMERA_SAFE_SCREEN_FRACTION := 0.62

# 충돌 끼임 방지. 접촉 응답 후 스킨 만큼 바깥에 놓아 "떠나는 중" 판정이
# 다음 프레임의 swept 접촉으로 다시 걸리지 않게 한다.
const COLLISION_SKIN := 1.5
const COLLISION_RESTITUTION := 0.35
const COLLISION_MIN_ESCAPE_SPEED := 30.0
const STAR_COLLISION_SKIN := 2.0
const STAR_CONTACT_DAMP := 0.92
# 고속 표면 접촉 판정 속도. 드라이브 ON/OFF와 무관하게 이 속도 이상이면
# 착륙 장면 대신 손상·급감속으로 처리한다(고속 OFF 전환 중 즉사 방지).
const HIGH_SPEED_IMPACT_SPEED := 900.0
# 충돌 후 갇힘 의심 계측(로컬 opt-in 계측에서만 기록).
const TRAP_SUSPECT_SPEED := 8.0
const TRAP_SUSPECT_TIME := 2.5
const TRAP_SUSPECT_RANGE := 10.0

# M8 생존 경제: 기본 모드에서는 위기 자원을 자동 생성하지 않는다.
const ASSISTED_MODE_DEFAULT := false
const ASSISTED_FLAG := "--m8-assisted"
const TELEMETRY_FLAG := "--m8-telemetry"
const OXYGEN_RESCUE_FUEL_COST := 8.0
const OXYGEN_RESCUE_HULL_COST := 10.0
const OXYGEN_RESCUE_ESCALATION := 1.0
const OXYGEN_RESCUE_KEEP_RATIO := 0.5
# 연료가 0이어도 완전히 멈춰 진행이 막히지 않도록 남기는 잔여 추력 비율.
const EMPTY_TANK_THRUST_RATIO := 0.12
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
const DOCKING_RANGE := 70.0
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
