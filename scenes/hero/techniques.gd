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
	"Два разреза и круговой удар по трём врагам.",
	"Три выпада сквозь строй. Последний достаёт на 3,2 м.",
	"Замах с плеча и обвал. Ударная волна расходится от бойка.",
]
const TINT := [Color("ffb641"), Color("62daf9"), Color("85efaa"), Color("c29bff")]
const DARK := [Color("e35423"), Color("2188d6"), Color("05927c"), Color("8854e3")]
# World-space ranges for the equipped Frontier rig. A cone stores the
# cosine of its half-angle. Each damage entry allows one more body.
const STEPS := [
	[
		{"style":&"side","reach":2.0,"damage":[44,20],"cone":cos(PI/4.)},
		{"style":&"rising","reach":2.0,"damage":[44,20],"cone":cos(PI/4.)},
		{"style":&"overhead","reach":2.0,"damage":[44,20],"cone":cos(PI/6.)},
	],
	[
		{"style":&"side","wind":.096,"period":.329,"reach":1.8,"damage":[27,19],"cone":cos(deg_to_rad(55.))},
		{"style":&"rising","wind":.112,"period":.358,"reach":1.8,"damage":[29,21],"cone":cos(deg_to_rad(55.))},
		{"style":&"side","wind":.221,"period":.562,"reach":1.9,"damage":[40,34,29],"cone":-1.0},
	],
	[
		{"style":&"side","wind":.144,"period":.460,"reach":2.65,"damage":[37,33],"width":.36},
		{"style":&"rising","wind":.123,"period":.402,"reach":2.7,"damage":[35,32],"width":.38},
		{"style":&"overhead","wind":.222,"period":.644,"reach":3.2,"damage":[56,49,42],"width":.45},
	],
	[
		{"style":&"side","wind":.259,"period":.782,"reach":1.8,"damage":[61,46],"cone":cos(deg_to_rad(50.))},
		{"style":&"overhead","wind":.398,"period":.968,"reach":2.78,"damage":[86,70,53],"center":1.43,"radius":1.35},
	],
]

static func contains(move:Dictionary, offset:Vector2, facing:Vector2) -> bool:
	if offset.length_squared()>float(move.reach)*float(move.reach): return false
	if move.has("width"):
		return facing.dot(offset)>0.0 and absf(facing.cross(offset))<=float(move.width)
	if move.has("radius"):
		return offset.distance_squared_to(facing*float(move.center))<=float(move.radius)*float(move.radius)
	return offset.normalized().dot(facing)>=float(move.cone)
