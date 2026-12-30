extends "res://tests/verify_mob_combat.gd"
## Follow boot pivots and the spider's lower legs in world space. On every
## step at least half the feet should stay planted, including during a turn.
const DT := 1.0/60
const TYPES := ["runner","orc","champion","mage","bone","guardian","brute"]

# Lowest points on the four lower-leg meshes, mirrored on the right.
const CLAWS := [Vector2(.661,-.472),Vector2(.826,-.216),Vector2(.811,.221),Vector2(.643,.493)]

func _feet(foe: Dictionary, kind: String) -> Array[Node3D]:
	var model: Node3D=foe.node
	var feet: Array[Node3D]=[]
	if kind=="guardian":
		model.player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		for side in ["L","R"]: feet.append(model.actor.find_child("Boot_"+side,true,false))
	elif kind=="brute":
		for i in 8: feet.append(foe.parts["Leg%d"%i][0])
	else:
		for side in ["L","R"]: feet.append(foe.parts["Foot"+side][0])
	return feet

func _sole(foot:Node3D, kind:String, i:int) -> Vector3:
	if kind!="brute": return foot.global_position
	var tip:Vector2=CLAWS[i%4]
	return foot.to_global(Vector3(-tip.x if i<4 else tip.x,-.464,tip.y))

func _exercise(kind: String) -> void:
	var unit:={"type":"runner" if kind in ["bone","mage"] else kind,"bone":kind=="bone","mage":kind=="mage","lab_tag":1}
	var foe:=_spawn(unit,Vector2(0,-26))
	var model: Node3D=foe.node
	var feet:=_feet(foe,kind)
	model.rotation.y=0.0 if kind=="guardian" else PI
	var last:=PackedVector3Array()
	last.resize(feet.size())
	var samples:=[]
	for speed: float in [1.32,.36,0.0,1.52]:
		var drift:=0.0
		var highest:=0.0
		var travel:=0.0
		for frame in 100:
			raid.elapsed+=DT
			var heading:=Vector2.DOWN.rotated(.016*frame if speed>1.5 else 0.0)
			foe.at+=heading*speed*DT
			raid._pose(foe,heading,speed*DT,DT)
			if kind=="guardian": model.player.advance(DT)
			var slides: Array[float]=[]
			for i in feet.size():
				var point:=_sole(feet[i],kind,i)
				var shift:=point-last[i]
				slides.append(Vector2(shift.x,shift.z).length())
				last[i]=point
				if frame>=60: highest=maxf(highest,shift.length())
			if frame>=24:
				slides.sort()
				drift+=slides[feet.size()/2-1]
				travel+=speed*DT
		var label:="%s speed %.2f drift %.4f" % [kind,speed,drift]
		_check(drift<.003+travel*.10,label+" planted feet slide")
		if speed==0: _check(highest<.003,label+" still stepping at rest")
		elif speed>1: _check(highest>speed*DT*1.25,label+" no swinging feet")
		samples.append(snappedf(drift,.001))
	print("FOOTING ",kind," support drift m ",samples)

# An interrupted step followed by a turn used to leave the last boot
# planted behind the body until the other foot had taken a full stride.
func _cut(kind: String, hz: int, braking: bool) -> void:
	var unit:={"type":"runner" if kind in ["bone","mage"] else kind,"bone":kind=="bone","mage":kind=="mage","lab_tag":1}
	var foe:=_spawn(unit,Vector2(0,-12))
	foe.node.rotation.y=PI
	var dt:=1./hz
	var velocity:=Vector2.ZERO
	var facing:=Vector2.DOWN
	var widest:=0.
	var reach:=0.
	var narrowest:=1.
	var left:Node3D=foe.parts.FootL[0]
	var right:Node3D=foe.parts.FootR[0]
	var last_l:=left.global_position
	var last_r:=right.global_position
	var heading:=[Quaternion.IDENTITY,Quaternion.IDENTITY]
	var angular_speed:=0.
	var drift:=0.
	for frame in 6*hz:
		var t:=frame*dt
		var turn:=-1.43*smoothstep(.71,.95,t)+2.71*smoothstep(1.71,1.9,t)-2.36*smoothstep(3.,3.2,t)
		var aim:=Vector2.DOWN.rotated(turn)*2.9
		if (t>1.3 and t<1.6) or (t>2.42 and t<2.82) or t>4.1: aim=Vector2.ZERO
		if braking:
			# Short, repeated stops while turning used to restart a swing
			# from the planted heading, flipping the boot in one frame.
			velocity=Vector2.ZERO if fposmod(t,.42)<.115 or t>4.1 else Vector2.DOWN.rotated(turn)*2.9
		else:
			velocity=velocity.lerp(aim,1.-exp(-12.*dt))
		if aim.is_zero_approx() and velocity.length()<.23: velocity=Vector2.ZERO
		if not velocity.is_zero_approx(): facing=velocity.normalized()
		if t>4.5: facing=Vector2.DOWN.rotated(-1.08+2.7*smoothstep(4.5,4.8,t))
		raid.elapsed+=dt
		foe.at+=velocity*dt
		raid._pose(foe,facing,velocity.length()*dt,dt)
		for i in 2:
			var boot:=left if i==0 else right
			var orientation:=boot.global_basis.orthonormalized().get_rotation_quaternion()
			if frame>0: angular_speed=maxf(angular_speed,orientation.angle_to(heading[i])/dt)
			heading[i]=orientation
		var l:=left.global_position
		var r:=right.global_position
		var l0:=left.get_parent_node_3d().to_global(foe.parts.FootL[1])
		var r0:=right.get_parent_node_3d().to_global(foe.parts.FootR[1])
		var across:=(r0-l0).slide(Vector3.UP)
		# A staggered stance can be narrow in projection. Measure both
		# the side ordering and the actual clearance in the ground plane.
		var gap:=(r-l).slide(Vector3.UP)
		if gap.dot(across)<=0.: narrowest=0.
		else: narrowest=minf(narrowest,gap.length()/across.length())
		widest=maxf(widest,l.distance_to(r))
		if frame>0: drift=maxf(drift,minf(l.distance_to(last_l),r.distance_to(last_r)))
		last_l=l
		last_r=r
		reach=maxf(reach,maxf((l-l0).slide(Vector3.UP).length(),(r-r0).slide(Vector3.UP).length()))
	_check(narrowest>.61,"%s %d Hz boot clearance %.3f"%[kind,hz,narrowest])
	_check(drift<.003,"%s %d Hz both boots slid %.3f m"%[kind,hz,drift])
	var label:="%s %d Hz %s"%[kind,hz,"braking" if braking else "turn"]
	_check(angular_speed<16.,label+" boot snapped %.1f rad/s"%angular_speed)
	_check(widest<(1.67 if braking else 1.55) and reach<(1.08 if braking else .98),label+" spread %.3f reach %.3f"%[widest,reach])
	_check(foe.walk.swing<0,kind+" did not finish interrupted swing")

# Hitting a wall can cancel a whole step while the route turns. Apply
# the same turn limit as in the crowd, but leave a strike free to aim.
func _blocked_turn() -> void:
	var foe:=_spawn({"type":"runner","lab_tag":1},Vector2(0,-24))
	var model:Node3D=foe.node
	var origin:Vector2=foe.at
	model.rotation.y=0.
	raid.motion.begin([foe])
	raid.planning_steps=true
	var peak:=0.
	for i in 36:
		var old:=model.rotation.y
		raid.elapsed+=DT
		raid._pose(foe,Vector2.RIGHT,0.,DT,raid.StepMode.MARCH)
		peak=maxf(peak,absf(angle_difference(old,model.rotation.y)))
	_check(peak<.10 and absf(angle_difference(model.rotation.y,-PI*.5))<.04,"abrupt or stalled turn while blocked")
	var old:=model.rotation.y
	raid.elapsed+=DT
	raid._pose(foe,Vector2.DOWN,0.,DT,raid.StepMode.BRACE)
	_check(absf(angle_difference(old,model.rotation.y))>.20,"marching limit held back attack aim")
	_check(foe.at==origin,"facing displaced the collision body")
	raid.planning_steps=false

# In a queue short and blocked steps alternate. A guardian must retain
# the clip, while the spider has to turn without crossing adjacent claws.
func _heavy_turn(kind:String, hz:int) -> void:
	var foe:=_spawn({"type":kind,"lab_tag":1},Vector2(0,-12))
	var model:Node3D=foe.node
	var feet:=_feet(foe,kind)
	model.rotation.y=0. if kind=="guardian" else PI
	var dt:=1./hz
	var last:=PackedVector3Array()
	last.resize(feet.size())
	var slide:=0.
	var clearance:=INF
	var resets:=0
	raid.planning_steps=true
	for i in 5*hz:
		var t:=i*dt
		var speed:=1.32 if t<2. else .87 if i%3>0 else 0.
		var facing:=Vector2.DOWN.rotated(1.48*sin(t*1.6))
		raid.elapsed+=dt
		raid.motion.begin([foe])
		foe.at+=facing*speed*dt
		raid._pose(foe,facing,speed*dt,dt,raid.StepMode.MARCH)
		if kind=="guardian":
			model.player.advance(dt)
			if model.state!=&"Walk": resets+=1
		var drift:Array[float]=[]
		for k in feet.size():
			var p:=_sole(feet[k],kind,k)
			drift.append((p-last[k]).slide(Vector3.UP).length())
			last[k]=p
			if k%4>0: clearance=minf(clearance,p.distance_to(last[k-1]))
		drift.sort()
		if t>.25: slide+=drift[feet.size()/2-1]
	raid.planning_steps=false
	var label:="%s %d Hz"%[kind,hz]
	print("FOOTING ",label," drift=",slide," clearance=",clearance," resets=",resets)
	_check(resets==0,label+" restarted walk in a queue")
	_check(clearance>(.44 if kind=="guardian" else .09),label+" feet overlap")
	_check(slide<.08,label+" lost ground contact")

func _run() -> void:
	fort=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	_open()
	raid.begin()
	g.arcade_horde.auto_spawn=false
	g.position_xz=Vector2(12,5)
	_blocked_turn()
	for kind in TYPES:
		_exercise(kind)
		if kind in ["brute","guardian"]:
			for hz in [40,60]: _heavy_turn(kind,hz)
		else:
			for hz in [40,60]:
				_cut(kind,hz,false)
				_cut(kind,hz,true)
	_clear_actors()
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	print("LEGACY FOOTING errors=",errors.size())
	quit(0 if errors.is_empty() else 1)
