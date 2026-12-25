extends SceneTree
## Exercise the same Frontier encounter, actor and damage path used by a real wave.
const MODE = preload("res://scenes/main_mode.gd")
const STEP := .05
const CASES := {
	"B03-lich": ["rebirth", 5.0, 3],
	"B04-crab": ["shell", 4.0, 4],
	"B05-elder": ["sap", 3.0, 3],
	"B06-eclipse": ["eclipse", 5.0, 3],
	"B07-kraken": ["tide", 4.0, 5],
	"B08-minotaur": ["charge", 3.0, 5],
	"B09-glacier": ["frost", 5.0, 4],
	"B10-dragon": ["embers", 4.0, 5],
}
var failures: Array[String] = []
var g: Node3D
var battle: Node3D
var tower: Dictionary
var model: String
var finished := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(model + " " + message)
		push_error(failures.back())

func place() -> Dictionary:
	for p in [Vector2(4,4), Vector2(-4,4), Vector2(4,-4), Vector2(-4,-4), Vector2(6,4)]:
		g.position_xz = p + Vector2.DOWN * 2.7
		var plan: Dictionary = g.build.snap("turret", p, 0)
		if g.build._placement(plan, "", false) == "" and not g.build._finish_ground(plan, false).is_empty():
			return g.build.records[plan.id]
	return {}

func spawn(skin: String, point: Vector2) -> Dictionary:
	battle._spawn({"portal":0, "type":"runner", "x":point.x, "z":point.y, "bestiary":skin})
	battle.spawn_index += 1
	var unit: Dictionary = battle.enemies.back()
	check(unit.bestiary == skin, "spawn changed identity")
	return unit

func ticks(count: int) -> void:
	for i in count:
		g.now += STEP
		battle.tick(STEP)

func events(kind: String, boss: Dictionary) -> Array:
	return g.events.filter(func(e): return e.kind == kind and e.get("source","") == boss.id)

func in_range(unit: Dictionary, active: bool) -> void:
	# Aim at one real enemy outside 75%, but well inside normal bolt range.
	var origin := Vector2(tower.x,tower.z)
	var profile: Dictionary = g.build.upgrades.profile("turret", tower.get("branch",""))
	var radius: float = g.build.upgrades.bolt_range(tower,profile) * .875
	var saved: Array = battle.enemies.duplicate()
	var at: Vector2 = unit.at
	battle.enemies.assign([unit])
	var clear := false
	for i in 32:
		unit.at = origin + Vector2.RIGHT.rotated(i * TAU / 32.0) * radius
		if not battle._can_shoot(tower,origin,unit): continue
		clear = true
		check(battle._target(tower).is_empty() == active, "incorrect ballista range")
		break
	check(clear, "no clear test shot")
	unit.at = at
	battle.enemies.assign(saved)

func stride(unit: Dictionary) -> float:
	var test := unit.duplicate()
	test.stun = 0.0
	test.route = PackedVector2Array()
	test.point = 0
	var at: Vector2 = test.at
	battle._enemy(test, STEP)
	return at.distance_to(test.at)

func effect(key: String, unit: Dictionary, active: bool) -> void:
	var hp := int(unit.hp)
	match key:
		"rebirth":
			battle._damage(unit,hp,Vector2.ZERO,false)
			if active:
				check(unit.hp == ceili(.30*unit.max_hp) and unit.get("revived",false), "revival HP")
				check(not unit.has("rebirth_until"), "revival not consumed")
			else:
				check(unit.hp == 0, "expired revival still worked")
		"shell", "frost":
			var hit := ceili(unit.max_hp * .20) + 2
			battle._damage(unit,hit,Vector2.ZERO,false)
			var blocked := 0
			if active: blocked = hit if key == "shell" else ceili(unit.max_hp * .20)
			check(unit.hp == hp - hit + blocked, "incorrect absorption")
			battle._damage(unit,1,Vector2.ZERO,false)
			check(unit.hp == hp - hit - 1 + blocked, "spent shield absorbed again")
		"sap":
			check(unit.hp == (20 if active else 20 + 3 * ceili(.05 * unit.max_hp)), "wrong healing")
		"eclipse":
			in_range(unit, active)
		"tide":
			if active: check(not unit.has("slow_until"), "existing slow survived impact")
			unit.slow_until = battle.elapsed + 4
			ticks(1)
			check(unit.has("slow_until") != active, "slow immunity")
			unit.erase("slow_until")
		"charge":
			var standard := unit.duplicate()
			standard.erase("charge_until")
			var speed := stride(standard)
			check(speed > .001 and absf(stride(unit) / speed - (1.3 if active else 1.0)) < .002, "march speed")
		"embers":
			var before := int(tower.hp)
			var carry := int(battle.damage_remainders.get("building:"+str(tower.id), 0))
			battle._structure_hit(tower,unit)
			var raw := roundi(unit.stats.damage * float(unit.stats.get("siege",1.0)))
			if active: raw = roundi(1.3 * raw)
			check(before - tower.hp == floori(carry / 40000.0 + raw * 1.25), "structure damage")
			tower.hp = before

func test() -> void:
	var key: String = CASES[model][0]
	var duration: float = CASES[model][1]
	var cap: int = CASES[model][2]
	var field := key + "_until"
	var origin := Vector2(tower.x,tower.z) + Vector2(5,2)
	var boss := spawn(model,origin)
	check(boss.threat == 6 and boss.node.skill != null, "missing boss controller")
	var skill: Node3D = boss.node.skill
	var far := spawn("01-drummer",origin + Vector2.RIGHT * 10)
	var excluded := spawn("01-drummer",origin + Vector2.DOWN * 2)
	excluded.warlord = true
	for mob in [far,excluded]:
		mob.stun = 30.0
		mob.hp = 20
	# Hero, commander, boss and out-of-range troops are not eligible. Probe
	# before spawning any eligible targets. The eclipse ballista is out of range.
	g.position_xz = origin + Vector2.LEFT
	var saved_x: float = tower.x
	tower.last_shot = battle.elapsed + 100.0
	tower.x = origin.x + 14.0
	check(not battle.boss_combat.step(battle,boss,STEP), "cast without a legal target")
	tower.x = saved_x
	if key == "eclipse":
		var saved_hp := int(tower.hp)
		tower.hp = 0
		check(skill._targets(battle,boss,skill.POWERS[model]).is_empty(), "selected a destroyed tower")
		tower.hp = saved_hp
		tower.type = "wall"
		check(skill._targets(battle,boss,skill.POWERS[model]).is_empty(), "selected a wall")
		tower.type = "turret"
	boss.stun = .21
	ticks(5)
	boss.stun = 0.0
	var allies := []
	for i in cap + 1:
		var mob := spawn("01-drummer",origin + Vector2(2.5,i - 2))
		mob.stun = 30.0
		mob.hp = 20 if key == "sap" else mob.max_hp
		if key == "tide": mob.slow_until = battle.elapsed + 8.0
		allies.append(mob)
	var target: Dictionary = tower if key == "eclipse" else allies[0]
	# Test exclusions on the live selector before the first legal cast.
	var probe: Dictionary = allies[0]
	var original_hp := int(probe.hp)
	probe.hp = 0
	check(not skill._targets(battle,boss,skill.POWERS[model]).has(probe), "selected a dead unit")
	probe.hp = original_hp
	probe.lab = true
	check(not skill._targets(battle,boss,skill.POWERS[model]).has(probe), "selected a lab target")
	probe.erase("lab")
	match key:
		"sap":
			probe.hp = probe.max_hp
			check(not skill._targets(battle,boss,skill.POWERS[model]).has(probe), "selected a healthy unit")
			probe.hp = original_hp
		"charge":
			var family: String = probe.family
			probe.family = "flyer"
			check(not skill._targets(battle,boss,skill.POWERS[model]).has(probe), "selected a flyer")
			probe.family = family
		"rebirth":
			probe.revived = true
			check(not skill._targets(battle,boss,skill.POWERS[model]).has(probe), "selected a previously revived unit")
			probe.erase("revived")
	var hp := int(g.hp)
	var hearth := int(battle.fire)
	ticks(1)
	var start := float(battle.elapsed)
	check(skill.is_casting() and boss.node.player.current_animation == "Skill", "skill did not start")
	ticks(21)
	check(not target.has(field) and events("bossGrant",boss).is_empty(), "premature impact")
	ticks(1)
	check(target.has(field), "no impact at 1.1s")
	check(absf(float(target.get(field,0.0)) - battle.elapsed - duration) < .001, "wrong duration")
	check(not far.has(field) and not excluded.has(field) and not boss.has(field), "ineligible target")
	check(not allies.back().has(field), "target cap exceeded")
	check(tower.has(field) == (key == "eclipse"), "wrong tower target")
	var count := 1 if key == "eclipse" else cap
	check(events("bossGrant",boss).size() == count, "incorrect grant count")
	for i in cap:
		check(allies[i].has(field) == (key != "eclipse"), "incorrect ally selection")
	effect(key,allies[0],true)
	# Keep the boss in range without disabling its cooldown or cast logic.
	boss.stats.speed = 0.0
	g.position_xz = Vector2(-14,-14)
	ticks(22)
	check(not skill.is_casting(), "skill did not finish")
	if key == "sap":
		check(allies[0].hp == 20 + ceili(.05 * allies[0].max_hp), "first healing tick")
	for i in 200:
		if battle.elapsed - start >= 9.86: break
		ticks(1)
	check(events("bossCast",boss).size() == 1, "premature second cast")
	check(g.hp == hp and battle.fire == hearth, "rally damaged hero or hearth")
	# Use an untouched unit for expiration, not one whose shield was spent.
	effect(key,allies[1],false)
	ticks(5)
	check(skill.is_casting() and events("bossCast",boss).size() == 2, "missing recast after ten seconds")
	if events("bossCast",boss).size() == 2:
		var second: float = events("bossCast",boss)[1].time
		check(absf(second - start - 10.0) <= STEP + .001, "wrong cooldown")
	battle._damage(boss,boss.hp,origin,false)
	check(not skill.is_casting() and boss.node.player.current_animation == "Death", "death failed to cancel cast")
	ticks(25)
	check(events("bossGrant",boss).size() == count, "extra impact after death")
	print("RALLY ",model," power=",key," targets=",count," duration=",duration)
	finished += 1
	for foe in battle.enemies: foe.node.queue_free()
	battle.enemies.clear()
	tower.erase(field)

func run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort.menu.mode_buttons[MODE.ID].pressed.emit()
	g = fort.session
	g.updating = false
	g.arcade_horde.auto_spawn = false
	battle = g.siege
	tower = place()
	check(not tower.is_empty(), "ballista placement")
	if not tower.is_empty() and battle.begin():
		for id in CASES:
			model = id
			test()
	check(finished == CASES.size(), "not all encounters completed")
	fort._leave_live()
	await process_frame
	print("RALLY Frontier cases=",finished," failures=",failures)
	quit(0 if failures.is_empty() else 1)
