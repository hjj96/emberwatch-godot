extends SceneTree
## Exercise the same run-local inventory, construction and damage paths as play.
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
	var coins: int = g.progress.coins
	check(forge.hand.is_empty(), "starting hand must be empty")
	var xp: Node = g.experience
	xp._rng.seed = 430
	for i in 600:
		xp.award_kill()
		if xp.pending:
			var choice: int = xp.choices.find_custom(func(card): return card.kind=="turret" and card.stat=="base")
			if choice < 0: choice = xp.choices.find_custom(func(card): return card.stat=="base")
			xp.choose(choice)
		if forge.base_count("turret") == 1: break
	check(forge.base_count("turret") == 1,"earn ballista from a level-up")
	check(siege.begin(),"start wave")
	siege.elapsed = 2.01
	forge.tick_wave()
	forge.tick_wave()
	check(forge.offers.size()==1 and forge.offers[0].size()==3,"first card choice appears once")
	var seen := {}
	for rune in forge.offers[0]:
		check(rune in ["F","M","Y","I","L"] and not seen.has(rune),"wave draft must offer three distinct runes")
		seen[rune] = true
	forge.open()
	var workbench: Control = forge.workbench
	check(paused and workbench._draft.visible,"open draft during combat")
	workbench._offer_cards[forge.offers[0].find("F")].pressed.emit()
	check(forge.hand.F==1 and forge.offers.is_empty() and not workbench._draft.visible,"take exactly one card")
	workbench._cards.F.pressed.emit()
	workbench._cells[1].pressed.emit()
	check(workbench.active==7 and not workbench._build_button.disabled,"craft flaming ballista")
	workbench._build_button.pressed.emit()
	check(not paused and forge.hand.B==1 and not forge.pending.is_empty(),"enter deployment with cards reserved")
	forge.place(Vector2.ZERO,0)
	check(forge.hand.B==1 and forge.hand.F==1 and not forge.pending.is_empty(),"failed placement preserves cards")
	g.build.hide_selection()
	check(forge.hand.B==1 and forge.hand.F==1 and forge.pending.is_empty(),"cancel placement")
	forge._submit(".F..B....",7,false)
	for p in [Vector2(4,4),Vector2(-4,4),Vector2(4,-4),Vector2(-4,-4),Vector2(6,4)]:
		forge.place(p,0)
		if forge.pending.is_empty(): break
	check(forge.pending.is_empty() and forge.hand.B==0 and forge.hand.F==0 and coins==g.progress.coins,"successful placement spends two cards")
	if g.build.records.is_empty():
		quit(1)
		return
	var rig: Dictionary = g.build.records.values()[0]
	var origin := Vector2(rig.x,rig.z)
	var heading := Vector2.RIGHT
	for i in 12:
		var step := Vector2.RIGHT.rotated(TAU*i/12.0)
		var aim := origin+step*4.5
		if not g._blocked(aim,aim,0,.4) and siege.projectile_clear(siege._muzzle(rig,1.5),siege._world(aim,.8),rig.id):
			heading = step
			break
	forge.original_rig = rig.id
	forge._submit("....B....",1,false)
	check(forge.hand.F==1 and forge.hand.B==0 and rig.forge_id==1,"refit refunds removed card, retains original base")
	forge.original_rig = ""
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
		var target := origin+heading*6.0
		for i in 4:
			var p := target+heading*((i-1)*.86)+heading.orthogonal()*(.38*(i%2))
			if recipe.alternate and i == 2:
				p = target + heading.orthogonal()*1.62
			siege._spawn({"portal":0,"type":"orc","x":p.x,"z":p.y,"hp":1000})
		var before: int = g.events.size()
		if id <= 3:
			siege._turrets(.016)
			siege.heavy.tick(.016)
		else:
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
	print("BATTLE FORGE ",checks," attack patterns, live damage, draft, placement, refunds, models ok=",errors.is_empty())
	quit(0 if errors.is_empty() else 1)
