extends RefCounted
## A deterministic schedule for one attack and its respite. The siege
## keeps its clock, living enemies and projectiles across schedule changes.

const ROSTER = preload("res://scenes/enemy_roster.gd")
const EVENTS = preload("res://scenes/wave_events.gd")
const THREATS = preload("res://scenes/bestiary/threat_roster.gd")
const PALETTES := ["Moss", "Crest", "Slate", "Ash", "RedAsh", "CreamCrest"]
const STYLES := ["crest", "rush", "hook", "column"]
const ACTIVE_SECONDS := 30.0
const BREAK_SECONDS := 45.0
const STAGE_SECONDS := ACTIVE_SECONDS + BREAK_SECONDS
# Added to march pace for the leading ranks on each opening front.
const OPENING_RUSH := [4.2,5.5,.8]
const PATROL_RUSH := 3.2
const FIRST_HEARTH_HIT := 20.0 # From entering the run, including preparation.
# A regular siege lasts 24 complete stages. The Warlord takes one of
# the last 200 places. Cap is high enough to dispatch even slow packs.
const OPENING := [
	34, 44, 54, 64, 74, 82, 90, 96,
	104, 112, 120, 128, 136, 144, 152, 160,
	166, 174, 182, 190, 196, 200, 200, 199,
]
const PEAK_WAVE := 22
const BOSS_WAVE := 24
const BOSS_AT := (BOSS_WAVE-1)*STAGE_SECONDS
const ROUND_SECONDS := BOSS_WAVE*STAGE_SECONDS
const MAX_ENEMIES := 200
const GATES_PER_PORTAL := 5 # RaidForest: gate = route + 4 * mouth

static func plan(number: int, portals: Array, perimeter := true, endless_from := 0, route_seed := 0) -> Dictionary:
	var wave := maxi(1, number)
	var endless := endless_from>0 and wave>=endless_from
	var endless_step := maxi(0,wave-endless_from) if endless else 0
	var count: int = OPENING[wave-1] if wave<=BOSS_WAVE else MAX_ENEMIES
	var cap := mini(MAX_ENEMIES, count+12)
	var chapter := mini(wave-1,7)
	var routes := _routes(portals, wave)
	var fronts := []
	fronts.resize(portals.size())
	fronts.fill(0)
	var queue: Array[Dictionary] = []
	var packets := {}
	var active_routes: Array[int] = []
	var started_at := (wave-1)*STAGE_SECONDS
	var result := {"queue":queue, "packets":packets, "routes":active_routes, "fronts":fronts, "started_at":started_at,
		"cap":cap, "maxBurst":4, "endless":endless, "event":EVENTS.kind(wave,endless,endless_step)}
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
					if wave==1 and row.rank<OPENING_RUSH.size():
						row.opening_rush=OPENING_RUSH[row.rank]
						# Send the first two pairs down the direct north and west
						# approaches. Keep both rifts and warnings at the actual gate.
						if row.rank<2: row.gate=route
					elif wave in [2,3] and route==routes[0] and row.rank<2:
						row.opening_rush=PATROL_RUSH
						row.gate=route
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
	queue.sort_custom(_earlier)
	var reserved := ROSTER.arcade(queue, wave, endless_step)
	THREATS.distribute(queue, wave, cap, reserved, endless_step)
	EVENTS.apply(queue,reserved,result.event)
	var first: float = queue.front().startAt
	var span := maxf(.01,float(queue.back().startAt)-first)
	# Build pressure gradually. Late ranks need combined fire from several
	# towers, while the speed ceiling keeps the last approach readable.
	var strength_step := mini(wave-1,BOSS_WAVE-1)+mini(endless_step,14)
	var toughness := 1.0 + strength_step*(.066 + .001*strength_step)
	var pace := 1.0 + mini(strength_step,22)*.0145
	for row in queue:
		var fraction := (float(row.startAt)-first)/span
		row.startAt = snappedf(started_at+lerpf(.55 if wave==1 else 0.0,ACTIVE_SECONDS-.35,fraction),.001)
		row.hp = THREATS.scaled_hp(row, toughness)
		if row.get("armored",false):
			row.plate=ceili(row.hp*.20)
			row.hp+=row.plate
		if row.threat == 6: row.wave_toughness = toughness
		row.raid_pace *= pace
		# Change only arrival times after assigning the original roster.
		if rift_mouths and wave==1 and row.rank==1:
			row.startAt=.85 if row.portal==routes[0] else 1.05
	if wave==1:
		queue.sort_custom(_earlier)
	elif wave>8 and rift_mouths:
		_shift_packs(result,wave,route_seed)
	return result

static func _earlier(a: Dictionary, b: Dictionary) -> bool:
	if a.startAt == b.startAt:
		return int(a.raid_pack) * 5 + int(a.raid_slot) < int(b.raid_pack) * 5 + int(b.raid_slot)
	return a.startAt < b.startAt

# Change whole packs after the roster roll. Keep opening ranks, bosses, gate
# offsets and the time / XP budgets. A forecast and a replay use the same seed.
static func _shift_packs(plan: Dictionary, wave: int, route_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = route_seed ^ (wave*1299709)
	var packs := {}
	var fixed := {}
	for row: Dictionary in plan.queue:
		if not packs.has(row.raid_pack): packs[row.raid_pack]=[]
		packs[row.raid_pack].append(row)
		if row.rank<5 or row.threat==6 or row.get("warlord",false):
			fixed[row.raid_pack]=true
	var sides := [0,1,2,3]
	# A seed-specific four-way rotation prevents consecutive assaults on
	# the same road. Do not add that pressure to the Warlord wave.
	var assault := wave%2==0 and wave!=BOSS_WAVE
	var side := posmod(route_seed+wave/2,4) if assault else rng.randi_range(0,3)
	var target := ceili(plan.queue.size()*.36) if assault else 0
	if assault: plan.focus_front=side
	sides.erase(side)
	for i in rng.randi_range(0,2): sides.push_back(sides.pop_front())
	for source: int in sides:
		var options := []
		for id in packs:
			if not fixed.has(id) and packs[id][0].portal==source:
				options.append(id)
		if options.is_empty(): continue
		# For a regular wave, redirect just one formation. In a concentrated
		# wave each of the other three roads contributes a limited detachment.
		var count := maxi(1,roundi(plan.queue.size()*.037)) if assault else 1
		while count>0 and not options.is_empty():
			var packet: Array=packs[options.pop_at(rng.randi_range(0,options.size()-1))]
			if plan.fronts[source]-packet.size()<plan.queue.size()*.14: break
			for row: Dictionary in packet:
				row.gate+=side-source
				row.portal=side
			count-=packet.size()
			plan.fronts[source]-=packet.size()
			plan.fronts[side]+=packet.size()
		if not assault or plan.fronts[side]>=target: break
	plan.fronts.fill(0)
	for row: Dictionary in plan.queue:
		row.rank=plan.fronts[row.portal]
		plan.fronts[row.portal]+=1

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
	# Rotate dispatch priority only within the unlocked fronts. An established
	# defence keeps covering its approaches when the next flank opens.
	if sorted.size() == 4 and wave < 5:
		sorted.resize(2 if wave < 3 else 3)
	var routes: Array[int] = []
	for i in sorted.size():
		routes.append(sorted[posmod(i + wave - 1, sorted.size())])
	return routes

static func _unit(chapter: int, beat: int, pack: int, slot: int, packet: int, rng: RandomNumberGenerator) -> Dictionary:
	if slot == 0 and beat > 0:
		# Concentrate variation in recognizable silhouettes, not armor-sponged
		# grunts. Don't let a whole flank become casts and expensive projectiles.
		if chapter >= 2 and pack == 0 and beat % 4 == 2:
			return ROSTER.CHAMPION.duplicate()
		if chapter >= 3 and pack == 1 and beat % 4 == 3:
			return {"type":"runner", "mage":true, "hp":48 + chapter * 3}
		if chapter >= 1 and packet % 6 == 2:
			return {"type":"runner", "thrower":true, "hp":44 + chapter * 3}
	if rng.randf() < .18 + float(chapter) * .014:
		return {"type":"orc", "hp":THREATS.ORC_HP}
	return {"type":"runner", "hp":27 + chapter * 2 + rng.randi_range(-4, 5)}
