extends "res://tests/verify_xp_towers.gd"
## Exercise real card fusions and siege damage, including the empty-lane case.
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const BURST = preload("res://scenes/fusion_burst.gd")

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
	if not combat.fx.visible_fx: combat.fx.setup(combat,true)
	g.position_xz = AT+Vector2.DOWN*2
	g.battle_forge.grant_card(1)
	var token: String = g.battle_forge.place_card(1,AT)
	rig = g.build.records[token]
	_check_volleys()
	_check_deferred()
	for id in RECIPES.PAIRS:
		if RECIPES.chain(id).size()!=4: continue
		_check_cast(id)
		tested += 1
	check(tested==15,"missing legendary tower")
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	print("FUSION BURST legendary=",tested," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)

func _install(source: int) -> void:
	_reset()
	var kit: Dictionary = g.battle_forge._kit(source)
	rig.type = kit.type
	g.battle_forge._install(rig,kit)

func _fuse(result: int) -> void:
	var card: int = RECIPES.PAIRS[result][1]
	g.battle_forge.grant_card(card)
	check(g.battle_forge.fuse(rig.id,card) and rig.forge_id==result,"fusion %d"%result)
	check(not BURST.detail(result).is_empty(),"no bonus description")

func _check_volleys() -> void:
	rig.last_shot = siege.elapsed
	rig.boss_reload_shot = siege.elapsed
	rig.boss_reload_lag = 3.0
	_fuse(16)
	check(siege.boss_combat.ready(rig,siege.elapsed,10.0),"old cooldown")
	_fuse(31)
	var boosted := _fire()
	var normal := _fire()
	check(normal>0 and absf(boosted-1.5*normal)<4,"first volley damage")
	_install(7)
	_fuse(17)
	_fire()
	var duration := status_duration
	_fire()
	check(status_duration>0 and is_equal_approx(duration,1.5*status_duration),"first volley burn")

func _bursts() -> Array:
	return g.events.filter(func(e): return e.kind=="forgeImpact" and e.mode=="fusion")

func _check_deferred() -> void:
	_install(7)
	_fuse(17)
	check(rig.get("fusion_volley",false),"uncharged third tier")
	siege.phase = "prep"
	g.battle_forge.grant_card(11)
	var donor: String = g.battle_forge.place_card(11,AT+Vector2.DOWN*4)
	check(g.battle_forge.fuse_rigs(rig.id,donor) and rig.forge_id==32,"field fusion")
	check(not rig.has("fusion_volley"),"inherited third tier charge")
	combat.reset()
	siege.phase = "wave"
	combat.tick()
	check(_bursts().is_empty(),"spent on empty lane")
	_spawn(AT+Vector2(5,0))
	siege.boss_combat._rates[rig.node] = 0.0
	siege.elapsed += .2
	combat.tick()
	check(_bursts().is_empty(),"fired while stunned")
	siege.boss_combat.begin_tick()
	for i in 4:
		siege.elapsed += .2
		combat.tick()
	check(_bursts().size()==1,"missing or repeated deferred burst")

func _check_cast(id: int) -> void:
	_install(RECIPES.PAIRS[id][0])
	check(not rig.has("fusion_volley"),"directly installed third tier got a charge")
	var before := _bursts().size()
	for i in BURST.MAX_CONTACTS+1: _spawn(AT+Vector2(5+i*.1,0))
	var foe: Dictionary = siege.enemies[5]
	var other: Dictionary = siege.enemies[6]
	var at: Vector2 = foe.at
	if id==48: foe.forge_poison = siege.elapsed+2
	if id==65: foe.hp -= 1
	var hp: int = foe.hp
	_fuse(id)
	var events := _bursts()
	check(events.size()==before+1 and events.back().hits==BURST.MAX_CONTACTS,"one capped burst")
	check(not rig.has("fusion_burst"),"charge after release")
	if id in combat.FIRE_TOWERS:
		check(foe.hp==10000 and foe.get("forge_burn",0)>siege.elapsed,"support damage or missing burn")
	else:
		check(foe.hp<hp,"missing damage")
	if id in [48,65]:
		check(hp-foe.hp==2*(10000-other.hp),"conditional double damage")
	match id:
		32,95: check(foe.get("forge_burn",0)>siege.elapsed,"missing burn")
		43,48: check(foe.get("forge_poison",0)>siege.elapsed,"missing poison")
		45,46,49,57,61,64: check(foe.stun>0,"missing hold")
		47: check(foe.get("slow_until",0)>siege.elapsed,"missing slow")
		62: check(foe.get("forge_ice",0)>siege.elapsed,"missing freeze")
		63: check(foe.has("gust"),"missing launch")
		94: check(foe.at.x>at.x,"missing push")
	siege.elapsed += .19
	combat.fx._process(.19)
	var visible := 0
	for batch in combat.fx.batches: visible += batch.visible_instance_count
	check(visible>0,"missing cast FX")
