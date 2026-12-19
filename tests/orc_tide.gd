extends RefCounted

static func run(root: Node3D, capture: bool) -> void:
	var issues: Array[String] = []
	for map in (["frontier"] if capture else ["compact","frontier"]):
		root.menu._select_map(map)
		root.menu.find_child("OrcTide",true,false).pressed.emit()
		var g: Node3D=root.session
		var s: Node3D=g.siege
		g.updating=false
		await root.get_tree().process_frame
		if s.phase!="wave" or not g.fort_test.orc_tide:
			issues.append(map+": menu did not launch tide")
			continue
		var initial := {}
		var peak := 0
		var motion_capture := capture and OS.get_cmdline_user_args().has("--clip-shot")
		var battle_capture := capture and OS.get_cmdline_user_args().has("--hammer-shot")
		var dt:=1.0/20.0 if motion_capture else .05
		for step in range(265 if motion_capture else 196 if capture else 155):
			if battle_capture or motion_capture:
				# Use the live gameplay camera and normal player abilities. Never
				# alter enemy placement, advance spawns, or stage additional bots.
				g.pitch=.31+.07*smoothstep(99,213,step)
				g.yaw=-.10+.17*smoothstep(100,190,step)
				g.distance=9.4+.82*smoothstep(110,226,step)
				if step==159: root._live_key(g,KEY_H)
				if step==164: root._live_key(g,KEY_C)
				if step==197: root._live_key(g,KEY_SPACE)
				if step==212: root._live_key(g,KEY_C)
			var input:=Vector2.ZERO
			if motion_capture and step in range(179,252):
				input=Vector2(.59,.81).rotated(-g.yaw)
			g.tick(dt,input,motion_capture and step>=183)
			for foe in s.enemies:
				if not initial.has(foe.id): initial[foe.id]=foe.at
			peak=maxi(peak,s.enemies.size())
			if motion_capture and step>=108 and step<248:
				g._update_view(dt,step==108)
				g._update_hud()
				await RenderingServer.frame_post_draw
				var img: Image=root.get_viewport().get_texture().get_image()
				var path:=OS.get_environment("EMBERWATCH_CAPTURE_DIR").path_join("tide-%04d.jpg"%(step-108))
				if img==null or img.is_empty() or img.save_jpg(path,.92)!=OK: issues.append("no viewport capture: "+path)
				if step%20==8: print("CLIP frame=",step-108," active=",s.enemies.size()," sim=",s.elapsed)
			elif capture and step in ([154,159,165,168,173,180,185,190] if battle_capture else [115,131,149,169,189]):
				g._update_view(.05,true)
				g._update_hud()
				await RenderingServer.frame_post_draw
				var img: Image=root.get_viewport().get_texture().get_image()
				var path:=OS.get_environment("EMBERWATCH_CAPTURE_DIR").path_join("%s-tide-%03d.png"%[map,step])
				if img==null or img.is_empty() or img.save_png(path)!=OK: issues.append("no viewport capture: "+path)
				else: print("CAPTURE ",path," size=",img.get_size()," active=",s.enemies.size()," sim=",s.elapsed)
		var launched := {}
		var families := {}
		for event in g.events:
			if event.kind=="spawn":
				launched[event.id]=true
				families[event.family]=int(families.get(event.family,0))+1
		var banners := 0
		var phases := {}
		for entry in s.opening.queue:
			if entry.standard: banners+=1
			phases[entry.step_phase]=true
		if banners!=5 or phases.size()!=100: issues.append(map+": missing distinct flagbearers or gait phases")
		var min_x := INF
		var max_x := -INF
		var min_z := INF
		var max_z := -INF
		var advanced := 0
		for foe in s.enemies:
			if not foe.family in ["orc","champion","mage"] or not is_instance_valid(foe.node):
				issues.append(map+": non-orc or missing actor "+str(foe.id))
			min_x=minf(min_x,foe.at.x); max_x=maxf(max_x,foe.at.x)
			min_z=minf(min_z,foe.at.y); max_z=maxf(max_z,foe.at.y)
			if foe.at.distance_to(initial[foe.id])>1.0: advanced+=1
		if launched.size()!=100 or s.spawn_index!=100 or initial.size()!=100 or peak!=100 or (not motion_capture and (max_x-min_x<9 or max_z-min_z<6 or advanced<75)) or s.fire<=0:
			issues.append(map+": wave shape, movement or spawn count incorrect")
		print("ORC TIDE ",map," unique=",launched.size()," peak=",peak," families=",families," frontage=",snappedf(max_x-min_x,.1)," depth=",snappedf(max_z-min_z,.1)," advanced=",advanced," hearth=",s.fire)
		if not capture:
			for step in range(650):
				if s.phase!="wave": break
				g.tick(.10,Vector2.ZERO)
			var hits := 0
			var gunshots := 0
			for event in g.events:
				if event.kind=="raidHit": hits+=1
				if event.kind=="artilleryLaunch": gunshots+=1
			if hits==0 or gunshots==0 or s.kills<=0 or s.phase!="done":
				issues.append(map+": no verified artillery, wall conflict or natural outcome")
			print("TIDE SIEGE ",map," result=",g.fort_test.status," wall hits=",hits," artillery=",gunshots," defeated=",s.kills," at ",snappedf(s.elapsed,.1))
		root._leave_live()
		await root.get_tree().process_frame
	for issue in issues: print("FAIL ",issue)
	root.get_tree().quit(0 if issues.is_empty() else 1)
