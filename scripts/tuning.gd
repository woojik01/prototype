class_name Tuning
extends RefCounted

## M2.5 튜닝 값 모음.
## 회전 속도, 추진력, 착륙 기준, 대기 저항, 상세 맵 스케일 등
## 게임 감각에 관련된 수치는 이 파일에서만 조정한다.

# --- 우주선 조작 ---
const INPUT_DEADZONE := 0.15          # 조이스틱/키 입력 데드존
const MAX_TURN_SPEED := PI            # 기수 회전 상한 (rad/s, = 180 deg/s)
const THRUST_ACCEL := 160.0           # 추진 가속도 (px/s^2)
const SOFT_SPEED_CAP := 460.0         # 최대 속도 소프트 캡 (px/s)
const SOFT_CAP_PULL := 3.0            # 소프트 캡 감쇠 강도
const SPEED_ARROW_MIN := 30.0         # 속도 방향 화살표 표시 최소 속도 (px/s)
const SPEED_ARROW_MISALIGN := 0.26    # 화살표를 강조색으로 보내는 각도 차 (rad)
const BRAKE_ALIGN_COS := 0.94         # 브레이크 추진 시작 정렬 코사인 (약 20도)
const BRAKE_STOP_SPEED := 20.0        # 브레이크 추진 종료 속도 (px/s)
const FUEL_BURN_RATE := 1.2           # 연료 소모 (출력 1.0 기준, /s)

# --- 착륙 판정 (행성 중심 방향 접근 속도, px/s) ---
const SAFE_MAX := 150.0               # 이하: 안전 착륙 (손상 없음)
const ROUGH_MAX := 260.0              # 이하: 거친 착륙
const COLLISION_MAX := 400.0          # 이하: 충돌, 초과: 게임 오버
const ROUGH_DAMAGE_MIN := 4.0
const ROUGH_DAMAGE_MAX := 10.0
const COLLISION_DAMAGE_MIN := 12.0
const COLLISION_DAMAGE_MAX := 28.0
const WARNING_SPEED := 260.0          # 경고 문구를 보여주는 접근 속도

# --- 대기 저항 ---
const ATMOSPHERE_HEIGHT_FACTOR := 1.8 # 대기권 경계 (행성 반지름 배수)
const MAX_DRAG_K := 0.25              # 표면에서의 최대 저항 계수 (1/s)

# --- 중력 ---
const GRAVITY_STRENGTH := 60.0

# --- 상세 행성 맵 ---
const SAMPLE_COUNT := 256             # 행성 둘레(360도) 지형 높이 샘플 수
const DETAIL_SCALE := 6.0             # 축소판 대비 상세 맵 배율
const HEIGHT_AMPLITUDE := 34.0        # 상세 맵 지형 높이 진폭 (px)
const BASE_GROUND_Y := 520.0
const BASE_GRAVITY := 900.0
const LANDING_PAD_HALF := 90.0        # 착륙 지점 평평한 구간 절반 폭
const LANDING_PAD_BLEND := 140.0      # 평평한 구간 -> 자연 지형 블렌드 폭
const DRAW_MARGIN := 800.0            # 맵 가장자리 밖 복제/그리기 여유 (px)

# --- 착륙/이륙 전환 ---
const HANDOFF_ZOOM := 6.0             # 장면 전환 순간 카메라 줌 (크기 연속성)
const SETTLE_DURATION := 1.4          # 착륙 정착(곡선->평지 모프) 시간
const TAKEOFF_DURATION := 1.6         # 이륙(평지->곡선 모프) 시간
const SHIP_TAIL_DROP := 29.0          # 우주선 원점에서 접지점(착륙 장비)까지 거리
