extends SceneTree
# godot --headless --path . --script res://tests/verify_damage_type.gd
const Type = preload("res://scenes/damage_type.gd")
const Roster = preload("res://scenes/enemy_roster.gd")
var problems: Array[String]=[]

func _initialize()->void:
	run.call_deferred()

func fail(reason:String)->void:
	problems.append(reason)
	printerr(reason)

func open_main(fort:Node3D)->Node3D:
	fort._open_live()
	var g:Node3D=fort.session
	g.updating=false
	g.enable_damage_type()
	return g

func opening(g:Node3D)->Vector2:
	for z in [-9,7,9,11,-11,13,-13,15]:
		for x in [9,-9,12,-12,16,-16,20,-20,24,-24]:
			var p:=Vector2(x,z)
			if not g._blocked(p,p,0.0,4.0,"",false) and g._surface(p,g.data.wet)<.065:
				return p
	return Vector2.INF

func stage(g:Node3D,at:Vector2)->void:
	g.position_xz=at
	g.yaw=0.0
	g.air=0.0
	g._update_view(0.0,true)
	g.siege.phase="wave"
	g.siege.wave=2
	g.siege.elapsed=0.0
	g.siege.spawn_index=g.siege.opening.queue.size()
	g.siege.departure_delay=0.0

func unit(g:Node3D,at:Vector2,hp:int,rank:int)->Dictionary:
	g.siege.spawn_index=rank
	g.siege._spawn({"type":"runner","portal":0,"x":at.x,"z":at.y,"hp":hp,"rank":rank})
	var foe:Dictionary=g.siege.enemies.back()
	foe.goal=at
	foe.next=150.0
	var node:Node3D=foe.node
	node.rotation.y=PI
	g.siege.spawn_index=g.siege.opening.queue.size()
	return foe

func last(dm:Type,key:StringName)->Type.Slug:
	var index:=int(dm.by_target.get(key,-1))
	return dm.slugs[index] if index>=0 else null

func counts(dm:Type,now:float)->Vector2i:
	var shown:=0
	var sparks:=0
	for s in dm.slugs:
		if s.until>now: shown+=1
	for c in dm.chips:
		if c.index>=0 and now-c.birth<.31: sparks+=1
	return Vector2i(shown,sparks)

func height_test(g:Node3D)->void:
	var focus:=Vector2(0,8.5)
	stage(g,focus)
	var dm:Type=g.damage_type
	var camera: Camera3D=g.cam
	var output:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	var capture:=not output.is_empty() and DisplayServer.get_name()!="headless"
	var lineup:=[{"type":"orc"},{"type":"runner"},Roster.ARCHER,Roster.THROWER,Roster.MAGE,
		{"type":"runner","bone":true},{"type":"flyer"},{"type":"brute"},Roster.GUARDIAN,
		{"type":"champion"},Roster.WARLORD,Roster.WARLORD.merged({"arcade_elite":true,"elite_number":1})]
	for i in lineup.size():
		var at:=focus+Vector2((i%6-2.5)*1.58,-2.8+.65*(i%2))
		g.siege.spawn_index=i
		g.siege._spawn(lineup[i].merged({"portal":0,"x":at.x,"z":at.y,"hp":350},true))
		var foe:Dictionary=g.siege.enemies.back()
		foe.node.position.y=g.ground(at)+foe.lift
		var height:=0.0
		for mesh:MeshInstance3D in foe.node.find_children("*","MeshInstance3D",true,false):
			if not mesh.mesh or not mesh.visible: continue
			var bounds:AABB=mesh.global_transform * mesh.get_aabb()
			height=maxf(height,bounds.end.y-foe.node.global_position.y)
		if foe.warlord: height=maxf(height,2.52*foe.node.scale.y)
		g.siege._damage(foe,12+3*i,focus,false,&"",0,[Type.SUPPORT,Type.STRIKE,Type.HEAVY][i%3])
		var slug:=last(dm,StringName(foe.id))
		if not slug or slug.anchor.y<foe.node.position.y+height-.08:
			fail("damage inside model or name for "+foe.id)
		if i%6!=5: continue
		g.now+=.16
		if is_instance_valid(g.hit_flash): g.hit_flash.advance(g.now)
		dm.draw_at(g.now,camera)
		if capture:
			g._update_hud()
			for frame in 2: await RenderingServer.frame_post_draw
			var path:=output.path_join("damage-"+("raiders" if i==5 else "specialists")+".png")
			if root.get_texture().get_image().save_png(path)!=OK: fail("damage capture")
		for actor in g.siege.enemies: actor.node.hide()
		dm.clear()
	print("DAMAGE HEIGHTS ",lineup.size()," profiles")

func overlap_test(g:Node3D)->void:
	var dm:Type=g.damage_type
	var cam:Camera3D=g.cam
	var at:=cam.global_position-cam.global_basis.z*10
	var observer:=Vector2(at.x,at.z)
	for i in 12:
		if not dm.push(StringName("crowd/%d"%i),at,14,Type.SUPPORT,g.now,observer,cam):
			fail("suppressed nearby value")
	dm.draw_at(g.now+.18,cam)
	var points:Array[Vector2]=[]
	# Measure both digits and their outline at the settled support size.
	var glyphs:=Type.NUMERALS.get_string_size("14",HORIZONTAL_ALIGNMENT_LEFT,-1,Type.FONT_SIZE)
	var height:=Type._size(Type.SUPPORT)
	var width:=(glyphs.x+2*Type.INK_WIDTH)*height/Type.FONT_SIZE
	for s in dm.slugs:
		if not s.mark.visible: continue
		var p:=cam.unproject_position(s.mark.global_position)
		for other in points:
			if absf(p.x-other.x)<width and absf(p.y-other.y)<height: fail("overlapping numbers at "+str(p))
		points.append(p)
	if points.size()!=12: fail("missing volley numbers")
	dm.clear()

func projection_test(g:Node3D)->void:
	var dm:Type=g.damage_type
	var sizes:={Type.SUPPORT:19,Type.STRIKE:24,Type.HEAVY:30,Type.INCOMING:28,Type.CRUSH:34}
	for mode in sizes:
		if Type._size(mode)!=sizes[mode]: fail("incorrect stamp size for "+str(mode))
	var camera:=Camera3D.new()
	g.add_child(camera)
	camera.rotation.x=-.58
	camera.set_orthogonal(10.0,.05,275.0)
	var probes:Array[Label3D]=[]
	for depth in [7,14]:
		var anchor:=camera.to_global(Vector3(-1.5 if depth==7 else 1.5,0,-depth))
		var id:=StringName("depth/%d"%depth)
		if dm.push(id,anchor,25,Type.HEAVY,g.now,Vector2.ZERO,camera):
			probes.append(last(dm,id).mark)
		else: fail("missing depth probe at %d m"%depth)
	# Measure a settled stamp in screen pixels while zooming the same two hits.
	for zoom:float in [10.0,16.0]:
		camera.size=zoom
		check_stamp_height(dm,camera,probes,g.now+.25)
	camera.keep_aspect=Camera3D.KEEP_WIDTH
	check_stamp_height(dm,camera,probes,g.now+.25)
	camera.keep_aspect=Camera3D.KEEP_HEIGHT
	camera.set_perspective(55.0,.05,275.0)
	check_stamp_height(dm,camera,probes,g.now+.25)
	dm.clear()
	camera.queue_free()

func check_stamp_height(dm:Type,camera:Camera3D,probes:Array[Label3D],now:float)->void:
	dm.draw_at(now,camera)
	for mark in probes:
		var top:=mark.to_global(Vector3.UP*mark.pixel_size*mark.font_size)
		var pixels:=camera.unproject_position(top).distance_to(camera.unproject_position(mark.global_position))
		if not mark.visible or absf(pixels-Type._size(Type.HEAVY))>.1:
			fail("damage height %.2f px in projection %d at size %.1f"%[pixels,camera.projection,camera.size])

func motion_test(g:Node3D,map:String)->void:
	var focus:=opening(g)
	if not focus.is_finite(): fail(map+" motion lane"); return
	stage(g,focus)
	var dm:Type=g.damage_type
	var at:=Vector3(focus.x,g.ground(focus)+1.55,focus.y-1.6)
	var t:float=g.now
	if not dm.push(&"sequence",at,8,Type.STRIKE,t,focus,g.cam):
		fail(map+" ordinary stamp not queued"); return
	if not dm.push(&"sequence",at,31,Type.HEAVY,t+.07,focus,g.cam):
		fail(map+" heavy stamp not queued"); return
	var big:=last(dm,&"sequence")
	if big.amount!=31 or counts(dm,t+.07).x!=2:
		fail(map+" heavy contact swallowed by ordinary ticks")
	var ages:=[.021,.078,.26]
	var scales:Array[float]=[]
	var points:Array[Vector2]=[]
	for age:float in ages:
		dm.draw_at(t+.07+age,g.cam)
		scales.append(big.mark.global_basis.y.length())
		points.append(g.cam.unproject_position(big.mark.global_position))
	if not (scales[0]<.76 and scales[1]>1.20 and absf(scales[2]-1.0)<.01):
		fail(map+" heavy stamp needs a visible squash, recoil and settled hold")
	if points[1].y>=points[0].y:
		fail(map+" recoil did not move above the hit")
	var last_y:=INF
	var opacity:=1.0
	for frame in range(1,56):
		var age:=frame/60.0
		dm.draw_at(t+.07+age,g.cam)
		var y:float=g.cam.unproject_position(big.mark.global_position).y
		if y>last_y+.01: fail("stamp reversed its rise")
		last_y=y
		if age>.55:
			if big.mark.modulate.a>opacity+.001: fail("stamp opacity increased during fade")
			opacity=big.mark.modulate.a
	if opacity>.05: fail("stamp did not fade before expiry")
	if last(dm,&"sequence")!=big:
		fail(map+" expired ordinary stamp removed newer heavy lookup")
	dm.clear()

func hit_test(g:Node3D,map:String)->void:
	var focus:=opening(g)
	if not focus.is_finite(): fail(map+" test lane"); return
	stage(g,focus)
	var dm:Type=g.damage_type
	var slugs_before:=dm.get_child_count()
	# All 33 Cyrillic capitals and the heavy-hit glyph must be present.
	for ch in "0123456789АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯABCDEFGHIJKLMNOPQRSTUVWXYZ·/✦":
		if not Type.FACE.has_char(ch.unicode_at(0)): fail(map+" missing carved glyph "+ch)
	if dm.chips.is_empty() or dm.chips[0].mark.font!=Type.FACE or dm.chips[0].mark.text!="✦":
		fail(map+" heavy contact glyph not using the carved face")
	for ch in "0123456789":
		if not Type.NUMERALS.has_char(ch.unicode_at(0)): fail(map+" missing combat digit "+ch)
	if Type.FACE==Type.NUMERALS: fail(map+" sparks and combat digits accidentally share outlines")
	var light:=unit(g,focus+Vector2(0,-1.7),76,11)
	if g.siege.axe(PI,&"side")!=0 or not dm.by_target.is_empty():
		fail(map+" back-swing/miss printed damage")
	if g.siege.axe(0.0,&"side")!=1:
		fail(map+" did not strike actual target")
	var first:=last(dm,StringName(light.id))
	if first==null or first.amount!=44 or first.mode!=Type.STRIKE or light.hp!=32:
		fail(map+" ivory value is not accepted first strike")
	g.now+=.11
	g.siege._damage(light,7,focus,false)
	if last(dm,StringName(light.id))!=first or first.amount!=51 or counts(dm,g.now).x!=1:
		fail(map+" fast actual HP deltas were not coalesced by target")
	var finish:=unit(g,focus+Vector2(.12,-1.13),9,12)
	var third:=unit(g,focus+Vector2(-.76,-1.78),60,13)
	g.now+=.30
	if g.siege.axe(0.0,&"overhead")!=2 or light.hp!=5 or third.hp!=60 or last(dm,StringName(third.id))!=null:
		fail(map+" axe cleave must hit only the nearest two targets")
	var heavy:=last(dm,StringName(finish.id))
	if heavy==null or heavy.amount!=9 or heavy.mode!=Type.HEAVY or finish.hp!=0 or int(g.siege.last_axe_impacts.front().actual_damage)!=9:
		fail(map+" overkill not clamped or heavy incorrectly classified")
	var same:=counts(dm,g.now)
	g.siege._damage(finish,200,focus)
	g.siege._damage(light,0,focus)
	if counts(dm,g.now)!=same: fail(map+" already dead or zero damage printed")
	dm.draw_at(g.now+.10,g.cam)
	if heavy and (not heavy.mark.visible or heavy.mark.no_depth_test or absf(heavy.mark.modulate.g-Type.AMBER.g)>.02):
		fail(map+" heavy unreadable or ignores scene depth")
	if heavy:
		if heavy.mark.font!=Type.NUMERALS or heavy.mark.outline_size<Type.INK_WIDTH or heavy.mark.outline_modulate.a<.98:
			fail(map+" missing bold comic numerals or solid ink contour")
		if heavy.mark.global_position.y-heavy.anchor.y<Type.CROWN_CLEARANCE:
			fail(map+" contact value still overlaps the head")
		# The steepest playable third-person pitch must preserve the screen-space gap.
		var camera:Camera3D=g.cam
		var saved:=camera.global_transform
		camera.global_position=heavy.anchor+Vector3(0,sin(1.15),cos(1.15))*8.0
		camera.look_at(heavy.anchor,Vector3.UP)
		var before:=camera.unproject_position(heavy.anchor)
		dm.draw_at(g.now+.10,camera)
		var after:=camera.unproject_position(heavy.mark.global_position)
		if before.y-after.y<Type._size(heavy.mode)*.67:
			fail(map+" steep camera lost the screen-space gap")
		camera.global_transform=saved
	if same.y!=1: fail(map+" one heavy should lease one effect slot")
	g.hp=5
	g.recover_at=g.now+.1
	if g.hurt_hero(12,"guard") or last(dm,&"Viking/host")!=null:
		fail(map+" invulnerability leaked incoming damage")
	g.now+=.15
	if not g.hurt_hero(12,"guard",focus+Vector2.UP,&"overhead"):
		fail(map+" accepted incoming rejected")
	var incoming:=last(dm,&"Viking/host")
	if incoming==null or incoming.mode!=Type.CRUSH or incoming.amount!=5:
		fail(map+" fatal incoming was not clamped")
	var guest:Node3D=g.crew
	guest.set_local(true)
	guest.at=focus+Vector2(-1.3,-1.7)
	guest.hp=5
	guest.recover_at=-1.0
	if not guest.hurt(14,"local-test"):
		fail(map+" co-op health fixture not accepted")
	var buddy:=last(dm,&"Viking/guest")
	if buddy==null or buddy.amount!=5 or buddy.mode!=Type.INCOMING:
		fail(map+" guest displayed wrong health delta")
	# Same action closes the visual pool at expiry, without allocation.
	dm.draw_at(g.now+1.30,g.cam)
	if not dm.by_target.is_empty() or dm.get_child_count()!=slugs_before:
		fail(map+" expired labels didn't return to the pool")
	var at:=Vector3(focus.x,g.ground(focus)+1.55,focus.y-1.6)
	var behind:Vector3=g.cam.global_position+g.cam.global_basis.z*3.0
	if dm.push(&"behind",behind,5,Type.STRIKE,g.now,focus,g.cam) or dm.push(&"remote",at+Vector3.RIGHT*33.0,5,Type.STRIKE,g.now,focus,g.cam):
		fail(map+" camera/observer cull off")
	dm.clear()
	g.now+=2.0
	for i in 114:
		var offset:=Vector3(float(i%7-3)*.10,float(i%3)*.033,float(i%5-2)*.10)
		dm.push(StringName("volley/%d"%i),at+offset,11,Type.SUPPORT,g.now,focus,g.cam)
	var full:=counts(dm,g.now)
	if full.x!=Type.LIMIT or dm.by_target.size()!=Type.LIMIT or dm.get_child_count()!=slugs_before:
		fail(map+" volley escapes fixed pool")
	g.now+=.08
	for i in 9:
		dm.push(StringName("heavy/%d"%i),at,17,Type.HEAVY,g.now,focus,g.cam)
	if counts(dm,g.now)!=Vector2i(Type.LIMIT,Type.EMBERS) or last(dm,&"heavy/8")==null:
		fail(map+" direct hit priority or heavy effects budget failed")
	print("DAMAGE ",map," accepted first=44 merged=51 cleave=20/0 overkill=9 incoming=5 P2=5 pool=",full.x," sparks=",counts(dm,g.now).y," glyphs=",Type.FACE.get_supported_chars().length())

func wave_pressure(fort:Node3D,capture:bool)->void:
	var g:=open_main(fort)
	await process_frame
	var map:String=g.map_id
	var raid:Node3D=g.siege
	# The early waves cap out below the 83-actor pressure fixture.
	var wave:int=g.arcade_horde.PRESSURE.PEAK_WAVE
	g.engineering.spawn_switch.button_pressed=true
	raid.wave=wave
	if not raid.begin():
		fail(map+" wave failed to start")
		return
	var expected:int=raid.opening.queue.size()
	# Release this roster at once while preserving the burst and crowd cap.
	# Jumping the assault clock would enter a break mid-dispatch.
	for row in raid.opening.queue: row.startAt=raid.elapsed
	var peak:=0
	var max_labels:=0
	var max_sparks:=0
	var dm:Type=g.damage_type
	var count:=dm.get_child_count()
	var bins:Dictionary={}
	var folder:=OS.get_environment("DAMAGE_CAPTURE")
	var start:=206 if capture else ceili(float(raid.opening.cap)/raid.opening.maxBurst)
	for i in range(start+180):
		g.tick(.05,Vector2.ZERO)
		peak=maxi(peak,raid.enemies.size())
		if i==start and not raid.enemies.is_empty():
			g.position_xz=raid.enemies[0].at.move_toward(Vector2.ZERO,3.0)
			g._update_view(.05,true)
		if i>=start and (i-start)%9==0:
			# Keep the real pack alive for the gallery, then resolve the full
			# roster through the same contact and death path as any other hit.
			var clear_wave:=not capture or i>=start+82
			for foe in raid.enemies:
				if foe.hp>0: raid._damage(foe,foe.hp if clear_wave else 1,g.position_xz,false)
			while g.experience.pending>0:
				if not g.experience.choose(0) or not g.experience.choose(1):
					fail(map+" could not accept level reward")
					return
		if i%2==0 or capture: g._update_view(.05)
		var present:=counts(dm,g.now)
		max_labels=maxi(max_labels,present.x)
		max_sparks=maxi(max_sparks,present.y)
		for s in dm.slugs:
			if s.until>g.now: bins[s.target]=true
		if capture and i>=start and i<start+82:
			g._update_hud()
			await RenderingServer.frame_post_draw
			var frame:=root.get_texture().get_image()
			if frame.save_jpg(folder.path_join("%03d.jpg"%(i-start)),.93)!=OK: fail("wave capture failed"); return
		if raid.phase!="wave" or (raid.kills==expected and raid.enemies.is_empty()): break
	if peak<83 or max_labels<3 or max_labels>Type.LIMIT or max_sparks>Type.EMBERS or dm.get_child_count()!=count:
		fail(map+" live stamp pressure or capacity incorrect")
	var killed: int=raid.kills
	if killed!=expected or raid.phase!="wave" or raid.wave!=wave or not raid.enemies.is_empty() or raid.fire<=0:
		fail(map+" damage display changed wave completion")
	# Continuous mode advances by time, even when the last enemy is already dead.
	raid.elapsed=wave*g.arcade_horde.PRESSURE.STAGE_SECONDS
	raid.tick(.01)
	if raid.phase!="wave" or raid.wave!=wave+1: fail(map+" damage blocked the next wave")
	print("DAMAGE WAVE ",map," peak=",peak," numbers=",max_labels," heavy sparks=",max_sparks,
		" targets=",bins.size()," kills=",killed," no alloc live children=",dm.get_child_count()," outcome=",raid.phase," stage=",raid.wave)

func render_damage(fort:Node3D)->void:
	var g:=open_main(fort)
	var focus:=opening(g)
	if not focus.is_finite(): quit(2); return
	stage(g,focus)
	var front:=Vector2.UP
	var primary:=unit(g,focus+Vector2(-.37,-1.92),190,21)
	primary.next=200.0
	var rival:=unit(g,focus+Vector2(.89,-2.16),115,22)
	rival.next=200.0
	var alternate:=unit(g,focus+Vector2(.35,-2.53),76,23)
	alternate.next=200.0
	g._update_hud()
	var output:=OS.get_environment("DAMAGE_CAPTURE")
	for i in 140:
		var dt:=1.0/30.0
		if i in [3,20,37,85,102,119]:
			# The real hero chain picks side -> rising -> overhead.
			g.attack("")
		var step:=front*.13 if i in range(18,26) or i in range(34,43) or i in range(66,78) else Vector2.ZERO
		g.tick(dt,step)
		g._update_view(dt)
		g._update_hud()
		var look:=Vector3(focus.x,g.ground(focus)+1.06,focus.y-1.10)
		g.cam.position=look+Vector3(3.57,2.24,4.28)
		g.cam.look_at(look)
		g.damage_type.draw_at(g.now,g.cam)
		await RenderingServer.frame_post_draw
		var frame:=root.get_texture().get_image()
		if frame.save_jpg(output.path_join("%03d.jpg"%i),.94)!=OK: quit(3); return
	quit(0)

func run()->void:
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	var args:=OS.get_cmdline_user_args()
	if args.has("--damage-gallery"):
		await render_damage(fort)
		return
	if args.has("--damage-wave-gallery") or args.has("--damage-wave"):
		await wave_pressure(fort,args.has("--damage-wave-gallery"))
	else:
		var g:=open_main(fort)
		hit_test(g,g.map_id)
		var fresh:=open_main(fort)
		motion_test(fresh,fresh.map_id)
		await height_test(fresh)
		overlap_test(fresh)
		projection_test(fresh)
	fort.queue_free()
	await process_frame
	quit(0 if problems.is_empty() else 1)
