extends SceneTree
## Exercise real enemy decisions, clips and the shared ImmediateMesh.
const FX = preload("res://scenes/melee_impact_fx.gd")
const STEP := 1.0/60.0
const AT := Vector2(0,11)
var g: Node3D
var b: Node3D
var fx: Node3D
var errors := 0
var serial := 0
var gallery := ""

func _initialize() -> void: run.call_deferred()

func check(ok: bool, why: String) -> void:
	if not ok:
		errors+=1
		push_error(why)

func spawn(details: Dictionary, gap := 1.23) -> Dictionary:
	for old in b.enemies:
		old.node.queue_free()
	b.enemies.clear()
	fx.clear_impact()
	g.position_xz=AT
	g.yaw=PI
	g.hp=700
	g.recover_at=-1.0
	serial+=1
	b._spawn(details.merged({"type":"runner","portal":0,"x":AT.x,"z":AT.y+gap,"palette":"Moss","hp":1000,"lab_tag":serial}))
	var f: Dictionary=b.enemies.back()
	f.node.rotation.y=PI if f.family=="guardian" else 0
	f.goal=AT+Vector2.UP*4
	if f.family=="guardian":
		f.node.player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	g._update_view(STEP,true)
	return f

func step(f: Dictionary) -> void:
	g.tick(STEP,Vector2.ZERO)
	if f.family=="guardian": f.node.player.advance(STEP)
	g._update_view(STEP,true)

func capture(label: String, reverse: bool, foe: Dictionary) -> void:
	if gallery.is_empty(): return
	# Side angle makes it possible to inspect the weapon endpoint, which
	# the player normally sees end-on or behind the helmet.
	var dir := -1.0 if reverse else 1.0
	# The live camera is orthographic. Moving it closer cannot zoom in.
	var at: Vector2=AT.lerp(foe.at,.5)
	var large:=label in ["troll","cross","slam"]
	var center:=Vector3(at.x,1.42 if large else 1.06,at.y)
	g.cam.size=4.7 if large else 3.65
	g.cam.position=center+Vector3(dir*5.6,1.45,-1.2 if label=="dive" else -2.55)
	g.cam.look_at(center)
	fx.draw_tick(g.now,g.actor.position,g.hero_motion,g.cam,b.elapsed)
	# A whole attack ran between renders. Flush the previous actor
	# and let the new MultiMesh appear without advancing combat.
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(gallery.path_join(label+".png"))==OK,label+" screenshot")

func strike(label: String, entry: Dictionary, style := -1, pair := false) -> void:
	var f:=spawn(entry,3.2 if label=="dive" else 1.23)
	if style>=0:
		for i in 3:
			if b.EnemyMelee.next_style(f,i)==style:
				f.attack_serial=i
				break
	if label=="slam": f.guardian_strikes=1
	if label=="slow": f.forge_time=b.elapsed+.30
	var seen:=false
	for frame in 86:
		step(f)
		if frame==0:
			check(not fx.swings.pending.is_empty() and fx.swings.visible.is_empty(),label+" wind-up")
		if fx.swings.visible.is_empty(): continue
		var s: Dictionary=fx.swings.visible.front()
		check(float(s.age)>=-float(s.lead) and s.age<.175,label+" outside active window")
		if s.age<0.0: continue
		check(fx.geometry.get_surface_count()==1,label+" should use the hero mesh")
		check(s.paths.size()==(2 if pair else 1),label+" limb count")
		for path in s.paths:
			check(path.size()>=2 and path[0].distance_to(path[-1])>.045,label+" static or missing trail")
		if style>=0:
			check(s.order.style==style,label+" style changed")
			var hand: Node3D=f.parts.HandR[0]
			var edge:=Vector3(-.323,.749,.405) if f.get("short_blade",false) else Vector3(-.177,.423,.983)
			check(hand.to_global(edge).distance_to(s.paths[0][-1])<.015,label+" blade drift")
		if label=="slow": check(float(s.order.contact)-float(s.order.start)>.35 and frame>26,"lost time field")
		if label=="reaver":
			var tip:=preload("res://scenes/bestiary/melee_socket.gd").sample(f)
			check(tip.distance_to(s.paths[0][-1])<.01,"scythe drift")
		var before: PackedVector3Array=s.paths[0].duplicate()
		fx.draw_tick(g.now,g.actor.position,g.hero_motion,g.cam,b.elapsed)
		check(before==s.paths[0],label+" advanced while paused")
		seen=true
		await capture(label,label in ["cross","slam","reaver","dive"],f)
		break
	check(seen,label+" missing at contact")
	for i in 15: step(f)
	check(fx.swings.visible.is_empty() and fx.swings.pending.is_empty(),label+" leaked after recovery")

func interruption() -> void:
	var f:=spawn({})
	for i in 21: step(f)
	check(not fx.swings.visible.is_empty(),"no precontact trail")
	b.axe(PI,&"side")
	step(f)
	check(fx.swings.pending.is_empty() and fx.swings.visible.is_empty(),"trail after interruption")
	f=spawn({"palette":"Crest","archer":true},6.0)
	for i in 70:
		step(f)
		check(fx.swings.visible.is_empty(),"arrow trail")
	check(f.has("bow_release"),"no ranged attack")
	check(fx.swings.pending.is_empty(),"ranged attack generated a swing")

func crowd() -> void:
	var base:=spawn({})
	for i in 60:
		var f:=base.duplicate()
		f.at=AT+Vector2.DOWN*(18.0-.25*i)
		b._swing_cue(f,b.elapsed-.10,b.elapsed,b.elapsed+.25)
	fx.draw_tick(g.now,g.actor.position,g.hero_motion,g.cam,b.elapsed)
	check(fx.swings.pending.size()==fx.swings.MAX_TRACKED,"unbounded queue")
	check(fx.swings.visible.size()==fx.swings.MAX_VISIBLE and fx.geometry.get_surface_count()==1,"crowd budget")
	check(fx.swings.visible[0].distance<12.0,"nearby attacker lost priority")
	b._clear_raid_fx()
	check(fx.swings.pending.is_empty(),"cleanup")

func boss() -> void:
	var tower:=Node3D.new()
	b.add_child(tower)
	tower.position=Vector3(AT.x,0,AT.y)
	for id in ["B01-gorr","B02-matriarch"]:
		var f:=spawn({"bestiary":id},4.0)
		var skill: Node3D=f.node.skill
		skill.remaining=0
		g.build.records["test_tower"]={"type":"turret","hp":100,"node":tower,"x":AT.x,"z":AT.y}
		b.boss_combat._try_cast(b,f,skill)
		g.build.records.erase("test_tower")
		check(skill.is_casting(),id+" did not cast")
		for i in 71:
			b.elapsed+=STEP
			b.boss_combat.step(b,f,STEP)
			fx.draw_tick(g.now,g.actor.position,g.hero_motion,g.cam,b.elapsed)
			if i==66: check(fx.swings.visible.is_empty()==skill.web,id+" wrong hammer/web trail")
		skill.cancel()
		fx.draw_tick(g.now,g.actor.position,g.hero_motion,g.cam,b.elapsed)
		check(fx.swings.pending.is_empty(),id+" stale cast")
	tower.queue_free()

func run() -> void:
	var host: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._open_live()
	g=host.session
	g.set_physics_process(false)
	g.updating=false
	g.canvas.hide()
	b=g.siege
	b.begin()
	g.arcade_horde.auto_spawn=false
	if not g.melee_fx:
		g.melee_fx=FX.new()
		g.add_child(g.melee_fx)
		g.melee_fx.setup()
	elif not OS.get_environment("EMBERWATCH_CAPTURE_DIR").is_empty():
		gallery=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
		root.mode=Window.MODE_WINDOWED
		root.size=Vector2i(1280,720)
		await process_frame
	fx=g.melee_fx
	await strike("side",{},0)
	await strike("high",{},1)
	await strike("rising",{},2)
	await strike("slow",{"palette":"Slate"},0)
	await strike("bone",{"bone":true})
	await strike("reaver",{"bestiary":"08-reaver"})
	await strike("troll",{"bestiary":"10-troll"})
	await strike("spider",{"type":"brute"},-1,true)
	await strike("cross",{"type":"guardian"})
	await strike("slam",{"type":"guardian"},-1,true)
	await strike("dive",{"type":"flyer"})
	interruption()
	boss()
	crowd()
	print("ENEMY TRAILS swings, slow, interruption, ranged, batch and cleanup errors=",errors)
	host.queue_free()
	await process_frame
	quit(0 if errors==0 else 1)
