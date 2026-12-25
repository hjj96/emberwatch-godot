extends "res://tests/verify_mob_combat.gd"
## Capture requests before distance attenuation and the mixer's voice budget.
## Reuse the combat fixtures so cancelled attacks and misses are real.
const ROSTER = preload("res://scenes/bestiary/threat_roster.gd")

class Recorder extends Node3D:
	var actors:=preload("res://scenes/actor_foley.gd").new()
	var cursor:=0
	var cues: Array[Dictionary]=[]

	func actor_cue(kind: String, at: Vector2, family: String, heavy:=false) -> void:
		cues.append({"kind":kind,"at":at,"family":family,"heavy":heavy})

	func tick(dt: float) -> void:
		actors.tick(dt)
		var events: Array=actors.g.events
		for i in range(cursor,events.size()): actors.event(events[i])
		cursor=events.size()

	func heard(kind: String, family: String) -> Array:
		tick(0.0)
		return cues.filter(func(c): return c.kind==kind and c.family==family)

var audio:=Recorder.new()

func _movement(lane: Array[Vector2]) -> void:
	g.position_xz=lane[0]
	for i in 12:
		g.tick(STEP,Vector2.RIGHT)
		g._update_view(STEP)
	_check(audio.heard("step","hero").size() in [1,2],"planted boots during movement")
	audio.cues.clear()
	g.jump()
	for i in 17: g.tick(STEP,Vector2.RIGHT)
	_check(audio.heard("step","hero").is_empty(),"footsteps in the air")
	for i in 28: g.tick(STEP,Vector2.ZERO)
	_check(audio.heard("land","hero").size()==1,"one landing")
	audio.cues.clear()
	raid.phase="wave"
	g.position_xz=lane[1]
	var walker:=_spawn({"type":"runner"},lane[0])
	for i in 16:
		if i>=3: walker.at+=Vector2.RIGHT*.11
		g.contacts.solve(g)
		g.now+=.10
		audio.tick(.10)
		if i==2: _check(audio.heard("step","runner").is_empty(),"stationary crowd")
	var steps:=audio.heard("step","runner").size()
	_check(steps>0 and steps<=5,"expected bounded nearby footfalls")
	walker.at=lane[1]+Vector2.LEFT
	raid._enemy(walker,STEP)
	_check(audio.heard("attack","runner").size()==1,"ordinary melee swing")
	walker.at=lane[0]+Vector2.RIGHT*60.0
	raid._damage(walker,5,lane[1],false)
	raid._damage(walker,500,lane[1],false)
	_check(audio.heard("hurt","orc").is_empty() and audio.heard("death","orc").is_empty(),"distant enemy")
	_clear_actors()

func _voices(lane: Array[Vector2]) -> void:
	var legacy := {"runner":"orc","orc":"orc","champion":"orc","mage":"mage",
		"bone":"bone","brute":"insect","flyer":"wing","guardian":"stone"}
	g.position_xz=lane[1]
	for family in legacy:
		_check(audio.actors.voice_family(family,"")==legacy[family],"legacy voice "+family)
		var foe := {"family":family,"at":lane[0]}
		for kind in ["hurt","land","death","attack","step"]:
			audio.actors.enemy(kind,foe)
			var expected: String=family if kind in ["attack","step"] else legacy[family]
			_check(audio.cues.back().family==expected,"legacy "+family+" "+kind)
	var voices: Dictionary=audio.actors.VOICES
	_check(voices.size()==ROSTER.UNITS.size() and voices.has_all(ROSTER.UNITS.keys()),"incomplete bestiary voices")
	var heard := {}
	for id in ROSTER.UNITS:
		var foe := _spawn({"type":ROSTER.UNITS[id].type,"bestiary":id},lane[0])
		foe.lab=true # Keep the reward draft out of this combat test.
		var voice: String=audio.actors.voice_family(foe.family,id)
		heard[voice]=true
		audio.cues.clear()
		if id=="55-grinder":
			raid._damage(foe,1,lane[0]-Vector2.RIGHT,true,&"rising")
		else:
			raid._damage(foe,1,lane[1],false)
		_check(audio.heard("hurt",voice).size()==1,id+" nonlethal impact")
		if id in ["19-hornet","55-grinder"]:
			if id=="19-hornet":
				g.battle_forge.combat._lift({"direction":Vector2.RIGHT,"source":"test"},foe)
			for i in 32:
				raid.elapsed+=STEP
				raid._enemy(foe,STEP)
				if not foe.has("gust") and not foe.has("axe_recoil"): break
		else:
			audio.actors.enemy("land",foe)
		var landings:=audio.heard("land",voice)
		_check(landings.size()==1 and landings[0].at==foe.at,id+" landing position and voice")
		raid._damage(foe,foe.hp,lane[1],false)
		raid._damage(foe,1,lane[1],false)
		_check(audio.heard("death",voice).size()==1 and audio.cues.size()==3,id+" single death without a second hurt")
		_clear_actors()
	_check(heard.size()==13,"missing bestiary voice family")
	print("CREATURE VOICES models=",ROSTER.UNITS.size()," legacy=",legacy.size()," families=",heard.size())

func _missiles(lane: Array[Vector2]) -> void:
	audio.cues.clear()
	_archer(lane)
	var arrows:=audio.heard("bow","runner")
	_check(arrows.size()==2 and arrows[0].at==lane[0],"cancelled draw audible or shot at wrong end")
	_check(audio.heard("hurt","orc").size()==1 and audio.heard("death","orc").size()==1,"nonlethal and fatal impacts")
	_check(audio.heard("hurt","hero").size()==1,"one arrow reached the hero")
	_heavy(lane)
	_check(audio.heard("attack","brute").size()==2,"spider windups")
	_check(audio.heard("attack","guardian").size()==2 and audio.heard("slam","guardian").size()==1,"ground slam")
	g.position_xz=lane[1]
	var thrower:=_spawn({"type":"runner","thrower":true,"palette":"CreamCrest"},lane[0])
	raid.throwers.update(thrower)
	raid.elapsed+=3.0
	raid.throwers.update(thrower)
	_check(audio.heard("throw","runner").size()==1,"released boulder")
	var wall: Dictionary=g.build.snap("wall",lane[1],1)
	g.build._finish_ground(wall,false)
	var mage:=_spawn({"type":"runner","mage":true},lane[0])
	raid.hexes.update(mage)
	raid.elapsed+=3.0
	raid.hexes.update(mage)
	_check(audio.heard("cast","mage").size()==1,"mage release")

func _bosses(lane: Array[Vector2]) -> void:
	var tower: Dictionary=g.build.snap("turret",lane[1]+Vector2.DOWN*2.0,0)
	g.build._finish_ground(tower,false)
	for id in ["B01-gorr","B02-matriarch"]:
		var boss:=_spawn({"type":"champion","bestiary":id},lane[0])
		var skill: Node3D=boss.node.skill
		raid.boss_combat.step(raid,boss,STEP)
		_check(skill.is_casting(),"boss windup "+id)
		for i in 84: raid.boss_combat.step(raid,boss,STEP)
		_check(audio.heard("land" if skill.web else "slam","champion").size()==1,"single boss impact "+id)
	_check(audio.heard("cast","champion").size()==1 and audio.heard("attack","champion").size()==1,"boss windups")

func _run() -> void:
	fort=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	_open()
	var mixer: Node3D=g.siege_audio
	g.add_child(audio)
	g.siege_audio=audio
	audio.actors.setup(g)
	g.arcade_horde.auto_spawn=false
	var lane:=_find_lane()
	_check(not lane.is_empty(),"open combat lane")
	if not lane.is_empty():
		_movement(lane)
		_voices(lane)
		_missiles(lane)
		_bosses(lane)
		_check(g.attack("") and not g.attack(""),"one accepted swing")
		_check(audio.heard("attack","hero").size()==1,"rejected attack was audible")
		var before:=audio.heard("hurt","hero").size()
		g.hurt_hero(1000,"orc",lane[0],&"overhead")
		_check(audio.heard("hurt","hero").size()==before and audio.heard("death","hero").size()==1,"no duplicate fatal grunt")
	g.siege_audio=mixer
	fort._leave_live()
	await process_frame
	print("ACTOR FOLEY ",MAP_ID," errors=",errors.size())
	quit(int(not errors.is_empty()))
