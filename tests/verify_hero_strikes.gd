extends SceneTree
# godot --headless --path . --script res://tests/verify_hero_strikes.gd
var issues:Array[String]=[]

func _initialize()->void:
	run.call_deferred()

func fail(reason:String)->void:
	issues.append(reason)
	printerr(reason)

func step(g:Node3D,dt:=1.0/120.0)->void:
	g.tick(dt,Vector2.ZERO)
	g._update_view(dt)

func target_fixture(fort:Node3D,g:Node3D,at:Vector2)->Dictionary:
	var unit:Dictionary=fort._rune_fixture(g,at,"runner")
	unit.hp=470
	return unit

func clear_course(g:Node3D)->Vector2:
	for z in range(-35,36,3):
		for x in range(-35,36,3):
			var p:=Vector2(x,z)
			if not g._blocked(p,p,0.0,4.6,"",false) and g._surface(p,g.data.wet)<.075:
				return p
	return Vector2(0,7)

func test_chain(fort:Node3D,g:Node3D,map:String)->void:
	g.position_xz=clear_course(g)
	g.siege.phase="wave"
	g.siege.wave=2
	g.siege.spawn_index=g.siege.opening.queue.size()
	var front:=target_fixture(fort,g,g.position_xz+Vector2.UP*1.72)
	var back:=target_fixture(fort,g,g.position_xz+Vector2.DOWN*1.72)
	var wrist:Node3D=g.motion_keys.HandR[0]
	var rest:Vector3=g.motion_keys.HandR[1]
	var hips:Node3D=g.motion_keys.BodyPivot[0]
	var pelvis:Vector3=g.motion_keys.BodyPivot[1]
	var horizon:float=g.now
	var seen:Dictionary={}
	for i in 3:
		var b:int=front.hp
		var b2:int=back.hp
		var fired:float=g.now
		g.yaw=0.0
		if not g.attack(""):
			fail(map+": missing accepted swing @ %d"%i)
			return
		var m=g.hero_motion
		var style:StringName=m.strike_style
		var delay:float=g.contact_at-fired
		var want:StringName=[&"side",&"rising",&"overhead"][i]
		var due:float=g.contact_at
		var ready:float=g.attack_at
		if style!=want or absf(delay-float([.085,.110,.154][i])/.70)>.002:
			fail(map+": chain lost order or contact timing")
		if absf(ready-fired-float([.380,.340,.420][i])/.70)>.002 or absf(m.strike_end-ready)>.002:
			fail(map+": each full swing should run at 70% speed")
		if g.attack("") or m.strike_style!=style:
			fail(map+": early tap restarted the action")
		var lift_min:=1.0
		var lift_max:=-1.0
		var exact_samples:=0
		var hand_at_contact:=Vector3.ZERO
		var hips_sink:=0.0
		g.yaw=PI
		while g.now<ready:
			var prior:float=g.now
			step(g)
			var local:=wrist.position-rest
			lift_min=minf(lift_min,local.y)
			lift_max=maxf(lift_max,local.y)
			hips_sink=maxf(hips_sink,pelvis.y-hips.position.y)
			if g.now<due and (front.hp!=b or back.hp!=b2):
				fail(map+": early damage before the contact frame")
			elif prior<due and g.now>=due:
				hand_at_contact=local
				if front.hp!=b-44 or back.hp!=b2:
					fail(map+": expected one exact hit on accepted aim bearing")
				exact_samples+=1
		if front.hp!=b-44 or back.hp!=b2 or exact_samples!=1:
			fail(map+": late or extra damage")
		seen[style]={"low":lift_min,"high":lift_max,"hand":hand_at_contact,"sink":hips_sink}
	var cycle: float=g.now-horizon
	if cycle>1.14/.7+3.0/120.0 or cycle<1.14/.7-.001:
		fail(map+": wrong three-swing cadence at 70% speed")
	if seen.side.hand.x<.19 or seen.side.hand.z<.34 or seen.rising.low>-.115 or seen.rising.high<.40 or seen.overhead.high<.43 or seen.overhead.sink<.15:
		fail(map+": one of the three real rig silhouettes did not register")
	for i in range(10):
		step(g,.06)
	if not g.attack("") or g.hero_motion.strike_style!=&"side":
		fail(map+": delayed click did not reset to side cut")
	while g.now<g.attack_at:
		step(g)
	g.siege.phase="prep"
	# A tree takes one hit without changing the combat chain or retargeting the hero.
	var tree:Dictionary=g.resources["tree-0"]
	var p:=Vector2(tree.x,tree.z)
	for offset in [Vector2.DOWN,Vector2.UP,Vector2.LEFT,Vector2.RIGHT]:
		g.position_xz=p+(offset as Vector2)*1.8
		if g._line_clear(p,tree.id): break
	if tree.hp<=0 or not g._line_clear(p,tree.id):
		fail(map+": no reachable tree")
		return
	g.yaw=atan2(g.position_xz.x-p.x,g.position_xz.y-p.y)
	var before:int=tree.hp
	if not g.attack(tree.id) or g.hero_motion.strike_style!=&"rising" or absf(g.contact_at-g.now-.110/.7)>.002 or not g.target_id.is_empty():
		fail(map+": melee attack was diverted to a tree")
	while g.now<g.attack_at:
		step(g)
	if tree.hp!=before-1:
		fail(map+": combat swing missed the tree or hit it twice")
	print("HERO STRIKES ",map," ",seen,"; measured cycle ",cycle," s, exact damage 3×44")

func test_hammer(g:Node3D)->void:
	g.rune_hammer.equipped=true
	var rule:Dictionary=g.rune_hammer.cfg.melee
	for repeat in [false,true]:
		g.melee_held=repeat
		var start:float=g.now
		if not g.attack(""):
			fail("hammer refused ready swing")
			return
		g.melee_held=false
		var interval:float=rule.finish if repeat else rule.period
		if absf(g.contact_at-start-rule.windup/.7)>.001 or absf(g.attack_at-start-interval/.7)>.001 or absf(g.hero_motion.strike_end-start-rule.finish/.7)>.001:
			fail("hammer timeline differs from hero speed")
		while g.now<maxf(g.attack_at,g.hero_motion.strike_end): step(g)

func run()->void:
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	var map:String=fort.session.map_id
	var g:Node3D=fort.session
	g.updating=false
	g.arcade_horde.due=INF
	test_chain(fort,g,map)
	test_hammer(g)
	fort.queue_free()
	await process_frame
	quit(0 if issues.is_empty() else 1)
