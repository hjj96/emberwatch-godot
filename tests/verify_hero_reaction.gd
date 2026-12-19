extends SceneTree
# godot --headless --path . --script res://tests/verify_hero_reaction.gd
var issues:Array[String]=[]

func _initialize()->void:
	run.call_deferred()

func fail(reason:String)->void:
	issues.append(reason)
	printerr(reason)

func step(g:Node3D,input:=Vector2.ZERO,dt:=1.0/120.0)->void:
	g.tick(dt,input)
	g._update_view(dt)

func part(g:Node3D,id:String)->Node3D:
	return g.motion_keys[id][0]

func clear_course(g:Node3D)->Vector2:
	for z in range(-37,39,3):
		for x in range(-39,38,3):
			var p:=Vector2(x,z)
			if not g._blocked(p,p,0.0,5.2,"",false) and g._surface(p,g.data.wet)<.06: return p
	return Vector2(0,7)

func reaction_case(g:Node3D,direction:Vector2,heavy:bool,map:String)->void:
	var feet:=[part(g,"FootL"),part(g,"FootR")]
	var hands:=[part(g,"HandL"),part(g,"HandR")]
	var eye:=part(g,"HeadPivot")
	var body:=part(g,"BodyPivot")
	var start_at:Vector2=g.position_xz
	var before_feet:=[feet[0].global_position,feet[1].global_position]
	var before_hands:=[hands[0].position,hands[1].position]
	var before_eye:=eye.rotation
	var before_body:=body.global_position
	var max_lift:=Vector2.ZERO
	var max_shift:=Vector2.ZERO
	var max_hands:=Vector2.ZERO
	var shift:=0.0
	var shake:=0.0
	var settle:=0.0
	var stationary:=0.0
	var stops:=0
	var m=g.hero_motion
	var instant:float=g.now
	m.receive_hit(direction,.95,instant,true,heavy)
	var previous:=Vector3.INF
	var peak_step_error:=0.0
	for i in 102:
		step(g)
		stationary=maxf(stationary,g.position_xz.distance_to(start_at))
		shift=maxf(shift,Vector2(body.global_position.x-before_body.x,body.global_position.z-before_body.z).dot(direction))
		if g.now-instant>.30 and g.now-instant<.58: shake=maxf(shake,absf(eye.rotation.y-before_eye.y))
		for k in 2:
			var foot_at:Vector3=feet[k].global_position
			max_lift[k]=maxf(max_lift[k],foot_at.y-float(before_feet[k].y))
			var lateral:=Vector2(foot_at.x-float(before_feet[k].x),foot_at.z-float(before_feet[k].z))
			max_shift[k]=maxf(max_shift[k],lateral.dot(direction))
			max_hands[k]=maxf(max_hands[k],hands[k].position.distance_to(before_hands[k]))
		if not m.hit_feet.is_empty():
			var age:float=(g.now-instant)/m.hit_length
			var idx:int=m.hit_feet.tip
			var p:Vector3=feet[idx].global_position
			if age>.32 and age<.46:
				stops+=1
				if previous.is_finite(): peak_step_error=maxf(peak_step_error,p.distance_to(previous))
				previous=p
		if i>=95:
			settle=maxf(settle,(body.global_position-before_body).length())
	print("HERO RECOIL ",map," direction=",direction," lift=",max_lift," feet shift=",max_shift,
		" arm offsets=",max_hands," recoil=",shift," settle=",settle," shake=",shake," drift=",peak_step_error)
	if minf(max_lift.x,max_lift.y)<.105 or minf(max_shift.x,max_shift.y)<.108 or maxf(max_shift.x,max_shift.y)<.28:
		fail(map+" no separate lift/replant on both feet")
	if minf(max_hands.x,max_hands.y)<.18 or shake<.065 or shift<.15 or settle>.046:
		fail(map+" lost directional full body pose or return")
	if stationary>.0001 or stops<7 or peak_step_error>.001:
		fail(map+" cosmetic planting moved the hitbox or slid the lead foot")

func run()->void:
	var f:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(f)
	await process_frame
	for map in ["compact","frontier"]:
		f._open_live(map)
		var g:Node3D=f.session
		g.updating=false
		g.position_xz=clear_course(g)
		for _i in 8: step(g)
		reaction_case(g,Vector2.LEFT,false,map)
		reaction_case(g,Vector2.RIGHT,true,map)
		reaction_case(g,Vector2.DOWN,true,map)
		var begin:Vector2=g.position_xz
		g.hero_motion.receive_hit(Vector2.LEFT,1.0,g.now,true,true)
		var max_actual:=0.0
		for _i in 12:
			step(g,Vector2.RIGHT)
			max_actual=maxf(max_actual,g.position_xz.distance_to(begin))
		if max_actual<.44:
			fail(map+" brace animation delayed walking")
		var jump_position:Vector2=g.position_xz
		var jump_momentum:Vector2=g.pace
		g.jump()
		step(g,Vector2.ZERO)
		if g.air<.06: fail(map+" recoil delayed jump")
		var actual_apex:=float(g.air)
		g.hero_motion.receive_hit(Vector2.LEFT,.76,g.now,false)
		var air_layer:=0.0
		for _i in 60:
			step(g)
			actual_apex=maxf(actual_apex,g.air)
			if not g.hero_motion.hit_feet.is_empty(): fail(map+" ghost feet planted in midair")
			air_layer=maxf(air_layer,float(g.hero_motion.received_pose(g.now,g.visual_yaw).get("snap",0.0)))
		g.hero_motion.clear_hit()
		g.position_xz=jump_position
		g.pace=jump_momentum
		g.air=0.0
		g.lift_velocity=0.0
		g.floor_id=""
		g.jump()
		var control_apex:=0.0
		for _i in 61:
			step(g)
			control_apex=maxf(control_apex,g.air)
		print("AIR RECOIL ",map," apex=",actual_apex," control=",control_apex," response=",air_layer)
		if actual_apex<1.48 or absf(actual_apex-control_apex)>.002 or air_layer<.65:
			fail(map+" missing airborne reaction or changed the jump")
		# Legacy hazards must not lose their old visual signal now that
		# directed melee takes a separate path.
		g.siege.phase="wave"
		g.siege.spawn_index=g.siege.opening.queue.size()
		if not g.hurt_hero(4,"qa-legacy"): fail(map+" legacy damage refused")
		g._update_view(1.0/120.0)
		if g.actor.rotation.z<.18 or not g.hero_motion.received_pose(g.now,g.visual_yaw).is_empty():
			fail(map+" did not preserve the old non-directional reaction")
		for _i in 34: step(g)
		if absf(g.actor.rotation.z)>.002: fail(map+" legacy animation did not settle")
	f.queue_free()
	await process_frame
	quit(0 if issues.is_empty() else 1)
