extends SceneTree
var fails:=PackedStringArray()
var captures:=""
func _initialize()->void:call_deferred("_run")
func ck(ok:bool,msg:String)->void:
	if not ok:
		fails.append(msg)
		push_error(msg)
func key(code:Key,press:bool,shift:=false)->void:
	var ev:=InputEventKey.new()
	ev.keycode=code
	ev.physical_keycode=code
	ev.pressed=press
	ev.shift_pressed=shift
	root.push_input(ev,true)
func snap(name:String)->void:
	if captures=="" or DisplayServer.get_name()=="headless":return
	await process_frame
	await RenderingServer.frame_post_draw
	ck(root.get_texture().get_image().save_png(captures.path_join(name+".png"))==OK,"PNG")
func _run()->void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--capture="):captures=a.trim_prefix("--capture=")
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for map_id in ["compact","frontier"]:
		for mode in ["normal","creator","fort_test","orc_tide"]:
			fort._open_live(map_id,mode,true)
			await process_frame
			var g:Node3D=fort.session
			g.set_physics_process(false)
			g._set_play_focus(true)
			if g.creator:g.creator.storage.auto=false
			var b:Node3D=g.build
			var sg:Node3D=g.siege
			var keeper:Node3D=b.kettle
			var tag:String=map_id+"/"+mode
			g.progress.camp_level=3
			key(KEY_F,true)
			g.build_wheel.track_pointer(Vector2.from_angle(g.build_wheel.FIRST+g.build_wheel.QUAD*(2+2.5/4))*200)
			key(KEY_F,false)
			ck(b.selected=="cannon",tag+" ring")
			key(KEY_R,true,true);key(KEY_R,false,true)
			ck(b.selected=="thunderKettle",tag+" variant")
			var at:=Vector2.INF
			for r in range(4,26,2):
				for x in range(-r,r+1,2):
					for z in [-r,r]:
						var p:=Vector2(x,z)
						g.position_xz=p+Vector2.DOWN*2.35
						if b._blueprint_reason(b.snap(b.selected,p,0))=="":at=p;break
					if at!=Vector2.INF:break
				if at!=Vector2.INF:break
			ck(at!=Vector2.INF,tag+" legal")
			if g.creator:ck(b.place(b.selected,at,0)!="",tag+" Creator")
			else:
				var p:String=b.stake_blueprint(b.selected,at,0)
				var pay:Dictionary={"wood":7,"stone":9,"shard":3}
				ck(p!="" and b.contribute_blueprint(p,pay,20)==19 and not b.blueprints.has(p),tag+" bill")
			b.hide_selection()
			var rig:Dictionary=b.records.values()[-1]
			var showit:bool=captures!="" and tag=="compact/normal"
			if showit:
				g.canvas.hide()
				g.cam.position=Vector3(at.x-3.0,g.ground(at)+2.15,at.y-2.6)
				g.cam.look_at(Vector3(at.x,g.ground(at)+1.08,at.y))
				await snap("01-thunder-kettle")
			sg.phase="wave";sg.wave=7
			sg._spawn({"portal":0,"type":"orc","rank":0,"x":at.x,"z":at.y-5.0,"hp":100});sg.spawn_index+=1
			keeper.tick(.11)
			ck(keeper.shots.is_empty(),tag+" no wasted pulse on lone foe")
			for i in (99 if mode=="orc_tide" else 8):
				var foe:Dictionary={"portal":0,"type":"orc","rank":i+1,"x":at.x+(i%3-1)*.52,"z":at.y-3.4-i%5,"hp":100}
				if i==1:foe.x=at.x+5;foe.z=at.y
				if i==2:foe.type="flyer"
				sg._spawn(foe);sg.spawn_index+=1
			sg.elapsed=.42;keeper.tick(.32)
			ck(keeper.shots.size()==1 and sg.enemies[0].hp==100,tag+" readable windup")
			for j in 5:
				sg.elapsed+=.11;keeper.tick(.11)
			if showit:
				g.cam.position=Vector3(at.x-6.2,g.ground(at)+3.25,at.y-1.6)
				g.cam.look_at(Vector3(at.x,g.ground(at)+.84,at.y-2.7))
				await snap("02-thunder-crest")
			for j in 15:
				sg.elapsed+=.1;keeper.tick(.1)
			ck(sg.enemies[0].hp==73 and sg.enemies[2].hp==100 and sg.enemies[3].hp==100,tag+" lane only; flyer and side intact")
			var hits:Array=g.events.filter(func(e):return e.kind=="kettleHit")
			ck(hits.size()>=3 and hits.size()<=sg.enemies.size()-2,tag+" multiple hits, each only once")
			ck(keeper.shots.is_empty() and float(rig.kettle_ready)>sg.elapsed,tag+" wave complete, cooling")
			sg.phase="prep";keeper.tick(.1)
			ck(not rig.has("kettle_ready"),tag+" reset")
			print("KETTLE ",tag," crowd=",sg.enemies.size()," hits=",hits.size()," ok=",fails.is_empty())
			fort._leave_live();await process_frame
	quit(0 if fails.is_empty() else 1)
