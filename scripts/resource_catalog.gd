class_name ResourceCatalog
extends RefCounted

const ICE := "ice"
const METHANE := "methane"
const IRON_ORE := "iron_ore"
const SILICATE := "silicate"
const SULFUR := "sulfur"
const CRYSTAL := "crystal"
const EXIUM := "exium"
const IDS := ["ice", "methane", "iron_ore", "silicate", "sulfur", "crystal", "exium"]
const RARE_IDS := ["silicate", "sulfur", "crystal"]
const DEFINITIONS := {
	"ice": {
		"display_name": "얼음",
		"color": Color(0.16, 0.62, 1.0),
	},
	"methane": {
		"display_name": "메탄",
		"color": Color(0.45, 1.0, 0.55),
	},
	"iron_ore": {
		"display_name": "철광석",
		"color": Color(1.0, 0.55, 0.25),
	},
	"silicate": {
		"display_name": "규화물",
		"color": Color(0.90, 0.76, 0.52),
	},
	"sulfur": {
		"display_name": "황",
		"color": Color(0.96, 0.86, 0.25),
	},
	"crystal": {
		"display_name": "수정",
		"color": Color(0.62, 1.0, 0.92),
	},
	"exium": {
		"display_name": "엑시움",
		"color": Color(0.72, 0.42, 1.0),
	},
}


## R12: "이 자원을 어디서 얻는가"를 UI가 사실대로 적기 위한 문구.
## 행성 종류별 자원 매핑(KIND_DEFS·BIOME)과 어긋나지 않게 한 곳에 모은다.
const SOURCE_HINTS := {
	"ice": "얼음·바다 행성 표면",
	"methane": "메탄 행성 표면",
	"iron_ore": "철광석·사막 행성 표면",
	"silicate": "희귀 · 드릴 II 필요",
	"sulfur": "희귀 · 드릴 II 필요",
	"crystal": "희귀 · 드릴 II 필요",
	"exium": "엑시움 신호 · 폐우주선",
}


static func source_hint(resource_id: String) -> String:
	return String(SOURCE_HINTS.get(resource_id, ""))


static func for_planet_kind(kind: int) -> String:
	match kind:
		0:
			return ICE
		1:
			return METHANE
		3:
			return CRYSTAL
		4:
			return SULFUR
		5:
			return ICE
		6:
			return SILICATE
		_:
			return IRON_ORE


static func is_rare(resource_id: String) -> bool:
	return RARE_IDS.has(resource_id)


static func definition(resource_id: String) -> Dictionary:
	return DEFINITIONS.get(resource_id, DEFINITIONS[ICE])


static func display_name(resource_id: String) -> String:
	return String(definition(resource_id)["display_name"])


static func color(resource_id: String) -> Color:
	return definition(resource_id)["color"]
