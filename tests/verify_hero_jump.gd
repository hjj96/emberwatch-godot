extends SceneTree
## Exercise the real leap, staggered touchdown and reversal on Frontier.
var errors:=0

func _initialize()->void:
	run.call_deferred()

func check(ok:bool,reason:String)->void:
	if ok: return
	errors+=1
	push_error(reason)

func step(g:Node3D,dt:float,dir:=Vector2.ZERO)->void:
	g.tick(dt,dir,true)
	g._update_view(dt)

func jump(g:Node3D,fps:int)->void:
	var dt:=1.0/float(fps)
	var chest:Node3D=g.motion_keys.BodyPivot[0]
	var armed:Node3D=g.motion_keys.HandR[0]
	var neutral:Vector3=g.motion_keys.BodyPivot[1]
	var feet:Array[Node3D]=[g.motion_keys.FootL[0],g.motion_keys.FootR[0]]
	var departure:Vector2=g.position_xz
	var lift:=0.0
	var twist:=0.0
	var axe:=0.0
	var glance:=0.0
	var front_pin:=Vector3.INF
	var rear_down:=-1.0
	var dip:=0.0
	var rise:=0.0
	g.jump()
	for i in ceili(1.19*fps):
		step(g,dt)
		if i==0: check(g.air>0,"Jump pose delayed the control")
		var delta:=chest.position-neutral
		var lead:int=g.hero_motion.lead
		if g.air>0.0:
			lift=maxf(lift,delta.y)
			twist=maxf(twist,absf(chest.rotation.y))
			axe=minf(axe,armed.rotation.x)
			if g.lift_velocity<0.0: glance=minf(glance,g.hero_expression.gaze.y)
			continue
		var walk:Dictionary=g.tide_stride.walk
		var since:float=g.now-g.hero_motion.landing_at
		if not front_pin.is_finite():
			front_pin=feet[lead].global_position
			check(walk.swing==1-lead and feet[1-lead].global_position.y-walk.stamp[1-lead].y>.077,"Both boots landed together")
		check(front_pin.distance_to(feet[lead].global_position)<.004,"First boot slid at rest")
		if walk.swing<0 and rear_down<0.0: rear_down=since
		if since<.12: dip=minf(dip,delta.y)
		else: rise=maxf(rise,delta.y)
	check(lift>.069 and twist>.24 and axe<-.67 and glance<-.52,"Flat launch, tuck or approach")
	check(rear_down>.05 and rear_down<.125 and dip<-.18 and rise>.04,"Incomplete touchdown and return")
	check(departure.distance_to(g.position_xz)<.001 and absf(chest.position.y-neutral.y)<.022,"Landing drifted")
	print("JUMP ",fps," FPS lift=",lift," twist=",twist," rear_delay=",rear_down," compression=",dip," rebound=",rise)

func turn(g:Node3D)->void:
	var dt:=1.0/60.0
	var hand:Node3D=g.motion_keys.HandR[0]
	var head:Node3D=g.motion_keys.HeadPivot[0]
	for i in 25: step(g,dt,Vector2.RIGHT)
	var lead:=0.0
	var drag:=0.0
	for i in 35:
		step(g,dt,Vector2.UP)
		if i<6:
			# The head sits under the turning chest. Measure world heading
			# relative to the moving root rather than neck rotation alone.
			var facing:=head.global_basis.z
			lead=maxf(lead,angle_difference(g.visual_yaw,atan2(-facing.x,-facing.z)))
		if i>=6: drag=minf(drag,hand.rotation.y)
	check(lead>.19 and drag<-.19,"Missing head lead or axe follow-through")
	check(absf(hand.rotation.y)<.018,"Wrist failed to settle")
	# Turning the mesh over several poses must never hold back the controls.
	var origin:Vector2=g.position_xz
	var largest:=0.0
	for i in 12:
		var old:float=g.visual_yaw
		step(g,1.0/30.0,Vector2.DOWN)
		largest=maxf(largest,absf(angle_difference(old,g.visual_yaw)))
		if i==0: check(g.position_xz.y>origin.y,"Reversal delayed movement")
	check(largest<.76 and absf(angle_difference(g.visual_yaw,PI))<.035,"Reversal snapped or stayed behind")
	print("CUT lead=",lead," axe lag=",drag," largest 30 Hz turn=",largest)

func run()->void:
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	var g:Node3D=fort.session
	g.updating=false
	g.arcade_horde.due=INF
	g.position_xz=Vector2(-6.0,5.6)
	step(g,1.0/60.0)
	for fps in [30,60,120]: jump(g,fps)
	turn(g)
	fort.queue_free()
	await process_frame
	quit(1 if errors else 0)
