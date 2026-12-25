extends RefCounted
## Base stats at wave 1, before the schedule's HP and march modifiers.
## Stats are private to each enemy. A combat effect must never edit the catalogue.
const ORC_HP := 43
const UNITS := {
	"01-drummer":   {"type":"orc",      "threat":2, "hp":48,  "damage":8,  "speed":1.61, "interval":1.20, "radius":.44, "reach":1.06},
	"02-horn":      {"type":"runner",   "threat":1, "hp":29,  "damage":6,  "speed":1.98, "interval":1.10, "radius":.38, "reach":1.00},
	"03-sapper":    {"type":"orc",      "threat":2, "hp":41,  "damage":10, "speed":1.68, "interval":1.33, "radius":.40, "reach":1.10, "siege":1.6},
	"04-trapper":   {"type":"orc",      "threat":2, "hp":44,  "damage":9,  "speed":1.69, "interval":1.29, "radius":.43, "reach":1.32},
	"05-cook":      {"type":"orc",      "threat":3, "hp":ORC_HP*3, "damage":12, "speed":1.47, "interval":1.38, "radius":.50, "reach":1.10, "siege":1.35},
	"06-climber":   {"type":"runner",   "threat":1, "hp":25,  "damage":7,  "speed":2.09, "interval":1.18, "radius":.36, "reach":1.03},
	"07-ironmaw":   {"type":"champion", "threat":4, "hp":ORC_HP*5, "damage":17, "speed":1.14, "interval":1.60, "radius":.62, "reach":1.30},
	"08-reaver":    {"type":"runner",   "threat":3, "hp":ORC_HP*3, "damage":12, "speed":1.96, "interval":1.02, "radius":.49, "reach":1.20},
	"09-abyss":     {"type":"mage",     "threat":3, "hp":54,  "damage":14, "speed":1.56, "interval":1.55, "radius":.42, "reach":1.10},
	"10-troll":     {"type":"champion", "threat":5, "hp":ORC_HP*7, "damage":24, "speed":1.02, "interval":1.85, "radius":.70, "reach":1.41},
	"11-stinger":   {"type":"runner",   "threat":3, "hp":61,  "damage":13, "speed":1.82, "interval":1.13, "radius":.47, "reach":1.23},
	"12-hexer":     {"type":"mage",     "threat":4, "hp":ORC_HP*3, "damage":19, "speed":1.40, "interval":1.63, "radius":.45, "reach":1.15},
	"13-stump":     {"type":"orc",      "threat":3, "hp":ORC_HP*3, "damage":13, "speed":1.35, "interval":1.46, "radius":.51, "reach":1.16},
	"14-toad":      {"type":"champion", "threat":4, "hp":ORC_HP*4, "damage":18, "speed":1.24, "interval":1.61, "radius":.64, "reach":1.32},
	"15-cap":       {"type":"orc",      "threat":2, "hp":39,  "damage":9,  "speed":1.72, "interval":1.18, "radius":.41, "reach":1.08},
	"B01-gorr":     {"type":"champion", "threat":6, "hp":480, "damage":34, "speed":1.22, "interval":2.10, "radius":.78, "reach":1.75},
	"B02-matriarch":{"type":"champion", "threat":6, "hp":390, "damage":28, "speed":1.40, "interval":1.82, "radius":.76, "reach":1.69},
}

# Both the first pack and later reinforcements draw from these unlocks.
const UNLOCKS := [
	["02-horn", "01-drummer", "06-climber", "15-cap"],
	["03-sapper", "04-trapper", "08-reaver"],
	["09-abyss", "11-stinger", "05-cook", "14-toad"],
	["12-hexer", "13-stump", "07-ironmaw"],
	["10-troll"],
]
const LINE := ["06-climber", "04-trapper", "11-stinger", "02-horn", "01-drummer",
	"03-sapper", "09-abyss", "15-cap", "08-reaver", "05-cook", "13-stump"]
const HEAVY := ["07-ironmaw", "14-toad", "12-hexer", "07-ironmaw", "10-troll", "14-toad"]

static func scaled_hp(row: Dictionary, toughness: float) -> int:
	# Round once, before applying a multiple, so the reaver always has the
	# health of exactly three normal orcs even when a wave has fractional scaling.
	var base := int(row.hp)
	if base % ORC_HP == 0:
		return roundi(ORC_HP * toughness) * (base / ORC_HP)
	return roundi(base * toughness)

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
	var scale_hp := float(entry.get("hp", UNITS[entry.bestiary].hp)) / float(UNITS[entry.bestiary].hp)
	assign(other, "10-troll" if entry.bestiary == "B01-gorr" else "12-hexer")
	other.hp = roundi(other.hp * scale_hp)
	other.threat = level(other)
	return other

static func _introductions(wave: int, endless_step: int) -> Array:
	var available := []
	for i in mini(wave, UNLOCKS.size()):
		available.append_array(UNLOCKS[i])
	if wave == 7 or endless_step % 4 == 1:
		available.push_front("B01-gorr")
	elif wave == 9 or endless_step % 4 == 3:
		available.push_front("B02-matriarch")
	return available

static func distribute(queue: Array, wave: int, cap: int, reserved: int, endless_step: int) -> void:
	# Keep the existing opening roles, directions, packet geometry and dispatch times.
	var free_slots: Array[int] = []
	for i in range(reserved, queue.size()):
		var row: Dictionary = queue[i]
		if row.type in ["runner","orc"] and not row.get("archer",false) and not row.get("thrower",false) and not row.get("mage",false) and not row.get("bone",false):
			free_slots.append(i)
	var early := 0
	for index in free_slots:
		if index < cap: early += 1
	# Take slots backwards so later removals cannot change the earlier indices.
	var available := _introductions(wave, endless_step)
	var line := LINE.filter(func(skin): return available.has(skin))
	var elites := HEAVY.filter(func(skin): return available.has(skin))
	var amount := mini(available.size(), free_slots.size())
	var span := maxi(amount, early)
	for j in range(amount - 1, -1, -1):
		var pos := floori(float(j) * span / amount)
		assign(queue[free_slots.pop_at(pos)], available[j])
	var heavy := 0
	for row in queue:
		if level(row) >= 4: heavy += 1
	# A scout wave, then about three percentage points more elites per minute.
	# Hold the share through the Warlord, then approach 40% in endless play.
	var share := .030 * mini(wave - 1, 9) + .010 * mini(endless_step, 13)
	var extra := clampi(roundi(queue.size() * share) - heavy, 0, free_slots.size())
	var used := 0
	for j in free_slots.size():
		var row: Dictionary = queue[free_slots[j]]
		# Distribute reinforcements across all packs, without using gameplay RNG.
		if not elites.is_empty() and (j + 1) * extra >= (used + 1) * free_slots.size():
			assign(row, elites[(used + wave) % elites.size()])
			used += 1
		elif (j + wave) % 5 == 0:
			assign(row, line[(j + wave * 2) % line.size()])
	for row in queue:
		row.threat = level(row)
