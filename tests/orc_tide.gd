extends RefCounted

const Tide = preload("res://scenes/orc_tide.gd")
const DIRECTIONS := ["north","west","east","south"]

static func run(root: Node3D,capture: bool) -> void:
	var issues: Array[String]=[]
	var clip:=capture and OS.get_cmdline_user_args().has("--siege-overview-clip")
	var active:=not capture and OS.get_cmdline_user_args().has("--active-siege-smoke")
	for map in (["frontier"] if capture else ["compact","frontier"]):
		root.menu._select_map(map)
		root.menu.find_child("OrcTide",true,false).pressed.emit()
		var g: Node3D=root.session
		var s: Node3D=g.siege
		g.updating=false
		await root.get_tree().process_frame
		if s.phase!="wave" or not g.tactical_siege() or root.cam.projection!=Camera3D.PROJECTION_ORTHOGONAL or g.build.records.size()!=88:
			issues.append(map+": incomplete test scenario/camera/fort")
			root._leave_live()
			continue
		if is_instance_valid(g.get("garrison")) or is_instance_valid(g.companion) or is_instance_valid(g.crew.model):
			issues.append(map+": the siege started with friendly actors")
		var point := Vector2(6.6,-5.7)
		var aim: Vector2=root.cam.unproject_position(Vector3(point.x,g.ground(point),point.y))
		g._tactical_aim(aim)
		var measured: Vector2=g.build.aim_point(aim)
		var aim_dir := Vector2.UP.rotated(-g.yaw)
		if measured.distance_to(point)>.12 or aim_dir.dot(g.position_xz.direction_to(point))<.998:
			issues.append(map+": overhead cursor ray/aim failed")
		var initial_zoom: float=g.fort_test.overview
		var wheel:=InputEventMouseButton.new()
		wheel.button_index=MOUSE_BUTTON_WHEEL_UP
		wheel.pressed=true
		g.updating=true
		g._unhandled_input(wheel)
		g.updating=false
		if g.fort_test.overview>=initial_zoom:
			issues.append(map+": wheel did not zoom")
		g.fort_test.overview=initial_zoom
		var peaks: Array[int]=[0,0,0,0]
		var advanced: Array[int]=[0,0,0,0]
		var peak:=0
		var sample_still:=["42","96","125","149","182","219"]
		var total:=305 if clip else 225 if capture else 1100
		var dt:=1.0/30.0 if clip else .05
		for step in range(total):
			var move:=Vector2.ZERO
			if clip:
				if step in range(193,225): move=Vector2(.6,-.21)
				if step in range(245,286): move=Vector2(-.49,-.45)
				if step==232: root._live_key(g,KEY_H)
				if step==270:
					g.yaw=-PI*.5
					root._live_key(g,KEY_C)
			if active:
				# Open the northern gate from inside, move outside under the same
				# collision rules as the live player, then aim at a real target.
				if step in range(0,27): move=Vector2(-.43,-1.0)
				elif step in range(27,58): move=Vector2(0,-1)
				if step==37: root._live_key(g,KEY_O)
				if step==64: root._live_key(g,KEY_H)
				if step in [67,81,105,143,203]:
					var pick: Dictionary={}
					var best := 9.0
					for foe in s.enemies:
						var distance: float=g.position_xz.distance_to(foe.at)
						if distance<best and distance>.38:
							best=distance
							pick=foe
					if not pick.is_empty():
						var destination: Vector2=pick.at
						g._tactical_aim(root.cam.unproject_position(Vector3(destination.x,g.ground(destination),destination.y)))
						root._live_key(g,KEY_C)
				if step in range(144,204): move=Vector2(.23,.71)
			g.tick(dt,move)
			if active: g._update_view(dt)
			peak=maxi(peak,s.enemies.size())
			var alive: Array[int]=[0,0,0,0]
			for enemy in s.enemies:
				var p: int=enemy.profile.portal
				alive[p]+=1
				var inward: Vector2=-Tide.DIRECTIONS[p]
				if not enemy.has("travel_reported") and (enemy.at-Tide.ORIGINS[p]).dot(inward)>4.4:
					enemy.travel_reported=true
					advanced[p]+=1
			for i in range(4): peaks[i]=maxi(peaks[i],alive[i])
			if capture and ((clip and step>=176) or (not clip and str(step) in sample_still)):
				g._update_view(dt,step==176 or not clip)
				g._update_hud()
				await RenderingServer.frame_post_draw
				var img: Image=root.get_viewport().get_texture().get_image()
				var dir:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
				var err:=FAILED
				if img and not img.is_empty():
					err=img.save_jpg(dir.path_join("siege-%04d.jpg"%(step-176)),.94) if clip else img.save_png(dir.path_join("overhead-%03d.png"%step))
				if err!=OK: issues.append(map+": could not save capture")
				elif not clip or step%30==26: print("OVERHEAD CAPTURE ",step," active=",alive," time=",snappedf(s.elapsed,.1))
			if not capture and s.phase=="done": break
		var spawned: Array[int]=[0,0,0,0]
		var wall_hits: Array[int]=[0,0,0,0]
		var positions := {}
		var stationed := {}
		var artillery := {}
		var towers:=0
		var magic := {}
		for row in g.build.records.values():
			if row.type=="turret" or row.type=="cannon" or row.type=="catapult": towers+=1
		for event in g.events:
			if event.kind=="spawn":
				var slot:=DIRECTIONS.find(event.portal)
				if slot<0 or int(spawned[slot])>30 or event.family not in ["orc","champion","mage","runner","flyer","brute","bone","guardian"]:
					issues.append(map+": invalid portal or family "+str(event))
					continue
				var along: Vector2=Tide.DIRECTIONS[slot]
				if (event.at as Vector2).dot(along)<14.5: issues.append(map+": spawned inside fort or on wrong side")
				positions[event.id]=slot
				spawned[slot]+=1
			elif event.kind=="raidHit" and positions.has(event.source):
				wall_hits[int(positions[event.source])]+=1
			elif event.kind=="shoot" and positions.has(event.target):
				var sector: int=positions[event.target]
				artillery[sector]=int(artillery.get(sector,0))+1
			elif event.kind=="artilleryLaunch":
				var hit: Vector2=event.get("target",Vector2.ZERO) if event.get("target") is Vector2 else Vector2.ZERO
				var sector: int=0 if hit.y<-5 else 3 if hit.y>10 else 1 if hit.x<-7 else 2 if hit.x>7 else -1
				if sector>=0: artillery[sector]=int(artillery.get(sector,0))+1
			elif event.kind in ["garrisonHit","crewCover","arcadeHire","builderHired"]:
				issues.append(map+": friendly NPC event during solo siege")
			elif event.kind=="portalOpen": stationed[event.portal]=true
			elif event.kind in ["thunderBegin","runeLaunch","runeHit","runeCatch"]:
				magic[event.kind]=int(magic.get(event.kind,0))+1
		if spawned!=[28,24,24,24] or positions.size()!=100 or stationed.size()!=4 or s.opening.routes.size()!=4 or towers!=8 or peak<72:
			issues.append(map+": full four fronts or eight-piece arsenal was not verified")
		if not capture and (advanced.min()<13 or wall_hits.min()<1 or s.phase!="done" or s.kills<55 or artillery.size()<3):
			issues.append(map+": four fronts did not physically advance/fight/resolve")
		if active and (not magic.has("thunderBegin") or not magic.has("runeLaunch") or not magic.has("runeCatch")):
			issues.append(map+": active smoke did not trigger storm and hammer cycle")
		print("FOUR FRONTS ",map," spawn=",spawned," peak=",peak," by portal=",peaks," advanced=",advanced,
			" wall hits=",wall_hits," artillery sectors=",artillery," magic=",magic," result=",g.fort_test.status," kills=",s.kills," at ",snappedf(s.elapsed,.1))
		root._leave_live()
		await root.get_tree().process_frame
	for issue in issues: print("FAIL ",issue)
	root.get_tree().quit(0 if issues.is_empty() else 1)
