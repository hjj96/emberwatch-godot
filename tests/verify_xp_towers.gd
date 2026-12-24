extends SceneTree
## Compare the same live shot with and without a family's level-up bonuses.
const AT := Vector2(4,4)
const BONUS := {"damage":1.5,"range":1.25,"rate":1.25}
var g: Node3D
var siege: Node3D
var combat: Node3D
var rig: Dictionary
var failures := PackedStringArray()
var tested := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, why: String) -> void:
	if ok: return
	failures.append("%s/%s/%s %s" % [g.map_id,"arcade" if g.arcade_horde else "normal",rig.forge_id,why])
	push_error(failures[-1])

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for map in ["compact","frontier"]:
		for mode in ["normal","arcade_horde"]:
			fort._open_live(map,mode)
			g = fort.session
			g.updating = false
			siege = g.siege
			siege.phase = "wave"
			combat = g.battle_forge.combat
			g.battle_forge._submit("....B....",1,false)
			g.battle_forge.place(AT,0)
			if g.build.records.is_empty() or not g.experience:
				push_error("Missing slot or experience")
				quit(1)
				return
			rig = g.build.records.values()[0]
			for recipe in combat.rules.patterns:
				rig.forge_board = recipe.row.grid.replace("*","P")
				rig.type = g.battle_forge.BASES[rig.forge_board[4]]
				rig.forge_id = recipe.row.id
				rig.forge_alternate = recipe.alternate
				combat.fit_model(rig)
				_compare()
				tested += 1
				if tested % 10 == 0: await process_frame
			fort._leave_live()
			await process_frame
	print("XP TOWERS patterns=",tested," failures=",failures.size())
	quit(0 if failures.is_empty() and tested == 4*68 else 1)

func _compare() -> void:
	g.experience.bonuses.clear()
	var cycle := _cycle()
	# Bonuses from a different chassis must not leak into this shot.
	g.experience.bonuses["turret" if rig.type != "turret" else "cannon"] = BONUS
	check(is_equal_approx(_cycle(),cycle),"unrelated family changed reload")
	var damage := _fire()
	g.experience.bonuses.clear()
	g.experience.bonuses[rig.type] = BONUS
	_reset()
	check(is_equal_approx(_cycle(),cycle/1.25),"rate")
	if rig.forge_id > 3:
		check(is_equal_approx(combat.reach(rig,rig.forge_id),combat.ATTACKS[rig.forge_id][3]*1.25),"range")
	var improved := _fire()
	# Individual splash hits, damage-over-time and chain hops round independently.
	check(damage > 0 and improved >= damage*1.35 and improved <= damage*1.65,
		"damage %d -> %d" % [damage,improved])
	if rig.forge_id in [1,2,3,4,8,12]:
		_check_reach()
	if rig.forge_id == 1: _check_kill()
	_reset()

func _check_kill() -> void:
	_reset()
	_spawn(AT+Vector2(5,0))
	var enemy: Dictionary = siege.enemies[0]
	# The power branch fires for 60. One +12% damage card makes it lethal.
	rig.branch = "power"
	enemy.hp = 67
	g.experience.bonuses.turret = {"damage":1.12}
	siege._turrets(.016)
	g.experience.bonuses.clear()
	if siege.arcade_volley:
		for i in 12: siege.arcade_volley.tick(.025)
	check(enemy.hp == 0 and g.experience.xp == g.experience.XP_PER_KILL,"tower kill did not grant XP")
	rig.erase("branch")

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

func _spawn(at: Vector2) -> void:
	siege._spawn({"portal":0,"type":"orc","x":at.x,"z":at.y,"hp":10000})
	siege.spawn_index += 1

func _fire() -> int:
	_reset()
	for offset in [Vector2(6,0),Vector2(5.2,0),Vector2(6,1.62),Vector2(6.7,.3)]:
		_spawn(AT+offset)
	if rig.forge_id == 1: siege._turrets(.016)
	elif rig.forge_id <= 3: siege.heavy.tick(.016)
	else: combat.launch(rig,siege.enemies[0])
	# Let only this shot and all of its secondary effects finish.
	rig.ammo = 0
	rig.forge_probe = INF
	for i in 45:
		siege.elapsed += .1
		if siege.arcade_volley: siege.arcade_volley.tick(.1)
		siege.heavy.tick(.1)
		combat.tick()
	var total := 0
	for foe in siege.enemies: total += 10000-int(foe.hp)
	return total

func _check_reach() -> void:
	_reset()
	_spawn(AT+Vector2(19,0))
	_spawn(AT+Vector2(19,.5))
	var visible := false
	for i in 24:
		var ray := Vector2.RIGHT.rotated(TAU*i/24.0)
		siege.enemies[0].at = AT+ray*19
		siege.enemies[1].at = AT+ray*19+ray.orthogonal()*.5
		if _targeted():
			visible = true
			break
	check(visible,"extended range")
	g.experience.bonuses.clear()
	check(not _targeted(),"unboosted range")

func _targeted() -> bool:
	if rig.forge_id == 1: return not siege._target(rig).is_empty()
	if rig.forge_id <= 3: return not siege.heavy.closest_target(rig).is_empty()
	return not combat._target(rig,rig.forge_id).is_empty()
