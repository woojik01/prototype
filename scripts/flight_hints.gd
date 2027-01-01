class_name FlightHints
extends RefCounted

## R12 첫 플레이 안내.
##
## 원칙: 목표를 지시하지 않는다. "지금 조작 가능한 것"만 한 줄로 알려주고, 한 번 본 안내는
## 다시 나오지 않는다. 화면을 가리지 않으며 게임을 멈추지 않는다. 설정에서 끌 수 있다.

const FLIGHT_CONTROLS := "flight_controls"
const BRAKE := "brake"
const NAV_CYCLE := "nav_cycle"
const LANDING_CONTROLS := "landing_controls"
const MINING := "mining"
const CRAFTING := "crafting"

## 저장 순서를 고정해 같은 진행이면 같은 목록이 남는다.
const ORDER := [
	FLIGHT_CONTROLS,
	BRAKE,
	NAV_CYCLE,
	LANDING_CONTROLS,
	MINING,
	CRAFTING,
]

## 숫자는 넣지 않는다. 등급에 따라 달라지는 값(채굴 시간 등)은 계기와 프롬프트가 보여준다.
const TEXTS := {
	FLIGHT_CONTROLS: "WASD·조이스틱 추진 · Space 브레이크",
	BRAKE: "접근이 빠릅니다 · Space 브레이크",
	NAV_CYCLE: "T · 안내 대상을 바꿉니다",
	LANDING_CONTROLS: "A/D · Shift 대시 · Space 점프 · E 이륙",
	MINING: "F · 누르고 있는 동안 채굴",
	CRAFTING: "C · 제작 패널 (우주선 곁에서)",
}

var _seen: Dictionary = {}


func reset() -> void:
	_seen.clear()


func has_seen(hint_id: String) -> bool:
	return _seen.has(hint_id)


func seen_count() -> int:
	return _seen.size()


static func text_for(hint_id: String) -> String:
	return String(TEXTS.get(hint_id, ""))


## 아직 보지 않은 안내면 문구를 돌려주고 본 것으로 표시한다. 이미 봤거나 모르는 id면 "".
func request(hint_id: String) -> String:
	if _seen.has(hint_id) or not TEXTS.has(hint_id):
		return ""
	_seen[hint_id] = true
	return text_for(hint_id)


## 저장용 목록. ORDER 순서를 지켜 결정론적으로 만든다.
func to_list() -> Array:
	var out: Array = []
	for hint_id in ORDER:
		if _seen.has(hint_id):
			out.append(String(hint_id))
	return out


func from_list(values: Array) -> void:
	reset()
	for value in values:
		var hint_id := String(value)
		if TEXTS.has(hint_id):
			_seen[hint_id] = true
