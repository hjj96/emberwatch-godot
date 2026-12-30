extends SceneTree
# godot --headless --path . --script res://tests/verify_enemy_contact.gd
const Fx := preload("res://scenes/melee_impact_fx.gd")
# Integration probe speaks the same path as the real controller without
# baking a particular parent signature into this independently run fixture.
class MotionProbe extends RefCounted:
	var received: Array[Dictionary]=[]
	var recovery_stamps: Array[Dictionary]=[]
	var strike_style:=&""
	var strike_contact:=-10.0
	var strike_from:=-10.0
	var strike_yaw:=0.0
	func receive_hit(away: Vector2, strength: float, now: float, planted: bool, heavy := false, style := &"") -> void:
		received.append({"away":away,"strength":strength,"now":now,"planted":planted,"heavy":heavy,"style":style})
	func cancel_strike() -> void:
		pass

var host: Node3D
var g: Node3D
var siege: Node3D
var errors: Array[String]=[]

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(g.map_id+" "+message)
		printerr(errors[-1])

func clear_area() -> Vector2:
	for z in range(-23,25,3):
		for x in range(-23,25,3):
			var p:=Vector2(x,z)
			if not g._blocked(p,p,0.0,4.0,"",false) and g._surface(p,g.data.wet)<.04: return p
	return Vector2.INF

func mob(at: Vector2) -> Dictionary:
	siege._spawn({"type":"runner","portal":1,"rank":0,"palette":"Moss","hp":90})
	siege.spawn_index+=1
	var foe: Dictionary=siege.enemies[-1]
	foe.at=at
	foe.node.position=siege._world(at,0.0)
	return foe

func wind(foe: Dictionary, style: StringName, guest := false, must_start := true) -> bool:
	foe.erase("hero_follow_until")
	foe.erase("hero_swing")
	var first:=63.0
	match style:
		&"side": first=0.0
		&"rising": first=1.0
		&"overhead": first=2.0
	foe.attack_serial=posmod(int(first)-int(foe.march_id)%2,3)
	foe.next=siege.elapsed
	var started: bool=siege._hero_attack(foe)
	if must_start:
		check(started and foe.has("hero_swing"),"real enemy not in attack window")
		if started and foe.has("hero_swing"):
			check(StringName(foe.hero_swing.get("style",""))==style and bool(foe.hero_swing.guest)==guest,"incorrect real committed attack")
	return started and foe.has("hero_swing")

func contact(foe: Dictionary) -> void:
	var when: float=foe.hero_swing.contact
	g.now+=when-float(siege.elapsed)+.0001
	siege.elapsed=when+.0001
	siege._hero_attack(foe)
	g.siege_audio.dispatch()

func event_count(kind: String) -> int:
	return g.events.filter(func(e): return e.kind==kind).size()

func cue_count() -> int:
	return int(g.siege_audio.counts.get("heroContact",0))

func ordered_contact(land: Vector2) -> void:
	var enemy_at:=land+Vector2.UP*1.07
	var foe:=mob(enemy_at)
	g.hp=100
	g.position_xz=land
	check(not g.crew.local_player,"unexpected player two at spawn")
	g.recover_at=-1.0
	var styles: Dictionary={}
	for style in [&"side",&"overhead",&"rising"]:
		var before: int=g.hp
		var cues:=cue_count()
		var events:=event_count("heroContact")
		var calls: int=g.hero_motion.received.size()
		var air:=.35 if style==&"rising" else 0.0
		g.air=air # still in the live reach band, but not planted
		g.lift_velocity=2.0 if air>.0 else 0.0
		if not wind(foe,style): return
		g.siege_audio.dispatch()
		check(g.hp==before and cue_count()==cues and event_count("heroContact")==events,"telegraph made contact before its time")
		var old_pose: Vector2=g.position_xz
		contact(foe)
		var hp: int=g.hp
		var payload: Dictionary=g.last_enemy_contact
		var world: Vector3=payload.get("at",Vector3.INF)
		var total:=floori(foe.stats.damage*1.2*(styles.size()+1))
		check(hp==100-total and cue_count()==cues+1 and event_count("heroContact")==events+1,"not exactly one accepted hit/sound")
		check(g.hero_motion.received.size()==calls+1 and bool(g.hero_motion.received[-1].heavy)==(style==&"overhead") and g.hero_motion.received[-1].style==style,"body callback lost or additional calls")
		check(g.position_xz==old_pose and is_equal_approx(g.air,air),"feedback moved physical avatar")
		check(payload.get("style")==style and payload.get("source")==foe.id and payload.get("away",Vector2.UP).dot(Vector2.DOWN)>.999,"contact bearing or role wrong")
		var offset: float=(land.y-world.z)/g.MAIN.ACTOR_SCALE
		check(offset>=.62 and offset<=.73 and absf(world.x-land.x)<.001 and bool(payload.get("planted",false))==(air==0.0),"contact is not at near armor surface/grounded state")
		check(g.melee_fx.incoming.back()==payload and g.melee_fx.hits.is_empty(),"wrong effect pool")
		var flags: Array=g.siege_audio._cue(payload,false)
		check(flags[1]==Vector2(world.x,world.z) and flags[5]==world.y,"3D sound not at armor/contact")
		styles[style]=[world.y-g.ground(land)-air,payload.strength,flags[3]]
	check(float(styles[&"overhead"][0])>float(styles[&"side"][0]) and float(styles[&"side"][0])>float(styles[&"rising"][0]),"all styles at same height")
	check(float(styles[&"overhead"][2])<float(styles[&"side"][2]) and float(styles[&"rising"][2])>float(styles[&"side"][2]),"all styles same pitch")
	print("HERO CONTACT accepted ",g.map_id," ",styles)
	g.air=0.0
	g.lift_velocity=0.0

func rejected_contact(land: Vector2) -> void:
	var foe:=mob(land+Vector2.UP*1.07)
	g.hp=100
	g.position_xz=land
	g.recover_at=-1.0
	var hp: int=g.hp
	var events:=event_count("heroContact")
	var cues:=cue_count()
	var calls: int=g.hero_motion.received.size()
	if wind(foe,&"side"):
		g.position_xz=land+Vector2.RIGHT*3.0
		contact(foe)
	check(g.hp==hp,"dodged blow dealt damage")
	g.position_xz=land
	if wind(foe,&"side"):
		g.recover_at=g.now+5.0
		contact(foe)
	check(g.hp==hp,"invulnerability didn't block damage")
	g.recover_at=-1.0
	g.crew.set_local(true)
	g.crew.at=land
	g.crew.hp=100
	g.crew.recover_at=-1.0
	g.position_xz=land+Vector2.RIGHT*3.0
	if wind(foe,&"rising",true): contact(foe)
	check(g.crew.hp==100-floori(foe.stats.damage*1.2) and g.hp==hp and event_count("crewHit")==1,"local guest target failed")
	g.crew.set_local(false)
	check(not wind(foe,&"side",false,false),"enemy targeted a disconnected player")
	check(event_count("heroContact")==events and cue_count()==cues and g.hero_motion.received.size()==calls,"miss, immunity or P2 leaked host feedback")
	# Generic damage (dive/range/script) remains authorized but is no melee cue.
	check(g.hurt_hero(4,"generic") and g.hp==hp-4 and event_count("heroContact")==events,"generic source incorrectly played melee")
	g.position_xz=land
	g.hp=1
	if wind(foe,&"overhead"): contact(foe)
	check(g.hp==0 and bool(g.last_enemy_contact.get("fatal",false)) and event_count("heroContact")==events+1 and g.hero_motion.received.size()==calls,"fatal impact must not start a competing body pose")

func wall_contact() -> void:
	g.hp=100
	g.recover_at=-1.0
	var events:=event_count("heroContact")
	var cues:=cue_count()
	var calls: int=g.hero_motion.received.size()
	var fixture:=false
	g.position_xz=Vector2(6,-6)
	g.arcade_horde.grant_sections(1)
	var wall_id:String=g.arcade_horde.place("wall",Vector2(1,-6))
	for panel in g.build.records.values():
		if panel.id!=wall_id or int(panel.hp)<=0: continue
		var s: Array=g.build.shape(panel)
		var x:=Vector2(s[0],s[1])
		var z:=Vector2(s[2],s[3])
		var along:=x.direction_to(z)
		var normal:=Vector2(-along.y,along.x)
		if along.is_zero_approx(): continue
		var mid:=x.lerp(z,.5)
		var start:=mid+normal*.57
		var clear:=start+along*.60
		var behind:=mid-normal*.57
		g.position_xz=behind
		if g.hero_melee_reachable(start,1.32): continue
		g.position_xz=clear
		if not g.hero_melee_reachable(start,1.32): continue
		var foe:=mob(start)
		if not wind(foe,&"side"): continue
		# Put the actual target behind that wall after the charging beat, and
		# hold a matching attack arc to isolate the obstruction check.
		g.position_xz=behind
		foe.hero_swing.aim=start.direction_to(behind)
		check(start.distance_to(behind)<1.32,"wall fixture accidentally out of reach")
		contact(foe)
		fixture=true
		break
	check(fixture,"no real obstruction fixture")
	check(g.hp==100 and event_count("heroContact")==events and cue_count()==cues and g.hero_motion.received.size()==calls,"wall contact leaked hero feedback")

func pool_and_sound(land: Vector2) -> void:
	g.hp=1000
	g.recover_at=-1.0
	g.position_xz=land
	g.melee_fx.clear_impact()
	g.siege_audio.dispatch()
	g.now+=1.0
	var cues:=cue_count()
	for i in 18:
		g.hurt_hero(2,"pool-"+str(i),land+Vector2.UP,&"side")
	g.siege_audio.dispatch()
	check(g.melee_fx.incoming.size()==Fx.MAX_INCOMING and g.melee_fx.incoming[-1].source=="pool-17","incoming sparks pool isn't bounded or current")
	check(cue_count()==cues+1 and g.siege_audio.voices.size()==g.siege_audio.VOICE_COUNT,"rapid contacts didn't debounce or add new voices")
	g.melee_fx.draw_tick(g.now+.06,g.actor.position,g.hero_motion,g.cam)
	check(g.melee_fx.visible_last,"live pooled mesh never rendered")
	g.melee_fx.draw_tick(g.now+.35,g.actor.position,g.hero_motion,g.cam)
	check(g.melee_fx.incoming.is_empty() and not g.melee_fx.visible_last,"expired impact never cleared")
	print("HERO CONTACT pool ",g.map_id," capped=",Fx.MAX_INCOMING," voices=",g.siege_audio.voices.size()," played one")

func recovery_pool(land: Vector2) -> void:
	g.hp=100
	g.recover_at=-1.0
	g.position_xz=land
	g.air=0.0
	g.lift_velocity=0.0
	g.melee_fx.clear_impact()
	var shoe:=Vector3(land.x+.18,g.ground(land)+.025,land.y-.09)
	var stamp: Dictionary={"at":shoe,"strength":.80,"style":&"overhead","foot":&"FootL","phase":&"brace"}
	g.last_enemy_contact={}
	g.hero_motion.recovery_stamps.append(stamp)
	g._melee_recovery_fx()
	check(g.melee_fx.dust.is_empty(),"unaccepted hit created a foot puff")
	g.hero_motion.recovery_stamps.clear()
	g.hurt_hero(12,"dust-setup",land+Vector2.UP,&"overhead")
	g._melee_recovery_fx()
	check(g.melee_fx.dust.is_empty(),"impact invented a footfall before the real brace")
	g.hero_motion.recovery_stamps.append(stamp)
	g._melee_recovery_fx()
	g._melee_recovery_fx()
	check(g.melee_fx.dust.size()==1 and g.melee_fx.dust[-1].at==shoe and g.melee_fx.dust[-1].phase==&"brace","footfall did not render once at the real shoe")
	g.air=.30
	g.hero_motion.recovery_stamps.append(stamp)
	g._melee_recovery_fx()
	check(g.melee_fx.dust.size()==1 and g.hero_motion.recovery_stamps.is_empty(),"aerial contact stamped ground")
	g.air=0.0
	g.floor_id="fixture-deck"
	g.hero_motion.recovery_stamps.append(stamp)
	g._melee_recovery_fx()
	check(g.melee_fx.dust.size()==1 and g.hero_motion.recovery_stamps.is_empty(),"wood platform stamped dirt")
	g.floor_id=""
	var too_high: Dictionary=stamp.duplicate()
	too_high.at+=Vector3.UP*.45
	g.hero_motion.recovery_stamps.append(too_high)
	g._melee_recovery_fx()
	check(g.melee_fx.dust.size()==1,"foot floating above ground stamped dirt")
	var back: Dictionary=stamp.duplicate()
	back.phase=&"return"
	back.strength=.35
	for i in 12: g.hero_motion.recovery_stamps.append(stamp)
	g.hero_motion.recovery_stamps.append(back)
	g._melee_recovery_fx()
	check(g.melee_fx.dust.size()==Fx.MAX_DUST and g.melee_fx.dust[-1].phase==&"return","dust cap or return phase lost")
	g.melee_fx.draw_tick(g.now+.06,g.actor.position,g.hero_motion,g.cam)
	check(g.melee_fx.visible_last and g.melee_fx.geometry.get_surface_count()==1 and g.melee_fx.get_child_count()==1 and not g.melee_fx.paint.no_depth_test,
		"dust and sparks failed to share one depth-tested batch")
	g.melee_fx.draw_tick(g.now+.38,g.actor.position,g.hero_motion,g.cam)
	check(g.melee_fx.dust.is_empty() and not g.melee_fx.visible_last,"dust survived life budget")
	print("RECOVERY FX ",g.map_id," unaccepted+air+deck=0 brace=1 return=1 cap=",Fx.MAX_DUST," shared_batch=1")

func run() -> void:
	host=(load("res://scenes/fort.tscn") as PackedScene).instantiate()
	root.add_child(host)
	await process_frame
	host._open_live()
	g=host.session
	siege=g.siege
	g.updating=false
	await process_frame
	siege.phase="wave"
	siege.elapsed=10.0
	g.now=10.0
	g.siege_audio.muted=false
	g.hero_motion=MotionProbe.new()
	if not is_instance_valid(g.melee_fx):
		g.melee_fx=Fx.new()
		g.add_child(g.melee_fx)
		g.melee_fx.setup()
	var land:=clear_area()
	check(land.is_finite(),"no open terrain on map")
	if not land.is_finite():
		quit(1)
		return
	ordered_contact(land)
	rejected_contact(land)
	wall_contact()
	pool_and_sound(land)
	recovery_pool(land)
	print("HERO CONTACT QA ",g.map_id," passed=",errors.is_empty())
	quit(0 if errors.is_empty() else 1)
