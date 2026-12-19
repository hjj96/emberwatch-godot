extends SceneTree
# godot --headless --path . --script res://tests/verify_hero_motion.gd
var issues: Array[String]=[]
var min_alignment:=1.0
var max_reach:=0.0
var max_slip:=0.0
var support_ticks:=0

func _initialize()->void:
	run.call_deferred()

func fail(reason: String) -> void:
	issues.append(reason)
	printerr(reason)

func has_stationary_combat_feet(g:Node3D,gait:Dictionary)->bool:
	return int(gait.get("swing",-1))<0 and g.stride_speed<2.4 and g.floor_id=="" and g.air<=.003 and (
		g.hero_motion.strike_style in [&"side",&"rising",&"overhead"] and
		g.now>=g.hero_motion.strike_from and g.now<g.hero_motion.strike_end)

func tick(g:Node3D,n:int,input:Vector2)->void:
	for i in n:
		var old_support:Dictionary={}
		var gait:Dictionary=g.tide_stride.get("walk",{})
		var prior_combat_feet:=has_stationary_combat_feet(g,gait)
		if not gait.is_empty():
			for slot in 2:
				if slot!=gait.swing and float(gait.u)>0.0:
					old_support[slot]=g.motion_keys[["FootL","FootR"][slot]][0].global_position
		g.tick(1.0/60.0,input)
		g._update_view(1.0/60.0)
		gait=g.tide_stride.get("walk",{})
		if not gait.is_empty():
			for slot in 2:
				var entry:Array=g.motion_keys[["FootL","FootR"][slot]]
				var foot:Node3D=entry[0]
				var hip:Vector3=foot.get_parent_node_3d().to_global(entry[1])
				max_reach=maxf(max_reach,Vector2(hip.x-foot.global_position.x,hip.z-foot.global_position.z).length())
				if old_support.has(slot) and slot!=gait.swing and float(gait.u)>0.0:
					support_ticks+=1
					var shift:Vector3=foot.global_position-(old_support[slot] as Vector3)
					# Combat can peel a stationary boot off the floor, but
					# its ground-plane anchor must still not slide. Walking
					# and all non-combat frames keep the full 3D assertion.
					if prior_combat_feet or has_stationary_combat_feet(g,gait): shift.y=0.0
					max_slip=maxf(max_slip,shift.length())

func check_heading(g:Node3D,expected:Vector2,label:String)->void:
	var head:Node3D=g.motion_keys.HeadPivot[0]
	var nose:Node3D=g.actor.find_child("Nose",true,false)
	var face:Vector3=nose.global_position-head.global_position
	var heading:=Vector2(face.x,face.z).normalized()
	var dot:=heading.dot(expected.normalized())
	min_alignment=minf(min_alignment,dot)
	if dot<.96: fail("%s: wrong model front: %s vs %s (dot %.3f)"%[label,heading,expected,dot])

func clear_course(g:Node3D)->Vector2:
	for z in range(-40,41,3):
		for x in range(-40,41,3):
			var p:=Vector2(x,z)
			if not g._blocked(p,p,0.0,5.4,"",false) and g._surface(p,g.data.wet)<.04: return p
	return Vector2(0,6)

func weight_case(g:Node3D,map:String)->void:
	var chest:Node3D=g.motion_keys.BodyPivot[0]
	var free:Node3D=g.motion_keys.HandL[0]
	var tool:Node3D=g.motion_keys.HandR[0]
	var neutral:Vector3=g.motion_keys.BodyPivot[1]
	var start:Vector2=g.position_xz
	var push:=0.0
	var min_brake:=0.0
	var max_bank:=0.0
	var balance:=Vector2.ZERO
	var opposing:=0
	var raw_release:=0.0
	var coast:=0.0
	# Same contact timing and controls used in game. The chest has to take
	# the weight while the floating hands move in real opposition.
	for i in 48:
		var wish:=Vector2.RIGHT if i<32 else Vector2.DOWN
		g.tick(1.0/60.0,wish,i>=12)
		g._update_view(1.0/60.0)
		if i<8: push=maxf(push,chest.rotation.x)
		if i in range(32,45): max_bank=maxf(max_bank,absf(chest.rotation.z))
		var l:float=free.position.z-float(g.motion_keys.HandL[1].z)
		var r:float=tool.position.z-float(g.motion_keys.HandR[1].z)
		if absf(l)>.05 and absf(r)>.04 and l*r<0: opposing+=1
		balance.x=minf(balance.x,chest.position.x-neutral.x)
		balance.y=maxf(balance.y,chest.position.x-neutral.x)
	var ran:float=(g.position_xz-start).length()
	var halt:Vector2=g.position_xz
	for i in 12:
		g.tick(1.0/60.0,Vector2.ZERO)
		g._update_view(1.0/60.0)
		coast=maxf(coast,g.position_xz.distance_to(halt))
		min_brake=minf(min_brake,chest.rotation.x)
		raw_release=maxf(raw_release,absf(chest.position.z-neutral.z))
	tick(g,32,Vector2.ZERO)
	var idle_min:=chest.position.y
	var idle_max:=idle_min
	for i in 40:
		tick(g,1,Vector2.ZERO)
		idle_min=minf(idle_min,chest.position.y)
		idle_max=maxf(idle_max,chest.position.y)
	print("HERO WEIGHT ",map," launch=",push," stop=",min_brake," bank=",max_bank,
		" opposing=",opposing," shift=",balance," idle spread=",idle_max-idle_min," coast=",coast)
	if push<.16 or min_brake>-.10 or max_bank<.075 or raw_release<.045:
		fail(map+" missing launch/corner/deceleration anticipation")
	if opposing<10 or balance.x>-.052 or balance.y<.052:
		fail(map+" not tracking alternating foot support")
	if ran<3.8 or coast>.14 or idle_max-idle_min>.0322:
		fail(map+" controls lost responsiveness or motion failed to settle")

func run()->void:
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for map in ["compact","frontier"]:
		fort._open_live(map)
		var g:Node3D=fort.session
		g.updating=false
		var seed_point:=clear_course(g)
		g.position_xz=seed_point
		tick(g,3,Vector2.ZERO)
		check_heading(g,Vector2.UP,map+" idle")
		weight_case(g,map)
		g.position_xz=seed_point
		tick(g,20,Vector2.ZERO)
		for dir in [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]:
			tick(g,24,dir)
			check_heading(g,dir,map+" walking")
		tick(g,24,Vector2.RIGHT)
		tick(g,5,Vector2.ZERO)
		check_heading(g,Vector2.RIGHT,map+" release hold")
		tick(g,30,Vector2.ZERO)
		check_heading(g,Vector2.UP,map+" normal idle aim")
		# Two real enemies on opposite sides. The target must not change
		# when the camera rotates between input and physical contact.
		g.siege.phase="wave"
		var initial:Dictionary=fort._rune_fixture(g,g.position_xz+Vector2.UP*1.6,"runner")
		var behind:Dictionary=fort._rune_fixture(g,g.position_xz+Vector2.DOWN*1.6,"runner")
		var front_hp:int=initial.hp
		var back_hp:int=behind.hp
		if not g.attack(""): fail(map+" swing refused")
		g.yaw=PI
		tick(g,6,Vector2.ZERO)
		check_heading(g,Vector2.UP,map+" impact locks old bearing after camera rotates")
		if absf(angle_difference(g.actor.rotation.y,0.))>.03 or initial.hp>=front_hp or behind.hp!=back_hp:
			fail(map+" locked bearing/root/damage target mismatch")
		g.siege.phase="prep"
		tick(g,32,Vector2.ZERO)
		check_heading(g,Vector2.DOWN,map+" release after impact")
		var press:float=g.now
		g.jump()
		var height:=0.0
		var max_leg_sep:=0.0
		var lifted:int=0
		var max_hand_lift:=0.0
		var landing_frames:=0
		var squash:=0.0
		var first_lift:=0.0
		for i in 85:
			tick(g,1,Vector2.RIGHT)
			height=maxf(height,g.air)
			if first_lift==0 and g.air>.003: first_lift=g.now-press
			if g.air>.2:
				lifted+=1
				var left:Node3D=g.motion_keys.FootL[0]
				var right:Node3D=g.motion_keys.FootR[0]
				max_leg_sep=maxf(max_leg_sep,absf((left.position.z-g.motion_keys.FootL[1].z)-(right.position.z-g.motion_keys.FootR[1].z)))
				max_hand_lift=maxf(max_hand_lift,g.motion_keys.HandL[0].position.y-g.motion_keys.HandL[1].y)
			elif g.hero_motion.landing_at>=0 and g.now-g.hero_motion.landing_at<.12:
				landing_frames+=1
				squash=maxf(squash,float(g.motion_keys.BodyPivot[1].y)-float(g.motion_keys.BodyPivot[0].position.y))
		if height<1.6 or lifted<30 or max_leg_sep<.25 or max_hand_lift<.25 or landing_frames<4 or squash<.107 or first_lift>.017: fail("%s incomplete air/land poses"%map)
		print("HERO MOTION ",map," real mesh headings ≥",min_alignment,"; apex=",height," pair reach spread=",max_leg_sep," arm lift=",max_hand_lift," landing frames=",landing_frames," crouch=",squash," jump input=",first_lift)
	print("FOOT CONTACT: worst flat displacement from neutral=",max_reach," held slip=",max_slip," measured=",support_ticks)
	if max_reach>1.02 or max_slip>.006 or support_ticks<130: fail("Boot range/plant stability")
	var h=preload("res://scenes/hero_motion.gd").new()
	h.movement(Vector2.RIGHT*.1,1./60.,0.)
	for i in 50: h.facing(.8,true,false,false,0.,i/60.,1./60.)
	if absf(angle_difference(h.visual,-PI*.5))>.01: fail("tactical rest must retain travel facing, not rotate after pointer")
	fort.queue_free()
	await process_frame
	quit(0 if issues.is_empty() else 1)
