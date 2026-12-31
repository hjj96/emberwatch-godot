extends SceneTree
## Compare the same live volley before and after consuming individual boosts.
const AIM = preload("res://tests/aim_fixture.gd")
const MAIN := preload("res://scenes/main_mode.gd")
const AT := Vector2(4,4)
const BONUS := {"damage":50,"range":100,"rate":100}
var g: Node3D
var siege: Node3D
var combat: Node3D
var rig: Dictionary
var failures := PackedStringArray()
var tested := 0
var status_duration := 0.0
var kills_by_tower := {}

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, why: String) -> void:
	if ok: return
	failures.append("%s/%s %s" % [g.map_id,rig.forge_id,why])
	push_error(failures[-1])

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live(MAIN.MAP_ID,MAIN.ID)
	g = fort.session
	g.updating = false
	siege = g.siege
	siege.phase = "wave"
	combat = g.battle_forge.combat
	g.battle_forge.grant_base("turret")
	g.position_xz = AT + Vector2.DOWN*2
	g.battle_forge.place_base("turret",AT)
	if g.build.records.is_empty() or not g.experience:
		push_error("Missing slot or experience")
		quit(1)
		return
	rig = g.build.records.values()[0]
	for recipe in combat.rules.patterns:
		rig.forge_board = recipe.row.grid.replace("*","K")
		rig.type = g.battle_forge.BASES[rig.forge_board[4]]
		rig.forge_id = recipe.row.id
		rig.forge_alternate = recipe.alternate
		combat.fit_model(rig)
		_compare()
		tested += 1
		if tested % 10 == 0: await process_frame
	var support := kills_by_tower.values().count(0)
	check(kills_by_tower.size()==95 and support==14,"expected 81 damaging and 14 support towers")
	fort._leave_live()
	await process_frame
	print("XP TOWERS patterns=",tested," towers=",kills_by_tower.size()," support=",support," failures=",failures.size())
	quit(0 if failures.is_empty() and tested == 98 else 1)

func _status_key(id: int) -> String:
	if id in combat.ICE_TOWERS: return "forge_ice"
	if id in combat.FIRE_TOWERS: return "forge_burn"
	return ""

func _compare() -> void:
	rig.erase("boosts")
	var cycle := _cycle()
	for stat in BONUS:
		g.battle_forge.grant_boost({"stat":stat,"percent":BONUS[stat]})
	check(is_equal_approx(_cycle(),cycle),"unspent cards changed reload")
	var damage := _fire()
	var base_duration := status_duration
	# Measure the damage card alone: increasing range can bring more
	# targets into the initial eruptions of the volcano.
	check(g.battle_forge.apply_boost(rig.id,g.experience.boosts.front()),"damage rejected")
	var improved := _fire()
	if not _status_key(rig.forge_id).is_empty():
		check(damage==0 and improved==0,"support shot dealt damage")
		check(base_duration>0 and is_equal_approx(status_duration,base_duration*1.50),"damage card extends status")
		rig.branch = "power"
		var powered := _fire()
		rig.erase("branch")
		check(powered==0 and is_equal_approx(status_duration,base_duration*1.50+.35),"power extends status by 0.35 s")
	else:
		# Splash hits, poison and chain hops round independently.
		check(damage > 0 and improved >= damage*1.35 and improved <= damage*1.65,
			"damage %d -> %d" % [damage,improved])
	for i in 2:
		check(g.battle_forge.apply_boost(rig.id,g.experience.boosts.front()),"boost rejected")
	_reset()
	check(is_equal_approx(_cycle(),cycle/2.0),"rate")
	if rig.forge_id > 3:
		check(is_equal_approx(combat.reach(rig,rig.forge_id),combat.ATTACKS[rig.forge_id][3]*.70*2.0),"range")
	if rig.forge_id in [1,2,3,4,8,12]:
		_check_reach()
	if rig.forge_id == 57:
		_reset()
		_spawn(AT+Vector2(9.5,0))
		check(AIM.wait_for_shot(siege,rig),"volcano did not acquire distant target")
		for i in 16:
			siege.elapsed += .1
			combat.tick()
		check(siege.enemies[0].hp==10000 and siege.enemies[0].get("forge_burn",0.0)>siege.elapsed,
			"distant target must burn without direct volcano damage")
	if rig.forge_id == 1: _check_kill()
	_check_rewards()
	_reset()

func _check_kill() -> void:
	_reset()
	_spawn(AT+Vector2(5,0))
	var enemy: Dictionary = siege.enemies[0]
	# Snapshot the attack before changing the tower during projectile flight.
	rig.branch = "power"
	enemy.hp = 19
	rig.boosts = {"damage":50}
	check(AIM.wait_for_shot(siege,rig,.016),"kill shot not launched")
	rig.erase("boosts")
	if siege.arcade_volley:
		for i in 12: siege.arcade_volley.tick(.025)
	check(enemy.hp == 0 and g.experience.xp == 0,"tower kill paid XP before arrival")
	g.experience.tick(2.0)
	check(g.experience.xp == g.experience.XP_PER_KILL,"tower kill did not grant XP")
	rig.erase("branch")

func _check_rewards() -> void:
	rig.erase("boosts")
	var xp: int = g.experience.xp
	var level: int = g.experience.level
	var index: int = siege.spawn_index
	var kills: int = siege.kills
	var reserve: float = g.arcade_horde.sections
	_fire(true)
	var dead := 0
	var earned := 0
	for foe in siege.enemies:
		if foe.hp > 0: continue
		dead += 1
		earned += g.experience.reward_for(foe.threat)
		siege._damage(foe,1,foe.at,false) # A late hit must not pay twice.
	kills_by_tower[rig.forge_id] = dead
	check((dead==0)==(not _status_key(rig.forge_id).is_empty()),"unexpected lethal volley result")
	check(g.arcade_horde.sections==reserve and g.experience.xp==xp,"no sections and deferred XP")
	g.experience.tick(2.0)
	# A multi-kill can now cross the first level boundary.
	var total: int=g.experience.xp-xp
	for crossed in range(level,g.experience.level): total+=g.experience.level_cost(crossed)
	check(siege.kills-kills==dead and total==earned,"one XP reward per kill")
	check(g.arcade_horde.sections==reserve,"XP absorption changed wall stock")
	g.experience.xp=xp
	g.experience.level=level
	g.experience.pending=0
	g.experience.choices.clear()
	siege.spawn_index = index # Preserve the normal samples' palette sequence.

func _cycle() -> float:
	if rig.forge_id == 1: return siege._bolt_cycle(rig,g.build.upgrades.profile("turret"))
	if rig.forge_id <= 3: return siege.heavy._cycle(rig)
	return combat._cooldown(rig,rig.forge_id)

func _reset() -> void:
	for foe in siege.enemies: foe.node.queue_free()
	siege.enemies.clear()
	siege.heavy.reset()
	if siege.arcade_volley: siege.arcade_volley.reset()
	combat.reset()
	rig.ammo = 6
	rig.last_shot = -100.0
	rig.erase("aim_again")
	siege.elapsed = 3.0

func _spawn(at: Vector2, hp := 10000) -> void:
	var entry := {"portal":0,"type":"orc","x":at.x,"z":at.y,"hp":hp}
	if hp==1: entry.palette = "Moss"
	siege._spawn(entry)
	siege.spawn_index += 1

func _fire(lethal := false) -> int:
	_reset()
	status_duration = 0.0
	var status := _status_key(rig.forge_id)
	var hp := 1 if lethal else 10000
	var rear := Vector2(9,0) if rig.forge_id==62 else Vector2(6.7,.3)
	for offset in [Vector2(6,0),Vector2(5.2,0),Vector2(6,1.62),rear]:
		var at: Vector2 = AT+offset*(.7 if rig.forge_id==57 else 1.)
		# Give the drakkar's rear volley a clear line past the scenery.
		if rig.forge_id==62: at = AT+(offset-Vector2.RIGHT).rotated(PI*.25)
		_spawn(at,hp)
	if rig.forge_id <= 3:
		check(AIM.wait_for_shot(siege,rig,.016),"missing base tower shot")
	else:
		check(AIM.face(rig,siege.enemies[0]),"failed to aim before damage sample")
		combat.launch(rig,siege.enemies[0])
	# Let only this shot and all of its secondary effects finish.
	rig.ammo = 0
	rig.forge_probe = INF
	var dt := .025 if lethal else .1
	for i in (200 if lethal else 45):
		siege.elapsed += dt
		if siege.arcade_volley: siege.arcade_volley.tick(dt)
		siege.heavy.tick(dt)
		combat.tick()
		if not status.is_empty():
			for foe in siege.enemies:
				status_duration = maxf(status_duration,float(foe.get(status,0.0))-siege.elapsed)
	var total := 0
	for foe in siege.enemies: total += hp-int(foe.hp)
	return total

func _check_reach() -> void:
	_reset()
	_spawn(AT+Vector2(18,0))
	_spawn(AT+Vector2(18,.5))
	var visible := false
	for i in 24:
		var ray := Vector2.RIGHT.rotated(TAU*i/24.0)
		siege.enemies[0].at = AT+ray*18
		siege.enemies[1].at = AT+ray*18+ray.orthogonal()*.5
		if _targeted():
			visible = true
			break
	check(visible,"extended range")
	rig.erase("boosts")
	check(not _targeted(),"unboosted range")

func _targeted() -> bool:
	if rig.forge_id == 1: return not siege._target(rig).is_empty()
	if rig.forge_id <= 3: return not siege.heavy.closest_target(rig).is_empty()
	return not combat._target(rig,rig.forge_id).is_empty()
