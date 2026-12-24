extends RefCounted
## A deterministic schedule for one minute of a running horde. The siege
## keeps its clock, living enemies and projectiles across schedule changes.

const ROSTER = preload("res://scenes/enemy_roster.gd")
const PALETTES := ["Moss", "Crest", "Slate", "Ash", "RedAsh", "CreamCrest"]
const STYLES := ["crest", "rush", "hook", "column"]
const STAGE_SECONDS := 60.0
const LIMITS := [42, 63, 84, 105, 121, 136, 146, 150]
const ROSTERS := [58, 84, 112, 142, 172, 202, 230, 256]
const ACCENTS := ["#f1bf6d", "#8ce1d7", "#b9a3fa", "#ff9476", "#7eeec4", "#fc728c", "#e7b5ff", "#ffcf76"]
const GATES_PER_PORTAL := 5 # RaidForest: gate = route + 4 * mouth

static func plan(number: int, portals: Array, perimeter := true) -> Dictionary:
	var wave := maxi(1, number)
	var chapter := mini(wave - 1, LIMITS.size() - 1)
	var cap: int = LIMITS[chapter]
	var count: int = ROSTERS[chapter]
	if wave > LIMITS.size():
		# Keep memory, CPU and difficulty growth bounded. The active cap
		# stays at 150; extra bodies are time-separated reinforcements.
		count += mini(wave - LIMITS.size(), 8) * 8
	var routes := _routes(portals, wave)
	var fronts := []
	fronts.resize(portals.size())
	fronts.fill(0)
	var queue: Array[Dictionary] = []
	var packets := {}
	var active_routes: Array[int] = []
	var started_at := (wave-1)*STAGE_SECONDS
	var result := {"queue":queue, "packets":packets, "routes":active_routes, "fronts":fronts, "started_at":started_at,
		"cap":cap, "maxBurst":4, "accent":Color(ACCENTS[chapter])}
	if routes.is_empty():
		return result
	var rng := RandomNumberGenerator.new()
	rng.seed = 63821 + wave * 4729
	var rift_mouths := perimeter and portals.size() == 4
	var beat := 0
	var clock := 1.15
	var packet := (wave-1) * 1000
	while queue.size() < count:
		# Each beat contributes one pack from every direction. Rotate who
		# goes first so an almost-full field keeps admitting every front.
		for index in routes.size():
			var route: int = routes[(index+beat)%routes.size()]
			if not active_routes.has(route):
				active_routes.append(route)
			var dispatch := clock + float(index) * .37
			var style: String = STYLES[posmod(packet + chapter + rng.randi_range(0, 2), STYLES.size())]
			if beat % 3 == 2 and index == 0:
				style = "rush"
			var group := mini(count - queue.size(), rng.randi_range(1+floori(chapter/2.0),2+floori(chapter/2.0)))
			var sign := -1.0 if (packet + route) % 2 == 0 else 1.0
			var mouth := posmod(packet * 2 + beat + index + wave, GATES_PER_PORTAL)
			var palette_shift := rng.randi_range(0, PALETTES.size() - 1)
			packets[packet] = group
			for slot in group:
				# Center-first silhouettes, then two irregular shoulders.
				# These are lane offsets, not extra units or visual-only copies.
				var side := -1.0 if slot % 2 == 1 else 1.0
				var lane := float(ceili(float(slot) * .5)) * side * sign
				lane *= {"column":.77, "hook":1.20, "crest":1.52, "rush":1.77}[style]
				lane += rng.randf_range(-.23, .23)
				var pace: float = {"column":.91, "hook":1.02, "crest":1.07, "rush":1.21}[style]
				var row := _unit(chapter, beat, index, slot, packet, rng)
				row.merge({"portal":route, "rank":fronts[route], "march":true, "arcade":true,
					"startAt":snappedf(dispatch + float(slot) * (.111 if style == "rush" else .161) + rng.randf_range(0, .046), .001),
					"raid_pack":packet, "raid_lane":lane, "raid_style":style, "raid_slot":slot,
					"raid_depth":absf(lane) * .23 + rng.randf_range(-.28, .40),
					"raid_hook":sign * (3.80 if style == "hook" else 1.31 if style == "column" else .48),
					"raid_pace":pace + rng.randf_range(-.065, .065),
					"palette":PALETTES[posmod(palette_shift + slot + (2 if style == "hook" else 0), PALETTES.size())]})
				if rift_mouths:
					row.gate = route + 4 * mouth
				if row.get("thrower", false):
					row.palette = "Ash" if packet % 2 == 0 else "CreamCrest"
				queue.append(row)
				fronts[route] += 1
			packet += 1
			if queue.size() >= count:
				break
		# Pairs of close beats and an occasional breath. No global RNG state:
		# replays remain debuggable but neighboring actors are never synced.
		clock += (4.6 if chapter < 2 else 3.75) + (.95 if beat % 3 == 2 else -.36) + rng.randf_range(-.47, .77)
		beat += 1
	queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.startAt == b.startAt:
			return int(a.raid_pack) * 5 + int(a.raid_slot) < int(b.raid_pack) * 5 + int(b.raid_slot)
		return a.startAt < b.startAt)
	ROSTER.arcade(queue,wave)
	var first: float = queue.front().startAt
	var span := maxf(.01,float(queue.back().startAt)-first)
	var toughness := 1.0 + minf(1.6,maxi(0,wave-8)*.055)
	for row in queue:
		var fraction := (float(row.startAt)-first)/span
		row.startAt = snappedf(started_at+lerpf(.55,STAGE_SECONDS-.35,fraction),.001)
		row.hp = roundi(int(row.hp)*toughness)
		row.raid_pace *= 1.0 + minf(.24,maxi(0,wave-4)*.009)
	return result

static func _routes(portals: Array, wave: int) -> Array[int]:
	var sorted: Array[int] = []
	for i in portals.size():
		sorted.append(i)
	sorted.sort_custom(func(a: int, b: int) -> bool:
		var left: Dictionary = portals[a]
		var right: Dictionary = portals[b]
		var a_angle := atan2(float(left.get("z", 0.0)), float(left.get("x", 0.0)))
		var b_angle := atan2(float(right.get("z", 0.0)), float(right.get("x", 0.0)))
		return a < b if is_equal_approx(a_angle, b_angle) else a_angle < b_angle)
	var routes: Array[int] = []
	for i in sorted.size():
		routes.append(sorted[posmod(i + wave - 1, sorted.size())])
	return routes

static func _unit(chapter: int, beat: int, pack: int, slot: int, packet: int, rng: RandomNumberGenerator) -> Dictionary:
	if slot == 0 and beat > 0:
		# Concentrate variation in recognizable silhouettes, not armor-sponged
		# grunts. Don't let a whole flank become casts and expensive projectiles.
		if chapter >= 2 and pack == 0 and beat % 4 == 2:
			return {"type":"champion", "hp":126 + chapter * 8}
		if chapter >= 3 and pack == 1 and beat % 4 == 3:
			return {"type":"runner", "mage":true, "hp":48 + chapter * 3}
		if chapter >= 1 and packet % 6 == 2:
			return {"type":"runner", "thrower":true, "hp":44 + chapter * 3}
	if rng.randf() < .18 + float(chapter) * .014:
		return {"type":"orc", "hp":43 + chapter * 3 + rng.randi_range(-4, 6)}
	return {"type":"runner", "hp":27 + chapter * 2 + rng.randi_range(-4, 5)}
