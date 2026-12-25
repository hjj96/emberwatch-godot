extends "res://tests/verify_mob_combat.gd"
## Compare both motion planners on identical moving neighbours. Include the
## post-walk contact pass: it must never move a crowd on its own.
const CONTACTS = preload("res://scenes/body_contacts.gd")
const MOTION = preload("res://scenes/crowd_motion.gd")

func _actor(at: Vector2, radius: float, lift:=0.0) -> Dictionary:
	return {"at":at,"body_radius":radius,"crowd_radius":radius+.18,"lift":lift,
		"hp":1,"point":0,"route":PackedVector2Array(),"stats":{"radius":radius-.045}}

func _snapshot(planner: RefCounted, actors: Array, target: Vector2) -> PackedVector2Array:
	var result:=PackedVector2Array()
	planner.begin(actors)
	for i in actors.size():
		var foe: Dictionary=actors[i]
		var at: Vector2=foe.at
		var wish:=at.direction_to(target)*(.025+.007*(i%5))
		if i%13==0: wish=Vector2.ZERO
		var step: Vector2=planner.plan(foe,at,wish,STEP)
		_check(step.length()<=wish.length()+.00001 and step.dot(wish)>=-.000001,"speed budget")
		if wish.is_zero_approx(): _check(step.is_zero_approx(),"stationary body was pushed")
		result.append(step)
		result.append(planner.straight(wish))
		foe.at+=step
		foe.walk_velocity=step/STEP
		if i%17==0: foe.lift=0.0
	return result

func _limits(planner: RefCounted) -> void:
	var a:=_actor(Vector2(0,6),.42)
	var b:=_actor(Vector2(0,4.95),.58)
	var pair:=[a,b]
	planner.begin(pair)
	var wish:=Vector2.UP*.05
	_check(planner.plan(a,a.at,wish,STEP).length()<.006,"brake at the front")
	_check(planner.plan(b,b.at,Vector2.ZERO,STEP)==Vector2.ZERO,"neighbour push")
	b.lift=2.5
	_check(planner.plan(a,a.at,wish,STEP).is_equal_approx(wish),"flying above the line")
	a.lift=2.5
	_check(planner.plan(a,a.at,wish,STEP).length()<.006,"two flyers at one height")
	b.hp=0
	_check(planner.plan(a,a.at,wish,STEP).is_equal_approx(wish),"dead blocker")

# Approach a 2.8 m opening between solid banks. Two large bodies cannot
# fit abreast. Both ranks must slow down, pass and spread out again.
func _passage() -> void:
	const ROSTER=preload("res://scenes/bestiary/threat_roster.gd")
	const KINDS=["02-horn","07-ironmaw","06-climber","08-reaver","01-drummer","05-cook"]
	g.position_xz=Vector2(14,3)
	g.buckets.clear()
	raid.opening.queue.clear()
	raid.fire=1000000
	# Only the 36 scripted actors belong in this passage. Freeze the dispatch
	# clock too, so the respite heal cannot clamp our test hearth to 420 HP.
	g.arcade_horde.auto_spawn=false
	for side in [-1,1]:
		g._index_one_solid([1.65*side,-21,1.65*side,-18,.25,3.0,null])
		for z in range(-21,-17):
			g._index_one_solid([1.65*side,z,14*side,z,.25,3.0,null])
	raid.nav_ready=false
	if raid.horde_kernel: raid.horde_kernel.index_world(g.buckets)
	for i in 36:
		var id: String=KINDS[(i+int(i/6)*3)%KINDS.size()]
		raid.spawn_index=i
		raid._spawn({"portal":0,"type":ROSTER.UNITS[id].type,"bestiary":id,"x":(i%6-2.5)*1.5,"z":-29-floori(i/6.0)*1.5})
		var e: Dictionary=raid.enemies.back()
		e.goal=Vector2.ZERO
		e.march_axis=e.at.direction_to(e.goal)
	raid.spawn_index=0
	var passed:={}
	var closest:=INF
	var fastest:=0.0
	var crossed:=false
	for frame in 2200:
		g.tick(STEP,Vector2.ZERO)
		for i in raid.enemies.size():
			var a: Dictionary=raid.enemies[i]
			if a.at.y> -14:
				passed[i]=true
				continue
			if a.at.y>=-21 and a.at.y<=-18 and absf(a.at.x)>1.405-float(a.stats.radius): crossed=true
			fastest=maxf(fastest,a.at.distance_to(a.walk_origin))
			if frame%4: continue
			for j in i:
				var b: Dictionary=raid.enemies[j]
				closest=minf(closest,a.at.distance_to(b.at)-a.body_radius-b.body_radius)
		if passed.size()==36: break
	_check(passed.size()==36 and closest>.04 and not crossed and fastest<.055,"narrow mixed passage")
	print("MIXED PASSAGE passed=",passed.size()," min_gap=",closest," max_step=",fastest)

func _run() -> void:
	fort=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	_open()
	_check(raid.begin(),"wave")
	var portable:=MOTION.new()
	_limits(portable)
	_limits(raid.motion)
	var worst:=0.0
	var changed:=0
	var contacts:=CONTACTS.new()
	contacts.limit=g.data.meta.limit
	for stage in 4:
		var actors: Array=[]
		for i in 300:
			var p:=Vector2(i%20-10,i/20-7)*(.86+stage*.13)+Vector2.from_angle(i*2.39)*.07
			var actor:=_actor(p,.32+.062*(i%9),2.5 if i%19==0 else .0)
			if i%7==0: actor.route=PackedVector2Array([p+Vector2(1,2)])
			if i%41==0: actor.crowd_radius=1.75
			actors.append(actor)
			if stage==0: contacts.add_body(p,actor.body_radius,actor.lift,0,actor)
		var target:=Vector2.from_angle(stage*1.57)*6.0
		var reference:=_snapshot(portable,actors.duplicate(true),target)
		var actual:=_snapshot(raid.motion,actors,target)
		for j in actual.size():
			worst=maxf(worst,actual[j].distance_to(reference[j]))
			if j%2==0 and j/2%13 and actual[j].length()<.02: changed+=1
	contacts._resolve(g,false)
	for body in contacts.bodies: _check(body.at==body.start,"post-walk displacement")
	_check(changed>100 and worst<.0001,"planner coverage or drift %d / %f"%[changed,worst])
	print("CROWD MOTION 4 x 300 native=",raid.horde_kernel!=null," slowed=",changed," max_delta=",worst," errors=",errors.size())
	_passage()
	fort._leave_live()
	await process_frame
	quit(0 if errors.is_empty() else 1)
