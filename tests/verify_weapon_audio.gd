extends "res://tests/verify_forge_abilities.gd"
## Route the actual release and delayed contact events from all 65 rigs.
const SOUND = preload("res://scenes/weapon_audio.gd")
const RELEASES := ["arcadeBoltLaunch","artilleryLaunch","forgeLaunch"]
const CONTACTS := ["arcadeBoltHit","artilleryImpact","forgeImpact"]
const SHOTS := ["ballista","catapult","cannon","frost","flame","storm","venom",
	"arcane","sun","void","swarm","barrage","mortar","stake"]
const HITS := ["bolt_hit","stone_hit","shell_hit","ice_hit","fire_hit","spark_hit","acid_hit","magic_hit"]
var signatures := {}
var routed := 0

func _voice(ev: Dictionary, release: bool, id: int) -> bool:
	var cue := SOUND.cue(ev,g)
	if cue.is_empty(): return false
	check(cue.size() in [5,6] and cue[1] is Vector2 and cue[2] in [2,3],"invalid mixer cue")
	check(cue[3] is float and cue[3]>.5 and cue[3]<1.6 and cue[4] is float,"invalid pitch or gain")
	if release:
		check(cue[0] in SHOTS and cue[1].is_equal_approx(HOME),"launch sound must come from the weapon")
		if cue.size()==6: check(cue[5] in SHOTS and cue[0]!=cue[5],"invalid release accent")
		var key := "%s/%s/%s"%[cue[0],cue[3],cue[5] if cue.size()==6 else ""]
		check(signatures.get(key,id)==id,"another weapon has the same sound")
		signatures[key] = id
	else:
		check(cue[0] in HITS and cue[1].is_equal_approx(ev.get("contact",ev.at)),"wrong impact location or sound")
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
	for i in 92:
		raid.elapsed += STEP
		if id==1: raid.arcade_volley.tick(STEP)
		elif id<=3: raid.heavy.tick(STEP)
		c.tick()
	var shots := 0
	var hits := 0
	for ev in g.events:
		if ev.kind in RELEASES and _voice(ev,true,id): shots += 1
		if ev.kind in CONTACTS and _voice(ev,false,id): hits += 1
	check(shots==1,"expected one release, got "+str(shots))
	check(hits>0,"no audible hit")
	if id==43: check(hits==1,"coil must not repeat on every link tick")
	if shots==1 and hits>0: routed += 1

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
	for id in range(1,66):
		_exercise(id)
		if id in [18,22,28]: _exercise(id,true)
		if id%8==0: await process_frame
	check(signatures.size()==65,"expected 65 release signatures")
	for ev in [{"kind":"forgeImpact","hits":0,"tower":4,"at":HOME},
			{"kind":"forgeImpact","hits":2,"tower":27,"mode":"field","at":HOME},
			{"kind":"artilleryImpact","item":"catapult","count":0,"covered":true,"at":HOME},
			{"kind":"forgeLaunch","tower":99,"at":HOME},{"kind":"axeHit","at":HOME}]:
		check(SOUND.cue(ev,g).is_empty(),"unexpected sound on "+ev.kind)
	var ev := {"kind":"arcadeBoltLaunch","at":HOME,"branch":"power"}
	var low := SOUND.cue(ev,g)
	ev.branch = "control"
	check(low[3]<SOUND.cue(ev,g)[3],"upgrade branches should differ")
	print("WEAPON AUDIO Frontier attacks=",routed," voices=",signatures.size()," checks=",checks," errors=",failures)
	fort._leave_live()
	await process_frame
	quit(0 if failures==0 else 1)
