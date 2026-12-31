class_name DamageReport
extends RefCounted

## R12 피해 피드백.
##
## 피해는 원인·량·선체 변화·회피 방법을 함께 보여준다. 플레이어가 이해하지 못한
## 피해를 받지 않게 하는 것이 목적이며, 생존 압박을 늘리는 것이 아니다.
## 원인 문자열은 피해를 만든 코드가 넘긴다(space_scene·game_state).

const ASTEROID := "asteroid"
const OBSTACLE := "obstacle"
const LANDING_ROUGH := "landing_rough"
const LANDING_COLLISION := "landing_collision"
const LANDING_FIRST := "landing_first"
const HIGH_SPEED_SURFACE := "high_speed_surface"
const OXYGEN_RESCUE := "oxygen_rescue"

const CAUSES := {
	ASTEROID: {
		"title": "소행성 충돌",
		"advice": "부딪히기 전에 브레이크(Space)로 속도를 줄이면 충격이 작아집니다",
		"avoidable": true,
	},
	OBSTACLE: {
		"title": "장애물 충돌",
		"advice": "잔해·운석은 접근 속도가 빠를수록 손상이 커집니다",
		"avoidable": true,
	},
	LANDING_ROUGH: {
		"title": "거친 착륙",
		"advice": "착륙 접근 속도 150 이하에서 접지하면 손상이 없습니다",
		"avoidable": true,
	},
	LANDING_COLLISION: {
		"title": "착륙 충돌",
		"advice": "대기 저항이 줄여 주지만, 150 이하까지 감속한 뒤 접지하세요",
		"avoidable": true,
	},
	LANDING_FIRST: {
		"title": "첫 착륙 보정",
		"advice": "두 번째 착륙부터는 접근 속도가 그대로 손상이 됩니다",
		"avoidable": false,
	},
	HIGH_SPEED_SURFACE: {
		"title": "표면 충돌",
		"advice": "드라이브 고속 항해 중에는 표면에 닿지 않게 항로를 잡으세요",
		"avoidable": true,
	},
	OXYGEN_RESCUE: {
		"title": "구조 비용",
		"advice": "산소는 표면을 걷는 동안만 줄어듭니다. 우주선에서 보충할 수 있습니다",
		"avoidable": true,
	},
}


static func title(cause_id: String) -> String:
	return String(CAUSES.get(cause_id, {}).get("title", "선체 손상"))


static func advice(cause_id: String) -> String:
	return String(CAUSES.get(cause_id, {}).get("advice", ""))


static func is_avoidable(cause_id: String) -> bool:
	return bool(CAUSES.get(cause_id, {}).get("avoidable", false))


static func known(cause_id: String) -> bool:
	return CAUSES.has(cause_id)


## HUD 한 줄 표기: "선체 -8 · 소행성 충돌" / 보정으로 피해가 없으면 "첫 착륙 보정 · 손상 없음".
static func headline(cause_id: String, amount: int) -> String:
	if amount <= 0:
		return "%s · 손상 없음" % title(cause_id)
	return "선체 -%d · %s" % [amount, title(cause_id)]
