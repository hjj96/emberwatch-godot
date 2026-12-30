extends SceneTree
## Use a placed ballista and its actual launch clock on Frontier. Keep the
## range fixed to isolate changes to reload from changes to line of sight.
const AIM = preload("res://tests/aim_fixture.gd")
const STEP := 0.01
const MODE = preload("res://scenes/main_mode.gd")
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func place(g: Node3D) -> Dictionary:
	for p in [Vector2(4,4), Vector2(-4,4), Vector2(4,-4), Vector2(-4,-4), Vector2(6,4)]:
		g.position_xz = p + Vector2.DOWN * 2.7
		var plan: Dictionary = g.build.snap("turret", p, 0)
		if g.build._placement(plan, "", false) == "" and not g.build._finish_ground(plan, false).is_empty():
			return plan
	return {}

func test(fort: Node3D, model: String, factor: float, duration: float) -> void:
	fort.menu.mode_buttons[MODE.ID].pressed.emit()
	var g: Node3D = fort.session
	g.updating = false
	g.arcade_horde.auto_spawn = false
	var battle: Node3D = g.siege
	var tower := place(g)
	check(not tower.is_empty(), "ballista placement")
	if tower.is_empty(): return
	var origin := Vector2(tower.x, tower.z)
	var aim := Vector2.INF
	for index in 16:
		var direction := Vector2.RIGHT.rotated(index * TAU / 16.0)
		# Allow knockback from the first volleys without pushing stationary
		# Gorr out of reach of his second hammer strike.
		var point := origin + direction * (6.0 if model == "B01-gorr" else 8.0)
		if point.length() < 5.0 or g._blocked(point, point, 0, 0.6):
			continue
		var source: Vector3 = battle.ForgeMotion.muzzle(tower, direction)
		if battle.projectile_clear(source, battle._world(point, 0.93), tower.id):
			aim = point
			break
	check(aim.is_finite(), "no clear shot")
	if not aim.is_finite(): return
	check(battle.begin(), "start wave")
	battle._spawn({"portal":0, "type":"champion", "x":aim.x, "z":aim.y, "bestiary":model})
	var foe: Dictionary = battle.enemies.back()
	foe.hp = 20000
	foe.stats = foe.stats.duplicate()
	foe.stats.speed = 0.0
	# Finish traversing before measuring reloads on either side of the boss effect.
	check(AIM.face(tower,foe),model + " could not line up the ballista")
	var skill: Node3D = foe.node.skill
	var shots: Array[float] = []
	var affected := 0.0
	var during: Array[float] = []
	var first := -1.0
	var last := -1.0
	var serial: int = battle.arcade_volley.serial
	var cycle: float = battle._bolt_cycle(tower, g.build.upgrades.profile("turret"))
	for index in 760:
		g.now += STEP
		battle.tick(STEP)
		var active: bool = battle.boss_combat.rate(tower) == factor
		if active:
			affected += STEP
			if first < 0:
				first = battle.elapsed
			last = battle.elapsed
		if battle.arcade_volley.serial != serial:
			serial = battle.arcade_volley.serial
			shots.append(battle.elapsed)
			if active:
				during.append(battle.elapsed)
		if index == 180:
			check(active, model + " no effect at 1.81 s")
			var clock: float = skill.elapsed
			paused = true
			await process_frame
			await process_frame
			check(skill.elapsed == clock and battle.boss_combat.rate(tower) == factor, "pause changed the effect")
			paused = false
	check(absf(affected - duration) < STEP, model + " wrong effect duration")
	check(shots.size() >= 5 and shots[1] < first and shots[-2] > last, model + " missing before/after shots")
	if shots.size() >= 5:
		check(absf(shots[1] - shots[0] - cycle) < STEP * 1.1, "initial cycle")
		check(absf(shots[-1] - shots[-2] - cycle) < STEP * 1.1, "cycle after recovery")
		if factor == 0.0:
			check(during.is_empty(), "earthquake did not stop firing")
			var resume := shots.bsearch(last)
			check(resume > 0 and resume < shots.size() and absf(shots[resume] - shots[resume-1] - cycle - duration) < STEP * 1.1, "earthquake lost partial reload")
		else:
			var expected:=duration*factor/cycle
			check(during.size() in [floori(expected),ceili(expected)], "wrong number of shots in web")
			for i in range(1,during.size()):
				check(absf(during[i] - during[i-1] - cycle / factor) < STEP * 1.1, "web did not halve rate")
	check(battle.boss_combat.rate(tower) == 1.0 and skill.affected.is_empty(), "effect failed to expire")
	check(foe.hp < 20000 and foe.at.distance_to(aim)<.01, "bolt must damage the boss without moving it out of cast range")
	# The second cast must also clean up if the boss dies before expiry.
	for index in 275:
		g.now += STEP
		battle.tick(STEP)
		if battle.boss_combat.rate(tower) == factor:
			break
	check(battle.boss_combat.rate(tower) == factor, "no second cast")
	battle._damage(foe, foe.hp, origin, false)
	battle.tick(STEP)
	check(skill.affected.is_empty() and battle.boss_combat.rate(tower) == 1.0, "effect remained after death")
	print("BOSS ", model, " active=", snappedf(affected, STEP), " factor=", factor, " launches=", shots)

func run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	await test(fort, "B01-gorr", 0.0, 1.25)
	fort._leave_live()
	await process_frame
	await test(fort, "B02-matriarch", 0.5, 4.0)
	fort._leave_live()
	await process_frame
	print("BOSS COMBAT Frontier ok=", failures.is_empty())
	quit(0 if failures.is_empty() else 1)
