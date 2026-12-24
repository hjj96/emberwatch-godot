extends SceneTree
# Camera regression from #69 with the shipping #76 warlord and #75 modal.
var errors := 0
var graphical := DisplayServer.get_name() != "headless"

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool,what:String) -> void:
	if not ok:
		errors+=1
		push_error(what)

func key(code:Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.physical_keycode=code
		event.pressed=down
		root.push_input(event,true)

func mouse(g:Node3D, button:MouseButton) -> void:
	var event:=InputEventMouseButton.new()
	event.button_index=button
	event.pressed=true
	g._unhandled_input(event)
	event.pressed=false
	g._input(event)

func capture(tag:String) -> void:
	var dir:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if not graphical or dir.is_empty(): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(tag+".png"))

func switch_view(g:Node3D,index:int) -> void:
	var panel:Control=g.engineering
	var raid:Node=g.siege
	var state:=[g.now,raid.elapsed,raid.wave,g.hp,raid.fire,raid.enemies.size(),g.build.records.size(),g.arcade_horde.warlord.due]
	key(KEY_F3)
	check(paused and panel.opened,"F3 pause")
	panel.picks.camera.select(index)
	panel.picks.camera.item_selected.emit(index)
	await process_frame
	check(not graphical or Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"cursor in F3")
	if index==1 and raid.wave==1 and g.arcade_horde.warlord.boss.is_empty(): await capture(g.map_id+"-panel")
	key(KEY_F3)
	check(not paused and not panel.opened and g.tactical_siege()==(index==0) and g.crosshair.visible==(index==1),"camera")
	check(g.cam.projection==(Camera3D.PROJECTION_PERSPECTIVE if index else Camera3D.PROJECTION_ORTHOGONAL),"projection")
	check(not graphical or Input.mouse_mode==(Input.MOUSE_MODE_CAPTURED if index else Input.MOUSE_MODE_VISIBLE),"cursor after F3")
	check(state==[g.now,raid.elapsed,raid.wave,g.hp,raid.fire,raid.enemies.size(),g.build.records.size(),g.arcade_horde.warlord.due],"F3 changed run")

func exercise(g:Node3D,index:int) -> void:
	var mode:Node=g.arcade_horde
	var zoom:float=mode.overview
	mouse(g,MOUSE_BUTTON_WHEEL_UP)
	check((mode.overview<zoom)==(index==0),"wheel controls wrong view")
	mouse(g,MOUSE_BUTTON_WHEEL_DOWN)
	var count:int=g.build.records.size()
	key(KEY_2)
	for x in range(-9,10,2):
		g.position_xz=Vector2(x,7)
		g.yaw=0
		g.pitch=.43
		g._update_view(.025,true)
		var aim:=Vector2(x+1.25,4)
		if index==0:
			var pixel:Vector2=g.cam.unproject_position(Vector3(aim.x,g.ground(aim),aim.y))
			if graphical:
				root.warp_mouse(pixel)
				await process_frame
				await process_frame
			else:
				# The dummy display has no cursor. Align its ray with the same target.
				for i in 3:
					var at:Vector2=g.build.aim_point()
					g.cam.position+=Vector3(aim.x-at.x,0,aim.y-at.y)
			g._tactical_aim()
		var p:Vector2=g.build.aim_point()
		if not mode.reason(g.build.snap("fence",p,0)).is_empty(): continue
		if index==0: check(p.distance_to(aim)<.25,"building did not track cursor: "+str(p))
		else: check(g.aim_pixel()==root.get_visible_rect().size*.5 and absf(p.x-x)<.05,"center ray")
		mouse(g,MOUSE_BUTTON_LEFT)
		break
	check(g.build.records.size()==count+1,"placement "+str(index))
	if g.build.selected!="": g.build.hide_selection()
	g._update_hud()
	await capture(g.map_id+"-view-"+str(index))
	var foe:Dictionary=g.siege.enemies[0]
	var forward:=Vector2.UP.rotated(-g.yaw)
	foe.at=g.position_xz+forward*1.25
	foe.hp=200
	foe.lift=0.0
	mouse(g,MOUSE_BUTTON_LEFT)
	check(g.contact_at>g.now,"attack started")
	g.now=g.contact_at+.01
	g._impact()
	g.contact_at=-1
	g.now+=1.0
	check(foe.hp<200,"axe hit in camera "+str(index))
	key(KEY_F4)
	key(KEY_F3)
	check(paused and not g.engineering.opened and is_instance_valid(g.battle_forge.workbench),"F3 during F4")
	g.battle_forge.close()
	await process_frame
	check(not paused and (not graphical or Input.mouse_mode==(Input.MOUSE_MODE_CAPTURED if index else Input.MOUSE_MODE_VISIBLE)),"F4 cursor")

func advance(g:Node3D,time:float) -> void:
	var raid:Node3D=g.siege
	while raid.assault_time()<time and raid.phase=="wave": g.tick(.025,Vector2.ZERO)

func run() -> void:
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort.menu.mode_buttons[preload("res://scenes/main_mode.gd").ID].pressed.emit()
	var g:Node3D=fort.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	var mode:Node=g.arcade_horde
	var raid:Node3D=g.siege
	check(g.tactical_siege() and mode.warlord.due==305.0,"initial state")
	for i in 310: g.tick(.025,Vector2.ZERO)
	g._update_hud()
	var entries: Array=g.events.filter(func(e): return e.kind=="spawn")
	var sides:={}
	for e in entries:
		sides[e.portal]=true
		check(e.forest and maxf(absf(e.at.x),absf(e.at.y))>=96.0,"spawned away from the perimeter")
	check(sides.size()==4 and entries.size()>4,"first packs on four sides")
	for index in [1,0]:
		await switch_view(g,index)
		await exercise(g,index)

	var survivor: Dictionary=raid.enemies.back()
	var built:int=g.build.records.size()
	raid.elapsed=59.99
	g.tick(.025,Vector2.ZERO)
	check(raid.phase=="wave" and raid.wave==2 and raid.enemies.has(survivor),"stage change removed a live enemy")
	check(g.build.records.size()==built and mode.last_bonus==7,"stage change broke construction or payout")
	advance(g,60.9)
	check(raid.spawn_index>0,"no next stage arrivals")

	for minute in [5,10,15,20]:
		g.now=mode.warlord.due-.1
		raid.elapsed=minute*60.0-.1
		g.tick(.05,Vector2.ZERO)
		check(mode.warlord.number==minute/5-1,"early warlord")
		advance(g,minute*60.0+.2)
		g._update_hud()
		var boss:Dictionary=mode.warlord.boss
		check(mode.warlord.number==minute/5 and not boss.is_empty(),"missing warlord")
		if boss.is_empty(): continue
		var birth:Vector2=g.events.filter(func(e): return e.kind=="spawn" and e.id==boss.id).back().at
		check(maxf(absf(birth.x),absf(birth.y))>=96.0 and boss.hp==1200,"warlord perimeter and HP")
		check(mode.emblem.text.contains("ВОЖДЬ ОРДЫ"),"boss HUD")
		raid._damage(boss,37,Vector2.ZERO,false)
		var hp:int=boss.hp
		for index in [1,0]:
			await switch_view(g,index)
			check(is_same(boss,mode.warlord.boss) and boss.hp==hp,"warlord reset")
		raid._damage(boss,2000,Vector2.ZERO,false)
		g.tick(.025,Vector2.ZERO)
		check(raid.phase=="wave" and raid.fire>0,"boss defeat ended run")
	check(g.events.filter(func(e): return e.kind=="arcadeBoss").size()==4,"warlord count")
	g._update_hud()
	check(mode.banner.text.begins_with("20:00"),"timer restarted")
	raid.fire=0
	g.tick(.025,Vector2.ZERO)
	check(raid.phase=="lose","hearth loss did not end run")
	key(KEY_BACKSPACE)
	await process_frame
	await process_frame
	g=fort.session
	check(g.siege.phase=="prep" and g.arcade_horde.warlord.number==0 and g.progress.coins==18,"restart")
	print("ENDLESS ",g.map_id," four perimeter fronts, recurring warlord, cameras, errors=",errors)
	fort._leave_live()
	await process_frame
	quit(1 if errors else 0)
