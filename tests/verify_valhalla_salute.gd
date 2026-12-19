extends SceneTree
# Selects a real sector, pays the existing shared bill, and triggers the manual
# action via L in the live session. Optional native capture: -- --salute-capture=/tmp/foo
var fails:=PackedStringArray()
var captures:=""
func _initialize() -> void: call_deferred("_run")
func ck(ok:bool,msg:String) -> void:
	if not ok:
		fails.append(msg)
		push_error(msg)

func key(code:Key,press:bool) -> void:
	var ev:=InputEventKey.new()
	ev.keycode=code
	ev.physical_keycode=code
	ev.pressed=press
	root.push_input(ev,true)

func snap(name:String) -> void:
	if captures=="" or DisplayServer.get_name()=="headless": return
	await process_frame
	await RenderingServer.frame_post_draw
	ck(root.get_texture().get_image().save_png(captures.path_join(name+".png"))==OK,"PNG "+name)

func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--salute-capture="): captures=a.trim_prefix("--salute-capture=")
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
			var tag:String=map_id+"/"+mode
			key(KEY_F,true)
			ck(g.build_wheel.opened,tag+" ring did not open")
			g.build_wheel.track_pointer(Vector2.from_angle(g.build_wheel.FIRST+g.build_wheel.QUAD*(2+(3.5/4)))*200)
			key(KEY_F,false)
			ck(b.selected=="salute",tag+" did not select Salute")
			var chosen:=Vector2.INF
			for r in range(4,26,2):
				for x in range(-r,r+1,2):
					for z in [-r,r]:
						var p:=Vector2(x,z)
						g.position_xz=p+Vector2.DOWN*2.15
						if b._blueprint_reason(b.snap("salute",p,0))=="":
							chosen=p
							break
					if chosen!=Vector2.INF: break
				if chosen!=Vector2.INF: break
			ck(chosen!=Vector2.INF,tag+" no legal site")
			if chosen==Vector2.INF:
				fort._leave_live()
				await process_frame
				continue
			var demo:bool=map_id=="compact" and mode=="normal" and captures!=""
			if g.creator:
				ck(b.place(b.selected,chosen,0)!="",tag+" Creator free placement")
			else:
				var resources:={"wood":8,"stone":4,"shard":2}
				var plan:String=b.stake_blueprint(b.selected,chosen,0)
				ck(plan!="",tag+" cannot stake")
				if plan=="":
					fort._leave_live()
					await process_frame
					continue
				var draft:Dictionary=b.blueprints[plan]
				ck(draft.cost==resources,tag+" wrong recipe")
				ck(b.contribute_blueprint(plan,resources,5)==5 and b.blueprints.has(plan) and draft.node.get_node("Runners").material_override==null and draft.node.get_node("Horns").material_override!=null,tag+" staged funding")
				ck(b.contribute_blueprint(plan,resources,20)==9 and resources.values().all(func(v):return v==0) and not b.blueprints.has(plan),tag+" exact cost/completion")
			b.hide_selection()
			var near:Dictionary=b.great.nearby()
			ck(not near.is_empty(),tag+" no manual interaction")
			if near.is_empty():
				fort._leave_live()
				await process_frame
				continue
			ck(not b.great.fire(near),tag+" fired before wave")
			sg.phase="wave"
			if g.day_cycle: g.day_cycle.enter_night()
			sg.wave=7
			var old:int=sg.enemies.size()
			for i in (100 if mode=="orc_tide" else 8):
				var offset:=-4.0-(i%3)*2.8
				var p:=chosen+Vector2((i%3-1)*.4,offset)
				if i>=6: p.x+=5+float(i%7)
				sg._spawn({"type":"orc","portal":0,"hp":100,"x":p.x,"z":p.y})
				sg.spawn_index+=1
			key(KEY_L,true)
			key(KEY_L,false)
			ck(b.great.shots.size()==1 and int(near.get("salute_wave",-1))==7,tag+" L did not launch")
			ck(not b.great.fire(near),tag+" refired in wave")
			if demo:
				g.canvas.hide()
				g.position_xz=chosen+Vector2(-1.6,1.85)
				g._update_view(0.0)
				g.cam.position=Vector3(chosen.x+4.2,g.ground(chosen)+2.30,chosen.y-2.7)
				g.cam.look_at(Vector3(chosen.x,g.ground(chosen)+.75,chosen.y-.20))
				await snap("01-salute-ready")
			b.great.tick(.70)
			ck(sg.enemies[old].hp==100 and not near.node.get_node("Loaded").visible,tag+" wind-up")
			b.great.tick(.45)
			ck(sg.enemies[old].hp==70 and sg.enemies[old+1].hp==100,tag+" beats not staggered")
			ck(sg.enemies[old].has("gust"),tag+" no physical hop")
			if demo:
				g.cam.position=Vector3(chosen.x+7.5,g.ground(chosen)+4.8,chosen.y+4.5)
				g.cam.look_at(Vector3(chosen.x,g.ground(chosen)+1.4,chosen.y-3.1))
				sg.elapsed+=.19
				for e:Dictionary in sg.enemies:
					if e.has("gust"): sg.traps.flight(e,.01)
				await snap("02-salute-rune")
			b.great.tick(.63)
			for i in 6: ck(sg.enemies[old+i].hp==70,tag+" overlapping beat charged twice")
			ck(sg.enemies[old+6].hp==100,tag+" protected other lane")
			if demo: await snap("03-salute-finale")
			b.great.tick(1.0)
			ck(b.great.shots.is_empty(),tag+" unfinished effect")
			sg.phase="prep"
			b.great.tick(.1)
			ck(near.node.get_node("Loaded").visible,tag+" did not reload")
			sg.wave+=1
			sg.phase="wave"
			ck(b.great.fire(near),tag+" next wave not armed")
			sg.phase="prep"
			b.great.tick(.1)
			ck(b.great.shots.is_empty(),tag+" stale volley")
			print("SALUTE ",tag," crowd=",sg.enemies.size()-old," passed=",fails.size()==0)
			fort._leave_live()
			await process_frame
	quit(0 if fails.is_empty() else 1)
