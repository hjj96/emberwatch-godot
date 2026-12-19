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
		var battle_capture := capture and OS.get_cmdline_user_args().has("--hammer-shot")
		for step in range(196 if capture else 155):
			if battle_capture and step in [42,132]:
				# Actual orbit controls; same camera bounds as a player dragging the mouse.
				g.pitch=.29 if step==42 else .32
				g.yaw=.04 if step==42 else .065
				g.distance=10.4
			if battle_capture and step==159: root._live_key(g,KEY_H)
			if battle_capture and step==162: root._live_key(g,KEY_C)
			g.tick(.05,Vector2.ZERO)
			for foe in s.enemies:
				if not initial.has(foe.id): initial[foe.id]=foe.at
			peak=maxi(peak,s.enemies.size())
			if capture and step in ([157,159,161,164,166,168,170,174] if battle_capture else [115,131,149,169,189]):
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
		if launched.size()!=100 or s.spawn_index!=100 or initial.size()!=100 or peak<90 or max_x-min_x<9 or max_z-min_z<6 or advanced<75 or s.fire<=0:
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
