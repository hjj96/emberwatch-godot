extends SceneTree
# Select the real sector and alternate before placement, pay the shared bill and
# exercise a live cast; optional native stills with -- --wasp-capture=/tmp/foo.
var fails:=PackedStringArray()
var captures:=""
func _initialize() -> void: call_deferred("_run")
func ck(ok:bool,msg:String) -> void:
	if not ok:
		fails.append(msg)
		push_error(msg)

func key(code:Key,press:bool,shift:=false) -> void:
	var ev:=InputEventKey.new()
	ev.keycode=code
	ev.physical_keycode=code
	ev.pressed=press
	ev.shift_pressed=shift
	root.push_input(ev,true)

func snap(name:String) -> void:
	if captures=="" or DisplayServer.get_name()=="headless": return
	await process_frame
	await RenderingServer.frame_post_draw
	ck(root.get_texture().get_image().save_png(captures.path_join(name+".png"))==OK,"PNG "+name)

func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wasp-capture="): captures=a.trim_prefix("--wasp-capture=")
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
			if g.creator: g.creator.storage.auto=false
			var b:Node3D=g.build
			var sg:Node3D=g.siege
			var h:Node3D=b.hive
			var tag:String=map_id+"/"+mode
			var stock_before:Dictionary=g.stock.duplicate()
			key(KEY_F,true)
			g.build_wheel.track_pointer(Vector2.from_angle(g.build_wheel.FIRST+g.build_wheel.QUAD*(2+(1.5/4)))*200)
			key(KEY_F,false)
			# Early camp can have locked ordinary artillery. Select it after reaching
			# its prerequisite as in normal progression, not by opening a new sector.
			if b.selected!="catapult":
				g.progress.camp_level=3
				key(KEY_F,true)
				g.build_wheel.track_pointer(Vector2.from_angle(g.build_wheel.FIRST+g.build_wheel.QUAD*(2+(1.5/4)))*200)
				key(KEY_F,false)
			ck(b.selected=="catapult",tag+" catapult's slot")
			var floor_before:int=b.storeys.story
			key(KEY_V,true)
			key(KEY_V,false)
			ck(b.selected=="catapult" and b.storeys.story!=floor_before,tag+" ordinary V keeps floor control")
			key(KEY_R,true,true)
			key(KEY_R,false,true)
			ck(b.selected=="waspJarl" and b.variant_tip().contains("Катапульта"),tag+" keyboard variant")
			var ev:=InputEventJoypadButton.new()
			ev.button_index=JOY_BUTTON_Y
			ev.device=4
			ev.pressed=true
			ck(not b.host_variant(ev,PackedInt32Array([3])) and b.selected=="waspJarl",tag+" do not take partner's controls")
			ck(b.host_variant(ev,PackedInt32Array([4])) and b.selected=="catapult" and b.host_variant(ev,PackedInt32Array([4])) and b.selected=="waspJarl",tag+" pad round trip")
			ck(g.stock==stock_before,tag+" free selection")
			if not g.creator:
				g.progress.camp_level=1
				ck(b._blueprint_reason(b.snap("waspJarl",Vector2(12,12),0)).contains("костёр уровня"),tag+" camp gate")
				g.progress.camp_level=2
			var at:=Vector2.INF
			for r in range(4,26,2):
				for x in range(-r,r+1,2):
					for z in [-r,r]:
						var p:=Vector2(x,z)
						g.position_xz=p+Vector2.DOWN*2.15
						if b._blueprint_reason(b.snap("waspJarl",p,0))=="": at=p;break
					if at!=Vector2.INF:break
				if at!=Vector2.INF:break
			ck(at!=Vector2.INF,tag+" missing legal site")
			if g.creator: ck(b.place(b.selected,at,0)!="",tag+" Creator")
			else:
				var p:String=b.stake_blueprint(b.selected,at,0)
				var pay:Dictionary={"wood":9,"stone":3,"shard":2}
				ck(p!="" and b.contribute_blueprint(p,pay,15)==14 and not b.blueprints.has(p),tag+" shared plan")
			b.hide_selection()
			var rig:Dictionary=b.records.values()[-1]
			var showit:bool=captures!="" and tag=="compact/normal"
			if showit:
				g.canvas.hide()
				g.cam.position=Vector3(at.x-3.1,g.ground(at)+2.6,at.y-3.3)
				g.cam.look_at(Vector3(at.x,g.ground(at)+1.08,at.y-.29))
				await snap("01-wasp-jarl")
			sg.phase="wave"
			sg.wave=7
			if g.day_cycle:g.day_cycle.enter_night()
			for i in (100 if mode=="orc_tide" else 7):
				var foe:Dictionary={"portal":0,"type":"orc","rank":0,"x":at.x+i%3-.6,"z":at.y-3.6-i%4,"hp":100}
				if i in [3,4,5]: foe.mage=true
				if i==6: foe.thrower=true;foe.palette="Ash"
				sg._spawn(foe)
				sg.spawn_index+=1
			var first:Dictionary=sg.enemies[3]
			first.hex_end=4.0
			first.hex_target={"x":at.x,"z":at.y}
			h.tick(.12)
			ck(h.live_shots.size()==1 and h.live_shots[0].targets[0].id==first.id and first.hex_end==4.0,tag+" target active spell, no instant effect")
			sg.elapsed=.26
			h.tick(.14)
			if showit:
				g.cam.position=Vector3(at.x+3.8,g.ground(at)+3.6,at.y+4.0)
				g.cam.look_at(Vector3(at.x,g.ground(at)+1.2,at.y-2.0))
				await snap("02a-hive-in-flight")
			sg.elapsed=.72
			h.tick(.46)
			ck(first.hex_end<0 and first.hex_next>=2.0 and first.stun>0,tag+" interrupted spell")
			ck(sg.enemies[0].get("wasp_safe",-1)<0 and sg.enemies.all(func(e):return e.hp==100),tag+" zero HP damage, no infantry target")
			ck(g.events.filter(func(e):return e.kind=="waspDisrupt").size()==3,tag+" disruption cap")
			if showit:
				g.cam.position=Vector3(at.x+3.0,g.ground(at)+3.6,at.y+4.0)
				g.cam.look_at(Vector3(at.x,g.ground(at)+1.15,at.y-2.0))
				await snap("02-wasp-swarm")
			h.tick(1.5)
			h.tick(.5)
			ck(h.live_shots.is_empty() and not rig.node.get_node("Loaded").visible,tag+" reload/cooldown")
			sg.phase="prep"
			h.tick(.1)
			ck(rig.node.get_node("Loaded").visible and h.live_shots.is_empty(),tag+" no pending swarm")
			print("WASP ",tag," crowd=",sg.enemies.size()," passed=",fails.size()==0)
			fort._leave_live()
			await process_frame
	quit(0 if fails.is_empty() else 1)
