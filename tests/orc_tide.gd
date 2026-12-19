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
		var gait_capture:=capture and OS.get_cmdline_user_args().has("--gait-shot")
		var support_samples:=0
		var worst_drift:=0.0
		var swing_samples:=0
		var old_support: Dictionary={}
		var subject: Dictionary={}
		var battle_capture := capture and OS.get_cmdline_user_args().has("--hammer-shot")
		var hero_capture:=capture and OS.get_cmdline_user_args().has("--gait-hero-shot")
		var dt:=1.0/30.0 if hero_capture else 1.0/20.0 if motion_capture else .05
		for step in range(303 if hero_capture else 265 if motion_capture else 196 if capture else 155):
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
			if hero_capture:
				g.pitch=.24+.072*smoothstep(176,264,step)
				g.yaw=-.22+.22*smoothstep(176,258,step)
				g.distance=8.35+.64*smoothstep(185,260,step)
				if step in range(179,205): input=Vector2(-.42,-.33)
				elif step in range(252,291): input=Vector2(.23,.52)
				if step==233: root._live_key(g,KEY_H)
				if step==244: root._live_key(g,KEY_C)
			if motion_capture and step in range(179,252):
				input=Vector2(.59,.81).rotated(-g.yaw)
			g.tick(dt,input,motion_capture and step>=183)
			for foe in s.enemies:
				if not initial.has(foe.id): initial[foe.id]=foe.at
			peak=maxi(peak,s.enemies.size())
			if subject.is_empty():
				for e in s.enemies:
					if int(e.profile.rank)==6:
						subject=e
						break
			if not subject.is_empty() and subject.hp>0 and subject.has("walk"):
				var gait: Dictionary=subject.walk
				var sample: Dictionary={}
				for slot in range(2):
					var limb: Node3D=subject.parts["FootL" if slot==0 else "FootR"][0]
					if int(gait.swing)==slot and float(gait.u)>0.0:
						if limb.global_position.y>g.ground(Vector2(limb.global_position.x,limb.global_position.z))+float(gait.sole[slot])+.024: swing_samples+=1
						continue
					var anchor: Vector3=gait.stamp[slot]
					sample[slot]=[anchor,limb.global_position,subject.at]
					if old_support.has(slot) and anchor.is_equal_approx(old_support[slot][0]) and (subject.at as Vector2).distance_squared_to(old_support[slot][2])>.0025:
						support_samples+=1
						worst_drift=maxf(worst_drift,limb.global_position.distance_to(old_support[slot][1]))
				old_support=sample
			if hero_capture and step>=177 and step<282:
				g._update_view(dt,step==177)
				g._update_hud()
				await RenderingServer.frame_post_draw
				var img: Image=root.get_viewport().get_texture().get_image()
				var dir:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
				if img==null or img.is_empty() or img.save_jpg(dir.path_join("walk-%04d.jpg"%(step-177)),.94)!=OK: issues.append("invalid hero capture")
				if step in [210,233,247,261]: img.save_png(dir.path_join("walk-%03d.png"%step))
				if step%30==27: print("GAIT CLIP ",step-177," active=",s.enemies.size())
			elif gait_capture and step>=123 and step<176 and not subject.is_empty():
				g._update_view(dt,step==123)
				g._update_hud()
				var at: Vector2=subject.at
				var focus:=Vector3(at.x-1.6,g.ground(at)+.94,at.y)
				var camera_offset:=Vector3(5.8,1.97,4.2).lerp(Vector3(5.1,1.88,4.9),float(step-123)/53.0)
				root.cam.position=focus+camera_offset
				root.cam.look_at(focus,Vector3.UP)
				await RenderingServer.frame_post_draw
				var img: Image=root.get_viewport().get_texture().get_image()
				var dir:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
				if img==null or img.is_empty() or img.save_jpg(dir.path_join("steps-%04d.jpg"%(step-123)),.94)!=OK: issues.append("invalid gait image")
				if step in [127,145,164]: img.save_png(dir.path_join("steps-%03d.png"%step))
			elif motion_capture and step>=108 and step<248:
				g._update_view(dt,step==108)
				g._update_hud()
				await RenderingServer.frame_post_draw
				var img: Image=root.get_viewport().get_texture().get_image()
				var path:=OS.get_environment("EMBERWATCH_CAPTURE_DIR").path_join("tide-%04d.jpg"%(step-108))
				if img==null or img.is_empty() or img.save_jpg(path,.92)!=OK: issues.append("no viewport capture: "+path)
				if step%20==8: print("CLIP frame=",step-108," active=",s.enemies.size()," sim=",s.elapsed)
			elif capture and not hero_capture and step in ([154,159,165,168,173,180,185,190] if battle_capture else [115,131,149,169,189]):
				g._update_view(.05,true)
				g._update_hud()
				await RenderingServer.frame_post_draw
				var img: Image=root.get_viewport().get_texture().get_image()
				var path:=OS.get_environment("EMBERWATCH_CAPTURE_DIR").path_join("%s-tide-%03d.png"%[map,step])
				if img==null or img.is_empty() or img.save_png(path)!=OK: issues.append("no viewport capture: "+path)
				else: print("CAPTURE ",path," size=",img.get_size()," active=",s.enemies.size()," sim=",s.elapsed)
		if support_samples<46 or swing_samples<25 or worst_drift>.002:
			issues.append(map+": no planted stride or excessive foot sliding")
		print("PLANTED TIDE ",map," consecutive support samples=",support_samples," airborne swing samples=",swing_samples," drift meters=",worst_drift)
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
		if launched.size()!=100 or s.spawn_index!=100 or initial.size()!=100 or peak!=100 or (not motion_capture and not hero_capture and (max_x-min_x<9 or max_z-min_z<6 or advanced<75)) or s.fire<=0:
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
