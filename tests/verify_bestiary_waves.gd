extends SceneTree
## Real Frontier schedule, skinned actors, combat events and kill rewards.
const MODE = preload("res://scenes/main_mode.gd")
const ROSTER = preload("res://scenes/bestiary/threat_roster.gd")
const FOREST := preload("res://scenes/enemy_roster.gd").FOREST
const CHIEFS := ["B05-elder","B08-minotaur","B01-gorr","B02-matriarch"]
const XP = preload("res://scenes/hero_experience.gd")
const ACTOR = preload("res://scenes/bestiary/bestiary_actor.gd")
var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)
		push_error(message)

func woodland(row: Dictionary) -> bool:
	if not row.has("bestiary"):
		return not row.get("bone",false) and row.type in ["runner","orc","champion","brute","flyer","guardian"]
	return row.bestiary in CHIEFS if row.threat==6 else row.bestiary in FOREST

func progression(mode: Node) -> void:
	check(mode.PRESSURE.ROUND_SECONDS==1800 and mode.PRESSURE.BOSS_AT==1725, "round clock")
	var round_enemies:=1 # The north-gate Warlord has a separate dispatch.
	var available_xp:=XP.reward_for(6)
	var previous_count := 0
	var previous_share := 0.0
	var min_hp := [99999,99999,99999,99999,99999,99999]
	var max_hp := [0,0,0,0,0,0]
	var previous_mean:=0.0
	var previous_fives:=0
	var previous_sides := []
	var counts := [40,52,68,84,104,120,140,160,184,207,230,256,272,288,304,320,332,348,364,380,392,400,400,399]
	var initial_bosses := ["B01-gorr","B02-matriarch","B05-elder","B01-gorr","B02-matriarch",
			"B05-elder","B08-minotaur","B05-elder","B08-minotaur"]
	check("08-reaver" in FOREST and "39-oak" in FOREST, "missing woodland signature creatures")
	for id in ["09-abyss","31-mummy","37-glacier","38-magma","40-sand","60-throne"]:
		check(ROSTER.UNITS.has(id) and id not in FOREST, "non-forest creature must stay in catalogue only "+id)
	for id in CHIEFS:
		var escort:=ROSTER.reinforcement({"bestiary":id})
		check(woodland(escort) and escort.threat in [4,5], "off-theme replacement for "+id)
	for wave in range(1, 25):
		var plan: Dictionary = mode.plan(wave)
		var population:=0
		var ranged := 0
		var heavy := 0
		var reward := XP.level_cost(1) if wave==1 else 0
		var count := 0
		var roster := {}
		var total_hp := 0
		var sides := []
		var bosses := []
		var leaders := 0
		var fives:=0
		var threat_sum:=0
		var last_at: float = (wave-1)*mode.PRESSURE.STAGE_SECONDS
		for row in plan.queue:
			check(woodland(row), "off-theme dispatch %d"%wave)
			check(row.startAt>=last_at and row.startAt<plan.started_at+mode.PRESSURE.ACTIVE_SECONDS,"dispatch outside assault")
			last_at=row.startAt
			if not sides.has(row.portal): sides.append(row.portal)
			check(row.gate % 4 == row.portal, "gate / front mismatch")
			if row.get("warlord",false): leaders += 1
			if row.threat == 6: bosses.append(row.bestiary)
			var single: bool=row.threat==6 or row.get("warlord",false)
			check(row.units==(1 if single else clampi(wave+1,5,10)),"formation size %d"%wave)
			population+=row.units
			if ROSTER.shoots(row): ranged += 1
			if row.threat >= 4: heavy += row.units
			if row.threat >= 5: fives += row.units
			threat_sum+=row.threat*row.units
			var tier: int=row.threat-1
			min_hp[tier]=mini(min_hp[tier],row.hp)
			max_hp[tier]=maxi(max_hp[tier],row.hp)
			var allowed:=4 if wave>=21 else 3 if wave>=15 else 2 if wave>=10 else 1
			check(row.threat>=allowed,"retired threat %d on wave %d"%[row.threat,wave])
			check(row.hp==ROSTER.health(row) and row.threat==ROSTER.level(row),"fixed HP and threat")
			if row.type=="orc" and not row.has("bestiary"):
				check(row.hp==76 and row.threat==2,"reference orc HP")
			check(row.reward>=row.units and row.reward<=XP.reward_for(row.threat),"orb budget per formation")
			reward += row.reward
			total_hp += row.hp*row.units
			if row.has("bestiary"):
				count += row.units
				roster[row.bestiary] = true
				var spec: Dictionary = ROSTER.UNITS[row.bestiary]
				check(int(spec.get("debut", 1)) <= wave, "premature " + row.bestiary)
				var hp: int=spec.hp
				var plate := ceili(hp*.20) if wave in [8,16] and spec.threat in [4,5] and not ROSTER.shoots(row) else 0
				check(row.threat == spec.threat and row.get("plate",0)==plate and row.hp == hp, "stats for " + row.bestiary)
		var share: float = float(heavy) / population
		if wave == 1:
			check(heavy == 0, "heavy enemies in scout wave")
			check(reward == 6864, "first wave XP")
		elif wave<=21:
			check(heavy > previous_count and share > previous_share, "heavy ramp %d" % wave)
		else:
			check(heavy==population,"only heavy troops on wave %d"%wave)
		var mean: float=float(threat_sum)/population
		check(mean>previous_mean and (wave<5 or fives>previous_fives),"threat ramp %d"%wave)
		previous_mean=mean
		previous_fives=fives
		round_enemies+=population
		available_xp+=reward
		check(reward==XP.WAVE_XP[wave-1],"full clear XP %d"%wave)
		check(plan.cap==mini(200,plan.queue.size()+12),"field cap %d"%wave)
		if wave>=22:
			check(plan.cap==200 and population+int(wave==24)==(4000 if wave==22 else 3991),"final waves")
		previous_count = heavy
		previous_share = share
		check(plan.queue.size() == counts[wave-1], "formation count %d" % wave)
		var group_size:=clampi(wave+1,5,10)
		check(population==plan.population and population==counts[wave-1]*group_size-(group_size-1)*(bosses.size()+leaders),"population %d"%wave)
		check(sides.size() == (2 if wave < 3 else 3 if wave < 5 else 4) and sides == plan.routes, "active fronts %d" % wave)
		for side in previous_sides: check(side in sides, "closed an active front")
		previous_sides = sides
		check(bosses == ([initial_bosses[(wave-7)/2]] if wave>=7 and wave%2==1 else []), "boss schedule %d" % wave)
		check(leaders == int(wave in [8,10]), "reinforcement leader %d" % wave)
		var regular: int = plan.queue.size() - bosses.size()
		check(ranged == roundi(regular * .30), "ranged share %d" % wave)
		if wave < 6:
			for id in FOREST:
				if ROSTER.UNITS[id].debut == wave:
					check(roster.has(id), "missing initial encounter " + id)
		print("Ranged formations ", ranged, "/", regular, " species=", roster.size())
		check(plan.queue == mode.plan(wave).queue, "unstable queue %d" % wave)
		print("Wave %d total=%d new=%d heavy=%d (%.1f%%) hp=%d xp=%d" % [
				wave, population, count, heavy, share * 100.0, total_hp, reward])
	for i in 5:
		check(max_hp[i]>0 and min_hp[i+1]>=2*max_hp[i],"adjacent tiers overlap at %d"%(i+1))
	check(round_enemies==55909,"round population including twelve single leaders")
	# Check the actual XP table against the scheduled mix, including bosses.
	# Leave room for kills which have not reached the hearth at 30:00.
	check(available_xp==877703, "total xp including the Warlord")
	for percent in [60,70,80,90,100]:
		var track:=XP.new()
		track._credit(floori(available_xp*percent*.01))
		check(track.level>=60 and track.level<=80,"round level at %d%% of available XP"%percent)
		if percent==100: check(track.level==80, "last boost band unreachable in a perfect defence")
		print("FRONTIER round enemies=",round_enemies," xp=",available_xp," collected=",percent,"% level=",track.level)
		track.free()
	var portals: Array = mode.g.data.meta.portals
	for wave in range(25, 67):
		var stage: Dictionary = mode.PRESSURE.plan(wave, portals, true, 25)
		var named: Array = stage.queue.filter(func(row): return row.threat == 6)
		var expected: String = CHIEFS[floori((wave-26)/2.0) % CHIEFS.size()] if wave % 2 == 0 else ""
		var ranged: int = stage.queue.filter(ROSTER.shoots).size()
		# A named boss and a reinforcement leader alternate after wave 25.
		check(stage.population==(4000 if wave==25 else 3991),"endless population %d"%wave)
		check(ranged == roundi((stage.queue.size() - named.size()) * .30), "endless ranged share %d" % wave)
		check(named.size() == int(not expected.is_empty()) and (named.is_empty() or named[0].bestiary == expected), "endless boss %d" % wave)
		for row in stage.queue:
			check(woodland(row), "off-theme endless dispatch %d"%wave)
			check(row.threat>=4 and row.hp==ROSTER.health(row),"endless retirement / fixed HP %d"%wave)
			if row.has("bestiary"): check(row.hp==ROSTER.UNITS[row.bestiary].hp,"endless species HP")
	var endless: Dictionary = mode.PRESSURE.plan(41, portals, true, 25)
	var late := 0
	for row in endless.queue:
		if row.threat >= 4: late += 1
	check(late == endless.queue.size(), "endless pressure")

func settle(raid: Node3D, xp: Node, foe: Dictionary) -> void:
	var before: int = xp.xp
	var cost: int = xp.required()
	var level: int = xp.level
	var row: Dictionary=raid.opening.queue[foe.march_id]
	var reward: int=row.reward
	if raid.g.arcade_horde.cleared_groups<2: reward+=176
	check(foe.get("units",1)==row.units and foe.max_hp==row.hp*row.units,"live formation "+str(foe.id))
	raid._damage(foe, 1, foe.at, false)
	if foe.has("bestiary"):
		check(foe.node.player.current_animation == "Hurt", "hurt " + foe.bestiary)
	raid._damage(foe, foe.hp+foe.get("plate",0), foe.at, false)
	raid._damage(foe, 20, foe.at, false)
	if foe.has("bestiary"):
		check(foe.node.player.current_animation == "Death", "death " + foe.bestiary)
	check(xp.xp == before and xp.level == level and xp.orbs.flights.size()==row.units, "one pending orb per death")
	xp.tick(1.0)
	check(xp.xp == before + reward - (cost if before + reward >= cost else 0) and xp.level == level + int(before + reward >= cost),
			"kill reward " + str(foe.id))

func attack(g: Node3D, foe: Dictionary) -> void:
	var raid: Node3D = g.siege
	g.hp = 100
	g.recover_at = -1.0
	foe.at = Vector2(1,5)
	g.position_xz = foe.at
	g.air = 0.0
	foe.next = 0.0
	var start: float = raid.elapsed
	var carry: int = raid.damage_remainders.get("host", 0)
	if not raid._hero_attack(foe) or not foe.has("hero_swing"):
		check(false, "attack setup " + foe.bestiary)
		return
	raid.elapsed = (start + float(foe.hero_swing.contact)) * .5
	raid._pose(foe, foe.hero_aim, 0.0, .025)
	check(foe.node.player.current_animation == "Attack", "attack clip " + foe.bestiary)
	raid.elapsed = foe.hero_swing.contact
	raid._hero_attack(foe)
	var expected := floori((carry + int(foe.stats.damage) * 112 * (115 + 5 * foe.threat)) / 40000.0)
	check(g.hp == 100 - expected, "damage " + foe.bestiary)
	# A complete fixed-point cycle verifies even the smallest fractional bonuses.
	var percent := 115 + 5 * int(foe.threat)
	check(raid.incoming_damage(foe.id, "hearth", 40000) == 112 * percent, "camp damage " + foe.bestiary)
	check(raid.incoming_damage(foe.id, "building:probe", 40000) == 245 * percent, "structure damage " + foe.bestiary)
	raid.elapsed = start

func run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort.menu.mode_buttons[MODE.ID].pressed.emit()
	var g: Node3D = fort.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	progression(g.arcade_horde)
	var raid: Node3D = g.siege
	var seen := {}
	var first := {}
	var bosses := {}
	var kills := 0
	var scheduled := 0
	var scheduled_xp:=0
	for wave in range(1,10):
		scheduled += g.arcade_horde.plan(wave).population
		scheduled_xp += XP.WAVE_XP[wave-1]
	check(raid.begin(), "start live schedule")
	# Resolve encounters at the actual gates. Drive the siege directly so the
	# pending drafts do not pause the replay. Stop inside the ninth break,
	# before the first pack of the tenth wave enters on the cycle boundary.
	var stop: float = 8.0*g.arcade_horde.PRESSURE.STAGE_SECONDS + g.arcade_horde.PRESSURE.ACTIVE_SECONDS + 1.0
	for i in ceili(stop/.05):
		g.now += .05
		raid.tick(.05)
		for foe: Dictionary in raid.enemies:
			if foe.has("bestiary") and not seen.has(foe.bestiary):
				var skin: String = foe.bestiary
				if not first.has(skin):
					var spec: Dictionary = ROSTER.UNITS[skin]
					var row: Dictionary = raid.opening.queue[foe.march_id]
					check(foe.node is ACTOR and foe.node.is_visible_in_tree(), "missing " + skin)
					check(foe.node.player.current_animation == "Move", "movement " + skin)
					check(foe.threat == spec.threat and foe.max_hp == row.hp*row.units and foe.stats.damage == spec.damage, "spawn stats " + skin)
					check(not foe.carries_bow and not foe.thrower, "legacy weapon " + skin)
					first[skin] = {"id":foe.id, "at":foe.at, "start":raid.elapsed}
					if skin.begins_with("B"):
						bosses[skin] = raid.wave
						_check_duplicate(raid, skin)
				var origin: Dictionary = first[skin]
				if origin.id == foe.id:
					if raid.elapsed - origin.start < .65: continue
					check(foe.at.distance_to(origin.at) > .12, "stuck " + skin)
					attack(g, foe)
					g.position_xz = Vector2.ZERO
					seen[skin] = true
			settle(raid, g.experience, foe)
			kills += foe.get("initial_units",1)
	check(seen.size() == FOREST.size()+2 and seen.has_all(FOREST), "missing " + str(FOREST.filter(func(s): return not seen.has(s))))
	check(bosses == {"B01-gorr":7, "B02-matriarch":9}, "wrong arrival " + str(bosses))
	check(g.arcade_horde.warlord.boss.is_empty(), "premature Warlord")
	check(kills == scheduled and g.arcade_horde.total_kills==kills, "missing kills %d / %d" % [kills,scheduled])
	var credited: int=g.experience.xp
	for level in range(1,g.experience.level): credited+=XP.level_cost(level)
	check(credited==scheduled_xp and g.experience.opening_kills==2,"XP budget after nine full waves")
	print("BESTIARY Frontier spawned=", seen.size(), " bosses=", bosses, " kills=", kills,
			" xp=",credited," level=", g.experience.level, " errors=", errors.size(), " ok=", errors.is_empty())
	fort._leave_live()
	await process_frame
	quit(0 if errors.is_empty() else 1)

func _check_duplicate(raid: Node3D, skin: String) -> void:
	var size_before: int = raid.enemies.size()
	var row := {"portal":0, "x":12, "z":12, "type":"champion", "bestiary":skin}
	raid._spawn(row)
	check(raid.enemies.size() == size_before + 1 and row.bestiary == skin, "lost reinforcement")
	var extra: Dictionary = raid.enemies.pop_back()
	check(woodland(extra) and extra.threat in [4,5] and extra.bestiary != skin, "duplicate living boss " + skin)
	check(extra.hp==ROSTER.UNITS[extra.bestiary].hp and extra.max_hp==extra.hp,"replacement has its own fixed HP")
	extra.node.free()
