extends RefCounted
## Base stats at wave 1, before the schedule's HP and march modifiers.
## Stats are private to each enemy. A combat effect must never edit the catalogue.
const ORC_HP := 43
const FIELD_SCALE := preload("res://scenes/main_mode.gd").ACTOR_SCALE
# Indexed by threat - 1. Apply these after the wave's original rounding.
const HP_PERCENT := [200, 220, 240, 260, 280, 300]
const HEALTH_SCALE := 0.80
const DAMAGE_PERCENT := [120, 125, 130, 135, 140, 145]
const UNITS := {
	"01-drummer":   {"type":"orc",      "threat":2, "hp":48,  "damage":8,  "speed":1.61, "interval":1.20, "radius":.44, "reach":1.06, "scale":1.00, "debut":1},
	"02-horn":      {"type":"runner",   "threat":1, "hp":29,  "damage":6,  "speed":1.98, "interval":1.10, "radius":.38, "reach":1.00, "scale":0.89, "debut":1},
	"03-sapper":    {"type":"orc",      "threat":2, "hp":41,  "damage":10, "speed":1.68, "interval":1.33, "radius":.40, "reach":1.10, "siege":1.6, "scale":0.87, "debut":2},
	"04-trapper":   {"type":"orc",      "threat":2, "hp":44,  "damage":9,  "speed":1.69, "interval":1.29, "radius":.43, "reach":1.32, "scale":0.94, "debut":2},
	"05-cook":      {"type":"orc",      "threat":3, "hp":ORC_HP*3, "damage":12, "speed":1.47, "interval":1.38, "radius":.50, "reach":1.10, "siege":1.35, "scale":1.04, "debut":3},
	"06-climber":   {"type":"runner",   "threat":1, "hp":25,  "damage":7,  "speed":2.09, "interval":1.18, "radius":.36, "reach":1.03, "scale":0.83, "debut":1},
	"07-ironmaw":   {"type":"champion", "threat":4, "hp":ORC_HP*5, "damage":17, "speed":1.14, "interval":1.60, "radius":.62, "reach":1.30, "scale":1.25, "debut":4},
	"08-reaver":    {"type":"runner",   "threat":3, "hp":ORC_HP*3, "damage":12, "speed":1.96, "interval":1.02, "radius":.49, "reach":1.20, "scale":1.30, "debut":2},
	"09-abyss":     {"type":"mage",     "threat":3, "hp":54,  "damage":14, "speed":1.56, "interval":1.55, "radius":.42, "reach":1.10, "scale":0.85, "debut":3},
	"10-troll":     {"type":"champion", "threat":5, "hp":ORC_HP*7, "damage":24, "speed":1.02, "interval":1.85, "radius":.70, "reach":1.41, "scale":1.58, "debut":5},
	"11-stinger":   {"type":"runner",   "threat":3, "hp":61,  "damage":13, "speed":1.82, "interval":1.13, "radius":.47, "reach":1.23, "scale":0.85, "debut":3},
	"12-hexer":     {"type":"mage",     "threat":4, "hp":ORC_HP*3, "damage":19, "speed":1.40, "interval":1.63, "radius":.45, "reach":1.15, "scale":1.11, "debut":4},
	"13-stump":     {"type":"orc",      "threat":3, "hp":ORC_HP*3, "damage":13, "speed":1.35, "interval":1.46, "radius":.51, "reach":1.16, "scale":1.16, "debut":4},
	"14-toad":      {"type":"champion", "threat":4, "hp":ORC_HP*4, "damage":18, "speed":1.24, "interval":1.61, "radius":.64, "reach":1.32, "scale":1.13, "debut":3},
	"15-cap":       {"type":"orc",      "threat":2, "hp":39,  "damage":9,  "speed":1.72, "interval":1.18, "radius":.41, "reach":1.08, "scale":0.69, "debut":1},
	"16-snail":     {"type":"champion", "threat":5, "hp":ORC_HP*6, "damage":20, "speed":0.96, "interval":1.94, "radius":.68, "reach":1.38, "siege":1.4, "scale":1.45, "debut":5},
	"17-serpent":   {"type":"runner",   "threat":2, "hp":44, "damage":10, "speed":1.86, "interval":1.23, "radius":.41, "reach":1.17, "scale":0.84, "debut":1},
	"18-briar":     {"type":"orc",      "threat":2, "hp":52, "damage":9, "speed":1.53, "interval":1.35, "radius":.45, "reach":1.22, "scale":0.83, "debut":2},
	"19-hornet":    {"type":"runner",   "threat":1, "hp":26, "damage":7, "speed":2.12, "interval":1.06, "radius":.35, "reach":1.03, "scale":0.60, "debut":1},
	"20-gargoyle":  {"type":"champion", "threat":4, "hp":ORC_HP*4, "damage":18, "speed":1.29, "interval":1.62, "radius":.56, "reach":1.27, "scale":1.13, "debut":4},
	"21-wyvern":    {"type":"champion", "threat":4, "hp":ORC_HP*3, "damage":18, "speed":1.59, "interval":1.50, "radius":.53, "reach":1.27, "scale":1.28, "debut":4},
	"22-moth":      {"type":"runner",   "threat":2, "hp":40, "damage":9, "speed":1.86, "interval":1.20, "radius":.42, "reach":1.12, "scale":0.77, "debut":1},
	"23-ray":       {"type":"orc",      "threat":3, "hp":62, "damage":13, "speed":1.73, "interval":1.40, "radius":.48, "reach":1.19, "scale":1.05, "debut":2},
	"24-bomber":    {"type":"orc",      "threat":3, "hp":55, "damage":15, "speed":1.51, "interval":1.57, "radius":.48, "reach":1.20, "siege":1.5, "scale":1.03, "debut":3},
	"25-wraith":    {"type":"orc",      "threat":2, "hp":44, "damage":9, "speed":1.72, "interval":1.29, "radius":.41, "reach":1.09, "scale":0.86, "debut":2},
	"26-mimic":     {"type":"orc",      "threat":2, "hp":49, "damage":10, "speed":1.75, "interval":1.21, "radius":.45, "reach":1.15, "scale":0.78, "debut":1},
	"27-reaper":    {"type":"orc",      "threat":3, "hp":78, "damage":15, "speed":1.53, "interval":1.38, "radius":.48, "reach":1.42, "scale":1.06, "debut":3},
	"28-bell":      {"type":"orc",      "threat":3, "hp":83, "damage":13, "speed":1.42, "interval":1.48, "radius":.52, "reach":1.20, "scale":1.14, "debut":3},
	"29-ram":       {"type":"champion", "threat":5, "hp":ORC_HP*7, "damage":24, "speed":1.12, "interval":1.87, "radius":.68, "reach":1.48, "siege":1.7, "scale":1.47, "debut":5},
	"30-kiln":      {"type":"champion", "threat":4, "hp":ORC_HP*4, "damage":18, "speed":1.19, "interval":1.60, "radius":.62, "reach":1.25, "siege":1.4, "scale":1.29, "debut":4},
	"31-mummy":     {"type":"orc",      "threat":2, "hp":50, "damage":9, "speed":1.55, "interval":1.24, "radius":.41, "reach":1.08, "scale":0.98, "debut":2},
	"32-banshee":   {"type":"runner",   "threat":2, "hp":39, "damage":10, "speed":1.82, "interval":1.29, "radius":.41, "reach":1.15, "scale":0.96, "debut":2},
	"33-draugr":    {"type":"orc",      "threat":3, "hp":78, "damage":14, "speed":1.52, "interval":1.39, "radius":.50, "reach":1.27, "scale":1.01, "debut":3},
	"34-skull":     {"type":"runner",   "threat":1, "hp":24, "damage":7, "speed":1.98, "interval":1.17, "radius":.34, "reach":1.03, "scale":0.63, "debut":1},
	"35-casket":    {"type":"orc",      "threat":3, "hp":85, "damage":12, "speed":1.31, "interval":1.42, "radius":.49, "reach":1.16, "scale":1.17, "debut":3},
	"36-vampire":   {"type":"champion", "threat":4, "hp":ORC_HP*3, "damage":17, "speed":1.79, "interval":1.27, "radius":.49, "reach":1.21, "scale":1.08, "debut":4},
	"37-glacier":   {"type":"champion", "threat":4, "hp":ORC_HP*5, "damage":19, "speed":1.15, "interval":1.72, "radius":.60, "reach":1.35, "scale":1.33, "debut":4},
	"38-magma":     {"type":"champion", "threat":5, "hp":ORC_HP*6, "damage":23, "speed":1.09, "interval":1.75, "radius":.67, "reach":1.41, "scale":1.58, "debut":5},
	"39-oak":       {"type":"champion", "threat":4, "hp":ORC_HP*5, "damage":17, "speed":1.22, "interval":1.66, "radius":.60, "reach":1.32, "scale":1.46, "debut":4},
	"40-sand":      {"type":"runner",   "threat":3, "hp":64, "damage":12, "speed":1.81, "interval":1.23, "radius":.48, "reach":1.20, "scale":1.13, "debut":3},
	"41-copper":    {"type":"champion", "threat":4, "hp":ORC_HP*4, "damage":17, "speed":1.36, "interval":1.40, "radius":.55, "reach":1.28, "scale":1.17, "debut":4},
	"42-church":    {"type":"champion", "threat":5, "hp":ORC_HP*7, "damage":22, "speed":0.94, "interval":1.94, "radius":.71, "reach":1.46, "siege":1.5, "scale":1.54, "debut":5},
	"43-pyro":      {"type":"orc",      "threat":3, "hp":56, "damage":14, "speed":1.53, "interval":1.54, "radius":.42, "reach":1.09, "scale":0.99, "debut":2},
	"44-frost":     {"type":"orc",      "threat":3, "hp":59, "damage":13, "speed":1.51, "interval":1.50, "radius":.43, "reach":1.12, "scale":0.96, "debut":3},
	"45-necro":     {"type":"champion", "threat":4, "hp":ORC_HP*3, "damage":18, "speed":1.35, "interval":1.58, "radius":.45, "reach":1.17, "scale":1.10, "debut":4},
	"46-storm":     {"type":"champion", "threat":4, "hp":ORC_HP*3, "damage":19, "speed":1.46, "interval":1.62, "radius":.48, "reach":1.20, "scale":1.15, "debut":4},
	"47-plague":    {"type":"orc",      "threat":3, "hp":62, "damage":13, "speed":1.59, "interval":1.50, "radius":.44, "reach":1.12, "scale":0.84, "debut":3},
	"48-time":      {"type":"champion", "threat":4, "hp":ORC_HP*3, "damage":17, "speed":1.38, "interval":1.52, "radius":.47, "reach":1.13, "scale":0.97, "debut":4},
	"49-hydra":     {"type":"champion", "threat":5, "hp":ORC_HP*7, "damage":23, "speed":1.19, "interval":1.67, "radius":.69, "reach":1.46, "scale":1.84, "debut":5},
	"50-worm":      {"type":"orc",      "threat":3, "hp":76, "damage":14, "speed":1.58, "interval":1.35, "radius":.51, "reach":1.21, "scale":1.29, "debut":3},
	"51-cyclops":   {"type":"champion", "threat":5, "hp":ORC_HP*6, "damage":24, "speed":1.11, "interval":1.82, "radius":.68, "reach":1.49, "siege":1.4, "scale":1.48, "debut":5},
	"52-slime":     {"type":"orc",      "threat":1, "hp":32, "damage":6, "speed":1.75, "interval":1.20, "radius":.39, "reach":1.01, "scale":0.72, "debut":1},
	"53-imp":       {"type":"runner",   "threat":1, "hp":25, "damage":7, "speed":2.14, "interval":1.11, "radius":.34, "reach":1.04, "scale":0.68, "debut":1},
	"54-gorgon":    {"type":"orc",      "threat":3, "hp":72, "damage":14, "speed":1.51, "interval":1.38, "radius":.50, "reach":1.22, "scale":1.12, "debut":3},
	"55-grinder":   {"type":"orc",      "threat":3, "hp":69, "damage":14, "speed":1.72, "interval":1.24, "radius":.49, "reach":1.23, "siege":1.5, "scale":1.05, "debut":3},
	"56-ballista":  {"type":"champion", "threat":4, "hp":ORC_HP*4, "damage":19, "speed":1.27, "interval":1.70, "radius":.58, "reach":1.22, "siege":1.4, "scale":1.19, "debut":4},
	"57-cauldron":  {"type":"orc",      "threat":3, "hp":75, "damage":13, "speed":1.38, "interval":1.47, "radius":.52, "reach":1.18, "scale":1.12, "debut":3},
	"58-book":      {"type":"orc",      "threat":2, "hp":37, "damage":10, "speed":1.69, "interval":1.30, "radius":.38, "reach":1.06, "scale":0.73, "debut":1},
	"59-flail":     {"type":"orc",      "threat":2, "hp":48, "damage":10, "speed":1.65, "interval":1.38, "radius":.43, "reach":1.31, "scale":0.81, "debut":2},
	"60-throne":    {"type":"champion", "threat":5, "hp":ORC_HP*6, "damage":21, "speed":1.11, "interval":1.82, "radius":.64, "reach":1.36, "scale":1.28, "debut":5},
	"B01-gorr":     {"type":"champion", "threat":6, "hp":480, "damage":34, "speed":1.22, "interval":2.10, "radius":.78, "reach":1.75, "scale":0.50},
	"B02-matriarch":{"type":"champion", "threat":6, "hp":390, "damage":28, "speed":1.40, "interval":1.82, "radius":.76, "reach":1.69, "scale":0.50},
	"B03-lich":     {"type":"champion", "threat":6, "hp":382, "damage":28, "speed":1.30, "interval":1.91, "radius":.75, "reach":1.71, "scale":0.48},
	"B04-crab":     {"type":"champion", "threat":6, "hp":548, "damage":32, "speed":1.05, "interval":2.19, "radius":.82, "reach":1.81, "scale":0.54},
	"B05-elder":    {"type":"champion", "threat":6, "hp":465, "damage":31, "speed":1.15, "interval":2.02, "radius":.78, "reach":1.74, "scale":0.60},
	"B06-eclipse":  {"type":"champion", "threat":6, "hp":402, "damage":29, "speed":1.36, "interval":1.88, "radius":.75, "reach":1.69, "scale":0.52},
	"B07-kraken":   {"type":"champion", "threat":6, "hp":498, "damage":33, "speed":1.20, "interval":2.07, "radius":.81, "reach":1.86, "scale":0.56},
	"B08-minotaur": {"type":"champion", "threat":6, "hp":492, "damage":36, "speed":1.33, "interval":1.92, "radius":.80, "reach":1.79, "scale":0.55},
	"B09-glacier":  {"type":"champion", "threat":6, "hp":566, "damage":35, "speed":1.02, "interval":2.25, "radius":.82, "reach":1.81, "scale":0.63},
	"B10-dragon":   {"type":"champion", "threat":6, "hp":532, "damage":37, "speed":1.29, "interval":2.08, "radius":.81, "reach":1.80, "scale":0.64},
}

const RANGED = preload("res://scenes/bestiary/ranged.gd")

static func combat_hp(base: int, threat: int) -> int:
	# Scale the actual integer HP from the wave and threat before adding armor.
	var health := roundi(base * HP_PERCENT[threat - 1] / 100.0)
	return maxi(1, roundi(health * HEALTH_SCALE))

static func scaled_hp(row: Dictionary, toughness: float) -> int:
	var base := int(row.hp)
	var wave_hp := roundi(ORC_HP * toughness) * (base / ORC_HP) if base % ORC_HP == 0 else roundi(base * toughness)
	return combat_hp(wave_hp, level(row))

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
	assign(other, "10-troll" if entry.bestiary == "B01-gorr" else "12-hexer")
	other.threat = level(other)
	# Keep the wave bonus, but use the replacement's own threat.
	other.hp = scaled_hp(other, entry.get("wave_toughness", 1.0))
	return other

static func shoots(row: Dictionary) -> bool:
	if row.has("bestiary"): return RANGED.PROFILES.has(row.bestiary)
	if row.get("bone",false): return false
	return row.get("archer",false) or row.get("mage",false) or row.get("thrower",false) or row.type == "mage" or (row.type in ["runner","orc"] and row.get("palette","") == "Crest")

static func distribute(queue: Array, wave: int, cap: int, reserved: int, endless_step: int) -> void:
	# Leave specialist roles, direction, timing and packet boundaries intact.
	var slots: Array[int] = []
	for i in range(reserved, queue.size()):
		var row: Dictionary = queue[i]
		if row.type in ["runner","orc"] and not row.get("archer",false) and not row.get("thrower",false) and not row.get("mage",false) and not row.get("bone",false):
			slots.append(i)
	var early := 0
	for index in slots:
		if index < cap: early += 1
	var bosses := []
	var pools := [[], [], [], []] # light melee, light ranged, heavy melee, heavy ranged
	for skin: String in UNITS:
		if skin.begins_with("B"):
			bosses.append(skin)
		elif UNITS[skin].debut <= wave:
			var group := 2 * int(UNITS[skin].threat >= 4) + int(RANGED.PROFILES.has(skin))
			pools[group].append(skin)
	# Keep the named encounters on waves seven and nine, then rotate the
	# rest through the second half, leaving the timed Warlord his own wave.
	var boss_index := 0 if wave == 7 else 1 if wave == 9 else -1
	if wave in [11,13,15,17,19,21,23]: boss_index = 2 + (wave-11)/2
	if endless_step % 2 == 1: boss_index = (2 + floori(endless_step / 2.0)) % bosses.size()
	var boss_count := int(boss_index >= 0 and early > 0)
	if boss_count:
		assign(queue[slots.pop_at(floori(early * .35))], bosses[boss_index])
	var heavy := 0
	var ranged := 0
	for row in queue:
		if level(row) >= 4: heavy += 1
		if shoots(row): ranged += 1
	# Ordinary Crest archers are replaceable. Count only those outside the pool.
	for index in slots:
		if shoots(queue[index]): ranged -= 1
	var share := .030 * mini(wave - 1, 9) + .010 * mini(endless_step, 13)
	var extra := 0 if pools[2].is_empty() else clampi(roundi(queue.size() * share) - heavy, 0, slots.size())
	# Keep the first armoured encounters and a rising share as the fourth front opens.
	if wave in [3,4,5]:
		extra = clampi([10,16,20][wave-3] - heavy, 0, slots.size())
	var shots := clampi(roundi((queue.size() - boss_count) * .30) - ranged, 0, slots.size())
	var elite_shots := 0 if pools[3].is_empty() else clampi(roundi(extra * .30), maxi(0, shots + extra - slots.size()), mini(shots, extra))
	var quota := [slots.size() - extra - shots + elite_shots, shots - elite_shots, extra - elite_shots, elite_shots]
	var used := [0,0,0,0]
	var starts := [0,0,0,0]
	# Cycle through each power band without drawing from gameplay RNG.
	for i in 4:
		if pools[i].is_empty(): continue
		starts[i] = ((wave - 1) * [11,7,5,3][i]) % pools[i].size()
		for j in pools[i].size():
			if UNITS[pools[i][j]].debut == wave:
				starts[i] = j
				break
	for j in slots.size():
		var group := -1
		var lag := -1
		for i in 4:
			var due: int = (j+1) * quota[i] - used[i] * slots.size()
			if used[i] < quota[i] and due > lag:
				group = i
				lag = due
		var row: Dictionary = queue[slots[j]]
		var n: int = used[group]
		used[group] += 1
		if group == 0 and n % 3 == 2:
			if row.get("palette","") == "Crest": row.palette = "Moss"
			continue
		var pool: Array = pools[group]
		var cursor: int = n - floori(n/3.0) if group == 0 else n
		assign(row, pool[(starts[group] + cursor) % pool.size()])
	for row in queue:
		row.threat = level(row)
