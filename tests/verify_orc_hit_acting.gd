extends "res://tests/verify_damage_type.gd"

func acting_check(g:Node3D,map:String,mode:String)->void:
	var focus:=opening(g)
	if not focus.is_finite(): fail(map+" test lane"); return
	stage(g,focus)
	var foe:=unit(g,focus+Vector2(0,-1.7),150,11)
	# Real narrow-phase axe accept, not manually injecting the acting layer.
	var head:Node3D=foe.parts.HeadPivot[0]
	var eye:Node3D=head.find_child("EyeL*",true,false)
	var other_eye:Node3D=head.find_child("EyeR*",true,false)
	var hand:Node3D=foe.parts.HandR[0]
	var palm:Node3D=hand.find_child("PalmR*",true,false)
	if palm==null or palm.get_child_count()==0: fail(map+" fixture lacks an actual held prop"); return
	var gear:=palm.get_child(0) as Node3D
	var grip_to_gear:=hand.global_transform.affine_inverse()*gear.global_transform
	var eye_rest:=eye.transform
	var eye_r_rest:=other_eye.transform
	if g.siege.axe(PI,&"side")!=0 or foe.has("hurt_acting"):
		fail(map+" whiff created a performance")
	if g.siege.axe(0.0,&"overhead")!=1 or not foe.has("hurt_acting"):
		fail(map+"/"+mode+" real hit not animated"); return
	var rig=foe.hurt_acting
	var at:float=g.siege.elapsed
	var mat:Material=rig.GLINT
	var body_max:=0.0
	var head_max:=0.0
	var l:=Vector3.ZERO
	var r:=Vector3.ZERO
	var foot_step:=0.0
	var blink:=1.0
	var different:=0.0
	var flashed:=false
	for frame in range(1,42):
		g.siege.elapsed=at+frame/60.0
		g.siege._pose(foe,Vector2.ZERO,0,1.0/60)
		if rig.active:
			var lp:Vector3=rig.joints[0].position-rig.before[0].origin
			var rp:Vector3=rig.joints[1].position-rig.before[1].origin
			if lp.length()>l.length(): l=lp
			if rp.length()>r.length(): r=rp
			different=maxf(different,lp.distance_to(rp))
			body_max=maxf(body_max,(rig.before[2].basis.get_rotation_quaternion() as Quaternion).angle_to(rig.joints[2].quaternion))
			head_max=maxf(head_max,(rig.before[3].basis.get_rotation_quaternion() as Quaternion).angle_to(rig.joints[3].quaternion))
			for leg in [4,5]:
				foot_step=maxf(foot_step,(rig.joints[leg].position as Vector3).distance_to(rig.before[leg].origin))
			if not (hand.global_transform.affine_inverse()*gear.global_transform).is_equal_approx(grip_to_gear):
				fail(map+" equipment escaped its animated hand")
			blink=minf(blink,eye.scale.y/eye_rest.basis.get_scale().y)
			if rig.lit and rig.rim.size()>0: flashed=rig.rim[0].material_overlay==mat
	if l.length()<.28 or r.length()<.28 or different<.38 or body_max<.23 or head_max<.18 or foot_step<.10 or blink>.22:
		fail(map+"/"+mode+" insufficient independent motion "+str([l,r,different,body_max,head_max,foot_step,blink]))
	if not flashed or rig.lit or rig.applied or not eye.transform.is_equal_approx(eye_rest) or not other_eye.transform.is_equal_approx(eye_r_rest):
		fail(map+"/"+mode+" face/lighting failed to reset")
	for skin in rig.rim:
		if skin.material_overlay!=null: fail(map+" lingering shared overlay")
	g.siege._damage(foe,4,focus)
	g.siege.elapsed+=.065
	g.siege._damage(foe,4,focus)
	if rig.flash_at>g.siege.elapsed-.06: fail(map+" rapid hits made the flash strobe")
	foe.gust_recover=g.siege.elapsed+.49
	g.siege.elapsed+=.11
	g.siege._enemy(foe,.11)
	if rig.lit: fail(map+" flash frozen through gust landing")
	g.siege._damage(foe,foe.hp,focus,true,&"rising")
	if foe.hp!=0 or not rig.active or not rig.applied: fail(map+" lethal hit left a stiff pose")
	print("ORC HIT ",map,"/",mode," hands ",snapped(l.length(),.001),"/",snapped(r.length(),.001),"m; head/body ",snapped(head_max,.01),"/",snapped(body_max,.01),"rad; eye ratio ",snapped(blink,.01),"; rim surfaces ",rig.rim.size())

func run()->void:
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for map in ["compact","frontier"]:
		for mode in ["normal","fort_test"]:
			fort.menu._select_map(map)
			fort.menu.mode_buttons[mode].pressed.emit()
			var g:Node3D=fort.session
			g.updating=false
			acting_check(g,map,mode)
			fort._leave_live()
			await process_frame
	fort.queue_free()
	await process_frame
	quit(0 if problems.is_empty() else 1)
