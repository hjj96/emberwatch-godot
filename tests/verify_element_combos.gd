extends "res://tests/verify_forge_abilities.gd"
## Real Frontier actors, trajectories, damage, regular artillery, XP and loot.
## Use the same deterministic, manual siege clock as the forge ability suite.

# A native arc rounds its base damage first. Conduction applies 35% to
# the unrounded direct hit and cannot itself trigger a second reaction.
const LIGHTNING_DAMAGE: int = preload("res://scenes/forge_combat.gd").ATTACKS[6][1]
const ARC_DAMAGE := roundi(roundi(LIGHTNING_DAMAGE*.55)*EXPECTED_DAMAGE_SCALE)
const CONDUCTION_DAMAGE := roundi(LIGHTNING_DAMAGE*EXPECTED_DAMAGE_SCALE*.35)

func reactions(kind: StringName) -> int:
	var total := 0
	for event in g.events:
		if event.kind == "forgeCombo" and event.mode == kind: total += 1
	return total

func cannon(target: Dictionary) -> void:
	AIM.MOTION.tick(rig,raid.elapsed)
	check(AIM.face(rig,target),"ordinary gun aimed")
	raid.heavy.launch(rig,raid.heavy.plan(rig,target.at))
	rig.last_shot = 9000.0
	for i in 18:
		raid.elapsed += STEP
		raid.heavy.tick(STEP)
		c.tick()

func overlap() -> void:
	reset(57)
	var foe:=enemy(5)
	# A fresh coal cannot overwrite a stronger, almost expired eruption.
	var strike:={"source":"volcano","origin":HOME,"id":57,"mode":"area","extra":""}
	c._hurt(strike,foe,0,"F",true)
	advance(1.5)
	strike.merge({"source":"coal","id":11},true)
	c._hurt(strike,foe,0,"F",true)
	raid._damage(foe,200,HOME,false)
	check(HP-foe.hp==700,"later weak burn displaced or stacked with the volcano")
	advance(.8)
	raid._damage(foe,20,HOME,false)
	check(HP-foe.hp==725,"weaker mark must survive without extending the eruption")
	advance(1.6)
	raid._damage(foe,20,HOME,false)
	check(HP-foe.hp==745,"both vulnerabilities expired")

	reset(7)
	foe=enemy(5)
	strike.merge({"source":"flame","id":7},true)
	c._hurt(strike,foe,0,"F",true)
	raid._damage(foe,10,HOME,false,&"",0,&"support",false,true)
	check(HP-foe.hp==17,"poison gets the percentage and preserves the direct hit")
	raid._damage(foe,10,HOME,false)
	check(HP-foe.hp==77,"first direct hit uses the minimum, not both bonuses")
	advance(.7)
	c._hurt(strike,foe,0,"F",true)
	raid._damage(foe,10,HOME,false)
	check(HP-foe.hp==94,"reapplying fire must not reset the minimum")
	advance(.4)
	raid._damage(foe,10,HOME,false)
	check(HP-foe.hp==154,"minimum recovers after a second")

	reset(55)
	foe=enemy(5)
	strike.merge({"source":"ridge","id":55},true)
	c._hurt(strike,foe,0,"I",true)
	advance(1.0)
	strike.merge({"source":"frost","id":51},true)
	c._hurt(strike,foe,0,"I",true)
	check(is_equal_approx(raid._ice_speed(foe),.35),"weaker ice must not reset the slow")
	check(c.COMBOS.shatter(c,foe,"ridge",10)==10,"no consumption by the same source")
	check(c.COMBOS.shatter(c,foe,"cannon",10)==150,"strongest pending shatter")
	check(c.COMBOS.shatter(c,foe,"other",10)==10,"one shatter per mark")
	advance(1.)
	check(is_equal_approx(raid._ice_speed(foe),.7),"layered frost expired out of order")
	advance(1.)
	check(raid._ice_speed(foe)==1.0 and foe.hp==HP,"frost expired without dealing damage")

func invested_support() -> void:
	# The mark snapshots cards at launch. Hits are still credited to the
	# partner. An uninvested copy cannot refresh a larger minimum.
	reset(7)
	var foe:=enemy(5)
	rig.boosts={"damage":20,"rate":40}
	fire(foe)
	rig.erase("boosts")
	advance(.6)
	check(foe.hp==HP,"invested fire tower cannot deal direct damage")
	raid._damage(foe,10,HOME,false)
	check(HP-foe.hp==94,"fire guarantees 50 x 1.2 x 1.4")
	advance(1.55)
	var plain:={"source":"base","origin":HOME,"id":7,"mode":"area","extra":""}
	c._hurt(plain,foe,0,"F",true)
	raid._damage(foe,10,HOME,false)
	check(HP-foe.hp==188,"weaker copy displaced invested fire")
	advance(1.2)
	raid._damage(foe,10,HOME,false)
	check(HP-foe.hp==248,"weaker copy extended invested fire")

	reset(52)
	foe=enemy(5)
	rig.boosts={"damage":40,"rate":80}
	fire(foe)
	advance(.8)
	plain.id=52
	c._hurt(plain,foe,0,"I",true)
	check(foe.hp==HP,"a boosted freeze cannot cause direct damage")
	check(c.COMBOS.shatter(c,foe,"cannon",16)==176,"shatter minimum caps at double")
	check(c.COMBOS.shatter(c,foe,"other",16)==16 and not foe.has("shatter_minimum"),"guarantee was not consumed")
	check(c.BALANCE.support_minimum(51,rig.boosts)==0,"basic frost has no guaranteed bonus")
	check(c.BALANCE.support_minimum(57,{"damage":500,"rate":300})==500,"volcano minimum at cap")

func meteor_support() -> void:
	for id in [22,35]:
		reset(id)
		var bonus := 145 if id == 22 else 165
		var minimum := roundi((140 if id == 22 else 160)*1.2*1.4)
		rig.boosts={"damage":20,"rate":40}
		rig.branch="power"
		var target:=enemy(5)
		fire(target)
		rig.erase("boosts")
		rig.erase("branch")
		advance(.65)
		check(target.hp<HP and raid.tower_hit(target,10,HOME,false)==10+minimum,"meteor impact lost invested fire")
		# Enter after the last impact, then leave the crater. Only allied
		# attacks deal damage here. Their minimum recovers once per second.
		advance(.7)
		var late:=enemy(5,.4)
		advance(.2)
		late.at=point(10)
		check(late.hp==HP and raid.tower_hit(late,10,HOME,false)==10+minimum,"crater did not transfer the mark")
		check(raid.tower_hit(late,100,HOME,false)==100+bonus,"wrong percentage while minimum recovers")
		advance(1.05)
		check(raid.tower_hit(late,10,HOME,false)==10+minimum,"minimum did not recover")
		# 2.18 × 1.2 + .35 s, independent of Frontier's physical multiplier.
		advance(1.65)
		check(raid.tower_hit(late,10,HOME,false)==10+minimum,"lost card or power duration")
		advance(.4)
		check(raid.tower_hit(late,100,HOME,false)==100,"meteor burn lasted too long")

func ice_cannon_levels() -> void:
	# The cannon keeps an area slow and primes a partner's round at every
	# level. Direct attacks may have fewer victims than the frost itself.
	var slows := [30,40,50,56,65]
	var shatters := [30,35,40,45,50]
	var path: Array = g.battle_forge.LEVELS.line(53)
	for i in path.size():
		reset(path[i])
		var main := enemy(5)
		enemy(5.4)
		enemy(5.6)
		enemy(5,.7)
		var flank := enemy(5,2.5)
		fire(main)
		advance(1.35)
		for foe in raid.enemies:
			check(is_equal_approx(raid._ice_speed(foe),1.-.01*slows[i]),"ice cannon lost coverage or slow")
			check(foe.get("combo_frost_source","")==rig.id,"missing cannon frost mark")
			check(c.COMBOS.shatter(c,foe,rig.id,20)==20,"ice cannon consumed its own frost")
			check(c.COMBOS.shatter(c,foe,"ally",20)==20+shatters[i]/5,"wrong allied shatter or support floor")
			check(c.COMBOS.shatter(c,foe,"other",20)==20,"duplicated shatter")
		if path[i] in [75,85]: check(flank.hp==HP,"slow exceeded direct damage target cap")
		if path[i]==60: check(main.get("forge_time",0)>raid.elapsed,"lost attack delay")
		if path[i]==62: check(reactions(&"steam")==0,"own broadside consumed the landing frost")

	# A promoted rig snapshots cards at launch. The physical hit's global
	# multiplier must not leak into the duration or the shatter window.
	reset(75)
	rig.boosts={"damage":50}
	rig.branch="power"
	var target:=enemy(5)
	var nearby:=enemy(5,.6)
	fire(target)
	rig.erase("boosts")
	rig.erase("branch")
	advance(3.8)
	check(is_equal_approx(raid._ice_speed(target),.6) and raid._ice_speed(nearby)==1.,"primary frost duration")
	check(c.COMBOS.shatter(c,target,"ally",20)==20,"cards extended the reaction window")
	advance(1.)
	check(raid._ice_speed(target)==1.,"fivefold duration from damage scaling")

	reset(62)
	target=enemy(5)
	c._hurt({"source":"ridge","origin":HOME,"id":55,"mode":"line"},target,0,"I",true)
	fire(target)
	advance(.7)
	check(target.get("combo_wet_source","")==rig.id,"stronger ice blocked soaking from a wave")
	check(target.get("combo_frost_source","")=="ridge","drakkar displaced a stronger shatter")
	target.erase("forge_ice")
	check(c.COMBOS.shatter(c,target,"ally",20)==20,"cleansed frost triggered shatter")

func ice() -> void:
	for id in [52,54,55,56,62,64]:
		reset(id)
		var target := enemy(5)
		fire(target)
		advance(1.2)
		if id != 64:
			check(target.get("combo_frost_source","") == rig.id,"ice contact from "+str(id))
		if id in [62,64]:
			check(target.get("combo_wet_source","") == rig.id,"soaking wave from "+str(id))
			check(reactions(&"steam") == 0,"no steam from own volley")
	reset(51)
	var foe := enemy(5)
	fire(foe)
	advance(.25)
	check(foe.get("combo_frost_source","") == rig.id and foe.forge_ice > raid.elapsed,"cold mark follows ice")
	rig = tower(point(0,3),3)
	var base := roundi(15*EXPECTED_DAMAGE_SCALE)
	var before: int = foe.hp
	cannon(foe)
	check(before-foe.hp == roundi(base*1.3) and reactions(&"shatter") == 1,"ordinary cannon shatters")
	c.fx._process(0.0)
	check(c.fx.count[c.fx.Shape.GEM] > 0,"visible shards")
	advance(3.0)
	before = foe.hp
	cannon(foe)
	check(before-foe.hp == base and reactions(&"shatter") == 1,"consumed frost cannot trigger twice")

	reset(51)
	foe = enemy(5)
	fire(foe)
	advance(2.2)
	rig = tower(point(0,3),12)
	fire(foe)
	advance(.27)
	check(reactions(&"shatter") == 0,"expiry before contact")
	reset(51)
	foe = enemy(5)
	fire(foe)
	advance(.25)
	before = foe.hp
	rig = tower(point(0,3),12)
	fire(foe)
	advance(.27)
	var venom := roundi(c.ATTACKS[12][1]*EXPECTED_DAMAGE_SCALE)
	check(before-foe.hp == roundi(venom*1.3) and reactions(&"shatter") == 1,"forged shot shatters")
	before = foe.hp
	advance(2.4)
	check(before-foe.hp == 4*roundi(venom*.19) and reactions(&"shatter") == 1,"poison ticks do not inherit shatter")

	reset(53)
	foe = enemy(5)
	fire(foe)
	advance(.3)
	before = foe.hp
	fire(foe)
	advance(.3)
	check(before == HP and foe.hp == HP and reactions(&"shatter") == 0,"repeated ice shells deal zero damage")
	foe.frost_until = raid.elapsed+1.0
	foe.ice_hp = 25
	before = foe.hp
	rig = tower(point(0,3),3)
	cannon(foe)
	check(foe.ice_hp == 0 and before-foe.hp == roundi(base*1.3)-25,"enemy ice armor is independent")

func steam() -> void:
	reset(51)
	var foe := enemy(5)
	fire(foe)
	advance(.25)
	rig = tower(point(0,3),7)
	fire(foe)
	advance(.30)
	check(foe.hp==HP and reactions(&"steam") == 1 and not foe.has("combo_frost_until"),"fire consumes frost")
	check(foe.get("combo_wet_source","") == rig.id and foe.forge_burn > raid.elapsed,"steam coexists with burning")
	c.fx._process(0.0)
	check(c.fx.count[c.fx.Shape.MIST] > 0,"visible steam")
	enemy(6)
	var extra := enemy(7)
	rig = tower(point(0,-3),6)
	fire(foe)
	advance(.30)
	check(extra.hp == HP and reactions(&"conduction") == 0,"no immediate combo cascade")
	advance(1.3)
	fire(foe)
	advance(.3)
	check(extra.hp == HP-CONDUCTION_DAMAGE and reactions(&"conduction") == 1,"steam conducts after cooldown")
	advance(2.4)
	fire(foe)
	advance(.3)
	check(extra.hp == HP-CONDUCTION_DAMAGE and reactions(&"conduction") == 1,"water expires on the siege clock")

func lightning() -> void:
	reset(24)
	var foe := enemy(5)
	fire(foe)
	advance(.6)
	check(foe.get("combo_wet_source","") == rig.id,"cyclone wets its target")
	var first := enemy(6)
	var a := enemy(6.6)
	var b := enemy(7.5)
	var spare := enemy(8)
	var far := enemy(9.2)
	var before: int = foe.hp
	rig = tower(point(0,3),6)
	fire(foe)
	advance(.3)
	check(before-foe.hp == roundi(LIGHTNING_DAMAGE*EXPECTED_DAMAGE_SCALE) and first.hp == HP-ARC_DAMAGE,"original hit and native arc each resolve once")
	check(a.hp == HP-CONDUCTION_DAMAGE and b.hp == HP-CONDUCTION_DAMAGE and spare.hp == HP and far.hp == HP,"nearest two new targets only")
	check(reactions(&"conduction") == 1,"one discharge per strike")
	c.fx._process(0.0)
	check(c.fx.count[c.fx.Shape.WAVE] > 0,"visible discharge")
	fire(foe)
	advance(.3)
	check(a.hp == HP-CONDUCTION_DAMAGE and reactions(&"conduction") == 1,"repeat strike observes recovery")

	reset(24)
	foe = enemy(5)
	fire(foe)
	advance(.6)
	enemy(6)
	a = enemy(7)
	rig.forge_id = 6
	c.fit_model(rig)
	fire(foe)
	advance(.3)
	check(a.hp == HP and reactions(&"conduction") == 0,"same placed tower after conversion cannot trigger itself")

func stream() -> void:
	reset(6)
	var foe := enemy(5)
	var tile := Vector2i(foe.at.round())
	foe.at = Vector2(tile)
	var limit := int(g.data.meta.limit)
	var pos := (tile.y+limit)*(2*limit+1)+tile.x+limit
	var old_depth: float = g.data.wet[pos]
	g.data.wet[pos] = 1.0
	g.build.boardwalk[tile] = true
	check(not c.COMBOS._conducts(c,foe,rig.id),"bridge is dry")
	g.build.boardwalk.erase(tile)
	foe.lift = 1.2
	check(not c.COMBOS._conducts(c,foe,rig.id),"airborne over the stream")
	foe.lift = 0.0
	check(c.COMBOS._conducts(c,foe,rig.id),"feet in the stream")
	var native := enemy(5.5)
	var blocked := enemy(7.7)
	var exposed := enemy(5,2.4)
	var at := point(6.6)
	g.build._finish_ground({"type":"wall","x":at.x,"z":at.y,"yaw":axis.angle()+PI/2},false)
	fire(foe)
	advance(.35)
	check(native.hp == HP-ARC_DAMAGE and exposed.hp == HP-CONDUCTION_DAMAGE and blocked.hp == HP,"water conducts around cover only")
	g.data.wet[pos] = old_depth

func rewards() -> void:
	reset(24)
	var foe := enemy(5)
	var a := enemy(6.7)
	var b := enemy(7.5)
	fire(foe)
	advance(.6)
	foe.hp = 1
	check(a.get("combo_wet_source","") == rig.id and b.get("combo_wet_source","") == rig.id,"wet secondary targets")
	a.hp = 1
	b.hp = 1
	enemy(6).at = foe.at+axis
	var spare := enemy(8)
	spare.at = foe.at+axis*3.2
	var horde: Node = g.arcade_horde
	var prior: int = horde.total_kills
	var expected_reserve: float = g.arcade_horde.sections
	var previous_level: int=g.experience.level
	var expected_xp: int = g.experience.xp
	for target in [foe,a,b]:
		expected_xp += g.experience.reward_for(target.threat)
	rig = tower(point(0,3),6)
	fire(foe)
	advance(.6)
	check(foe.hp == 0 and a.hp == 0 and b.hp == 0 and spare.hp == HP,"lethal discharge does not recurse")
	check(horde.total_kills == prior+3 and g.arcade_horde.sections == expected_reserve,"no sections for kills")
	g.experience.tick(2.0)
	for level in range(previous_level,g.experience.level): expected_xp-=g.experience.level_cost(level)
	check(g.experience.xp == expected_xp,"one XP reward per enemy")
	var ids := {}
	for event in g.events:
		if event.kind == "foeDown": ids[event.id] = true
	check(ids.size() == 3 and reactions(&"conduction") == 1,"three unique deaths and one discharge")

func run() -> void:
	fort = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live(preload("res://scenes/main_mode.gd").MAP_ID,"arcade_horde")
	g = fort.session
	g.updating = false
	g.position_xz = Vector2(-2,1)
	raid = g.siege
	c = g.battle_forge.combat
	raid.begin()
	if not c.fx.visible_fx: c.fx.setup(c,true)
	axis = Vector2(1,1).normalized()
	overlap()
	invested_support()
	meteor_support()
	ice_cannon_levels()
	ice()
	await process_frame
	steam()
	await process_frame
	lightning()
	await process_frame
	stream()
	await process_frame
	rewards()
	print("ELEMENT COMBOS ",g.map_id," checks=",checks," errors=",failures)
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	fort.queue_free()
	for i in 12: await process_frame
	quit(0 if failures == 0 else 1)
