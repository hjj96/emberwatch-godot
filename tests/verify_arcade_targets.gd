extends SceneTree
## Only the initial positions, health and shot timing are staged. Use the
## live combat, movement, collision and reservation code on Frontier.
const AIM = preload("res://tests/aim_fixture.gd")
const STEP := .025
const NEAR := Vector2(4,4)
const FAR := Vector2(-4,4)
var fort: Node3D
var g: Node3D
var raid: Node3D
var targets: RefCounted
var errors := 0

func _initialize() -> void: _run.call_deferred()

func _check(ok: bool, detail: String) -> bool:
	if not ok:
		errors += 1
		push_error(g.map_id+" "+detail)
	return ok

func _open(map_id: String) -> void:
	fort._open_live(map_id,"arcade_horde")
	g = fort.session
	g.updating = false
	g.arcade_horde.sections = 200
	for kind in g.battle_forge.BASES.values(): g.battle_forge.grant_base(kind,2)
	g.position_xz = Vector2(-1,5)
	raid = g.siege
	targets = g.arcade_horde.targets
	g.engineering.spawn_switch.button_pressed = true
	raid.begin()
	raid.opening.queue.clear()

func _spawn(at: Vector2, role := {}) -> Dictionary:
	# A Crest palette alone can turn a runner into an archer.
	var row := {"portal":0,"type":"orc","palette":"Moss","x":at.x,"z":at.y,"hp":1000}
	row.merge(role,true)
	raid.opening.queue.append(row)
	raid._spawn(row)
	raid.spawn_index += 1
	var foe: Dictionary = raid.enemies.back()
	foe.goal = Vector2.ZERO
	return foe

func _decision(delay := .8) -> void:
	g.now += delay
	g.arcade_horde.tick()

func _target(foe: Dictionary) -> String:
	return foe.get("siege_target","")

func _under_fire() -> void:
	var foe := _spawn(Vector2(4,9))
	for i in 12: g.tick(STEP,Vector2.ZERO)
	_check(foe.at.length()<Vector2(4,9).length() and _target(foe)=="","unguarded approach to hearth")
	var nearest: String = g.battle_forge.place_base("turret",NEAR)
	var distant: String = g.battle_forge.place_base("turret",FAR)
	if not _check(nearest!="" and distant!="","two live turrets"): return
	var first: Dictionary = g.build.records[nearest]
	var second: Dictionary = g.build.records[distant]
	for rig in [first,second]: _check(AIM.face(rig,foe),"aim before overlapping threats")
	raid._shot(second,foe,false)
	raid._shot(first,foe,false)
	_decision(.3)
	raid._guide(foe)
	_check(_target(foe)==nearest,"nearest of two actual attackers")
	# Let the orc recover from both bolts instead of repeatedly pushing it back.
	for rig in [first,second]: rig.last_shot = raid.elapsed+10.0
	for i in 240:
		g.tick(STEP,Vector2.ZERO)
		if first.hp<first.max_hp: break
	_check(first.hp<first.max_hp and second.hp==second.max_hp,"reached and hit the nearer rig")
	raid._structure_hit(first,foe,9999)
	_decision()
	raid._guide(foe)
	_check(not targets.owners.keys().any(func(key): return key.begins_with(nearest+"/")),"destroyed rig kept a slot")
	_decision(6.1)
	raid._guide(foe)
	_check(_target(foe)=="" and foe.goal==Vector2.ZERO and targets.owners.is_empty(),"return to hearth when threats expire")

func _reservations() -> void:
	var nearest: String = g.battle_forge.place_base("turret",NEAR)
	var distant: String = g.battle_forge.place_base("turret",FAR)
	if not _check(nearest!="" and distant!="","reservation fixtures"): return
	var owners: Array[Dictionary] = []
	for axis in [Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT,Vector2.UP]:
		var foe := _spawn(NEAR+axis*2.7)
		owners.append(foe)
		targets.fired(foe,nearest)
	_decision()
	for foe in owners: raid._guide(foe)
	_check(targets.owners.size()==3 and targets.budget==0,"more or fewer than three decisions in a step")
	_decision()
	raid._guide(owners[3])
	_check(targets.owners.size()==4 and owners.all(func(f): return _target(f)==nearest),"four distinct attack slots")
	var extra := _spawn(Vector2(4,9))
	targets.fired(extra,nearest)
	targets.fired(extra,distant)
	_decision()
	raid._guide(extra)
	_check(_target(extra)==distant,"fifth attacker did not choose the other tower")
	var idle := _spawn(Vector2(6,9))
	targets.fired(idle,nearest)
	_decision()
	raid._guide(idle)
	_check(_target(idle)=="" and idle.goal==Vector2.ZERO,"no available slot should mean hearth")
	raid._damage(owners[0],1000,Vector2.ZERO,false)
	_check(targets.owners.size()==4 and not targets.owners.values().has(owners[0].id),"dead attacker retained a slot")
	_decision()
	raid._guide(extra)
	_check(_target(extra)==nearest and targets.owners.size()==4,"switch failed or left a stale reservation")
	raid.elapsed=g.arcade_horde.PRESSURE.ACTIVE_SECONDS+.01
	g.arcade_horde.refresh_pressure()
	_check(raid.wave==1 and targets.owners.size()==4,"break removed occupied slots")
	raid.elapsed=g.arcade_horde.PRESSURE.STAGE_SECONDS+.01
	g.arcade_horde.refresh_pressure()
	_check(raid.wave==2 and targets.owners.size()==4,"next stage removed occupied slots")

func _artillery(kind: String) -> void:
	var id: String = g.battle_forge.place_base(kind,NEAR)
	if not _check(id!="","artillery fixture "+kind): return
	# Start the moving pair far enough out to stay beyond the catapult's
	# minimum range until the 180-degree turn finishes.
	var a := _spawn(Vector2(3.5,12))
	var b := _spawn(Vector2(4.5,12))
	# Include the turn toward the rear cluster, then allow the original
	# two seconds for projectile travel and the attackers' reaction.
	for i in ceili((AIM.MAX_TURN_SECONDS+2.0)/STEP):
		g.tick(STEP,Vector2.ZERO)
		if _target(a)==id or _target(b)==id: break
	var fired: bool = g.events.any(func(e): return e.kind=="artilleryLaunch" and e.source==id)
	_check(fired,"no launch from "+kind)
	_check(_target(a)==id or _target(b)==id,"no retaliation after "+kind+" shot")

func _shot_memory() -> void:
	var id: String = g.battle_forge.place_base("cannon",NEAR)
	if not _check(id!="","splash fixture"): return
	var tower: Dictionary = g.build.records[id]
	var center := _spawn(Vector2(4,10))
	var shoulder := _spawn(Vector2(8,10))
	var outside := _spawn(Vector2(-2,10))
	if not _check(AIM.face(tower,center),"splash aim"): return
	raid.heavy.launch(tower,raid.heavy.plan(tower,center.at))
	targets.artillery()
	_check(center.get("attackers",{}).has(id) and not shoulder.has("attackers"),"base splash footprint")
	raid.elapsed+=4.0
	tower.boosts={"size":100}
	raid.heavy.launch(tower,raid.heavy.plan(tower,center.at))
	tower.erase("boosts")
	targets.artillery()
	_check(shoulder.get("attackers",{}).has(id) and not outside.has("attackers"),"splash memory must use launch size")

func _specialists() -> void:
	var id: String = g.battle_forge.place_base("turret",NEAR)
	if not _check(id!="","specialist fixture"): return
	for role in [{"archer":true},{"mage":true},{"type":"flyer"},{"type":"guardian"},{"type":"champion","warlord":true}]:
		var foe := _spawn(Vector2(4,9),role)
		targets.fired(foe,id)
		_decision()
		raid._guide(foe)
		_check(_target(foe)=="" and targets.owners.is_empty(),"special attack replaced by ordinary siege AI: "+str(role))

func _forge(id: int) -> void:
	var forge: Node = g.battle_forge
	var key := preload("res://tests/tower_fixture.gd").deploy(forge,id,NEAR)
	if not _check(key!="" and g.build.records.size()==1,"levelled tower placement"): return
	var rig: Dictionary = g.build.records.values()[0]
	var foe := _spawn(Vector2(4,9))
	var reacted := false
	for i in 80:
		g.tick(STEP,Vector2.ZERO)
		if _target(foe)==rig.id: reacted = true
		if reacted and (foe.hp<1000 or foe.has("forge_burn")): break
	var shot: bool = g.events.any(func(e): return e.kind=="forgeLaunch" and e.source==rig.id and e.target==foe.id)
	_check(shot and reacted,"forged shot must provoke its victim")
	if id==7:
		_check(foe.hp==1000 and foe.get("forge_burn",0.0)>raid.elapsed,"fire must mark without direct damage")
	else:
		_check(foe.hp<1000,"lightning must deal damage")

func _wall(at: Vector2, turns := 0) -> String:
	var row: Dictionary = g.build.snap("wall",at,turns)
	return g.build._finish_ground(row,false)

func _marcher(at: Vector2, role:={}) -> Dictionary:
	var foe:=_spawn(at,role)
	foe.raid=raid.opening.queue.back()
	foe.raid_link=false
	g.position_xz=Vector2(-9,5)
	return foe

func _exposed() -> void:
	var key: String=g.battle_forge.place_base("turret",NEAR)
	if not _check(not key.is_empty(),"exposed tower fixture"): return
	var gun: Dictionary=g.build.records[key]
	gun.last_shot=INF
	var foe:=_marcher(Vector2(6,6))
	var start: int=raid.fire
	for i in 1800:
		g.tick(STEP,Vector2.ZERO)
		if raid.fire<start: break
	_check(gun.hp==0 and not foe.has("siege_target"),"break silent blocking tower and relinquish slot")
	_check(raid.fire<start,"attack fire after tower falls")

func _ignore_rear_gun() -> void:
	var key: String=g.battle_forge.place_base("turret",NEAR)
	if not _check(not key.is_empty(),"rear tower fixture"): return
	var foe:=_marcher(Vector2(2,2))
	targets.fired(foe,key)
	_decision()
	raid._guide(foe)
	_check(_target(foe).is_empty(),"do not turn back from the fire toward a gun")

func _breach_route() -> void:
	var hole:=Vector2(1,-6)
	var key:=_wall(hole)
	for x in [-4,-2,2,4]: _wall(hole+Vector2(x,0))
	g.build.invalidate_index()
	var foe:=_marcher(Vector2(1,-9))
	var wall: Dictionary=g.build.records[key]
	_check(targets.blocker(foe.at,foe.stats.radius,6.).get("id","")==key,"nearest blocking wall")
	raid._structure_hit(wall,foe,9999)
	g.tick(STEP,Vector2.ZERO)
	_check(g.events.any(func(e): return e.kind=="breachRoute" and e.wall==key),"advance through opening")
	for i in 220:
		g.tick(STEP,Vector2.ZERO)
		if foe.at.y>-5.: break
	_check(foe.at.y>-5.,"cross the breach")

func _siege_cast() -> void:
	var key:=_wall(Vector2(1,-6))
	var wall: Dictionary=g.build.records[key]
	var before: int=raid.fire
	var foe:=_marcher(Vector2(1,-9),{"bestiary":"09-abyss"})
	for target in [key,"hearth"]:
		foe.next=0.
		foe.ranged_ready=0.
		if not _check(raid.ranged.update(foe) and foe.get("ranged_order",{}).get("target","")==target,"select "+target): return
		for i in 95:
			raid.elapsed+=STEP
			if foe.has("ranged_order"): raid._enemy(foe,STEP)
			raid.ranged.tick()
		if target==key:
			_check(wall.hp<wall.max_hp and raid.fire==before,"projectile strikes wall first")
			raid._structure_hit(wall,foe,9999)
		else:
			_check(raid.fire<before,"clear line onto hearth")

func _hero_break() -> void:
	const FORMS=preload("res://scenes/hero/techniques.gd")
	var boss:=_spawn(g.position_xz+Vector2.UP*1.65,{"type":"champion","warlord":true,"arcade_elite":true})
	var hammer: Node3D=g.rune_hammer
	_check(hammer._hit(boss,40,g.position_xz,false,"arc")==40 and not boss.has("disrupted_until"),"arc cannot disrupt")
	for chain: Array in FORMS.STEPS:
		var attack: Dictionary=chain.front()
		var hp: int=boss.hp
		_check(raid.axe(0.,attack.style,attack)==1 and hp-boss.hp==roundi(attack.damage[0]*1.5),"Warlord melee contact")
		raid.elapsed+=3.5
		_check(raid.boss_combat.disrupted(boss,raid.elapsed),"repeat contact extends the effect")
	_check(g.events.filter(func(e): return e.kind=="bossDisrupted").size()==1,"no repeated warning during one opening")
	raid.elapsed+=.5
	_check(not raid.boss_combat.disrupted(boss,raid.elapsed),"end after four seconds")
	_check(hammer._hit(boss,40,g.position_xz,false,"out")==60 and
		raid.boss_combat.disrupted(boss,raid.elapsed),"direct hammer impact opens a new window")

func _siege_damage() -> void:
	var gun: Dictionary=g.build.records[g.battle_forge.place_base("turret",NEAR)]
	var wall: Dictionary=g.build.records[_wall(Vector2(1,-6))]
	for skin: String in raid.ThreatRoster.UNITS:
		var spec: Dictionary=raid.ThreatRoster.UNITS[skin]
		if not spec.has("siege") and spec.threat!=6: continue
		var foe:=_marcher(Vector2(4,9),{"bestiary":skin,"gate":0})
		var boss: bool=spec.threat==6
		var multiplier: float=2.5 if boss else spec.siege
		var raw:=roundi(spec.damage*multiplier)
		var percent: int=115+spec.threat*5
		for target: Dictionary in [gun,wall]:
			raid.damage_remainders.clear()
			target.hp=target.max_hp
			raid._structure_hit(target,foe)
			var rate:=245 if target.type=="wall" else 400
			_check(target.max_hp-target.hp==floori(raw*percent*rate/40000.0),"one siege bonus "+skin+" "+target.type)
		_check(raid.incoming_damage(foe.id,"hearth",40000)==112*percent,"no siege multiplier on fire "+skin)
		if not boss: continue
		# An artillery recoil profile must never count as a player intervention.
		_check(raid._damage(foe,40,foe.at,false,&"side")==40 and not foe.has("disrupted_until"),"tower recoil "+skin)
		_check(raid._damage(foe,40,foe.at,false,&"side",0,&"strike",true,false,true)==60,"hero disruption "+skin)
		_check(raid._damage(foe,40,foe.at,false)==60,"team opening "+skin)
		gun.hp=gun.max_hp
		raid.damage_remainders.clear()
		raid._structure_hit(gun,foe)
		_check(gun.max_hp-gun.hp==floori(spec.damage*1.45),"siege bonus suppressed "+skin)
		raid.elapsed+=4.0
		_check(raid._damage(foe,40,foe.at,false)==40,"opening ended "+skin)
		gun.hp=gun.max_hp
		raid.damage_remainders.clear()
		raid._structure_hit(gun,foe)
		_check(gun.max_hp-gun.hp==floori(raw*1.45),"siege restored "+skin)

func _enclosed() -> void:
	var nearest: String = g.battle_forge.place_base("turret",NEAR)
	var distant: String = g.battle_forge.place_base("turret",FAR)
	if not _check(nearest!="" and distant!="","enclosed rig fixtures"): return
	var foe := _spawn(Vector2(4,9))
	targets.fired(foe,nearest)
	targets.fired(foe,distant)
	_decision()
	raid._guide(foe)
	_check(_target(foe)==nearest,"fixture not initially reachable")
	# Erect a closed square after the shot. Each side consists of two panels.
	for side in [-2,2]:
		for offset in [-1,1]:
			_wall(NEAR+Vector2(offset,side))
			_wall(NEAR+Vector2(side,offset),1)
	g.build.invalidate_index()
	_decision()
	raid._guide(foe)
	_check(_target(foe)==distant and targets.owners.size()==1,"sealed attacker must give way to a reachable one")

func _wall_lane(closed: bool) -> void:
	var center := Vector2(1,-6)
	var outward := Vector2.UP
	g.position_xz = Vector2(6,-6)
	var id: String = g.arcade_horde.place("wall",center)
	if not _check(id!="" and g.arcade_horde.sections==199,"place one blocking section"): return
	var panel: Dictionary = g.build.records[id]
	if closed:
		for dx in [-4,-2,2,4]: _wall(center+Vector2(dx,0))
	g.build.invalidate_index()
	var foe := _spawn(center+outward*2.7)
	foe.march_lane = 0.0
	var crossed := false
	for i in 1600:
		g.tick(STEP,Vector2.ZERO)
		if outward.dot(foe.at-center)<-.65:
			crossed = true
			break
	if closed:
		var breach: bool = g.events.any(func(e): return e.kind=="breach" and e.target==id)
		_check(crossed and breach and panel.hp==0,"breach the blocking section and cross through it")
	else:
		var detour: bool = g.events.any(func(e): return e.kind=="arcadeWallDetour" and e.wall==id)
		_check(crossed and detour and panel.hp==panel.max_hp,"use open shoulder without damaging stone wall")

func _run() -> void:
	fort = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for map_id in [preload("res://scenes/main_mode.gd").MAP_ID]:
		var prior := errors
		for test in [_under_fire,_reservations,_specialists,_forge.bind(7),_forge.bind(6),_artillery.bind("cannon"),_artillery.bind("catapult"),
				_shot_memory,_enclosed,_wall_lane.bind(false),_wall_lane.bind(true),
				_exposed,_ignore_rear_gun,_breach_route,_siege_cast,_siege_damage,_hero_break]:
			_open(map_id)
			test.call()
			fort._leave_live()
			await process_frame
		print("ARCADE TARGETS ",map_id," hearth, slots, specialists, forge, enclosed rig, detour and breach errors=",errors-prior)
	fort.queue_free()
	await process_frame
	quit(1 if errors else 0)
