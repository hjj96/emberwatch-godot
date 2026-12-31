extends SceneTree
## Exercise a capped queue, a survivor and a live construction site on Frontier.
const STEP := .025
const AT := Vector2(6,4)
const PRESSURE = preload("res://scenes/arcade_pressure.gd")
var fort: Node3D
var g: Node3D
var raid: Node3D
var mode: Node
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,reason: String) -> void:
	if ok: return
	failures+=1
	push_error("Respite: "+reason)

func open_run() -> void:
	fort._open_live()
	g=fort.session
	g.set_physics_process(false)
	raid=g.siege
	mode=g.arcade_horde
	g._set_play_focus(true)

func key(code: Key) -> void:
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.pressed=down
		e.keycode=code
		e.physical_keycode=code
		root.push_input(e,true)

func capture() -> void:
	var dir:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name()=="headless": return
	g._update_view(STEP,true)
	g._update_hud()
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(dir.path_join("wave-break.png"))==OK,"save screenshot")

func build_and_service() -> void:
	var forge: Node=g.battle_forge
	g.position_xz=AT+Vector2.DOWN*1.7
	forge.grant_card(1,2)
	var id: String=forge.place_card(1,AT)
	check(id!="","place a tower")
	if id=="": return
	mode.grant_sections(1)
	check(mode.place("wall",AT-Vector2.RIGHT*2)!="","place a wall")
	check(preload("res://tests/tower_fixture.gd").upgrade(forge,id),"level")
	var r: Dictionary=g.build.records[id]
	var card:={"stat":"damage","percent":15}
	forge.grant_boost(card)
	check(forge.apply_boost(id,card) and r.boosts.damage==15,"upgrade")
	r.hp-=10
	g.yaw=0.0
	g.pitch=.68
	g._update_view(STEP,true)
	g._update_hud()
	var before: float=g.arcade_horde.sections
	check(g.build.repair_action() and g.build.repair_id==r.id,"start repair in respite")
	g.build.tick_repair(5.0)
	check(r.hp==r.max_hp and g.arcade_horde.sections==before,"free repair")
	check(r.forge_id==16 and r.boosts.damage==15,"repair lost weapon or boost")

func first_wave() -> void:
	open_run()
	check(mode.break_left==0 and raid.phase=="prep" and not mode.scout.visible,"opening prep")
	for child in g.field_hud.get_children():
		if child is Label:
			check(child in [g.readout,g.preview,g.prompt],"unexpected permanent combat title")
	var watch: Control=g.field_hud.get_node("HearthHUD")
	check(watch._dispatch_left()==0,"no dispatch countdown in prep")
	raid.begin()
	check(watch._dispatch_left()==200 and is_equal_approx(watch._seconds_left(),75.),"dispatch and wave clocks are distinct")
	raid.fire=300
	raid.elapsed=PRESSURE.ACTIVE_SECONDS-2*STEP
	g.now+=raid.elapsed
	raid._spawn({"portal":0,"type":"orc","x":0.0,"z":-70.0,"hp":2500})
	raid.spawn_index=1
	var survivor: Dictionary=raid.enemies.front()
	# Leave due orders in the old queue and free a slot on the EXACT boundary.
	raid.opening.cap=1
	g.tick(STEP,Vector2.ZERO)
	check(mode.break_left==0 and raid.spawn_index==1 and raid.departure_delay==0,"cap before break")
	check(watch._dispatch_left()==195,"195 waiting after the first dispatch")
	raid.opening.cap=30
	g.tick(STEP,Vector2.ZERO)
	g._update_hud()
	check(raid.phase=="wave" and raid.wave==1 and raid.enemies.has(survivor),"entry lost survivor")
	check(watch._dispatch_left()==0 and is_equal_approx(watch._seconds_left(),PRESSURE.BREAK_SECONDS),"no stale queued enemies after dispatch closes")
	check(raid.spawn_index==1 and is_equal_approx(mode.break_left,PRESSURE.BREAK_SECONDS) and mode.scout.seconds_left==PRESSURE.BREAK_SECONDS,"first frame of rest")
	check(mode.scout.visible and mode.scout.report.wave==2 and mode.scout.can_skip,"next wave and early start")
	check(g.arcade_horde.sections==0 and raid.fire==348,"hearth repair on entry")
	check(mode.approaches.cues.is_empty() and raid.rifts.charge_index==-1,"false arrival warning")
	check(g.engineering.lab.spawn(0,0,1)==0 and raid.enemies.size()==1,"manual spawn bypass")
	await capture()
	# Deliver the synthetic key events with the same focus as a player,
	# even when the graphics test runs behind the editor.
	g._set_play_focus(true)
	key(KEY_ESCAPE)
	check(paused and g.pause_menu.opened,"Escape pause")
	await process_frame
	key(KEY_ESCAPE)
	await process_frame
	check(not paused and is_equal_approx(mode.break_left,PRESSURE.BREAK_SECONDS),"Escape resume")
	g._set_play_focus(true)
	key(KEY_F3)
	check(paused and g.engineering.opened,"F3 pause")
	var frozen: float=mode.break_left
	await process_frame
	key(KEY_F3)
	check(not paused and mode.break_left==frozen,"resume")
	g._set_play_focus(true)
	g.engineering.spawn_switch.button_pressed=false
	var old: Vector2=survivor.at
	for i in 40: g.tick(STEP,Vector2.ZERO)
	check(raid.spawn_index==1 and mode.break_left==frozen and survivor.at!=old,"spawn toggle froze actors or changed countdown")
	g.engineering.spawn_switch.button_pressed=true
	build_and_service()
	var balance: float=g.arcade_horde.sections
	var leaked:=false
	var missed:=false
	for i in range(1,roundi(PRESSURE.BREAK_SECONDS/STEP)):
		g.tick(STEP,Vector2.ZERO)
		if raid.spawn_index!=1 or raid.wave!=1 or raid.enemies.size()!=1: leaked=true
		if i%40==0:
			g._update_hud()
			var left:=PRESSURE.BREAK_SECONDS-i*STEP
			if not mode.scout.visible or mode.scout.seconds_left!=ceili(left) or not mode.scout.can_skip: missed=true
	check(not leaked and not missed,"full interval of quiet and correct countdown")
	check(raid.enemies.has(survivor) and survivor.at!=old,"lost active orc")
	check(raid.rifts.charge_index==-1 and mode.approaches.cues.is_empty(),"stale forecast at end of break")
	check(g.arcade_horde.sections==balance and raid.fire==348,"repeated repairs")
	g.tick(STEP,Vector2.ZERO)
	g._update_hud()
	check(raid.wave==2 and raid.spawn_index>0 and raid.enemies.size()>1 and raid.enemies.has(survivor),"new wave with survivor")
	check(watch._dispatch_left()==260-raid.spawn_index*5,"fresh dispatch count ignores survivor")
	check(mode.break_left==0 and not mode.scout.visible and mode.scout.report.is_empty(),"stale forecast")
	check(g.arcade_horde.sections==balance and raid.fire==348,"double payout at start")
	check(g.events.filter(func(e): return e.kind=="arcadeBreak").size()==1,"duplicated rest event")
	raid.elapsed=PRESSURE.STAGE_SECONDS+PRESSURE.ACTIVE_SECONDS+raid.held_spawns
	g.tick(STEP,Vector2.ZERO)
	check(g.arcade_horde.sections==balance,"second rest stock")
	raid.fire=0
	g.tick(STEP,Vector2.ZERO)
	g._update_hud()
	check(raid.phase=="lose" and not mode.scout.visible,"defeat during rest")
	check(g.prompt.visible and g.prompt.text.contains("КОСТЁР ПОГАС") and
		g.prompt.text.contains("ПОВЕРЖЕНО  %d"%mode.total_kills) and g.prompt.text.contains("Backspace"),"loss summary")

func clear_during_break() -> void:
	open_run()
	raid.begin()
	raid.elapsed=PRESSURE.ACTIVE_SECONDS-STEP
	raid._spawn({"portal":0,"type":"orc","x":0.0,"z":-70.0,"hp":20})
	raid.spawn_index=1
	g.tick(STEP,Vector2.ZERO)
	for i in 400: g.tick(STEP,Vector2.ZERO)
	raid._damage(raid.enemies.front(),9999,Vector2.ZERO,false)
	g.tick(STEP,Vector2.ZERO)
	g._update_hud()
	check(raid.enemies.is_empty() and mode.scout.seconds_left==PRESSURE.BREAK_SECONDS-10,"time to build after clearing")
	build_and_service()
	for i in (roundi(PRESSURE.BREAK_SECONDS/STEP)-402): g.tick(STEP,Vector2.ZERO)
	check(raid.enemies.is_empty() and raid.spawn_index==1 and mode.break_left>0,"clearing ended rest early")
	g.tick(STEP,Vector2.ZERO)
	check(raid.wave==2 and raid.spawn_index>0,"second wave at 75 seconds")

func boss_and_endless() -> void:
	open_run()
	check(mode.break_left==0 and g.arcade_horde.sections==0,"restart")
	raid.wave=PRESSURE.BOSS_WAVE-1
	raid.begin()
	raid.elapsed=PRESSURE.BOSS_AT-PRESSURE.BREAK_SECONDS-STEP
	g.tick(STEP,Vector2.ZERO)
	g._update_hud()
	check(mode.scout.visible and mode.scout.report.heading.contains("ВОЖДЬ") and mode.scout.report.wave==PRESSURE.BOSS_WAVE,"boss warning")
	for i in roundi(PRESSURE.BREAK_SECONDS/STEP)-1: g.tick(STEP,Vector2.ZERO)
	check(raid.enemies.is_empty() and mode.warlord.boss.is_empty(),"early escort or warlord")
	g.tick(STEP,Vector2.ZERO)
	check(not mode.warlord.boss.is_empty() and raid.wave==24,"warlord on schedule")
	if mode.warlord.boss.is_empty(): return
	var boss: Dictionary=mode.warlord.boss
	raid.elapsed=PRESSURE.BOSS_AT+PRESSURE.ACTIVE_SECONDS
	g.tick(STEP,Vector2.ZERO)
	check(raid.enemies.has(boss) and mode.break_left==0 and not mode.start_early(),"despawned boss")
	raid._damage(boss,boss.hp,Vector2.ZERO,false)
	var count: int=raid.spawn_index
	g.tick(.5,Vector2.ZERO)
	check(raid.spawn_index>=count and mode.break_left==0 and mode.warlord.boss.is_empty(),"killing boss broke timer")
	raid.elapsed=PRESSURE.BOSS_AT+PRESSURE.STAGE_SECONDS
	g.tick(STEP,Vector2.ZERO)
	check(raid.wave==24 and raid.phase=="victory","expected finale")
	mode.continue_endless()
	check(raid.wave==25 and raid.opening.endless and mode.break_left==0,"endless restart")
	raid.elapsed+=PRESSURE.ACTIVE_SECONDS
	g.tick(STEP,Vector2.ZERO)
	check(mode.break_left>PRESSURE.BREAK_SECONDS-.1 and g.events.filter(func(e): return e.kind=="arcadeBoss").size()==1,"endless rest or repeat boss")

func run() -> void:
	fort=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	preload("res://scenes/language.gd").select("ru")
	await process_frame
	await first_wave()
	clear_during_break()
	boss_and_endless()
	fort._leave_live()
	await process_frame
	print("WAVE BREAKS Frontier active=45 rest=30 boss=28:45 errors=",failures)
	quit(0 if failures==0 else 1)
