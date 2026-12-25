extends SceneTree
## Real Frontier schedule, skinned actors, combat events and kill rewards.
const MODE = preload("res://scenes/main_mode.gd")
const ROSTER = preload("res://scenes/bestiary/threat_roster.gd")
const XP = preload("res://scenes/hero_experience.gd")
const ACTOR = preload("res://scenes/bestiary/bestiary_actor.gd")
var errors: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)
		push_error(message)

func progression(mode: Node) -> void:
	var previous_count := 0
	var previous_share := 0.0
	for wave in range(1, 13):
		var plan: Dictionary = mode.plan(wave)
		var heavy := 0
		var reward := 0
		var count := 0
		var roster := {}
		var total_hp := 0
		for row in plan.queue:
			if row.threat >= 4: heavy += 1
			reward += XP.reward_for(row.threat)
			total_hp += row.hp
			if row.has("bestiary"):
				count += 1
				roster[row.bestiary] = true
				var spec: Dictionary = ROSTER.UNITS[row.bestiary]
				check(row.threat == spec.threat and row.hp >= spec.hp, "stats for " + row.bestiary)
		var share: float = float(heavy) / plan.queue.size()
		if wave <= mode.PRESSURE.PEAK_WAVE:
			check(heavy > previous_count and share > previous_share, "heavy ramp %d" % wave)
		previous_count = heavy
		previous_share = share
		check(roster.size() == ROSTER.UNITS.size(), "incomplete roster wave %d" % wave)
		check(plan.queue == mode.plan(wave).queue, "unstable queue %d" % wave)
		print("Wave %d total=%d new=%d heavy=%d (%.1f%%) hp=%d xp=%d" % [
				wave, plan.queue.size(), count, heavy, share * 100.0, total_hp, reward])
	var portals: Array = mode.g.data.meta.portals
	var endless: Dictionary = mode.PRESSURE.plan(29, portals, true, 13)
	var late := 0
	for row in endless.queue:
		if row.threat >= 4: late += 1
	check(float(late) / endless.queue.size() >= .39, "endless pressure")

func settle(raid: Node3D, xp: Node, foe: Dictionary) -> void:
	var before: int = xp.xp
	var cost: int = xp.required()
	var level: int = xp.level
	var reward := XP.reward_for(foe.threat)
	raid._damage(foe, 1, foe.at, false)
	if foe.has("bestiary"):
		check(foe.node.player.current_animation == "Hurt", "hurt " + foe.bestiary)
	raid._damage(foe, foe.hp, foe.at, false)
	raid._damage(foe, 20, foe.at, false)
	if foe.has("bestiary"):
		check(foe.node.player.current_animation == "Death", "death " + foe.bestiary)
	check(xp.xp == (before + reward) % cost and xp.level == level + int(before + reward >= cost),
			"kill reward " + str(foe.id))

func attack(g: Node3D, foe: Dictionary) -> void:
	var raid: Node3D = g.siege
	g.hp = 100
	g.recover_at = -1.0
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
	var expected := floori((carry + int(foe.stats.damage) * 112) / 400.0)
	check(g.hp == 100 - expected, "damage " + foe.bestiary)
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
	var last_arrival := 0.0
	var bosses := 0
	for i in 2100:
		g.tick(.025, Vector2.ZERO)
		for foe: Dictionary in raid.enemies:
			if not foe.has("bestiary") or seen.has(foe.bestiary): continue
			var skin: String = foe.bestiary
			var spec: Dictionary = ROSTER.UNITS[skin]
			check(foe.node is ACTOR and foe.node.is_visible_in_tree(), "missing " + skin)
			check(foe.node.player.current_animation == "Move", "movement " + skin)
			check(foe.threat == spec.threat and foe.max_hp == spec.hp and foe.stats.damage == spec.damage, "spawn stats " + skin)
			check(not foe.carries_bow and not foe.thrower, "legacy weapon " + skin)
			seen[skin] = true
			first[skin] = foe.at
			last_arrival = raid.assault_time()
			if skin.begins_with("B"): bosses += 1
		if seen.size() == 17 and raid.enemies.size() == raid.opening.cap: break
	check(raid.wave == 1 and seen.size() == 17 and bosses == 2, "first wave roster " + str(seen.keys()))
	check(g.arcade_horde.warlord.boss.is_empty(), "premature Warlord")
	for i in 42: g.tick(.025, Vector2.ZERO)
	for skin in ["B01-gorr", "B02-matriarch"]:
		var size_before: int = raid.enemies.size()
		var row := {"portal":0, "x":12, "z":12, "type":"champion", "bestiary":skin}
		raid._spawn(row)
		check(raid.enemies.size() == size_before + 1 and row.bestiary == skin, "lost reinforcement")
		var extra: Dictionary = raid.enemies.pop_back()
		check(extra.threat in [4,5] and extra.bestiary != skin, "duplicate living boss " + skin)
		extra.node.free()
	for foe: Dictionary in raid.enemies:
		if foe.has("bestiary") and first.has(foe.bestiary):
			check(foe.at.distance_to(first[foe.bestiary]) > .12, "stuck " + foe.bestiary)
			first.erase(foe.bestiary)
			attack(g, foe)
		settle(raid, g.experience, foe)
	check(first.is_empty() and raid.kills == raid.opening.cap, "missing kills")
	print("BESTIARY Frontier spawned=", seen.size(), " bosses=", bosses, " by=", snappedf(last_arrival, .01),
			"s kills=", raid.kills, " errors=", errors.size(), " ok=", errors.is_empty())
	fort._leave_live()
	await process_frame
	quit(0 if errors.is_empty() else 1)
