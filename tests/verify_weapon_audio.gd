extends "res://tests/verify_forge_abilities.gd"
## Route the actual release and delayed contact events from all rigs.
const SOUND = preload("res://scenes/weapon_audio.gd")
const RELEASES := ["arcadeBoltLaunch","artilleryLaunch","forgeLaunch"]
const CONTACTS := ["arcadeBoltHit","artilleryImpact","forgeImpact"]
var signatures := {}
var routed := 0

func _voice(ev: Dictionary, release: bool, id: int) -> bool:
	var cue := SOUND.cue(ev,g)
	if cue.is_empty(): return false
	check(cue.size()==5 and cue[1] is Vector2 and cue[2] in [2,3,4],"invalid mixer cue")
	check(cue[3] is float and cue[3]>.5 and cue[3]<1.6 and cue[4] is float,"invalid pitch or gain")
	check(g.siege_audio.samples.has(cue[0]),"missing sound "+cue[0])
	if release:
		check(cue[1].is_equal_approx(HOME),"launch sound must come from the weapon")
		# Two different pitches of the same sample no longer count as distinct.
		var key: String = cue[0]
		check(signatures.get(key,id)==id,"another weapon has the same sound")
		signatures[key] = id
	else:
		var at: Vector2 = ev.get("contact",ev.at)
		if ev.get("mode") in ["collapse","ship_volley"] or (id==61 and ev.get("phase")=="return"): at=ev.at
		check(cue[1].is_equal_approx(at),"wrong impact location or sound")
		if ev.get("mode","")=="line" and id==31:
			check(cue[1].distance_to(HOME)<8.0,"beam sounded at its distant endpoint")
	return true

func _exercise(id: int, alt := false) -> void:
	reset(id,alt)
	if rig.is_empty():
		check(false,"missing tower "+str(id))
		return
	var first := enemy(5.5)
	enemy(6.0)
	enemy(5.5,1.62)
	enemy(5.5,-1.62)
	if id<=3: check(AIM.face(rig,first),"failed to aim before audio sample")
	if id==1: raid._shot(rig,first,false)
	elif id<=3: raid.heavy.launch(rig,raid.heavy.plan(rig,first.at))
	else: fire(first)
	rig.last_shot = 9000.0
	for i in (148 if id==86 else 92):
		raid.elapsed += STEP
		if id==1: raid.arcade_volley.tick(STEP)
		elif id<=3: raid.heavy.tick(STEP)
		c.tick()
	var shots := 0
	var hits := 0
	var stages := []
	for ev in g.events:
		if ev.kind=="towerPhase":
			var cue := SOUND.cue(ev,g)
			check(not cue.is_empty() and g.siege_audio.samples.has(cue[0]),"missing phase "+ev.phase)
			stages.append(ev.phase)
		if ev.kind in RELEASES and _voice(ev,true,id): shots += 1
		if ev.kind in CONTACTS and _voice(ev,false,id): hits += 1
	check(shots==1,"expected one release, got "+str(shots))
	check(hits>0,"no audible hit")
	if id in [66,68,74]: check(_sounds().count("rewind")==1,"one return pass")
	if id==70: check(_sounds().count("spike_mine_hit")==3 and _sounds().count("mine_burst")==1,"mine spins then detonates")
	if id==77: check(_sounds().count("gong_hit")==2,"one extra echo")
	if id==85: check(_sounds().count("ice_chimes_hit")==4,"one contact per icicle")
	if id==86: check(_sounds()==["belfry","war_bell_hit","belfry_hit"],"light mark then one heavy bell")
	if id==94: check(_sounds()==["tide_whale","storm_anchor_hit","tide_whale_hit"],"anchor drop then whale splash")
	if id==95: check(_sounds().count("rebirth")==1,"one phoenix rebirth")
	if id==43: check(hits==1,"coil must not repeat on every link tick")
	if id in [16,26,39,40]:
		check(stages.count("round")==(4 if id in [26,39] else 2),"one report per extra barrel")
	if id in [2,3]: check(stages==["flyby"],"mid-flight at half travel")
	if id in [45,59]: check(stages==["pull"],"gravity starts once")
	if id==41: check(stages==["breath"],"one sustained sweep")
	if id==62: check(stages==["broadside"],"one broadside for three shells")
	if id==50: check(stages.count("rocket")==4,"five firework launches")
	if shots==1 and hits>0: routed += 1

func _sounds() -> Array:
	var result := []
	for event in g.events:
		var cue := SOUND.cue(event,g)
		if not cue.is_empty(): result.append(cue[0])
	return result

func _timing() -> void:
	for id in [26,39]:
		for heat in [0,3]:
			reset(id)
			if heat>0:
				rig.forge_axis=axis
				rig.forge_heat=heat-1
				rig.last_shot=2.0
			rig.branch="power"
			fire(enemy(5.5))
			var times := []
			var cursor := 0
			for i in 65:
				for j in range(cursor,g.events.size()):
					var ev: Dictionary=g.events[j]
					if ev.kind in ["towerPhase","forgeLaunch"]: times.append(i)
					if ev.kind in ["towerPhase","forgeLaunch","forgeImpact"]:
						check(ev.branch=="power","upgrade snapshot lost")
				cursor=g.events.size()
				raid.elapsed+=.01
				c.tick()
			check(times==([0,6,12,18,24] if heat else [0,12,24,36,48]),"burst timing "+str(times))
	reset(19)
	fire(enemy(5.5))
	advance(.55)
	check("capacitor" in _sounds() and "discharge" not in _sounds(),"held Tesla charge")
	enemy(6.)
	advance(.25)
	check(_sounds().count("discharge")==1,"Tesla discharge")
	reset(20)
	boulder(enemy(5.),"raven")
	advance(.1)
	check(_sounds().count("wings")==1,"one interception")
	reset(34)
	fire(enemy(5.))
	advance(.4)
	check(_sounds().count("sheep")==1,"transformation")
	reset(34)
	fire(enemy(5.,0.,"champion"))
	advance(.4)
	check("sheep" not in _sounds(),"champion did not turn into a sheep")
	reset(43)
	var first:=enemy(5.)
	var second:=enemy(6.)
	fire(first)
	advance(.55)
	check("bite" not in _sounds(),"slack loop")
	second.at=point(8.5)
	advance(.3)
	check(_sounds().count("bite")==1,"taut loop")
	reset(61)
	fire(enemy(5.))
	advance(1.3)
	check(_sounds()==["hammer","thunder_strike","hammer_return"],"outward strike and catch")
	for id in [63,64,65]:
		reset(id)
		fire(enemy(5.5))
		advance(1.25)
		var pitches := []
		for ev in g.events:
			if ev.kind=="forgeImpact": pitches.append(SOUND.cue(ev,g)[3])
		check(pitches.size()==2 and pitches[0]>pitches[1],"distinct aftershock")
	for id in [45,59]:
		reset(id)
		var target:=enemy(5.)
		fire(target)
		target.at=point(15.,10.)
		advance(2.)
		check(_sounds().count(SOUND.VOICES[id][1])==1,"missed collapse should still explode")
	for item in ["catapult","cannon"]:
		var empty := SOUND.cue({"kind":"artilleryImpact","item":item,"count":0,"at":HOME},g)
		check(not empty.is_empty(),"missed artillery")
		var cover := SOUND.cue({"kind":"artilleryImpact","item":item,"count":0,"covered":true,"at":HOME},g)
		check(cover[0]=="stone_hit","blocked shell")
	for triple in [[66,"return","rewind"],[68,"return","rewind"],[74,"return","rewind"],
			[70,"burst","mine_burst"],[95,"burst","rebirth"],[77,"echo","gong_hit"],
			[79,"repeat","war_drum_hit"],[91,"repeat","berserker_hit"]]:
		var strike := {"tower":triple[0],"phase":triple[1],"kind":"forgeImpact","at":HOME,
			"contact":point(5.),"hits":1}
		var stage := SOUND.cue(strike,g)
		check(not stage.is_empty() and stage[0]==triple[2] and stage[1]==strike.contact and
			g.siege_audio.samples.has(stage[0]),"special impact "+triple[2])
	for mode in SOUND.REACTIONS:
		var cue := SOUND.cue({"kind":"forgeCombo","mode":StringName(mode),"at":HOME},g)
		check(cue[0]==mode and g.siege_audio.samples.has(mode),"combo "+mode)

func run() -> void:
	fort = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	g = fort.session
	g.updating = false
	g.position_xz = Vector2(-2,1)
	raid = g.siege
	c = g.battle_forge.combat
	raid.begin()
	axis = Vector2(1,1).normalized()
	for id in c.rules.catalog:
		_exercise(id)
		if id in [18,22,28]: _exercise(id,true)
		if id%8==0: await process_frame
	check(signatures.size()==95 and signatures.size()==SOUND.VOICES.size(),"expected 95 release signatures")
	for ev in [{"kind":"forgeImpact","hits":0,"tower":4,"at":HOME},
			{"kind":"forgeImpact","hits":2,"tower":27,"mode":"field","at":HOME},
			{"kind":"forgeLaunch","tower":99,"at":HOME},{"kind":"axeHit","at":HOME}]:
		check(SOUND.cue(ev,g).is_empty(),"unexpected sound on "+ev.kind)
	var ev := {"kind":"arcadeBoltLaunch","at":HOME,"branch":"power"}
	var low := SOUND.cue(ev,g)
	ev.branch = "control"
	check(low[3]<SOUND.cue(ev,g)[3],"upgrade branches should differ")
	_timing()
	print("WEAPON AUDIO Frontier attacks=",routed," voices=",signatures.size()," checks=",checks," errors=",failures)
	fort._leave_live()
	await process_frame
	quit(0 if failures==0 else 1)
