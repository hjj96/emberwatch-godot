extends "res://tests/verify_tower_balance.gd"
## One launch per trial. Count distinct wounded actors, not hit events, across
## the initial impact and all secondary strikes, tethers and delayed reactions.
const RESONANCE = preload("res://scenes/forge_resonance.gd")
const PACK_SIZE := 16

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	g = fort.session
	g.updating = false
	g.position_xz = AT + Vector2.DOWN*2
	siege = g.siege
	siege.phase = "wave"
	combat = g.battle_forge.combat
	g.battle_forge.grant_card(1)
	var token: String = g.battle_forge.place_card(1,AT)
	if token.is_empty():
		push_error("Missing artillery site")
		quit(1)
		return
	rig = g.build.records[token]
	for id in range(66,96):
		_equip(id)
		for count in [1,PACK_SIZE]:
			_volley(id,count)
			tested += 1
		if id % 6 == 0: await process_frame
	for id in [73,75,79,81,82,83,84,86,87,91,93,95]:
		_equip(id)
		var inert := _reaction(id,false)
		var active := _reaction(id,true)
		if id==86:
			check(active.y<inert.y and active.x<inert.x,"early bell must be quicker and weaker")
		elif id in [93,95]:
			check(active.x-inert.x==14,"tether must pass one wound without recursion")
		else:
			check(active.x>inert.x,"did not react to trigger")
	_test_crossing()
	_test_spikes()
	_test_rebirth()
	_reset()
	fort._leave_live()
	await process_frame
	print("RESONANCE towers=30 volleys=",tested," reactions=12, flank spikes and rebirth failures=",failures.size())
	quit(0 if failures.is_empty() and tested==60 else 1)

func _test_crossing() -> void:
	_equip(91)
	_reset()
	combat.fit_model(rig)
	for side in [0,1,-1]: _spawn(AT+Vector2(6,side),HEALTH)
	var focus: Dictionary = siege.enemies[0]
	check(AIM.face(rig,focus),"turn the mask toward the centre")
	combat.launch(rig,focus)
	rig.forge_probe = INF
	var crossed := false
	for frame in roundi(1.6/STEP):
		siege.elapsed += STEP
		combat.tick()
		# Switch flanks after the first beat. Locking the victims to their
		# first sector prevents both a missed hit and a second hit.
		if not crossed and siege.enemies.any(func(foe): return foe.hp<HEALTH):
			var first: Vector2 = siege.enemies[1].at
			siege.enemies[1].at = siege.enemies[2].at
			siege.enemies[2].at = first
			crossed = true
	check(crossed and siege.enemies[1].hp<HEALTH and siege.enemies[1].hp==siege.enemies[2].hp,
		"each crossing enemy receives exactly one drum beat")

func _volley(id: int, count: int) -> void:
	_reset()
	g.events.clear()
	combat.fit_model(rig)
	# Four ranks fit within the narrowest strip. The front orc is always
	# the primary target. Others are behind it for the flytrap's seed fan.
	for i in count:
		var offset := Vector2(6.0+.37*floorf(i/4.0),[0.0,.29,-.29,.58][i%4])
		_spawn(AT+offset,HEALTH)
	var main: Dictionary = siege.enemies[0]
	check(AIM.face(rig,main),"cannot turn to target")
	combat.launch(rig,main)
	rig.forge_probe = INF
	if combat.pending.size()!=1:
		check(false,"expected one initial projectile")
		return
	var contact: float = combat.pending[0].at
	var expected := mini(count,RESONANCE.LIMIT[id])
	var note := " (%d actors)" % count
	var damaged := 0
	# Advance only siege time, leaving orcs stationary. Six seconds allow the
	# three-second bell mark and lingering poison to expire without a reset.
	for frame in roundi(6.0/STEP):
		siege.elapsed += STEP
		combat.tick()
		if combat.pending.size()>PACK_SIZE:
			check(false,"unbounded follow-up queue"+note)
			return
		damaged = 0
		for foe: Dictionary in siege.enemies:
			if foe.hp<HEALTH: damaged += 1
		if damaged>0 and siege.elapsed<contact:
			check(false,"damage before impact"+note)
			return
		if damaged>expected:
			check(false,"exceeded target limit"+note)
			return
	check(main.hp<HEALTH,"missed primary target"+note)
	check(damaged==expected,"wounded %d, expected %d" % [damaged,expected]+note)
	check(g.events.filter(func(e): return e.kind=="forgeLaunch").size()==1,"unexpected repeat launch"+note)
	check(g.events.any(func(e): return e.kind=="forgeImpact" and e.tower==id),"no contact event"+note)
	check(combat.pending.is_empty() and combat.dots.is_empty() and combat.resonance.watching.is_empty()
		and combat.resonance.links.is_empty(),"unresolved effects"+note)

# Compare identical formations over the whole cycle. Return the total
# damage excluding the external wound, and the frame of the last hit.
func _reaction(id:int,action:bool) -> Vector2i:
	_reset()
	g.events.clear()
	combat.fit_model(rig)
	for i in 8:
		_spawn(AT+Vector2(6+.37*floorf(i/4.),[0,.29,-.29,.58][i%4]),HEALTH)
	if action:
		if id==75: siege.enemies[0].forge_ice=10.
		if id==82: combat.resonance.excess+=45
		if id==83: combat.resonance.structure_hits+=1
		if id==91: g.hit_at=g.now+1
	check(AIM.face(rig,siege.enemies[0]),"aim")
	combat.launch(rig,siege.enemies[0])
	rig.forge_probe=INF
	var t=0
	var total=0
	var before_echo:=0
	for frame in 240:
		siege.elapsed+=STEP
		if action and frame==29:
			for foe in siege.enemies:
				if id in [73,79]: foe.at+=Vector2(.7,0)
				if id in [81,84]: foe.hero_swing={"start":siege.elapsed,"contact":siege.elapsed+.5}
				if id==86: foe.at+=Vector2(6.,0)
				if id==87: foe.at+=Vector2(0,-.8)
			if id in [93,95]:
				before_echo=siege.enemies[1].hp
				siege._damage(siege.enemies[0],14,AT,false)
		combat.tick()
		if action and frame==35 and id in [93,95]:check(siege.enemies[1].hp == before_echo - 14,"next wound echoed exactly once")
		var dmg=0
		for foe in siege.enemies: dmg+=HEALTH-foe.hp
		if dmg!=total:
			total=dmg
			t=frame
	check(combat.pending.is_empty() and combat.dots.is_empty() and combat.resonance.watching.is_empty() and combat.resonance.links.is_empty() and combat.resonance.rebirths.is_empty(),"unresolved")
	if action and id in [93,95]:total-=14
	return Vector2i(total,t)

func _advance(steps:int) -> void:
	for i in steps:
		siege.elapsed+=STEP
		combat.tick()

func _test_spikes() -> void:
	_equip(90)
	for y in [0.,-2.7,2.7,5.1]: _spawn(AT+Vector2(6.,y),HEALTH)
	check(AIM.face(rig,siege.enemies[0]),"comet aim")
	combat.launch(rig,siege.enemies[0])
	rig.forge_probe=INF
	_advance(24)
	for i in 3: check(siege.enemies[i].hp<HEALTH,"missed column or flank")
	check(siege.enemies[3].hp==HEALTH,"spike exceeded radius")

func _test_rebirth() -> void:
	_equip(95)
	g.events.clear()
	for y in [0.,-1.,4.,-5.]: _spawn(AT+Vector2(6.,y),HEALTH)
	check(AIM.face(rig,siege.enemies[0]),"phoenix aim")
	combat.launch(rig,siege.enemies[0])
	rig.forge_probe=INF
	_advance(28)
	# The first to die is not the first target in the array.
	var fallen:Dictionary = siege.enemies[2]
	var far:Dictionary = siege.enemies[3]
	siege._damage(fallen,HEALTH,AT,false)
	siege._damage(siege.enemies[0],HEALTH,AT,false)
	_advance(6)
	var hp:int = far.hp
	_advance(32)
	check(g.events.any(func(e): return e.kind=="forgeImpact" and e.get("phase")=="burst" and e.at==fallen.at),"wrong rebirth point")
	check(far.hp==hp,"rebirth hit a target outside the new circle")
	check(combat.resonance.rebirths.is_empty(),"leaked rebirth")
