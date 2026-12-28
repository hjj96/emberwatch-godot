extends RefCounted
## Timing, shape and damage for the weapon held when a swing starts.
## Distances are in world metres. Wind / duration are in real seconds.
const AXE := 0
const SWORD := 1
const SPEAR := 2
const MAUL := 3
const NAMES := ["Топор", "Меч", "Копьё", "Молот"]
const TITLES := ["Скол горы", "Северный ветер", "Клык змея", "Раскат грома"]
const NOTES := [
	"Две рубки и удар сверху. Держи врагов перед собой.",
	"Два быстрых разреза и круговой удар по шести врагам.",
	"Три выпада сквозь строй. Последний достаёт на 5 метров.",
	"Замах с плеча и обвал. Ударная волна расходится от бойка.",
]
const TINT := [Color("ffb641"), Color("62daf9"), Color("85efaa"), Color("c29bff")]
const DARK := [Color("e35423"), Color("2188d6"), Color("05927c"), Color("8854e3")]
const STEPS := [
	[
		{"style":&"side","reach":3.25,"damage":[44,20,14],"cone":.50},
		{"style":&"rising","reach":3.25,"damage":[44,20,14],"cone":.50},
		{"style":&"overhead","reach":3.25,"damage":[44,20,14],"cone":.50},
	],
	[
		{"style":&"side","wind":.096,"period":.329,"reach":2.76,"damage":[27,19,12],"cone":.30},
		{"style":&"rising","wind":.112,"period":.358,"reach":2.76,"damage":[29,21,12],"cone":.30},
		{"style":&"side","wind":.221,"period":.562,"reach":2.94,"damage":[40,34,29,25,22,18],"cone":-1.0},
	],
	[
		{"style":&"side","wind":.144,"period":.460,"reach":4.05,"damage":[37,33,26,21],"width":.57},
		{"style":&"rising","wind":.123,"period":.402,"reach":4.12,"damage":[35,32,28,21],"width":.60},
		{"style":&"overhead","wind":.222,"period":.644,"reach":5.0,"damage":[56,49,42,37,30],"width":.71},
	],
	[
		{"style":&"side","wind":.259,"period":.782,"reach":3.08,"damage":[61,46,35,28],"cone":.36},
		{"style":&"overhead","wind":.398,"period":.968,"reach":4.04,"damage":[86,70,53,43,32,26],"center":1.93,"radius":2.11},
	],
]

static func contains(move:Dictionary, offset:Vector2, facing:Vector2) -> bool:
	if offset.length_squared()>float(move.reach)*float(move.reach): return false
	if move.has("width"):
		return facing.dot(offset)>0.0 and absf(facing.cross(offset))<=float(move.width)
	if move.has("radius"):
		return offset.distance_squared_to(facing*float(move.center))<=float(move.radius)*float(move.radius)
	return offset.normalized().dot(facing)>=float(move.cone)
