extends SceneTree
# Overhead controls, modal input and continuous warlord encounters.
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
		event.keycode=code
		event.physical_keycode=code
		event.pressed=down
		root.push_input(event,true)

func mouse(g:Node3D, button:MouseButton) -> void:
	var event:=InputEventMouseButton.new()
	event.button_index=button
	event.pressed=true
	g._unhandled_input(event)
	if button==MOUSE_BUTTON_LEFT and g.build.selected=="wall": g.build.tick_wall(3.0)
	event.pressed=false
	g._input(event)

func capture(tag:String) -> void:
	var dir:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if not graphical or dir.is_empty(): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(tag+".png"))

func check_engineering(g:Node3D) -> void:
	var panel:Control=g.engineering
	var raid:Node=g.siege
	var state:=[g.now,raid.elapsed,raid.wave,g.hp,raid.fire,raid.enemies.size(),g.build.records.size(),raid.assault_time()]
	key(KEY_F3)
	check(paused and panel.opened,"F3 pause")
	check(not panel.picks.has("camera"),"retired camera selector")
	key(KEY_TAB)
	check(panel.opened and not is_instance_valid(g.battle_forge.workbench),"Tab opened workbench through F3")
	await process_frame
	check(not graphical or Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"cursor in F3")
	if raid.wave==1 and g.arcade_horde.warlord.boss.is_empty(): await capture(g.map_id+"-panel")
	key(KEY_F3)
	check(not paused and not panel.opened and g.crosshair.visible,"camera")
	check(g.cam.projection==Camera3D.PROJECTION_ORTHOGONAL,"projection")
	check(not graphical or Input.mouse_mode==Input.MOUSE_MODE_CAPTURED,"cursor after F3")
	check(state==[g.now,raid.elapsed,raid.wave,g.hp,raid.fire,raid.enemies.size(),g.build.records.size(),raid.assault_time()],"F3 changed run")

func exercise(g:Node3D) -> void:
	var mode:Node=g.arcade_horde
	var zoom:float=g.distance
	mouse(g,MOUSE_BUTTON_WHEEL_UP)
	check(g.distance<zoom,"wheel did not zoom")
	mouse(g,MOUSE_BUTTON_WHEEL_DOWN)
	check(is_equal_approx(g.distance,zoom),"wheel did not restore zoom")
	var count:int=g.build.records.size()
	key(KEY_1)
	check(g.build.selected=="","retired shortcut has no construction")
	mode.grant_sections(1)
	key(KEY_2)
	check(g.build.selected=="wall","2 selects stone wall")
	for x in range(-9,10,2):
		g.position_xz=Vector2(x,7)
		g.yaw=0
		g.pitch=.43
		g._update_view(.025,true)
		var p:Vector2=g.build.aim_point()
		if not mode.reason(g.build.snap("wall",p,0)).is_empty(): continue
		check(g.aim_pixel()==root.get_visible_rect().get_center() and absf(p.x-x)<.05,"center ray")
		mouse(g,MOUSE_BUTTON_LEFT)
		break
	check(g.build.records.size()==count+1,"overhead placement")
	if g.build.selected!="": g.build.hide_selection()
	g._update_hud()
	await capture(g.map_id+"-overhead")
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
	check(foe.hp<200,"overhead axe hit")
	key(KEY_F4)
	check(not paused and not is_instance_valid(g.battle_forge.workbench),"F4 still opens the workbench")
	key(KEY_TAB)
	check(paused and is_instance_valid(g.battle_forge.workbench),"Tab did not open the workbench")
	check(not graphical or Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"cursor in workbench")
	await capture(g.map_id+"-workbench")
	key(KEY_F3)
	check(paused and not g.engineering.opened and is_instance_valid(g.battle_forge.workbench),"F3 during workbench")
	key(KEY_TAB)
	await process_frame
	check(not paused and not is_instance_valid(g.battle_forge.workbench),"Tab did not close the workbench")
	check(not graphical or Input.mouse_mode==Input.MOUSE_MODE_CAPTURED,"cursor after workbench")

func advance(g:Node3D,time:float) -> void:
	var raid:Node3D=g.siege
	while raid.assault_time()<time and raid.phase=="wave": g.tick(.025,Vector2.ZERO)

func check_boss_approach(fort: Node3D) -> void:
	# Jump to the encounter. Let normal boss movement cover the entire
	# distance from the edge while additional spawns are suspended.
	fort._open_live()
	var g:Node3D=fort.session
	g.set_physics_process(false)
	var raid:Node3D=g.siege
	var arrival:float=g.arcade_horde.PRESSURE.BOSS_AT
	g.recover_at=9999.0
	raid.begin()
	raid.elapsed=arrival-.01
	g.tick(.025,Vector2.ZERO)
	var boss:Dictionary=g.arcade_horde.warlord.boss
	check(not boss.is_empty(),"no boss for route verification")
	if not boss.is_empty():
		g.engineering.spawn_switch.button_pressed=false
		while raid.elapsed<arrival+55.0 and boss.at.length()>7.0:
			g.tick(.1,Vector2.ZERO)
		check(boss.at.length()<=7.0,"boss failed to reach the camp in 55 seconds")
		print("BOSS APPROACH ",g.map_id," travel_seconds=",snappedf(raid.elapsed-arrival,.1))
		g._update_view(.025,true)
		g._update_hud()
		await capture(g.map_id+"-boss")
	fort._leave_live()
	await process_frame

func run() -> void:
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	preload("res://scenes/language.gd").select("ru")
	await process_frame
	fort.menu.mode_buttons[preload("res://scenes/main_mode.gd").ID].pressed.emit()
	var g:Node3D=fort.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	var mode:Node=g.arcade_horde
	var raid:Node3D=g.siege
	var cycle: float=mode.PRESSURE.STAGE_SECONDS
	check(g.cam.projection==Camera3D.PROJECTION_ORTHOGONAL and is_zero_approx(raid.assault_time()) and is_equal_approx(mode.PRESSURE.BOSS_AT,1725.0),"initial state")
	check(not graphical or Input.mouse_mode==Input.MOUSE_MODE_CAPTURED,"cursor at game start")
	check(mode.auto_spawn and g.engineering.spawn_switch.button_pressed,"initial spawn setting")
	for i in 310: g.tick(.025,Vector2.ZERO)
	g._update_hud()
	var entries: Array=g.events.filter(func(e): return e.kind=="spawn")
	var sides:={}
	for e in entries:
		sides[e.portal]=true
		check(e.forest and maxf(absf(e.at.x),absf(e.at.y))>=float(g.data.meta.limit)-8.0,"spawned away from the perimeter")
	check(sides.size()==2 and entries.size()>=2,"first packs on two sides")
	await check_engineering(g)
	await exercise(g)

	var survivor: Dictionary=raid.enemies.back()
	var built:int=g.build.records.size()
	var stock: float=g.arcade_horde.sections
	raid.elapsed=mode.PRESSURE.ACTIVE_SECONDS-.01
	g.tick(.025,Vector2.ZERO)
	check(raid.phase=="wave" and raid.wave==1 and raid.enemies.has(survivor),"break removed a live enemy")
	check(g.build.records.size()==built and g.arcade_horde.sections==stock,"break lost construction or stock")
	raid.elapsed=cycle-.01
	g.tick(.025,Vector2.ZERO)
	check(raid.phase=="wave" and raid.wave==2 and raid.enemies.has(survivor),"stage change removed a live enemy")
	check(g.build.records.size()==built and g.arcade_horde.sections==stock,"stage change lost construction or changed stock")
	advance(g,cycle+.9)
	check(raid.spawn_index>0,"no next stage arrivals")

	var peak: Dictionary=mode.plan(22)
	var before_boss: Dictionary=mode.plan(mode.PRESSURE.BOSS_WAVE-1)
	var escort: Dictionary=mode.plan(mode.PRESSURE.BOSS_WAVE)
	check(peak.queue.size()==400 and before_boss.queue.size()==400 and escort.queue.size()==399,"400 enemies including one warlord")
	for completed in [5,9]:
		raid.elapsed=completed*cycle-.01
		g.tick(.025,Vector2.ZERO)
		check(mode.warlord.boss.is_empty(),"boss appeared before the climax")
	var arrival: float=mode.PRESSURE.BOSS_AT
	raid.elapsed=arrival-.1
	g.engineering.spawn_switch.button_pressed=false
	for i in 8: g.tick(.025,Vector2.ZERO)
	check(is_equal_approx(raid.assault_time(),arrival-.1) and mode.warlord.boss.is_empty(),"boss timer ran with waves off")
	g.engineering.spawn_switch.button_pressed=true
	advance(g,arrival+.2)
	g._update_hud()
	var boss:Dictionary=mode.warlord.boss
	check(not boss.is_empty() and raid.wave==mode.PRESSURE.BOSS_WAVE,"boss missing at 28:45")
	if not boss.is_empty():
		var birth:Vector2=g.events.filter(func(e): return e.kind=="spawn" and e.id==boss.id).back().at
		check(maxf(absf(birth.x),absf(birth.y))>=float(g.data.meta.limit)-8.0 and boss.hp==mode.warlord.HP and boss.hp>4320 and mode.warlord.FURY_HEALTH*2==boss.hp,"perimeter boss and HP")
		check(raid.incoming_damage(boss.id,"host",boss.stats.damage)==17,"boss damage before fury")
		check(raid.enemies.has(boss) and not mode.scout.visible,"active boss encounter")
		raid._damage(boss,mode.warlord.FURY_HEALTH-1,Vector2.ZERO,false)
		check(not mode.warlord.furious,"early fury")
		raid._damage(boss,1,Vector2.ZERO,false)
		check(mode.warlord.furious and boss.stats.damage==56 and boss.stats.interval==1.35,"fury at half HP")
		check(raid.incoming_damage(boss.id,"hearth",boss.stats.damage)==22,"boss damage in fury")
		raid._damage(boss,37,Vector2.ZERO,false)
		check(g.events.filter(func(e): return e.kind=="arcadeBossFury").size()==1,"fury repeated")
		var hp:int=boss.hp
		await check_engineering(g)
		check(is_same(boss,mode.warlord.boss) and boss.hp==hp,"warlord reset")
		raid.elapsed=arrival+cycle-.2+raid.held_spawns
		g.tick(.025,Vector2.ZERO)
		check(raid.enemies.has(boss) and not raid.opening.endless,"elapsed time replaced the boss encounter")
		raid.fire=200
		var before: float=g.arcade_horde.sections
		raid._damage(boss,boss.hp,Vector2.ZERO,false)
		check(raid.phase=="wave" and raid.fire==284 and mode.warlord.endless_from==0,"warlord defeat repairs the hearth")
		check(g.arcade_horde.sections==before,"warlord cannot create a wall section")
		g.tick(.025,Vector2.ZERO)
		g._update_hud()
		check(mode.warlord.boss.is_empty() and not mode.plan(raid.wave+1).endless,"no second boss before victory")
	raid.elapsed=mode.PRESSURE.ROUND_SECONDS-.025+raid.held_spawns
	g.tick(.025,Vector2.ZERO)
	check(raid.phase=="victory" and mode.round_clock()=="00:00" and raid.wave==24,"30:00 victory")
	check(g._offer_level_reward() and paused and is_instance_valid(g.summary),"result takes priority over pending choices")
	await process_frame
	await capture("victory")
	key(KEY_F3)
	check(not g.engineering.opened and paused,"F3 passed through result")
	var follow:=g.summary.find_child("ContinueEndless",true,false) as Button
	check(is_instance_valid(follow) and follow.is_visible_in_tree(),"missing endless choice")
	follow.pressed.emit()
	check(not is_instance_valid(g.summary),"summary reference left after accepting")
	await process_frame
	check(not paused and raid.wave==25 and raid.opening.endless and mode.round_clock()=="∞","opt in to endless")
	for completed in [25,27,30]:
		raid.elapsed=completed*cycle-.01+raid.held_spawns
		g.tick(.025,Vector2.ZERO)
		advance(g,completed*cycle+.9)
		check(raid.phase=="wave" and raid.opening.endless and raid.wave==completed+1 and raid.spawn_index>0,
			"ordinary endless dispatch did not continue")
	check(g.events.filter(func(e): return e.kind=="arcadeBoss").size()==1,"extra boss spawned")
	g._update_hud()
	check(floori(raid.assault_time())==30*cycle,"timer restarted")
	raid.fire=0
	g.tick(.025,Vector2.ZERO)
	check(raid.phase=="lose","hearth loss did not end run")
	check(g._offer_level_reward() and paused and not g.summary._won,"defeat result")
	await process_frame
	check(g.summary.find_child("ContinueEndless",true,false)==null,"defeat cannot continue")
	await capture("defeat")
	key(KEY_BACKSPACE)
	await process_frame
	await process_frame
	g=fort.session
	check(g.siege.phase=="prep" and g.arcade_horde.warlord.boss.is_empty() and g.arcade_horde.warlord.endless_from==0 and g.arcade_horde.sections==0,"restart")
	check(g.cam.projection==Camera3D.PROJECTION_ORTHOGONAL and g.crosshair.visible,"restart camera")
	check(g.arcade_horde.auto_spawn and g.engineering.spawn_switch.button_pressed,"restart spawn setting")
	check(not graphical or Input.mouse_mode==Input.MOUSE_MODE_CAPTURED,"cursor after restart")
	var map_id:String=g.map_id
	g.updating=false
	g.siege.begin()
	g.siege.fire=0
	g.tick(.025,Vector2.ZERO)
	g._offer_level_reward()
	var back:=g.summary.find_child("ReturnHome",true,false) as Button
	check(is_instance_valid(back) and back.is_visible_in_tree(),"defeat menu button")
	back.pressed.emit()
	await process_frame
	check(not paused and not is_instance_valid(fort.session) and fort.menu.visible,"defeat returns to home")
	await check_boss_approach(fort)
	print("ENDLESS ",map_id," two opening fronts, breaks, wave 24 climax, fury, 30 min victory, endless through 30 cycles, errors=",errors)
	quit(1 if errors else 0)
