extends "res://tests/verify_tower_balance.gd"
## Launch-time snapshots, capped rewards and hit geometry for the three
## projectile systems. Run with a graphical driver to check the bolt mesh too.

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	g = fort.session
	g.updating = false
	g.position_xz = AT + Vector2.DOWN*2
	siege = g.siege
	siege.begin()
	combat = g.battle_forge.combat
	var forge: Node = g.battle_forge
	forge.clear_hand()
	forge.grant_card(1)
	var token: String = forge.place_card(1,AT)
	if token.is_empty():
		push_error("Missing artillery site")
		quit(1)
		return
	rig = g.build.records[token]
	for value in range(0,106):
		check(g.experience.valid_boost({"stat":"size","percent":value}) == (value in [30,60,100]),"invalid size step %d" % value)
	_bolts(forge)
	_heavy(forge)
	_forged(forge)
	for id in range(1,96):
		_equip(id)
		rig.erase("boosts")
		_grant(forge,100)
		check(is_equal_approx(g.build.upgrades.projectile_scale(rig),1.6),"size multiplier")
		var damage := _fire()
		if _status_key(id).is_empty():
			check(damage>0,"sized shot never reached the target")
		else:
			check(damage==0 and status_duration>0,"support role changed")
		if id%10==0: await process_frame
	fort._leave_live()
	fort.queue_free()
	await process_frame
	print("PROJECTILES pool, graze, size cap, artillery, 95 max-size profiles, errors=",failures.size())
	quit(0 if failures.is_empty() else 1)

func _grant(forge: Node, amount: int) -> void:
	var card := {"stat":"size","percent":amount}
	forge.grant_boost(card)
	check(forge.apply_boost(rig.id,card),"rejected legitimate size card")
	check(not forge.apply_boost(rig.id,card),"replayed size card")

func _bolts(forge: Node) -> void:
	_reset()
	_spawn(AT+Vector2(6,0))
	_spawn(AT+Vector2(6,.88))
	_spawn(AT+Vector2(6,1.32))
	_spawn(AT+Vector2(6,1.82))
	var foe: Dictionary = siege.enemies[0]
	var volley: Node = siege.arcade_volley
	check(AIM.face(rig,foe),"ballista facing")
	siege._shot(rig,foe,false)
	_grant(forge,30)
	var first: Dictionary = volley.bolts.front()
	check(is_equal_approx(first.projectile_scale,.8),"in-flight bolt size changed")
	if volley.streaks:
		var mesh: Transform3D = volley.streaks.get_instance_transform(first.slot)
		check(is_equal_approx(mesh.basis.x.length(),volley.WIDTH*.8),"original bolt mesh width")
	for i in 20: volley.tick(STEP)
	check(foe.hp<10000 and siege.enemies[1].hp==10000,"unboosted direct hit grazed a neighbour")
	check(is_equal_approx(g.build.upgrades.projectile_scale(rig),1.04),"30 percent of new base")
	check(volley.graze(foe,1.04).size()==1,"30 percent footprint")
	_grant(forge,60)
	check(rig.boosts["size"]==90 and is_equal_approx(g.build.upgrades.projectile_scale(rig),1.52),"additive size")
	_grant(forge,30)
	check(rig.boosts["size"]==100 and is_equal_approx(g.build.upgrades.projectile_scale(rig),1.6),"size cap")
	var spare: Dictionary = {"stat":"size","percent":100}
	forge.grant_boost(spare)
	check(not forge.compatible(rig,spare) and not forge.apply_boost(rig.id,spare) and forge.cards.has(spare),"spent above cap")
	forge.clear_hand()
	var prior: int = foe.hp
	siege._shot(rig,foe,false)
	var shot: Dictionary = volley.bolts.front()
	check(is_equal_approx(shot.projectile_scale,1.6),"boosted launch")
	for i in 20: volley.tick(STEP)
	check(foe.hp==prior-shot.damage and siege.enemies[1].hp==10000-roundi(shot.damage*.5) and
			siege.enemies[2].hp==siege.enemies[1].hp and siege.enemies[3].hp==10000,"primary, graze and clear target")
	var upgrade := {"stat":"level"}
	forge.grant_boost(upgrade)
	check(forge.apply_boost(rig.id,upgrade) and rig.forge_id==forge.LEVELS.next(1) and rig.boosts["size"]==100,"lost size on level up")

func _heavy(forge: Node) -> void:
	for id in [2,3]:
		_equip(id)
		rig.erase("boosts")
		var aim := AT+Vector2(6,0)
		_spawn(aim)
		check(AIM.face(rig,siege.enemies[0]),"artillery facing")
		var before: Dictionary = siege.heavy.plan(rig,aim)
		siege.heavy.launch(rig,before)
		_grant(forge,60)
		var after: Dictionary = siege.heavy.plan(rig,aim)
		siege.heavy.launch(rig,after)
		check(is_equal_approx(before.projectile_scale,.8) and is_equal_approx(after.projectile_scale,1.28),"heavy projectile sizes")
		check(is_equal_approx(before.area_scale,1.0) and is_equal_approx(after.area_scale,1.6) and before.aim==after.aim,"heavy launch snapshot")
		var weapon: Dictionary = g.build.upgrades.profile(rig.type)
		_spawn(aim+Vector2.DOWN*weapon.radius*1.25)
		var other: Dictionary = siege.enemies[1]
		siege.heavy.impact(before,before.dst,false)
		check(other.hp==10000,"vanilla blast footprint")
		siege.heavy.impact(after,after.dst,false)
		check(other.hp<10000,"enlarged blast missed new target")

func _forged(forge: Node) -> void:
	_equip(8)
	rig.erase("boosts")
	_spawn(AT+Vector2(6,0))
	var foe: Dictionary=siege.enemies[0]
	check(AIM.face(rig,foe),"forge facing")
	combat.launch(rig,foe)
	var prior: Dictionary=combat.pending.front()
	_grant(forge,100)
	combat.launch(rig,foe)
	var after: Dictionary=combat.pending.back()
	check(is_equal_approx(prior.projectile_scale,.8) and is_equal_approx(after.projectile_scale,1.6),"forge sizes")
	check(is_equal_approx(after.radius,prior.radius*2) and prior.range==after.range,"size changed firing range")
