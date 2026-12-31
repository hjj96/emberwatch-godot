extends SceneTree
## Time the real opening on Frontier with the hero at the default spawn.
## No teleporting, advancing the clock or injecting damage.
var failures:=0
var fort: Node3D

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if ok: return
	failures+=1
	push_error("First contact / "+message)

func capture(g: Node3D, label: String) -> void:
	var dir:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name()=="headless": return
	g._update_view(1.0/60.0,true)
	g.arcade_horde.updated=-10.0
	g._update_hud()
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(dir.path_join(label+".png"))==OK,label)

func opening(hz: int) -> void:
	fort._open_live()
	var g: Node3D=fort.session
	g.set_physics_process(false)
	var raid: Node3D=g.siege
	var mode: Node=g.arcade_horde
	var start_hp: int=raid.fire
	var start:=0.0
	var near:=0.0
	var hit:=0.0
	var follow_up:=0.0
	var step:=1.0/hz
	var source: Dictionary={}
	var scouts:=0
	var roads: Array[int]=[]
	for entry: Dictionary in raid.opening.queue:
		if entry.has("opening_rush"): scouts+=1
		if entry.get("vanguard",false):
			var road: Dictionary=g.raid_forest.departure(entry)
			check(road.start.length()>g.MAIN.HERO_RADIUS and road.start.length()<30.,"scouts on a clear approach")
			roads.append(entry.portal)
	check(roads.count(0)==2 and roads.count(1)==2 and roads.size()==4,"two pairs on the approach roads")
	check(scouts==6 and raid.opening.queue.size()==40,"opening vanguard and count")
	for wave in [2,3]:
		var patrol: Array=mode.plan(wave).queue.filter(func(r): return r.has("opening_rush"))
		check(patrol.size()==2 and patrol[0].portal==patrol[1].portal,"paired scouts %d"%wave)
		for scout in patrol:
			check(scout.gate==scout.portal and scout.rank<2 and scout.opening_rush==mode.PRESSURE.PATROL_RUSH,"patrol route")
	for wave in [4,5,12,24]:
		check(not mode.plan(wave).queue.any(func(r): return r.has("opening_rush")),"rush leaked to wave %d"%wave)
	for frame in range(1,23*hz+1):
		g.tick(step,Vector2.ZERO)
		if raid.enemies.is_empty(): continue
		var leader: Dictionary=raid.enemies.front()
		if start==0.0: start=g.now
		if near==0.0 and leader.at.length()<18.0: near=g.now
		if frame==16*hz and hz==60: await capture(g,"first-approach")
		if hit==0.0 and raid.fire<start_hp:
			hit=g.now
			var events: Array=g.events.filter(func(e): return e.kind=="hearthHit")
			check(events.size()==1,"one opening strike")
			if events.is_empty(): break
			for enemy: Dictionary in raid.enemies:
				if enemy.id==events.front().source: source=enemy
			check(not source.is_empty() and absf(source.at.length()-source.hearth_reach)<.08,"attacker reached the fire")
			if source.is_empty(): break
			check(is_equal_approx(source.raid.raid_pace,source.raid_base_pace),"combat pace restored")
			if hz==60: await capture(g,"first-hit")
		elif not source.is_empty() and is_equal_approx(source.strike,raid.elapsed):
			var strikes: Array=g.events.filter(func(e): return e.kind=="hearthHit" and e.source==source.id)
			if strikes.size()>1:
				follow_up=g.now-hit
				break
	check(start>=1.0 and start<=1.6,"first spawn")
	check(near>6.0 and near<9.0,"approach")
	check(absf(hit-20.0)<.00001,"expected an actual strike at 20 s, got %.4f"%hit)
	check(not source.is_empty() and absf(follow_up-source.stats.interval)<=step+.00001,"attack interval")
	print("FIRST CONTACT Frontier %d Hz native=%s spawn=%.3f near=%.3f hit=%.3f next=%.3f"%[hz,raid.horde_kernel!=null,start,near,hit,follow_up])
	fort._leave_live()
	await process_frame

func run() -> void:
	fort=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	await opening(60)
	await opening(40)
	quit(0 if failures==0 else 1)
