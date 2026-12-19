extends SceneTree
# godot --headless --path . --script res://tests/verify_ally_performance.gd
var issues:Array[String]=[]

func _initialize()->void:
	run.call_deferred()

func fail(reason:String)->void:
	issues.append(reason)
	printerr(reason)

func guard_pair(g:Node3D,map:String)->void:
	var guards:Array=g.garrison.guards
	if guards.size()<3:
		fail(map+" garrison absent")
		return
	var unit:Dictionary=guards[0]
	var other:Dictionary=guards[1]
	var start:Vector2=unit.at
	for i in 106:
		g.now+=1.0/60.0
		g.garrison.tick(1.0/60.0)
	var route_move:float=start.distance_to(unit.at)
	if route_move<.45: fail(map+" actual patrol never moved")
	g.position_xz=Vector2(-4.0,-24.0)
	unit.at=g.position_xz
	other.at=g.position_xz+Vector2(1.9,1.0)
	unit.look=Vector2.RIGHT
	other.look=Vector2.LEFT
	unit.duty="patrol"
	other.duty="hold"
	unit.anim.invalidate()
	other.anim.invalidate()
	var rig=unit.anim
	var rig2=other.anim
	var count0:int=rig.footfalls
	var still_samples:=0
	var last:Dictionary={}
	var drift:=0.0
	var lift:=0.0
	var lean:=0.0
	var brake:=0.0
	var steer:=0.0
	var blink:=1.0
	var blink_other:=1.0
	var first_blink:=-1
	var other_blink:=-1
	var fixed_count:=0
	var eye:Node3D=rig.face.EyeL[0]
	var eye2:Node3D=rig2.face.EyeL[0]
	var body:Node3D=unit.parts.BodyPivot[0]
	var tempo:=0.0
	for k in 320:
		var dt:=1.0/60.0
		var forward:=Vector2.RIGHT if k<99 else Vector2.DOWN
		var speed:=1.52 if k<180 else 0.0
		unit.at+=forward*speed*dt
		if speed>.0: unit.look=forward
		g.garrison._pose(unit,speed,dt)
		g.garrison._pose(other,0.0,dt)
		var tested:Vector3=unit.node.position
		if Vector2(tested.x,tested.z).distance_squared_to(unit.at)>.00002: fail(map+" pose moved the gameplay root")
		var active:int=rig.swing
		for i in 2:
			var shoe:Node3D=unit.parts["FootL" if i==0 else "FootR"][0]
			var p:=shoe.global_position
			var anchor:Vector3=rig.pins[i]
			if i!=active and last.has(i) and anchor.is_equal_approx(last[i]) and speed>0:
				drift=maxf(drift,anchor.distance_to(p))
				still_samples+=1
			if i==active:
				lift=maxf(lift,p.y-g.ground(Vector2(p.x,p.z))-float(rig.soles[i]))
				last.erase(i)
			else:
				last[i]=anchor
		if k<20: lean=maxf(lean,body.rotation.x)
		if k>97 and k<122: steer=maxf(steer,absf(body.rotation.z))
		if k in range(178,194): brake=minf(brake,body.rotation.x)
		if k==179: tempo=float(rig.footfalls-count0)/3.0
		if k==224: fixed_count=rig.footfalls
		var closure:=eye.scale.y/float(rig.face.EyeL[2].y)
		var closure2:=eye2.scale.y/float(rig2.face.EyeL[2].y)
		blink=minf(blink,closure)
		blink_other=minf(blink_other,closure2)
		if closure<.40 and first_blink<0: first_blink=k
		if closure2<.40 and other_blink<0: other_blink=k
	var pupil:Node3D=rig.face.PupilL[0]
	var brow:Node3D=rig.face.BrowL[0]
	var neutral_pupil:Vector3=rig.face.PupilL[1]
	var neutral_brow:Vector3=rig.face.BrowL[3]
	unit.target={"at":unit.at+Vector2.LEFT*2.0}
	for _i in 28: g.garrison._pose(unit,0.0,1.0/60.0)
	print("ALLY PATROL ",map," actual route=",route_move," footfall/s=",tempo,
		" support drift=",drift," support samples=",still_samples," boot arc=",lift,
		" launch=",lean," brake=",brake," turn=",steer," stagger blink frames ",first_blink," / ",other_blink,
		" pupil offset=",pupil.position.x-neutral_pupil.x," brow=",brow.rotation.z-neutral_brow.z)
	if tempo<1.6 or tempo>2.65 or still_samples<145 or drift>.00013 or lift<.09:
		fail(map+" gait too fast or planted step slid")
	if lean<.08 or steer<.06 or brake>-.045 or rig.footfalls!=fixed_count:
		fail(map+" missing launch/turn/settle or stepping in place")
	if blink>.23 or blink_other>.23 or abs(first_blink-other_blink)<7:
		fail(map+" eyes did not blink independently")
	if absf(pupil.position.x-neutral_pupil.x)<.027 or absf(brow.rotation.z-neutral_brow.z)<.06:
		fail(map+" pupils or brows ignore a real target")

func recruit(g:Node3D,map:String)->void:
	g.position_xz=g.hired_builders.camp
	g.siege.phase="prep"
	g.updating=true
	var tap:=InputEventKey.new()
	tap.physical_keycode=KEY_K
	tap.pressed=true
	g._unhandled_input(tap)
	g.updating=false
	if g.hired_builders.team.is_empty():
		fail(map+" K at camp did not hire")
		return
	var helper:Dictionary=g.hired_builders.team[0]
	var eye:Node3D=helper.anim.face.EyeL[0]
	if not helper.anim.face.has(&"BrowR") or eye==g.crew.anim.face.EyeL[0]: fail(map+" recruit face rig shared incorrectly")

func enter_normal(f:Node3D,map:String)->Node3D:
	f.menu._select_map(map)
	f.menu.find_child("normal_"+map,true,false).pressed.emit()
	var g:Node3D=f.session
	g.updating=false
	return g

func gallery(f:Node3D)->void:
	var g:=enter_normal(f,"frontier")
	g.canvas.hide()
	var folder:=OS.get_environment("ALLIES_CAPTURE_DIR")
	var at:=Vector2(-4.4,-24.0)
	g.position_xz=at+Vector2(5.4,8.0)
	var rows:Array=g.garrison.guards
	rows[0].at=at+Vector2(-.43,-.66)
	rows[1].at=at+Vector2(1.43,.68)
	rows[2].node.hide()
	for i in 78:
		var dt:=1.0/30.0
		g.now+=dt
		for j in 2:
			var actor:Dictionary=rows[j]
			var direction:=Vector2.RIGHT if i<32 else Vector2.DOWN
			var speed:=1.52 if j==0 else 1.26
			if i<4 or i>=50: speed=0.0
			actor.at+=direction*speed*dt
			actor.look=direction if speed>.001 else actor.look
			actor.duty="patrol"
			actor.stride+=speed*dt*6.0
			g.garrison._pose(actor,speed,dt)
		g._update_view(dt)
		var center:Vector2=(rows[0].at as Vector2).lerp(rows[1].at,.41)
		var p:=Vector3(center.x,g.ground(center)+1.08,center.y)
		g.cam.position=p+Vector3(-.25,1.30,-4.40)
		g.cam.look_at(p)
		await RenderingServer.frame_post_draw
		var img:=root.get_texture().get_image()
		if img.save_jpg(folder.path_join("%03d.jpg"%i),.93)!=OK:
			quit(3)
			return
	quit(0)

func run()->void:
	var f:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(f)
	await process_frame
	if OS.get_cmdline_user_args().has("--allies-gallery"):
		await gallery(f)
		return
	for map in ["compact","frontier"]:
		var g:=enter_normal(f,map)
		guard_pair(g,map)
		recruit(g,map)
		f.menu._select_map(map)
		f.menu.find_child("OrcTide",true,false).pressed.emit()
		await process_frame
		var tide:Node3D=f.session
		tide.updating=false
		if not tide.fort_test.orc_tide or tide.garrison.guards.size()<4 or not tide.garrison.guards[3].anim.face.has(&"PupilL"):
			fail(map+" menu tide garrison lost updated rig")
	f.queue_free()
	await process_frame
	quit(0 if issues.is_empty() else 1)
