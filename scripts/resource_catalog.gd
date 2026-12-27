class_name ResourceCatalog
extends RefCounted

const ICE := "ice"
const METHANE := "methane"
const IRON_ORE := "iron_ore"
const EXIUM := "exium"
const IDS := ["ice", "methane", "iron_ore", "exium"]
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
	"exium": {
		"display_name": "엑시움",
		"color": Color(0.72, 0.42, 1.0),
	},
}


static func for_planet_kind(kind: int) -> String:
	match kind:
		0:
			return ICE
		1:
			return METHANE
		_:
			return IRON_ORE


static func definition(resource_id: String) -> Dictionary:
	return DEFINITIONS.get(resource_id, DEFINITIONS[ICE])


static func display_name(resource_id: String) -> String:
	return String(definition(resource_id)["display_name"])


static func color(resource_id: String) -> Color:
	return definition(resource_id)["color"]
