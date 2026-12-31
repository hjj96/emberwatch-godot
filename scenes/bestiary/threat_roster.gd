extends RefCounted
## HP is the actual, fixed in-game value. Neither wave nor endless cycle
## changes a species. Keep temporary shields out of HP and max_hp.
const FIELD_SCALE := preload("res://scenes/main_mode.gd").ACTOR_SCALE
const WARLORD_HP := 35200
const DAMAGE_PERCENT := [120, 125, 130, 135, 140, 145]
const UNITS := {
	"01-drummer":   {"type":"orc",      "threat":2, "hp":82,    "damage":8,  "speed":1.61, "interval":1.20, "radius":.44, "reach":1.06, "scale":1.00, "debut":1},
	"02-horn":      {"type":"runner",   "threat":1, "hp":34,    "damage":6,  "speed":1.98, "interval":1.10, "radius":.38, "reach":1.00, "scale":0.89, "debut":1},
	"03-sapper":    {"type":"orc",      "threat":2, "hp":86,    "damage":10, "speed":1.68, "interval":1.33, "radius":.40, "reach":1.10, "siege":2.4, "scale":0.87, "debut":2},
	"04-trapper":   {"type":"orc",      "threat":2, "hp":80,    "damage":9,  "speed":1.69, "interval":1.29, "radius":.43, "reach":1.32, "scale":0.94, "debut":2},
	"05-cook":      {"type":"orc",      "threat":3, "hp":200,   "damage":12, "speed":1.47, "interval":1.38, "radius":.50, "reach":1.10, "siege":2.0, "scale":1.04, "debut":3},
	"06-climber":   {"type":"runner",   "threat":1, "hp":32,    "damage":7,  "speed":2.09, "interval":1.18, "radius":.36, "reach":1.03, "scale":0.83, "debut":1},
	"07-ironmaw":   {"type":"champion", "threat":4, "hp":456,   "damage":17, "speed":1.14, "interval":1.60, "radius":.62, "reach":1.30, "scale":1.25, "debut":4},
	"08-reaver":    {"type":"runner",   "threat":3, "hp":194,   "damage":12, "speed":1.96, "interval":1.02, "radius":.49, "reach":1.20, "scale":1.30, "debut":2},
	"09-abyss":     {"type":"mage",     "threat":3, "hp":172,   "damage":14, "speed":1.56, "interval":1.55, "radius":.42, "reach":1.10, "scale":0.85, "debut":3},
	"10-troll":     {"type":"champion", "threat":5, "hp":1040,  "damage":24, "speed":1.02, "interval":1.85, "radius":.70, "reach":1.41, "scale":1.58, "debut":5},
	"11-stinger":   {"type":"runner",   "threat":3, "hp":182,   "damage":13, "speed":1.82, "interval":1.13, "radius":.47, "reach":1.23, "scale":0.85, "debut":3},
	"12-hexer":     {"type":"mage",     "threat":4, "hp":402,   "damage":19, "speed":1.40, "interval":1.63, "radius":.45, "reach":1.15, "scale":1.11, "debut":4},
	"13-stump":     {"type":"orc",      "threat":3, "hp":190,   "damage":13, "speed":1.35, "interval":1.46, "radius":.51, "reach":1.16, "scale":1.16, "debut":4},
	"14-toad":      {"type":"champion", "threat":4, "hp":430,   "damage":18, "speed":1.24, "interval":1.61, "radius":.64, "reach":1.32, "scale":1.13, "debut":3},
	"15-cap":       {"type":"orc",      "threat":2, "hp":76,    "damage":9,  "speed":1.72, "interval":1.18, "radius":.41, "reach":1.08, "scale":0.69, "debut":1},
	"16-snail":     {"type":"champion", "threat":5, "hp":1138,  "damage":20, "speed":0.96, "interval":1.94, "radius":.68, "reach":1.38, "siege":2.1, "scale":1.45, "debut":5},
	"17-serpent":   {"type":"runner",   "threat":2, "hp":80,    "damage":10, "speed":1.86, "interval":1.23, "radius":.41, "reach":1.17, "scale":0.84, "debut":1},
	"18-briar":     {"type":"orc",      "threat":2, "hp":84,    "damage":9, "speed":1.53, "interval":1.35, "radius":.45, "reach":1.22, "scale":0.83, "debut":2},
	"19-hornet":    {"type":"runner",   "threat":1, "hp":32,    "damage":7, "speed":2.12, "interval":1.06, "radius":.35, "reach":1.03, "scale":0.60, "debut":1},
	"20-gargoyle":  {"type":"champion", "threat":4, "hp":418,   "damage":18, "speed":1.29, "interval":1.62, "radius":.56, "reach":1.27, "scale":1.13, "debut":4},
	"21-wyvern":    {"type":"champion", "threat":4, "hp":400,   "damage":18, "speed":1.59, "interval":1.50, "radius":.53, "reach":1.27, "scale":1.28, "debut":4},
	"22-moth":      {"type":"runner",   "threat":2, "hp":76,    "damage":9, "speed":1.86, "interval":1.20, "radius":.42, "reach":1.12, "scale":0.77, "debut":1},
	"23-ray":       {"type":"orc",      "threat":3, "hp":178,   "damage":13, "speed":1.73, "interval":1.40, "radius":.48, "reach":1.19, "scale":1.05, "debut":2},
	"24-bomber":    {"type":"orc",      "threat":3, "hp":192,   "damage":15, "speed":1.51, "interval":1.57, "radius":.48, "reach":1.20, "siege":2.4, "scale":1.03, "debut":3},
	"25-wraith":    {"type":"orc",      "threat":2, "hp":80,    "damage":9, "speed":1.72, "interval":1.29, "radius":.41, "reach":1.09, "scale":0.86, "debut":2},
	"26-mimic":     {"type":"orc",      "threat":2, "hp":84,    "damage":10, "speed":1.75, "interval":1.21, "radius":.45, "reach":1.15, "scale":0.78, "debut":1},
	"27-reaper":    {"type":"orc",      "threat":3, "hp":186,   "damage":15, "speed":1.53, "interval":1.38, "radius":.48, "reach":1.42, "scale":1.06, "debut":3},
	"28-bell":      {"type":"orc",      "threat":3, "hp":188,   "damage":13, "speed":1.42, "interval":1.48, "radius":.52, "reach":1.20, "scale":1.14, "debut":3},
	"29-ram":       {"type":"champion", "threat":5, "hp":1180,  "damage":24, "speed":1.12, "interval":1.87, "radius":.68, "reach":1.48, "siege":2.8, "scale":1.47, "debut":5},
	"30-kiln":      {"type":"champion", "threat":4, "hp":474,   "damage":18, "speed":1.19, "interval":1.60, "radius":.62, "reach":1.25, "siege":2.2, "scale":1.29, "debut":4},
	"31-mummy":     {"type":"orc",      "threat":2, "hp":84,    "damage":9, "speed":1.55, "interval":1.24, "radius":.41, "reach":1.08, "scale":0.98, "debut":2},
	"32-banshee":   {"type":"runner",   "threat":2, "hp":76,    "damage":10, "speed":1.82, "interval":1.29, "radius":.41, "reach":1.15, "scale":0.96, "debut":2},
	"33-draugr":    {"type":"orc",      "threat":3, "hp":186,   "damage":14, "speed":1.52, "interval":1.39, "radius":.50, "reach":1.27, "scale":1.01, "debut":3},
	"34-skull":     {"type":"runner",   "threat":1, "hp":30,    "damage":7, "speed":1.98, "interval":1.17, "radius":.34, "reach":1.03, "scale":0.63, "debut":1},
	"35-casket":    {"type":"orc",      "threat":3, "hp":188,   "damage":12, "speed":1.31, "interval":1.42, "radius":.49, "reach":1.16, "scale":1.17, "debut":3},
	"36-vampire":   {"type":"champion", "threat":4, "hp":406,   "damage":17, "speed":1.79, "interval":1.27, "radius":.49, "reach":1.21, "scale":1.08, "debut":4},
	"37-glacier":   {"type":"champion", "threat":4, "hp":462,   "damage":19, "speed":1.15, "interval":1.72, "radius":.60, "reach":1.35, "scale":1.33, "debut":4},
	"38-magma":     {"type":"champion", "threat":5, "hp":986,  "damage":23, "speed":1.09, "interval":1.75, "radius":.67, "reach":1.41, "scale":1.58, "debut":5},
	"39-oak":       {"type":"champion", "threat":4, "hp":462,   "damage":17, "speed":1.22, "interval":1.66, "radius":.60, "reach":1.32, "scale":1.46, "debut":4},
	"40-sand":      {"type":"runner",   "threat":3, "hp":176,   "damage":12, "speed":1.81, "interval":1.23, "radius":.48, "reach":1.20, "scale":1.13, "debut":3},
	"41-copper":    {"type":"champion", "threat":4, "hp":432,   "damage":17, "speed":1.36, "interval":1.40, "radius":.55, "reach":1.28, "scale":1.17, "debut":4},
	"42-church":    {"type":"champion", "threat":5, "hp":1162,  "damage":22, "speed":0.94, "interval":1.94, "radius":.71, "reach":1.46, "siege":2.4, "scale":1.54, "debut":5},
	"43-pyro":      {"type":"orc",      "threat":3, "hp":172,   "damage":14, "speed":1.53, "interval":1.54, "radius":.42, "reach":1.09, "scale":0.99, "debut":2},
	"44-frost":     {"type":"orc",      "threat":3, "hp":174,   "damage":13, "speed":1.51, "interval":1.50, "radius":.43, "reach":1.12, "scale":0.96, "debut":3},
	"45-necro":     {"type":"champion", "threat":4, "hp":400,   "damage":18, "speed":1.35, "interval":1.58, "radius":.45, "reach":1.17, "scale":1.10, "debut":4},
	"46-storm":     {"type":"champion", "threat":4, "hp":404,   "damage":19, "speed":1.46, "interval":1.62, "radius":.48, "reach":1.20, "scale":1.15, "debut":4},
	"47-plague":    {"type":"orc",      "threat":3, "hp":176,   "damage":13, "speed":1.59, "interval":1.50, "radius":.44, "reach":1.12, "scale":0.84, "debut":3},
	"48-time":      {"type":"champion", "threat":4, "hp":402,   "damage":17, "speed":1.38, "interval":1.52, "radius":.47, "reach":1.13, "scale":0.97, "debut":4},
	"49-hydra":     {"type":"champion", "threat":5, "hp":994,  "damage":23, "speed":1.19, "interval":1.67, "radius":.69, "reach":1.46, "scale":1.84, "debut":5},
	"50-worm":      {"type":"orc",      "threat":3, "hp":182,   "damage":14, "speed":1.58, "interval":1.35, "radius":.51, "reach":1.21, "scale":1.29, "debut":3},
	"51-cyclops":   {"type":"champion", "threat":5, "hp":1116,  "damage":24, "speed":1.11, "interval":1.82, "radius":.68, "reach":1.49, "siege":2.2, "scale":1.48, "debut":5},
	"52-slime":     {"type":"orc",      "threat":1, "hp":36,    "damage":6, "speed":1.75, "interval":1.20, "radius":.39, "reach":1.01, "scale":0.72, "debut":1},
	"53-imp":       {"type":"runner",   "threat":1, "hp":32,    "damage":7, "speed":2.14, "interval":1.11, "radius":.34, "reach":1.04, "scale":0.68, "debut":1},
	"54-gorgon":    {"type":"orc",      "threat":3, "hp":186,   "damage":14, "speed":1.51, "interval":1.38, "radius":.50, "reach":1.22, "scale":1.12, "debut":3},
	"55-grinder":   {"type":"orc",      "threat":3, "hp":196,   "damage":14, "speed":1.72, "interval":1.24, "radius":.49, "reach":1.23, "siege":2.3, "scale":1.05, "debut":3},
	"56-ballista":  {"type":"champion", "threat":4, "hp":460,   "damage":19, "speed":1.27, "interval":1.70, "radius":.58, "reach":1.22, "siege":2.5, "scale":1.19, "debut":4},
	"57-cauldron":  {"type":"orc",      "threat":3, "hp":184,   "damage":13, "speed":1.38, "interval":1.47, "radius":.52, "reach":1.18, "scale":1.12, "debut":3},
	"58-book":      {"type":"orc",      "threat":2, "hp":76,    "damage":10, "speed":1.69, "interval":1.30, "radius":.38, "reach":1.06, "scale":0.73, "debut":1},
	"59-flail":     {"type":"orc",      "threat":2, "hp":82,    "damage":10, "speed":1.65, "interval":1.38, "radius":.43, "reach":1.31, "scale":0.81, "debut":2},
	"60-throne":    {"type":"champion", "threat":5, "hp":948,  "damage":21, "speed":1.11, "interval":1.82, "radius":.64, "reach":1.36, "scale":1.28, "debut":5},
	"B01-gorr":     {"type":"champion", "threat":6, "hp":4600,  "damage":34, "speed":1.22, "interval":2.10, "radius":.78, "reach":1.75, "scale":0.50},
	"B02-matriarch":{"type":"champion", "threat":6, "hp":5600,  "damage":28, "speed":1.40, "interval":1.82, "radius":.76, "reach":1.69, "scale":0.50},
	"B03-lich":     {"type":"champion", "threat":6, "hp":7000,  "damage":28, "speed":1.30, "interval":1.91, "radius":.75, "reach":1.71, "scale":0.48},
	"B04-crab":     {"type":"champion", "threat":6, "hp":11000, "damage":32, "speed":1.05, "interval":2.19, "radius":.82, "reach":1.81, "scale":0.54},
	"B05-elder":    {"type":"champion", "threat":6, "hp":12800, "damage":31, "speed":1.15, "interval":2.02, "radius":.78, "reach":1.74, "scale":0.60},
	"B06-eclipse":  {"type":"champion", "threat":6, "hp":13600, "damage":29, "speed":1.36, "interval":1.88, "radius":.75, "reach":1.69, "scale":0.52},
	"B07-kraken":   {"type":"champion", "threat":6, "hp":18000, "damage":33, "speed":1.20, "interval":2.07, "radius":.81, "reach":1.86, "scale":0.56},
	"B08-minotaur": {"type":"champion", "threat":6, "hp":20400, "damage":36, "speed":1.33, "interval":1.92, "radius":.80, "reach":1.79, "scale":0.55},
	"B09-glacier":  {"type":"champion", "threat":6, "hp":26000, "damage":35, "speed":1.02, "interval":2.25, "radius":.82, "reach":1.81, "scale":0.63},
	"B10-dragon":   {"type":"champion", "threat":6, "hp":26000, "damage":37, "speed":1.29, "interval":2.08, "radius":.81, "reach":1.80, "scale":0.64},
}

const RANGED = preload("res://scenes/bestiary/ranged.gd")

static func health(row: Dictionary) -> int:
	if row.has("bestiary"): return UNITS[row.bestiary].hp
	if row.get("arcade_elite",false): return WARLORD_HP
	if row.get("warlord",false): return 1022
	if row.type=="guardian": return 460
	if row.type=="champion": return 424
	if row.type=="brute": return 188
	if row.get("bone",false): return 82
	if row.type=="mage" or row.get("mage",false): return 176
	if row.get("thrower",false): return 180
	if shoots(row): return 172
	if row.type=="flyer": return 34
	return 32 if row.type=="runner" else 76

static func level(row: Dictionary) -> int:
	if row.has("bestiary"): return UNITS[row.bestiary].threat
	if row.get("arcade_elite",false): return 6
	if row.get("warlord",false): return 5
	if row.type in ["champion","guardian"]: return 4
	if row.type in ["brute","mage"] or row.get("mage",false) or row.get("thrower",false) or row.get("archer",false): return 3
	if row.get("bone",false): return 2
	if row.get("palette","")=="Crest" and row.type in ["runner","orc"]: return 3
	return 1 if row.type in ["runner","flyer"] else 2

static func assign(row: Dictionary, skin: String) -> void:
	var spec: Dictionary = UNITS[skin]
	row.bestiary = skin
	row.type = spec.type
	row.hp = spec.hp
	row.erase("palette")

static func reinforcement(entry: Dictionary) -> Dictionary:
	var other := entry.duplicate()
	match entry.bestiary:
		"B01-gorr": assign(other,"10-troll")
		"B02-matriarch": assign(other,"14-toad")
		"B08-minotaur": assign(other,"29-ram")
		_: assign(other,"39-oak")
	other.threat = level(other)
	return other

static func shoots(row: Dictionary) -> bool:
	if row.has("bestiary"): return RANGED.PROFILES.has(row.bestiary)
	if row.get("bone",false): return false
	return row.get("archer",false) or row.get("mage",false) or row.get("thrower",false) or row.type == "mage" or (row.type in ["runner","orc"] and row.get("palette","") == "Crest")
