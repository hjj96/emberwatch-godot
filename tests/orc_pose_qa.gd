extends RefCounted

static func run(root: Node3D,capture: bool) -> void:
	root._open_live("frontier","orc_tide",true)
	var g: Node3D=root.session
	var s: Node3D=g.siege
	g.updating=false
	await root.get_tree().process_frame
	if capture:
		await _capture(root,g,s)
		return
	var errors: Array[String]=[]
	var acquired: Dictionary={}
	for family in ["runner","champion"]:
		s._spawn({"type":family,"portal":1,"rank":21 if family=="champion" else 4})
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
	var timings := {}
	for family in acquired:
		var foe: Dictionary=acquired[family]
		var panel: Dictionary={}
		var facing:=Vector2.DOWN
		for candidate in g.build.records.values():
			if candidate.type!="wall" or candidate.z!=-8 or candidate.hp<=50: continue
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
		if panel.hp!=hp-int(foe.stats.damage) or visible_wind<.24: errors.append(family+": missing wall hit or readable charge (before %s after %s)"%[hp,panel.hp])
		# A second wind-up interrupted by actual damage leaves no delayed hit.
		foe.stun=0.0
		var unchanged: int=panel.hp
		s._wall_begin(foe,panel,facing)
		s._damage(foe,1,foe.at-Vector2(1,0),true)
		if foe.has("wall_order") or foe.has("actor_attack") or not foe.has("impact_cue") or panel.hp!=unchanged:
			errors.append(family+": interrupted attack still live or flinch missing")
		var before: Vector2=foe.at
		var reaction := 0.0
		for i in range(31):
			s.elapsed+=1.0/60.0
			s._enemy(foe,1.0/60.0)
			var body: Node3D=foe.parts.BodyPivot[0]
			if i<14: reaction=maxf(reaction,absf(body.rotation.z))
		var core: Node3D=foe.parts.BodyPivot[0]
		timings[family]={"wind":due-from,"wrist":visible_wind,"recoil":reaction,"travel":before.distance_to(foe.at),"recover_roll":absf(core.rotation.z)}
		if before.distance_to(foe.at)<.19 or reaction<.035 or absf(core.rotation.z)>reaction:
			errors.append(family+": didn't receive, travel, and settle after knockback")
	if not timings.has("runner") or not timings.has("champion") or float(timings.champion.wind)<=float(timings.runner.wind)+.08:
		errors.append("heavy windup did not differ from a light strike")
	print("ORC MOTION ",measures," WALL / RECOVERY ",timings)
	for error in errors: print("FAIL ",error)
	root._leave_live()
	await root.get_tree().process_frame
	root.get_tree().quit(0 if errors.is_empty() else 1)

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
		cam.position=Vector3(-15.9,5.1,10.15)
		cam.look_at(Vector3(-13.0,.90,3.34),Vector3.UP)
		await RenderingServer.frame_post_draw
		var img: Image=root.get_viewport().get_texture().get_image()
		if img==null or img.is_empty() or img.save_jpg(dir.path_join("pose-%04d.jpg"%(frame-82)),.94)!=OK:
			failed=true
			break
		if frame in [101,125,149]: img.save_png(dir.path_join("pose-%03d.png"%frame))
		if frame%30==22: print("ORC CAPTURE ",frame," active=",s.enemies.size())
	root._leave_live()
	await root.get_tree().process_frame
	root.get_tree().quit(int(failed))
