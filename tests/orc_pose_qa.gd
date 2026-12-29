extends RefCounted

static func run(root: Node3D,capture: bool) -> void:
	root._open_live()
	var g: Node3D=root.session
	var s: Node3D=g.siege
	g.updating=false
	await root.get_tree().process_frame
	if capture:
		await _capture(root,g,s)
		return
	# These measurements use the scripted gait's per-foot support markers.
	s.horde_kernel=null
	var errors: Array[String]=[]
	var acquired: Dictionary={}
	for family in ["runner","champion"]:
		s._spawn({"type":family,"portal":1,"rank":21 if family=="champion" else 4})
		s.spawn_index+=1
		acquired[family]=s.enemies[-1]
	var measures: Dictionary={}
	for family in acquired:
		var foe: Dictionary=acquired[family]
		foe.at=Vector2(-19.1,3.8 if family=="runner" else 5.3)
		var max_lift:=0.0
		var longest:=0.0
		var drift:=0.0
		var exact:=0
		var counter:=0
		var support:=0
		var old := {}
		for i in range(120):
			s.elapsed=float(i)/60.0
			var speed:=1.75 if family=="champion" else 3.70
			var heading:=Vector2.RIGHT if i<62 else Vector2.DOWN
			var pace:=speed/60.0 if i<102 else 0.0
			foe.at+=heading*pace
			s._pose(foe,heading,pace,1.0/60.0)
			var gait: Dictionary=foe.walk
			var updated := {}
			for f in range(2):
				var shoe: Node3D=foe.parts["FootL" if f==0 else "FootR"][0]
				var q: Vector3=shoe.global_position
				longest=maxf(longest,Vector2(q.x-foe.at.x,q.z-foe.at.y).length())
				if int(gait.swing)==f and float(gait.u)>0.0:
					max_lift=maxf(max_lift,q.y-g.ground(Vector2(q.x,q.z))-float(gait.sole[f]))
				else:
					var held: Vector3=gait.stamp[f]
					updated[f]=[held,q]
					if old.has(f) and held.is_equal_approx(old[f][0]) and pace>.013:
						drift=maxf(drift,q.distance_to(old[f][1]))
						support+=1
			old=updated
			var arm: float=foe.performance.arm
			var left: Array=foe.parts.HandL
			var right: Array=foe.parts.HandR
			var left_node: Node3D=left[0]
			var right_node: Node3D=right[0]
			var gap:=left_node.position.z-float(left[1].z)-right_node.position.z+float(right[1].z)
			if absf(arm)>.11:
				exact+=1
				if signf(arm)==signf(gap): counter+=1
		measures[family]={"drift":drift,"swing":max_lift,"reach":longest,"support":support,"opposed":counter,"samples":exact}
		if drift>.001 or support<58 or max_lift<.047 or counter<exact*.68 or exact<30 or longest>1.41:
			errors.append(family+": failed support/arm/turn quality")
	if float(measures.runner.swing)<=float(measures.champion.swing)*1.17:
		errors.append("light and heavy gait are not readable")
	g.position_xz=Vector2(6,-6)
	g.arcade_horde.grant_sections(1)
	var wall_id:String=g.arcade_horde.place("wall",Vector2(1,-6))
	var timings := {}
	for family in acquired:
		var foe: Dictionary=acquired[family]
		var panel: Dictionary={}
		var facing:=Vector2.DOWN
		for candidate in g.build.records.values():
			if candidate.id!=wall_id or candidate.hp<=50: continue
			for gap in [1.12,.98,.84]:
				foe.at=Vector2(candidate.x,candidate.z-float(gap))
				var valid: Dictionary=s._near_panel(foe,facing)
				if not valid.is_empty() and valid.type=="wall":
					panel=valid
					break
			if not panel.is_empty(): break
		if panel.is_empty():
			errors.append(family+": no reachable wall face in fixture")
			continue
		foe.goal=Vector2.ZERO
		foe.node.position=s._world(foe.at,0)
		foe.next=0.0
		foe.erase("walk")
		foe.erase("wall_recover")
		var hp: int=panel.hp
		var carry: int=s.damage_remainders.get("building:"+str(panel.id),0)
		var damage := floori((carry+foe.stats.damage*400*(115+5*foe.threat))/40000.0)
		var from: float=s.elapsed
		s._wall_begin(foe,panel,facing)
		var due: float=foe.wall_order.contact
		var pose_start: Quaternion=foe.parts.HandR[0].quaternion
		var visible_wind := 0.0
		while s.elapsed+1.0/60.0<due:
			s.elapsed+=1.0/60.0
			s._wall_resolve(foe)
			s._pose(foe,facing,0,1.0/60.0)
			visible_wind=maxf(visible_wind,pose_start.angle_to(foe.parts.HandR[0].quaternion))
			if panel.hp!=hp: errors.append(family+": damaged the wall before contact")
		s.elapsed=due+.003
		s._wall_resolve(foe)
		if panel.hp!=hp-damage or visible_wind<.24: errors.append(family+": missing wall hit or readable charge (before %s after %s)"%[hp,panel.hp])
		# Interrupt a real second wind-up. The cooldown blocks new orders
		# on the contact tick, while the first follow-through is still visible.
		foe.stun=0.0
		s.elapsed=foe.next
		s._pose(foe,facing,0,1.0/60.0)
		var unchanged: int=panel.hp
		var serial: int=foe.attack_serial
		s._wall_begin(foe,panel,facing)
		if not foe.has("wall_order") or not foe.has("actor_attack") or foe.attack_serial!=serial+1:
			errors.append(family+": missing second wind-up")
			continue
		var interrupted_due: float=foe.wall_order.contact
		var hit_at:=lerpf(foe.wall_order.start,interrupted_due,.68)
		while s.elapsed<hit_at:
			s.elapsed=minf(s.elapsed+1.0/60.0,hit_at)
			s._wall_resolve(foe)
			s._pose(foe,facing,0,1.0/60.0)
		s._damage(foe,1,foe.at-Vector2(1,0),true)
		if foe.has("wall_order") or foe.has("actor_attack") or not foe.has("impact_cue") or panel.hp!=unchanged:
			errors.append(family+": interrupted attack still live or flinch missing")
		var before: Vector2=foe.at
		var reaction := 0.0
		var shut := 0.0
		var reopened := false
		var checked_contact := false
		for i in range(31):
			s.elapsed+=1.0/60.0
			s._enemy(foe,1.0/60.0)
			if not checked_contact and s.elapsed>=interrupted_due:
				checked_contact=true
				if panel.hp!=unchanged: errors.append(family+": damage after cancelled wind-up")
			if foe.has("expression"):
				var blink: float=foe.expression.frame.z
				if i<8: shut=maxf(shut,blink)
				elif i>=12 and blink<.1: reopened=true
			var body: Node3D=foe.parts.BodyPivot[0]
			if i<14: reaction=maxf(reaction,absf(body.rotation.z))
		if not checked_contact: errors.append(family+": did not reach cancelled contact time")
		if shut<.94 or not reopened: errors.append(family+": missing blink or recovery after hit")
		var core: Node3D=foe.parts.BodyPivot[0]
		timings[family]={"wind":due-from,"wrist":visible_wind,"recoil":reaction,"blink":shut,"travel":before.distance_to(foe.at),"recover_roll":absf(core.rotation.z)}
		if before.distance_to(foe.at)<.19 or reaction<.035 or absf(core.rotation.z)>reaction:
			errors.append(family+": didn't receive, travel, and settle after knockback")
	if not timings.has("runner") or not timings.has("champion") or float(timings.champion.wind)<=float(timings.runner.wind)+.08:
		errors.append("heavy windup did not differ from a light strike")
	_profile_variation(s,errors)
	print("ORC MOTION ",measures," WALL / RECOVERY ",timings)
	for error in errors: print("FAIL ",error)
	root._leave_live()
	await root.get_tree().process_frame
	await root.menu.stop_music_for_exit()
	root.get_tree().quit(0 if errors.is_empty() else 1)

static func _profile_variation(s: Node3D,errors: Array[String])->void:
	# Two runners, same model, same collision-free pace and boots. Only the
	# individual motion choice may differ here; no movement or gameplay writes.
	var orcs:Array[Dictionary]=[]
	var notes: Dictionary={}
	for rank in [0,22]:
		s._spawn({"type":"runner","portal":1,"rank":0})
		var e:Dictionary=s.enemies[-1]
		e.march_id=rank
		e.at=Vector2(-30,6)
		e.node.rotation.y=-PI*.5
		orcs.append(e)
		notes[rank]={"look_max":0.0,"call_max":0.0,"fps_delta":0.0}
	var arm_split:=0.0
	var max_brake:=0.0
	var max_bank:=0.0
	var rush_max:=0.0
	var settle_max:=0.0
	var planted_drift:=0.0
	var prev:Dictionary={}
	for i in range(345):
		s.elapsed=float(i)/60.0
		var fast:=i<230
		var stride:=3.08/60.0 if fast else 0.0
		var heading:=Vector2.RIGHT if i<203 else Vector2.DOWN
		for e in orcs:
			var body:Node3D=e.parts.BodyPivot[0]
			var head:Node3D=e.parts.HeadPivot[0]
			var before:=head.rotation
			var hp:int=e.hp
			e.at+=heading*stride
			s._pose(e,heading,stride,1.0/60.0)
			if e.hp!=hp or e.has("actor_attack") or Vector2(e.node.position.x,e.node.position.z).distance_squared_to(e.at)>.00001:
				errors.append("the pose mutated gameplay or root")
				return
			var motion:Dictionary=e.performance
			var note:Dictionary=notes[e.march_id]
			note.look_max=maxf(float(note.look_max),absf(float(motion.scan)))
			note.call_max=maxf(float(note.call_max),float(motion.yell))
			note.fps_delta=maxf(float(note.fps_delta),head.rotation.distance_to(before))
			if i in range(207,227): max_bank=maxf(max_bank,absf(body.rotation.z))
			if i<202: rush_max=maxf(rush_max,body.rotation.x)
			if i in range(230,239): max_brake=minf(max_brake,body.rotation.x)
			if i>272: settle_max=maxf(settle_max,absf(body.rotation.x))
			var gait:Dictionary=e.walk
			for f in 2:
				if int(gait.swing)==f: continue
				var key:=int(e.march_id)*10+f
				var anchor:Vector3=gait.stamp[f]
				var foot:Node3D=e.parts["FootL" if f==0 else "FootR"][0]
				if prev.has(key) and anchor.is_equal_approx(prev[key][0]) and stride>0.0:
					planted_drift=maxf(planted_drift,foot.global_position.distance_to(prev[key][1]))
				prev[key]=[anchor,foot.global_position]
		var l:Node3D=orcs[0].parts.HandL[0]
		var r:Node3D=orcs[1].parts.HandL[0]
		arm_split=maxf(arm_split,absf(l.rotation.x-r.rotation.x))
	print("ORC HORDE PROFILE ",notes," independent arm angle=",arm_split," rush=",rush_max,
		" bank=",max_bank," brake=",max_brake," settle=",settle_max," foot slip=",planted_drift)
	if arm_split<.14 or float(notes[22].call_max)<.37 or float(notes[0].call_max)>.018 or float(notes[0].look_max)<.37:
		errors.append("shared runner model did not visibly individuate")
	if float(notes[22].fps_delta)>.2 or rush_max<.21 or max_brake>-.07 or max_bank<.075 or settle_max>.01 or planted_drift>.0001:
		errors.append("rush, corner or settle did not read cleanly")

static func _capture(root: Node3D,g: Node3D,s: Node3D) -> void:
	s.begin()
	var dir:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	var failed:=false
	for frame in range(186):
		g.tick(1.0/30.0,Vector2.ZERO)
		if frame<82 or frame>=174: continue
		g._update_view(1.0/30.0,true)
		var cam: Camera3D=root.cam
		cam.projection=Camera3D.PROJECTION_PERSPECTIVE
		if s.enemies.is_empty():
			failed=true
			break
		var subject: Vector3=s.enemies[0].node.global_position
		cam.position=subject+Vector3(-2.9,5.1,6.81)
		cam.look_at(subject+Vector3.UP*.90,Vector3.UP)
		await RenderingServer.frame_post_draw
		var img: Image=root.get_viewport().get_texture().get_image()
		if img==null or img.is_empty() or img.save_jpg(dir.path_join("pose-%04d.jpg"%(frame-82)),.94)!=OK:
			failed=true
			break
		if frame in [101,125,149]: img.save_png(dir.path_join("pose-%03d.png"%frame))
		if frame%30==22: print("ORC CAPTURE ",frame," active=",s.enemies.size())
	root._leave_live()
	await root.get_tree().process_frame
	await root.menu.stop_music_for_exit()
	root.get_tree().quit(int(failed))
