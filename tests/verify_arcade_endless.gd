extends SceneTree
# Camera, all-direction arrivals and continuity across pressure stages.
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
	var state:=[g.now,raid.elapsed,raid.wave,g.hp,raid.fire,raid.enemies.size(),g.build.records.size()]
	key(KEY_F3)
	check(paused and panel.opened,"F3 pause")
	panel.picks.camera.select(index)
	panel.picks.camera.item_selected.emit(index)
	await process_frame
	check(not graphical or Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"cursor in F3")
	if index==1 and raid.wave==1: await capture(g.map_id+"-panel")
	key(KEY_F3)
	check(not paused and not panel.opened and g.tactical_siege()==(index==0) and g.crosshair.visible==(index==1),"camera")
	check(g.cam.projection==(Camera3D.PROJECTION_PERSPECTIVE if index else Camera3D.PROJECTION_ORTHOGONAL),"projection")
	check(not graphical or Input.mouse_mode==(Input.MOUSE_MODE_CAPTURED if index else Input.MOUSE_MODE_VISIBLE),"cursor after F3")
	check(state==[g.now,raid.elapsed,raid.wave,g.hp,raid.fire,raid.enemies.size(),g.build.records.size()],"F3 changed run")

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

func _advance(g: Node3D, until: float) -> void:
	while g.siege.elapsed < until:
		g.tick(.025,Vector2.ZERO)

func _test_continuity(g: Node3D) -> void:
	var raid: Node3D=g.siege
	var mode: Node=g.arcade_horde
	var survivor: Dictionary=raid.enemies.front()
	# Pin a real existing enemy briefly so it survives the diagnostic jump.
	survivor.stun=8.0
	var buildings: int=g.build.records.size()
	var level: int=g.experience.level
	var clock:=59.98
	raid.elapsed=clock
	g.tick(.05,Vector2.ZERO)
	check(raid.phase=="wave" and raid.wave==2 and raid.elapsed>clock,"minute transition restarted combat")
	check(raid.enemies.any(func(foe): return is_same(foe,survivor)),"minute transition deleted a living enemy")
	check(g.build.records.size()==buildings and g.experience.level>=level,"minute transition reset progress")
	check(mode.last_bonus>0 and g.events.filter(func(e): return e.kind=="arcadeStage").size()==1,"missing or duplicate minute bonus")
	_advance(g,60.9)
	check(raid.spawn_index>0,"no arrivals after minute change")

	for minute in [5,10,15,20]:
		raid.elapsed=minute*60.0-.025
		_advance(g,minute*60.0+.25)
		var elite: Array=raid.enemies.filter(func(foe): return foe.get("arcade_elite",false) and foe.hp>0)
		check(elite.size()==1,"expected one warlord at minute %d"%minute)
		if elite.is_empty(): continue
		var boss: Dictionary=elite[0]
		raid._damage(boss,37,Vector2.ZERO,false)
		var hp: int=boss.hp
		for index in [1,0]:
			await switch_view(g,index)
			check(boss.hp==hp and raid.enemies.any(func(foe): return is_same(foe,boss)),"changing view reset the warlord")
		raid._damage(boss,10000,Vector2.ZERO,false)
		g.tick(.025,Vector2.ZERO)
		check(raid.phase=="wave" and raid.fire>0,"beating a warlord ended the run")
	check(g.events.filter(func(row): return row.kind=="arcadeBoss").size()==4,"elite spawn count")
	g._update_hud()
	check(mode.banner.text.contains("20:00"),"timer restarted or hidden after 15 minutes")

func run() -> void:
	var game:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(game)
	await process_frame
	for map in ["compact","frontier"]:
		game._open_live(map,"arcade_horde")
		var g:Node3D=game.session
		g.set_physics_process(false)
		g._set_play_focus(true)
		var raid:Node3D=g.siege
		check(g.tactical_siege() and raid.phase=="prep","initial state")
		for i in 320: g.tick(.025,Vector2.ZERO)
		g._update_hud()
		var fronts: Array=raid.active_portals.keys()
		var first: Array=raid.enemies.map(func(foe): return int(foe.raid.portal))
		check(fronts.size()==4 and [0,1,2,3].all(func(portal): return portal in first),"first attack missed a map direction")
		if raid.enemies.is_empty():
			continue
		for index in [1,0]:
			await switch_view(g,index)
			await exercise(g,index)
		await _test_continuity(g)
		raid.fire=0
		g.tick(.025,Vector2.ZERO)
		var ended: float=raid.elapsed
		for i in 8: g.tick(.025,Vector2.ZERO)
		check(raid.phase=="lose" and raid.elapsed==ended,"defeat did not stop the clock")
		key(KEY_BACKSPACE)
		await process_frame
		await process_frame
		g=game.session
		g.set_physics_process(false)
		g._set_play_focus(true)
		check(g.siege.wave==1 and g.siege.elapsed==0.0 and g.tactical_siege() and g.siege.phase=="prep","restart retained old pressure")
		print("ENDLESS ",map," four fronts, 20 minutes, camera and survival loop, errors=",errors)
	game.queue_free()
	await process_frame
	quit(1 if errors else 0)
