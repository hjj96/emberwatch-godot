extends SceneTree
# godot --headless --path . --script res://tests/verify_hero_combat_acting.gd
const DT:=1.0/120.0
var failures:=0

func _initialize()->void:
	run.call_deferred()

func check(ok:bool,what:String)->void:
	if ok: return
	failures+=1
	printerr(what)

func step(g:Node3D,move:=Vector2.ZERO,dt:=DT)->void:
	g.tick(dt,move)
	g._update_view(dt)

func part(g:Node3D,id:String)->Node3D:
	return g.motion_keys[id][0]

func clear_course(g:Node3D)->Vector2:
	for z in range(-38,38,3):
		for x in range(-38,38,3):
			var p:=Vector2(x,z)
			if not g._blocked(p,p,0.0,5.2,"",false) and g._surface(p,g.data.wet)<.04: return p
	return Vector2(0,7)

func strikes(g:Node3D,fort:Node3D)->void:
	g.crew.set_local(true)
	g.siege.phase="wave"
	g.siege.wave=2
	g.siege.spawn_index=g.siege.opening.queue.size()
	var origin:Vector2=g.position_xz
	var target:Dictionary=fort._rune_fixture(g,origin+Vector2.UP*1.72,"runner")
	target.hp=470
	var foot_l:=part(g,"FootL")
	var foot_r:=part(g,"FootR")
	var hand:=part(g,"HandL")
	var face:Dictionary=g.hero_motion.face_parts
	check(face.size()==5,g.map_id+" missing face parts")
	if face.size()!=5: return
	var eye:Node3D=face[&"EyeL"][0]
	var eye_rest:Vector3=face[&"EyeL"][3]
	var neutral_hand:Vector3=g.motion_keys.HandL[2]
	var f_l:Vector3=foot_l.position
	var f_r:Vector3=foot_r.position
	var silhouettes:Array[Vector4]=[]
	for i in 3:
		var hp:int=target.hp
		check(g.attack(""),g.map_id+" attack refused")
		var at:float=g.contact_at
		var ready:float=g.attack_at
		var first_contact:=0
		var shape:=Vector4.ZERO
		var focus:=1.0
		var max_height:=Vector2.ZERO
		var offhand:=0.0
		while g.now<ready:
			var previous:float=g.now
			step(g)
			var palm:float=hand.rotation.x-neutral_hand.x
			offhand=maxf(offhand,absf(palm))
			focus=minf(focus,eye.scale.y/eye_rest.y)
			max_height.x=maxf(max_height.x,foot_l.position.y-f_l.y)
			max_height.y=maxf(max_height.y,foot_r.position.y-f_r.y)
			if g.now<at: check(target.hp==hp,g.map_id+" damage before contact")
			if previous<at and g.now>=at:
				first_contact+=1
				shape=Vector4(foot_l.position.y-f_l.y,foot_r.position.y-f_r.y,foot_l.rotation.x,palm)
				check(target.hp==hp-29,g.map_id+" expected one exact contact")
		check(first_contact==1 and target.hp==hp-29,g.map_id+" missed or duplicated hit event")
		check(offhand>.18 and focus<.95,g.map_id+" missing free-hand or focus response")
		check(maxf(max_height.x,max_height.y)>.095,g.map_id+" both feet static throughout swing")
		silhouettes.append(shape)
	check(silhouettes[0].y>silhouettes[0].x+.055 and silhouettes[1].x>silhouettes[1].y+.095,g.map_id+" side/rising do not load opposite legs")
	check(silhouettes[2].x<.045 and silhouettes[2].y<.045,g.map_id+" overhead boots not down at impact")
	check(silhouettes[2].w>.12 and silhouettes[0].w<-.12,g.map_id+" overhead offhand not distinct")
	check(g.position_xz.distance_to(origin)<.0001,g.map_id+" cosmetic posing moved actor root")
	print("HERO ACTING STRIKES ",g.map_id," contact silhouettes=",silhouettes," count=3; damage 3×29")

func reactions(g:Node3D)->void:
	var face:Dictionary=g.hero_motion.face_parts
	if face.size()!=5: return
	var l:Node3D=face[&"EyeL"][0]
	var r:Node3D=face[&"EyeR"][0]
	var beard:Node3D=face[&"BeardPivot"][0]
	var brow:Node3D=face[&"BrowL"][0]
	var eye_l_rest:Vector3=face[&"EyeL"][3]
	var eye_r_rest:Vector3=face[&"EyeR"][3]
	var beard_rest:Vector3=face[&"BeardPivot"][2]
	var brow_rest:Vector3=face[&"BrowL"][2]
	for i in 3:
		var styles:Array[StringName]=[&"side",&"rising",&"overhead"]
		var sides:=[Vector2.RIGHT,Vector2.LEFT,Vector2.DOWN]
		var hp:int=g.hp
		check(g.hurt_hero(12,"qa-acting",g.position_xz+sides[i]*1.18,styles[i]),
			g.map_id+" actual damage refused")
		var closure:=Vector2.ONE
		var difference:=0.0
		var drag:=0.0
		var frown:=0.0
		var closed_frames:=0
		for _frame in 104:
			step(g)
			var e:=Vector2(l.scale.y/eye_l_rest.y,r.scale.y/eye_r_rest.y)
			closure=closure.min(e)
			if e.x<.66: closed_frames+=1
			difference=maxf(difference,absf(e.x-e.y))
			drag=maxf(drag,beard.rotation.distance_to(beard_rest))
			frown=maxf(frown,brow.rotation.distance_to(brow_rest))
		check(g.hp==hp-12,g.map_id+" invalid damage/ghost hit during pose")
		check(maxf(closure.x,closure.y)<.64 and frown>.16 and drag>.065,g.map_id+" missing squint, eyebrow or follow-through")
		if i<2: check(difference>.08,g.map_id+" both eyes respond equally to a glancing blow")
		if i==2: check(closed_frames>=23,g.map_id+" heavy blow has no visibly longer brace")
		check(l.scale.is_equal_approx(eye_l_rest) and r.scale.is_equal_approx(eye_r_rest)
			and brow.rotation.is_equal_approx(brow_rest) and beard.rotation.is_equal_approx(beard_rest),
			g.map_id+" settle drift or final pose snap")
		print("HERO ACTING RECEIVED ",g.map_id," ",styles[i]," eyes=",closure," asymmetry=",difference,
			" closed_frames=",closed_frames," beard=",drag," brow=",frown)

func moving_whiff(g:Node3D)->void:
	var origin:Vector2=g.position_xz
	var hp:int=g.hp
	g.yaw=PI  # Deliberately face away from the target.
	check(g.attack(""),g.map_id+" moving whiff input refused")
	var duration:float=g.attack_at
	var at:float=g.contact_at
	while g.now<duration:
		step(g,Vector2.RIGHT)
		if g.now>=at: check(g.siege.last_axe_impacts.is_empty(),g.map_id+" missed axe made a fake contact")
	check(g.position_xz.x-origin.x>1.0 and absf(g.position_xz.y-origin.y)<.04,
		g.map_id+" supporting pose altered movement")
	check(g.hp==hp,g.map_id+" movement fixture unexpectedly lost hp")
	print("HERO ACTING WHIFF ",g.map_id," sideways=",g.position_xz.x-origin.x," contact count=0")

func run()->void:
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for map in ["compact","frontier"]:
		fort._open_live(map)
		var g:Node3D=fort.session
		g.updating=false
		g.position_xz=clear_course(g)
		for _i in 8: step(g)
		strikes(g,fort)
		# No incidental attacks: the guard is a real registered hit, while
		# the high-HP fixture keeps the three outgoing hit checks repeatable.
		reactions(g)
		moving_whiff(g)
	fort.queue_free()
	await process_frame
	quit(0 if failures==0 else 1)
