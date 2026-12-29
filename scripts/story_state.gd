extends RefCounted

## R6: 고정 은하·경계 관문 경로를 걷어낸 뒤 남은 서사 상태는 두 가지뿐이다.
##  - 지구 통신 4단계: 거리로만 결정되는 환경 단서(방향을 알려주지 않는다)
##  - 프롤로그 시청 여부: 장면을 다시 재생할지 결정한다

enum EarthLink {
	CONNECTED,
	DELAYED,
	ONE_WAY,
	LOST,
}

var earth_link: int = EarthLink.CONNECTED
var intro_seen := false


func reset_progress() -> void:
	earth_link = EarthLink.CONNECTED
	intro_seen = false


func on_procedural_distance(distance: float) -> void:
	if distance >= Tuning.EARTH_LINK_ONE_WAY_DISTANCE and earth_link != EarthLink.LOST:
		earth_link = EarthLink.ONE_WAY
	elif distance >= Tuning.EARTH_LINK_DELAY_DISTANCE and earth_link == EarthLink.CONNECTED:
		earth_link = EarthLink.DELAYED


func earth_link_text() -> String:
	match earth_link:
		EarthLink.CONNECTED:
			return "연결"
		EarthLink.DELAYED:
			return "지연"
		EarthLink.ONE_WAY:
			return "일방 수신"
		EarthLink.LOST:
			return "단절"
		_:
			return "알 수 없음"
