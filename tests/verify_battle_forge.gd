extends SceneTree
## Exercise the same run-local inventory, construction and damage paths as play.
const AIM = preload("res://tests/aim_fixture.gd")
var errors: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)
		push_error(message)

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort.menu.mode_buttons.arcade_horde.pressed.emit()
	var g: Node3D = fort.session
	check(g.map_id==preload("res://scenes/main_mode.gd").MAP_ID,"wrong map")
	g.updating = false
	var siege: Node3D = g.siege
	var forge: Node = g.battle_forge
	var combat: Node3D = forge.combat
	var sections: int = g.arcade_horde.sections
	check(forge.starter_id in [1,2,3] and forge.hand.size()==1 and forge.card_count(forge.starter_id)==1, "one starter tower")
	forge.clear_hand() # Earn the tower and a level card exclusively through level-ups below.
	var xp: Node = g.experience
	xp._rng.seed = 430
	for i in 200:
		xp.xp = xp.required() - xp.XP_PER_KILL
		xp.award_kill()
		var picks := 0
		for slot in xp.choices.size():
			if xp.choices[slot].stat=="level" and xp.choose(slot):
				picks+=1
				break
		for slot in xp.choices.size():
			if xp.choices[slot].stat!="base": continue
			var tower: int = xp.choices[slot].tower
			var count: int = forge.card_count(tower)
			check(xp.choose(slot) and forge.card_count(tower)==count+1,"earned the selected tower")
			picks += 1
			if picks==2: break
		if picks==1:
			var bonus: int=xp.choices.find_custom(func(c): return c.stat not in ["base","walls"])
			check(bonus>=0 and xp.choose(bonus),"take an upgrade beside the sole tower")
		check(picks>=1 and xp.pending==0,"draft complete with at least one tower")
		if forge.card_count(1)>0 and xp.boosts.any(func(card): return card.stat=="level"): break
	check(forge.card_count(1)>0 and xp.boosts.any(func(card): return card.stat=="level"),"earn ballista and level card from level-ups")
	check(siege.begin(),"start wave")
	siege.elapsed = 2.01
	var hand: Dictionary = forge.hand.duplicate()
	forge.open()
	var book: Control = forge.workbench
	book.select_tower(7)
	check(paused and book.active==7,"inspect fire ballista during combat")
	forge.close()
	check(not paused and forge.hand==hand and forge.pending.is_empty(),"tower book is read-only")
	forge.select_arcade_rig("turret")
	forge.place(Vector2.ZERO,0)
	check(forge.hand==hand and not forge.pending.is_empty(),"failed placement preserves cards")
	g.build.hide_selection()
	check(forge.hand==hand and forge.pending.is_empty(),"cancel placement")
	forge.select_arcade_rig("turret")
	for p in [Vector2(4,4),Vector2(-4,4),Vector2(4,-4),Vector2(-4,-4),Vector2(6,4)]:
		forge.place(p,0)
		if forge.pending.is_empty(): break
	hand.B -= 1
	check(forge.pending.is_empty() and forge.hand==hand and sections==g.arcade_horde.sections,"successful placement spends one card")
	if g.build.records.is_empty():
		quit(1)
		return
	var rig: Dictionary = g.build.records.values()[0]
	var origin := Vector2(rig.x,rig.z)
	g.position_xz = origin + Vector2.DOWN*2
	var old_model: Node3D = rig.node
	var level_card: Dictionary=xp.boosts.filter(func(card): return card.stat=="level").front()
	check(forge.apply_boost(rig.id,level_card),"level up ballista")
	check(forge.hand==hand and sections==g.arcade_horde.sections and rig.forge_id==16 and rig.node!=old_model,
		"level replaces the model and preserves all tower cards")
	var heading := Vector2.RIGHT
	for i in 12:
		var step := Vector2.RIGHT.rotated(TAU*i/12.0)
		var aim := origin+step*4.5
		if not g._blocked(aim,aim,0,.4) and siege.projectile_clear(siege._muzzle(rig,1.5),siege._world(aim,.8),rig.id):
			heading = step
			break
	var checks := 0
	for recipe in combat.rules.patterns:
		var row: Dictionary = recipe.row
		var id: int = row.id
		for foe in siege.enemies:
			if is_instance_valid(foe.node): foe.node.queue_free()
		siege.enemies.clear()
		combat.reset()
		siege.heavy.reset()
		siege.arcade_volley.reset()
		var layout: String = row.grid.replace("*","P")
		rig.type = forge.BASES[layout[4]]
		rig.forge_board = layout
		rig.forge_id = id
		rig.forge_alternate = recipe.alternate
		rig.ammo = 6
		rig.last_shot = -100.0
		rig.erase("forge_probe")
		rig.erase("aim_again")
		siege.elapsed = 3.0
		combat.fit_model(rig)
		var target := origin+heading*(4.0 if id==57 else 6.0)
		for i in 4:
			var p := target+heading*((i-1)*.86)+heading.orthogonal()*(.38*(i%2))
			if id == 62 and i == 3: p = target + heading*3.0 # Rear line under the broadside.
			if recipe.alternate and i == 2:
				p = target + heading.orthogonal()*1.62
			siege._spawn({"portal":0,"type":"orc","x":p.x,"z":p.y,"hp":1000})
		var before: int = g.events.size()
		if id <= 3:
			check(AIM.wait_for_shot(siege,rig,.016),"initial shot for %d" % id)
		else:
			check(AIM.face(rig,siege.enemies[1]),"aim for %d" % id)
			combat.launch(rig,siege.enemies[1])
		for i in 28:
			siege.elapsed += .16
			if id <= 3:
				siege.arcade_volley.tick(.16)
				siege.heavy.tick(.16)
			else:
				combat.tick()
		var damage := 0
		for foe in siege.enemies:
			damage += 1000-int(foe.hp)
		if id in combat.ICE_TOWERS or id in combat.FIRE_TOWERS:
			var status := "forge_ice" if id in combat.ICE_TOWERS else "forge_burn"
			check(damage == 0 and siege.enemies.any(func(foe): return foe.has(status)),"status without damage %d" % id)
		else:
			check(damage > 0,"%d%s failed to damage an enemy" % [id,"a" if recipe.alternate else ""])
		check(g.events.size() > before,"no firing events for %d" % id)
		check(is_instance_valid(rig.node) and rig.ammo==6,"invalid model or arcade ammo for %d" % id)
		if id == 65:
			var line_hits: Array = g.events.slice(before).filter(func(event): return event.kind=="forgeImpact" and event.mode=="line" and event.hits>=2)
			check(line_hits.size()>=2,"Fenrir beam and aftershock hit the column")
		checks += 1
		await process_frame
	fort._leave_live()
	await process_frame
	print("BATTLE FORGE ",checks," attack patterns, live damage, rewards, placement, levels, models ok=",errors.is_empty())
	quit(0 if errors.is_empty() else 1)
