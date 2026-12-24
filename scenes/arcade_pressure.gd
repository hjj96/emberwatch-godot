extends RefCounted
## Endless arcade mode only. Build the route/formation queue once per assault;
## Siege still owns spawn limits, collision, animation, and rift presentation.

const ROSTER = preload("res://scenes/enemy_roster.gd")
const PALETTES := ["Moss", "Crest", "Slate", "Ash", "RedAsh", "CreamCrest"]
const STYLES := ["crest", "rush", "hook", "column"]
const LIMITS := [42, 63, 84, 105, 121, 136, 146, 150]
const ROSTERS := [58, 84, 112, 142, 172, 202, 230, 256]
const LABELS := ["Разведка", "Удар с фланга", "Тиски", "Кольцо", "Море орков", "Багровая орда", "Ночь знаменосцев", "Великий натиск"]
const ACCENTS := ["#f1bf6d", "#8ce1d7", "#b9a3fa", "#ff9476", "#7eeec4", "#fc728c", "#e7b5ff", "#ffcf76"]
const GATES_PER_PORTAL := 5 # RaidForest/HordeDirector: gate = route + 4 * mouth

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
	var result := {"queue":queue, "packets":packets, "routes":active_routes, "fronts":fronts,
		"cap":cap, "maxBurst":4, "label":LABELS[chapter], "accent":Color(ACCENTS[chapter])}
	if routes.is_empty():
		return result
	var rng := RandomNumberGenerator.new()
	rng.seed = 63821 + wave * 4729
	var rift_mouths := perimeter and portals.size() == 4
	var beat := 0
	var clock := 1.15
	var packet := 0
	while queue.size() < count:
		var raid_routes := _beat_routes(routes, chapter, beat)
		# Two nearby packs reinforce the first approach, then overlapping
		# crescents hit neighboring routes. Short lulls are not build phases.
		var packs := raid_routes.size() + (2 if chapter >= 3 else 1)
		for index in packs:
			var route: int = raid_routes[index % raid_routes.size()]
			if not active_routes.has(route):
				active_routes.append(route)
			var dispatch := clock + float(index) * (.31 if chapter >= 3 else .43)
			var style: String = STYLES[posmod(packet + chapter + rng.randi_range(0, 2), STYLES.size())]
			if beat % 3 == 2 and index == 0:
				style = "rush"
			var group := mini(count - queue.size(), rng.randi_range(3 if chapter < 2 else 4, 5))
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
	if active_routes.size() >= 2 and chapter <= 2:
		var first: int = queue[0].portal
		var second := 1
		while second < queue.size() and int(queue[second].portal) == first:
			second += 1
		if second < queue.size():
			# Announce before the first newcomer. The siege handles the visual
			# lead, and pressure still respects the authoritative spawn clock.
			result.flank = {"index":queue[second].portal, "warnAfter":second}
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

static func _beat_routes(routes: Array[int], chapter: int, beat: int) -> Array[int]:
	if routes.size() <= 1:
		return routes
	var order: Array[int] = []
	if chapter == 0:
		# The first groups arrive on the same broad frontage; rotate in the
		# first flank before the player settles into one firing lane.
		order.append(routes[0 if beat < 2 else (beat - 2) % 2])
		return order
	if chapter == 1:
		if beat % 3 == 0:
			order.append(routes[floori(float(beat) / 3.0) % 2])
		else:
			order.append(routes[0])
			order.append(routes[mini(2, routes.size() - 1)])
		return order
	var direction := -1 if beat % 3 == 1 else 1
	var n := mini(routes.size(), 3 if chapter == 2 else 4)
	for i in n:
		order.append(routes[posmod(beat + i * direction, routes.size())])
	return order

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

static func close_gates(forest: Node3D) -> int:
	# The campaign entrances are on the outside of each map (52 / 104 m).
	# The arcade camera fights on the woodline. Move the same rift slots
	# inward, before SiegeRifts and ScoutMinimap place their visuals.
	var chosen: Array[Vector2] = []
	var widths := [0.0, -6.1, 6.1, -12.0, 12.0]
	var sides := [Vector2.UP, Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]
	for gate in forest.gates.size():
		var bank: int = floori(float(gate) / sides.size())
		if bank >= widths.size():
			break
		var forward: Vector2 = sides[gate % sides.size()]
		var right := Vector2(-forward.y, forward.x)
		var width: float = widths[bank]
		var found := false
		for distance in [20.4, 23.6, 26.4, 29.8, 33.2]:
			var depth: float = distance + .84 * float(bank % 3)
			for shift in [0.0, 1.8, -1.8, 3.5, -3.5]:
				var start := forward * depth + right * (width + float(shift))
				var site := _candidate(forest, start, forward, chosen)
				if site.is_empty(): continue
				forest.gates[gate] = site
				chosen.append(start)
				found = true
				break
			if found: break
		if found: continue
		# Frontier shore bends can block an entire rectangular row. Find a
		# second mouth on the same broad frontage instead of making that
		# packet hike across a 104 m map (or spawning it in water).
		var preferred := atan2(width, 24.0)
		for radius in [22.8, 19.7, 26.6, 30.1, 34.0, 37.5, 40.0]:
			for offset in [0.0, .13, -.13, .25, -.25, .39, -.39, .53, -.53, .69, -.69]:
				var angle: float = preferred + offset
				if absf(angle) > .84: continue
				var heading := forward.rotated(angle)
				var start := heading * float(radius)
				var site := _candidate(forest, start, heading, chosen)
				if site.is_empty(): continue
				forest.gates[gate] = site
				chosen.append(start)
				found = true
				break
			if found: break
	return chosen.size()

static func _candidate(forest: Node3D, start: Vector2, forward: Vector2, chosen: Array[Vector2]) -> Dictionary:
	if chosen.any(func(other: Vector2) -> bool: return other.distance_squared_to(start) < 8.0):
		return {}
	var right := Vector2(-forward.y, forward.x)
	for hook in [0.0, .45, -.45, .74, -.74]:
		var neck := start - forward * 2.70 + right * float(hook) * 2.3
		var leave := neck - forward * 2.85 - right * float(hook) * .9
		var ahead := leave - forward * 2.05
		if forest._link(start, neck, .88) and forest._link(neck, leave, .88) and forest._link(leave, ahead, .82):
			return {"start":start, "neck":neck, "leave":leave,
				"path":PackedVector2Array([neck, leave, ahead])}
	return {}
