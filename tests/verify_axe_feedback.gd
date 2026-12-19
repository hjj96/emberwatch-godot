extends "res://tests/verify_damage_type.gd"
# Reuse the normal-menu and real native actor fixtures; validate hit feedback,
# not damage from a synthetic broadcast or an unconditional play() call.
const Fx = preload("res://scenes/melee_impact_fx.gd")
const Foley = preload("res://scenes/contact_foley.gd")
const DT:=1.0/120.0

func advance(g:Node3D,frames:int,input:=Vector2.ZERO)->void:
	for _i in frames: g.tick(DT,input)

func one(g:Node3D,map:String)->void:
	var focus:=opening(g)
	if not focus.is_finite(): fail(map+" no test lane"); return
	stage(g,focus)
	# Install the actual visual recorder in NullDisplay; normal rendering
	# already creates this node itself.
	if not is_instance_valid(g.melee_fx):
		g.melee_fx=Fx.new()
		g.add_child(g.melee_fx)
		g.melee_fx.setup()
	var witness:=unit(g,focus+Vector2.RIGHT*12,900,15)
	witness.next=900.0
	var sound:Node3D=g.siege_audio
	var fx:Node3D=g.melee_fx
	var m:RefCounted=g.hero_motion
	# A complete heavy whiff must not freeze, emit contact FX or play Foley.
	m.chain_next=2
	m.chain_until=g.now+1
	if not g.attack(""): fail(map+" whiff input rejected"); return
	advance(g,65)
	if m.held_strike or not fx.hits.is_empty() or sound.counts.get("meleeBody",0)!=0: fail(map+" whiff leaked contact")

	var foe:=unit(g,focus+Vector2.UP*1.76,230,18)
	var second:=unit(g,focus+Vector2(.42,-2.16),230,19)
	# A loose cross-body blow must not get a stop or another voice for the
	# secondary cleave. Advance the host exactly to the real contact frame.
	m.chain_next=0
	m.chain_until=g.now+1
	if not g.attack(""): fail(map+" side input rejected"); return
	while g.contact_at>=0: advance(g,1)
	if m.held_strike or sound.counts.get("meleeBody",0)!=1 or fx.hits.size()!=2: fail(map+" side not one audible impact / two visible hits")
	if not fx.dust.is_empty(): fail(map+" landing dust emitted during contact")
	if g.siege.last_axe_impacts.is_empty() or g.siege.last_axe_impacts[0].surface!=&"body": fail(map+" unarmed flesh tagged as metal")
	advance(g,58)
	if fx.dust.is_empty(): fail(map+" missing real post-recoil dust")

	# Use the same normal controls for the decisive chop. A living second
	# actor must keep advancing in world time while ONLY the axe pose holds.
	foe.at=focus+Vector2.LEFT*8
	second.at=focus+Vector2.RIGHT*8
	var bone_at:=focus+Vector2.UP*1.54
	g.siege.spawn_index=23
	g.siege._spawn({"type":"runner","bone":true,"hp":100,"portal":0,"x":bone_at.x,"z":bone_at.y,"rank":23})
	var bone:Dictionary=g.siege.enemies.back()
	bone.next=150.0
	g.siege.spawn_index=g.siege.opening.queue.size()
	m.chain_next=2
	m.chain_until=g.now+1
	if not g.attack(""): fail(map+" overhead rejected"); return
	var deadline:float=g.attack_at
	while g.contact_at>=0: advance(g,1)
	var cross_time:float=m.strike_contact
	if not m.held_strike or sound.counts.get("meleeBone",0)!=1 or fx.hits[-1].surface!=&"bone":
		fail(map+" overhead/bone not accepted")
	var pose:Dictionary=m.strike_pose(cross_time)
	var now:float=g.now
	var sim:float=g.siege.elapsed
	var from:Vector2=g.position_xz
	var time_scale:=Engine.time_scale
	advance(g,3,Vector2.RIGHT)
	if m.strike_pose(g.now)!=pose or g.now<=now or g.siege.elapsed<=sim or g.position_xz==from:
		fail(map+" held pose affected input/simulation or was not held")
	if time_scale!=Engine.time_scale or g.attack_at!=deadline or not is_equal_approx(m.strike_visual_time(deadline),deadline):
		fail(map+" altered global clock/recovery")
	advance(g,61)
	if not m.strike_pose(g.now).is_empty(): fail(map+" stuck after contact")
	if Foley.bank().size()!=3 or Foley.bank()["meleeBody"]==Foley.bank()["meleeMetal"]:
		fail(map+" sound bank not distinct/cached")

	# Real cancellation, not a fictional armour flag: remove the heavy
	# fixture then interrupt the living target's armed, pre-contact attack.
	foe.at=focus+Vector2.UP*1.12
	bone.at=focus+Vector2.LEFT*12
	second.at=focus+Vector2.RIGHT*8
	g.position_xz=focus
	g.yaw=0
	foe.hp=17
	foe.next=g.siege.elapsed
	foe.carries_bow=false
	foe.node.rotation.y=PI
	if not g.siege._hero_attack(foe): fail(map+" weapon fixture not armed"); return
	m.chain_next=0
	m.chain_until=g.now+1
	if not g.attack(""): fail(map+" finishing input rejected"); return
	while g.contact_at>=0: advance(g,1)
	if foe.hp!=0 or sound.counts.get("meleeMetal",0)!=1 or fx.hits[-1].surface!=&"metal": fail(map+" fatal weapon interruption missed metal cue")
	if fx.hits.size()>Fx.MAX_HITS or fx.dust.size()>Fx.MAX_DUST or sound.voices.size()!=8: fail(map+" unbounded FX/voices")
	# Non-final, actual tree damage deserves its own wood sound; final
	# harvest still uses the original event, not two stacked sounds.
	g.siege.phase="prep"
	advance(g,65)
	var tree:Dictionary=g.resources["tree-0"]
	var at:=Vector2(tree.x,tree.z)
	for offset:Vector2 in [Vector2.DOWN,Vector2.UP,Vector2.LEFT,Vector2.RIGHT]:
		g.position_xz=at+offset*1.8
		if g._line_clear(at,tree.id): break
	var old_hp:=int(tree.hp)
	var wood_before:=int(sound.counts.get("woodCut",0))
	if not g.attack(tree.id): fail(map+" tree input rejected"); return
	while g.contact_at>=0: advance(g,1)
	if tree.hp!=old_hp-1 or int(sound.counts.get("woodCut",0))!=wood_before+1: fail(map+" missing exactly one wood impact")
	print("AXE FEEDBACK ",map," held_ms=",m.CONTACT_HOLD*1000," material_voices=",sound.counts," max_dust=",Fx.MAX_DUST)

func run()->void:
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for map:String in ["compact","frontier"]:
		var g:=open_normal(fort,map)
		one(g,map)
		await process_frame
	fort.queue_free()
	await process_frame
	quit(0 if problems.is_empty() else 1)
