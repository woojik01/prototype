class_name CameraRig
extends RefCounted

## M8.1 우주 항해 카메라 순수 로직.
##
## Camera2D 노드 없이도 헤드리스 테스트에서 검증할 수 있도록 계산만 담당한다.
## - 속도가 높을수록 zoom 값이 작아진다(멀리 보인다).
## - 전방 look-ahead는 속도 방향으로만 주고, 화면 안전 영역 클램프로
##   우주선이 어떤 경우에도 화면 밖으로 밀려나지 않게 한다.


## 속도에 대한 목표 zoom. 단조 비증가(속도↑ → zoom↓)이다.
static func zoom_for_speed(speed: float) -> float:
	var span := maxf(Tuning.CAMERA_ZOOM_SPEED_END - Tuning.CAMERA_ZOOM_SPEED_START, 0.001)
	var t := clampf((speed - Tuning.CAMERA_ZOOM_SPEED_START) / span, 0.0, 1.0)
	return lerpf(Tuning.CAMERA_ZOOM_CLOSE, Tuning.CAMERA_ZOOM_FAR, t)


## 급격한 확대·축소를 막는 지수 스무딩.
static func smooth_zoom(current: float, target: float, delta: float) -> float:
	return lerpf(current, target, 1.0 - exp(-Tuning.CAMERA_ZOOM_SMOOTH * maxf(delta, 0.0)))


## 속도 방향 전방 look-ahead offset. 상한이 있어 저속에서도 과도하게 앞서지 않는다.
static func lookahead_offset(velocity: Vector2) -> Vector2:
	var speed := velocity.length()
	if speed < 0.001:
		return Vector2.ZERO
	var distance := minf(speed * Tuning.CAMERA_LOOKAHEAD_TIME, Tuning.CAMERA_LOOKAHEAD_MAX)
	return velocity.normalized() * distance


## 카메라가 따라갈 목표 월드 좌표(우주선 실제 좌표 + look-ahead).
static func follow_target(ship_position: Vector2, velocity: Vector2) -> Vector2:
	return ship_position + lookahead_offset(velocity)


## 우주선이 화면 안전 영역 안에 항상 들어오도록 카메라 위치를 클램프한다.
## 청크 리빌드·장면 전환·고속 이동 중에도 이 클램프가 마지막 보루가 된다.
static func clamp_to_safe_area(camera_position: Vector2, ship_position: Vector2, zoom: float, viewport_size: Vector2) -> Vector2:
	var safe_zoom := maxf(absf(zoom), 0.01)
	var half := viewport_size * 0.5 * Tuning.CAMERA_SAFE_SCREEN_FRACTION
	var max_offset := Vector2(half.x / safe_zoom, half.y / safe_zoom)
	var offset := camera_position - ship_position
	var clamped := Vector2(
		clampf(offset.x, -max_offset.x, max_offset.x),
		clampf(offset.y, -max_offset.y, max_offset.y)
	)
	return ship_position + clamped


## 우주선이 화면 안전 영역 안에 있는지 여부(테스트·계측용).
static func ship_inside_safe_area(camera_position: Vector2, ship_position: Vector2, zoom: float, viewport_size: Vector2) -> bool:
	var safe_zoom := maxf(absf(zoom), 0.01)
	var half := viewport_size * 0.5 * Tuning.CAMERA_SAFE_SCREEN_FRACTION
	var offset := (ship_position - camera_position) * safe_zoom
	return absf(offset.x) <= half.x + 0.01 and absf(offset.y) <= half.y + 0.01
