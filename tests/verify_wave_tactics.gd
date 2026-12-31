extends SceneTree
## Frontier. Forward only to phase boundaries. Real input, roster, enemy
## instances, launch timers and rewards are used on both sides of each one.
const STEP := .025
const PRESSURE = preload("res://scenes/arcade_pressure.gd")
const SCOUT = preload("res://scenes/wave_scout.gd")
var fort: Node3D
var g: Node3D
var raid: Node3D
var mode: Node
var failures:=0
var checks:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,reason: String) -> void:
	checks+=1
	if ok: return
	failures+=1
	push_error("Wave tactics: "+reason)

func open_run(wave: int) -> void:
	fort._open_live()
	g=fort.session
	g.set_physics_process(false)
	raid=g.siege
	mode=g.arcade_horde
	g._set_play_focus(true)
	raid.wave=wave
	raid.begin()

func key(code: Key, echo:=false) -> void:
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.pressed=down
		e.echo=down and echo
		e.keycode=code
		e.physical_keycode=code
		root.push_input(e,true)

func advance_to_rest(left:=PRESSURE.BREAK_SECONDS) -> void:
	var dt: float=raid.wave*PRESSURE.STAGE_SECONDS-mode.skipped_breaks-raid.assault_time()-left-STEP
	raid.elapsed+=dt
	g.now+=dt
	g.tick(STEP,Vector2.ZERO)
	g._update_hud()
	check(is_equal_approx(mode.break_left,left) and mode.scout.visible and mode.scout.seconds_left==ceili(left),"rest/forecast")
	check(mode.forecast.wave==raid.wave+1 and is_same(mode.scout.report,mode.forecast),"stale forecast")

func capture(label: String) -> void:
	var dir:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name()=="headless": return
	g._update_view(STEP,true)
	g._update_hud()
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(dir.path_join(label+".png"))==OK,"save "+label)
	g._set_play_focus(true)

func fighters(rows: Array) -> int:
	var n:=0
	for row: Dictionary in rows: n+=row.units
	return n

func rosters() -> void:
	var kinds:={3:"bats",5:"rush",6:"siege",8:"armor",12:"rush",14:"siege",16:"armor",18:"grove",20:"rush",22:"siege"}
	for wave in range(1,25):
		var plan: Dictionary=mode.plan(wave)
		var data:=SCOUT.summarize(plan,wave)
		check(plan.event==kinds.get(wave,""),"event "+str(wave))
		check(data.total==plan.population+int(wave==24),"total %d"%wave)
		check(not data.chief.is_empty()==(wave in [7,8,9,10,11,13,15,17,19,21,23,24]),"boss %d"%wave)
		var boss: Array=plan.queue.filter(func(r): return r.threat==6)
		var road: int=0 if wave==24 else -1 if boss.is_empty() else boss[0].portal
		check(data.boss_front==road,"announced boss approach %d"%wave)
		for side in 4:
			var count:=fighters(plan.queue.filter(func(r): return r.portal==side))
			check(data.fronts[side]==count+int(wave==24 and side==0),"front %d of %d"%[side,wave])
		check(data.bats==fighters(plan.queue.filter(func(r): return r.type=="flyer")),"bats")
		if wave==3: check(data.bats>=10*PRESSURE.formation_size(wave),"fewer than ten flying squads")
		if wave in kinds and wave!=3: check(data.special>=100,"specialists %d"%wave)
		if wave in [6,14,22]:
			var engines:=fighters(plan.queue.filter(func(r): return PRESSURE.THREATS.UNITS.get(r.get("bestiary",""),{}).has("siege")))
			check(data.special==engines,"siege forecast")
		if wave==18:
			var oaks:=fighters(plan.queue.filter(func(r): return r.get("bestiary","")=="39-oak"))
			check(data.bats==0 and data.special==oaks and oaks>200,"oak assault without retired bats")
			check(data.heading.contains("дубовых") and data.tags[0][1]=="Стражи ×%d"%oaks,"oak guard forecast")
		if wave in kinds: print("Wave ",wave," ",data.heading," ",data.tags," fronts=",data.fronts)
	for step in 20:
		var plan:=PRESSURE.plan(25+step,g.data.meta.portals,true,25)
		check(plan.event==["grove","","rush","","siege","","armor",""][step%8],"endless %d"%step)
		check(plan.queue.any(func(r): return r.threat==6)==(step%2==1),"endless boss %d"%step)
		if step%2==1:
			check(SCOUT.summarize(plan,25+step).chief in SCOUT.BOSS.values(),"named warning %d"%step)

func spawned_modifiers() -> void:
	var rush: Dictionary=mode.plan(5).queue.filter(func(r): return r.type=="runner" and r.get("haste",false) and not r.has("bestiary")).front()
	var speed: float=raid.db.stats.runner.speed
	raid._spawn(rush)
	raid.spawn_index+=1
	check(is_equal_approx(raid.enemies.back().stats.speed,speed*1.28) and raid.db.stats.runner.speed==speed,"private haste")
	var siege: Dictionary=mode.plan(6).queue.filter(func(r): return r.get("bestiary","")=="03-sapper").front()
	raid._spawn(siege)
	raid.spawn_index+=1
	check(raid.enemies.back().stats.siege==2.4,"sapper")
	var armor: Dictionary=mode.plan(8).queue.filter(func(r): return r.has("plate")).front()
	raid._spawn(armor)
	raid.spawn_index+=1
	var guard: Dictionary=raid.enemies.back()
	check(guard.plate==armor.plate*armor.units and armor.plate==ceili(armor.hp*.2) and guard.max_hp==guard.hp and guard.hp==armor.hp*armor.units,"plate")
	raid._damage(guard,guard.plate-1,Vector2.ZERO,false)
	check(guard.plate==1 and guard.hp==guard.max_hp and raid.arcade_volley.remaining(guard)==guard.hp+1,"plate last point")
	raid._damage(guard,4,Vector2.ZERO,false)
	check(not guard.has("plate") and not guard.has("plate_badge") and guard.hp==guard.max_hp-3,"pierce")

func controls() -> void:
	key(KEY_ENTER)
	check(raid.wave==2 and mode.skipped_breaks==0 and g.arcade_horde.sections==0,"early outside respite")
	advance_to_rest()
	check(mode.scout.report.heading.contains("мышей") and mode.scout.report.bats>0,"swarm forecast")
	var pending: Dictionary=mode.next_plan
	var before: float=g.arcade_horde.sections
	await capture("wave-scout")
	key(KEY_ENTER,true)
	check(raid.wave==2,"keyboard repeat")
	key(KEY_F3)
	check(paused and not mode.start_early(),"engineering pause")
	await process_frame
	key(KEY_F3)
	g._set_play_focus(true)
	g.engineering.spawn_switch.button_pressed=false
	g.tick(.5,Vector2.ZERO)
	g._update_hud()
	key(KEY_ENTER)
	check(raid.wave==2 and not mode.scout.visible and g.arcade_horde.sections==before,"disabled waves")
	g.engineering.spawn_switch.button_pressed=true
	g.tick(STEP,Vector2.ZERO)
	g._update_hud()
	check(mode.scout.visible and mode.scout.can_skip and mode.scout.seconds_left==PRESSURE.BREAK_SECONDS,"resume")
	mode.award({"id":"champion","type":"champion","family":"champion","at":Vector2(12,9)})
	check(g.arcade_horde.sections==before,"kill changed stock during break")
	var t: float=g.now
	var live: float=raid.elapsed
	var saved: float=mode.break_left
	key(KEY_ENTER)
	key(KEY_ENTER)
	check(raid.wave==3 and is_same(pending,raid.opening) and raid.opening.event=="bats","consume preview")
	check(g.now==t and raid.elapsed==live,"live clocks")
	check(g.arcade_horde.sections==before and not mode.scout.visible and mode.break_left==0,"early wave preserves stock")
	g.tick(STEP,Vector2.ZERO)
	check(raid.spawn_index>0 and raid.assault_time()<raid.opening.started_at,"immediate dispatch")
	advance_to_rest(10.0)
	check(mode.scout.seconds_left==10 and mode.scout.can_skip,"ten seconds left")
	before=g.arcade_horde.sections
	key(KEY_KP_ENTER)
	check(raid.wave==4 and g.arcade_horde.sections==before and is_equal_approx(mode.skipped_breaks,saved+10.),"accumulated offset")
	advance_to_rest(.05)
	check(mode.scout.seconds_left==1,"last second")
	before=g.arcade_horde.sections
	for i in 2: g.tick(STEP,Vector2.ZERO)
	g._update_hud()
	check(raid.wave==5 and raid.spawn_index>0 and g.arcade_horde.sections==before and not mode.scout.visible,"ordinary transition after voluntary ones")
	advance_to_rest()
	raid.fire=0
	g.tick(STEP,Vector2.ZERO)
	g._update_hud()
	check(raid.phase=="lose" and not mode.scout.visible and not mode.start_early(),"defeat")

func finale() -> void:
	open_run(23)
	check(mode.skipped_breaks==0 and mode.forecast.is_empty(),"reset")
	advance_to_rest()
	await capture("wave-chief")
	check(mode.forecast.total==fighters(mode.next_plan.queue)+1 and mode.forecast.chief.contains("Вождь"),"north reinforcement")
	key(KEY_ENTER)
	g.tick(STEP,Vector2.ZERO)
	check(raid.wave==24 and mode.warlord.boss.hp>0 and raid.spawn_index>0,"early boss with escort")
	var watch: Control=g.field_hud.get_node("HearthHUD")
	check(watch._dispatch_left()==fighters(raid.opening.queue.slice(raid.spawn_index)),"dispatch excludes summoned boss")
	raid.elapsed+=PRESSURE.ACTIVE_SECONDS
	g.tick(STEP,Vector2.ZERO)
	check(mode.break_left==0 and not mode.start_early() and mode.forecast.is_empty(),"no early finale")
	raid._damage(mode.warlord.boss,99999,Vector2.ZERO,false)
	g._update_hud()
	check(mode.warlord.summoned and mode.warlord.boss.is_empty() and not mode.start_early(),"boss defeated")
	raid.elapsed=PRESSURE.ROUND_SECONDS-mode.skipped_breaks
	g.tick(STEP,Vector2.ZERO)
	check(raid.phase=="victory","earned victory")
	mode.continue_endless()
	check(raid.wave==25 and raid.opening.endless and raid.opening.event=="grove","endless from results")
	check(g.events.filter(func(e): return e.kind=="arcadeBoss").size()==1,"unique boss")

func run() -> void:
	fort=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	preload("res://scenes/language.gd").select("ru")
	await process_frame
	open_run(2)
	rosters()
	await controls()
	fort._leave_live()
	await process_frame
	await finale()
	fort._leave_live()
	await process_frame
	open_run(6)
	advance_to_rest(19)
	await capture("wave-boss")
	fort._leave_live()
	await process_frame
	open_run(7)
	advance_to_rest(14)
	await capture("wave-armor")
	spawned_modifiers()
	fort._leave_live()
	await process_frame
	print("WAVE TACTICS Frontier checks=",checks," errors=",failures)
	quit(0 if failures==0 else 1)
