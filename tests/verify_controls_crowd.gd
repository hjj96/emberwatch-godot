extends SceneTree
# Drive the real input dispatcher, Frontier scene and movement at fixed time steps.
const PACE_SCALE:=.70
var failures:=0
var g: Node3D
var seen: Array[float]=[]

func _initialize() -> void:
	call_deferred("_run")

func check(ok:bool,what:String) -> void:
	if not ok:
		failures+=1
		push_error(what)

func mouse(button:MouseButton, pressed:=true) -> void:
	var ev:=InputEventMouseButton.new()
	ev.button_index=button
	ev.position=root.get_visible_rect().get_center()
	ev.pressed=pressed
	root.push_input(ev,true)

func click() -> void:
	mouse(MOUSE_BUTTON_LEFT)
	mouse(MOUSE_BUTTON_LEFT,false)

func steps(n:int, dir:=Vector2.ZERO) -> void:
	for f in n:
		g.tick(1.0/60,dir)
		if g.last_attack>=0 and (seen.is_empty() or seen.back()!=g.last_attack):
			seen.append(g.last_attack)

func inputs() -> void:
	click()
	steps(70)
	check(seen.size()==1,"single press")
	mouse(MOUSE_BUTTON_LEFT)
	steps(83)
	var held:=seen.size()
	mouse(MOUSE_BUTTON_LEFT,false)
	steps(75)
	check(held>=4 and seen.size()==held,"hold and release")
	click()
	var deadline:float=g.hero_motion.strike_end
	steps(3)
	for i in 8: click()
	check(g.melee_queued and g.hero_motion.strike_end==deadline,"one pending, uninterrupted")
	steps(110)
	check(seen.size()==held+2 and absf(seen[-1]-deadline)<.017,"only one extra at recovery")
	print("LMB ",seen)
	var b:Node3D=g.build
	var sections:int=g.arcade_horde.sections
	for down in [true,false]:
		var key:=InputEventKey.new()
		key.physical_keycode=KEY_2
		key.pressed=down
		root.push_input(key,true)
	b.preview()
	check(b.selected=="wall" and is_instance_valid(b.ghost) and b.ghost.visible,"2 previews a wall")
	mouse(MOUSE_BUTTON_RIGHT)
	mouse(MOUSE_BUTTON_RIGHT,false)
	steps(4)
	check(b.selected=="" and is_instance_valid(b.ghost) and not b.ghost.visible,"right click cancels the preview")
	check(b.records.is_empty() and g.arcade_horde.sections==sections,"cancelled selection placed a wall or spent sections")
	check(not g.melee_held and not g.melee_queued and seen.size()==held+2,"selection or cancellation triggered a strike")
	click()
	steps(50)
	check(seen.size()==held+3,"combat restored")

func bodies() -> void:
	g.crew.set_local(true)
	var scale:float=g.MAIN.ACTOR_SCALE
	g.buckets.clear()
	g.position_xz=Vector2(-1,6)
	g.crew.at=Vector2(1,6)
	g.crew.local_input(Vector2.LEFT,false)
	steps(36,Vector2.RIGHT)
	check(g.position_xz.x<g.crew.at.x and g.position_xz.distance_to(g.crew.at)>.90*scale,"head on")
	g.crew.local_input(Vector2.ZERO,false)
	g.crew.pace=Vector2.ZERO
	g.position_xz=Vector2(0,4)
	g.crew.at=Vector2(.25,5)
	steps(ceili(8./PACE_SCALE),Vector2.DOWN)
	check(g.crew.at.y>5.1 and g.crew.at.x>.25,"side push")
	g.crew.at=Vector2(10,8)
	g.position_xz=Vector2(0,6)
	var raid: Node3D=g.siege
	raid.phase="wave"
	raid._spawn({"type":"runner","portal":0,"x":.6*scale,"z":6.0})
	var foe: Dictionary=raid.enemies.back()
	var starting_hp:int=foe.hp
	g.contacts.solve(g)
	check(g.position_xz.x<-.1*scale and foe.at.x>.7*scale and foe.hp==starting_hp and g.hp==g.HERO_MAX_HP,"host and runner without hit")
	g.crew.at=Vector2(1.35*scale,6)
	g.contacts.solve(g)
	check(g.crew.at.x>1.4*scale and g.crew.hp==g.crew.MAX_HP,"enemy and P2")
	print("CONTACT ",g.position_xz," ",foe.at," ",g.crew.at)
	g.crew.set_local(false)
	g.position_xz=Vector2(3,6)
	var point:Vector2=g.position_xz
	g.crew.at=point
	g.contacts.solve(g)
	check(g.position_xz==point,"a disconnected P2 left an invisible collider")

func speed_test() -> void:
	g.buckets.clear()
	g.position_xz=Vector2(12,5)
	var raid:Node3D=g.siege
	raid.phase="wave"
	var base:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(raid.REFERENCE))
	for role in ["runner","orc","champion","brute","bone","mage","thrower","flyer"]:
		var type:String="runner" if role in ["mage","bone","thrower"] else role
		raid._spawn({"portal":0,"type":type,"x":0.0,"z":-26.0,"bone":role=="bone","mage":role=="mage","thrower":role=="thrower","palette":"Ash"})
		var e:Dictionary=raid.enemies.back()
		var saved:Dictionary=e.stats
		var distances: Array[float]=[]
		for stats in [base.stats.get(e.family,base.stats.runner),saved]:
			e.at=Vector2(0,-26)
			e.goal=Vector2.ZERO
			e.march_axis=Vector2.DOWN
			e.stats=stats
			var distance:=0.0
			for i in 30:
				var previous:Vector2=e.at
				raid._enemy(e,1.0/30)
				distance+=previous.distance_to(e.at)
			distances.append(distance)
		print("TRAVEL ",role," ",distances)
		check(absf(distances[0]*.5*PACE_SCALE-distances[1])<.001 and distances[1]>.8*PACE_SCALE,"actual speed "+role)

func passage() -> void:
	var raid: Node3D=g.siege
	var base:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(raid.REFERENCE))
	for family in base.stats:
		var old:Dictionary=base.stats[family]
		var current:Dictionary=raid.db.stats[family]
		check(is_equal_approx(current.speed,old.speed*.5*PACE_SCALE) and current.interval==old.interval,"speed "+family)
		print("SPEED ",family," ",old.speed," -> ",current.speed)
	g.position_xz=Vector2(14,3)
	g.buckets.clear()
	raid.phase="wave"
	raid.opening.queue.clear()
	# Gap between two solid banks, 2.8 metres wide, 3 metres deep.
	for side in [-1,1]:
		g._index_one_solid([1.65*side,-21,1.65*side,-18,.25,3.0,null])
		for z in range(-21,-17):
			g._index_one_solid([1.65*side,z,14*side,z,.25,3.0,null])
	raid.nav_ready=false
	if raid.horde_kernel: raid.horde_kernel.index_world(g.buckets)
	for i in 40:
		raid.spawn_index=i
		raid._spawn({"portal":0,"type":"runner","x":(i%5-2)*.91,"z":-30-floori(i/5.0)*.91})
		var e:Dictionary=raid.enemies.back()
		e.goal=Vector2.ZERO
		e.march_axis=e.at.direction_to(e.goal)
	raid.spawn_index=0
	var spread:=Vector2(INF,-INF)
	var exit:=Vector2(INF,-INF)
	var passed:={}
	var crossed:=false
	var nearest:=INF
	var largest:=0.0
	for frame in ceili(1350./PACE_SCALE):
		var before:=PackedVector2Array()
		for e in raid.enemies: before.append(e.at)
		g.tick(.025,Vector2.ZERO)
		for i in raid.enemies.size():
			var e:Dictionary=raid.enemies[i]
			var p:Vector2=e.at
			largest=maxf(largest,p.distance_to(before[i]))
			if p.y>-27 and p.y< -23: spread=Vector2(minf(spread.x,p.x),maxf(spread.y,p.x))
			if p.y>=-21 and p.y<=-18 and absf(p.x)>1.40-float(e.stats.radius)+.001: crossed=true
			if p.y> -14 and p.y< -9: exit=Vector2(minf(exit.x,p.x),maxf(exit.y,p.x))
			if p.y> -10: passed[i]=true
			if frame%12==0:
				for j in i: nearest=minf(nearest,p.distance_to(raid.enemies[j].at))
		if passed.size()==40: break
	print("PASSAGE passed=",passed.size()," before=",spread," after=",exit," closest=",nearest," max_step=",largest," crossed_wall=",crossed)
	check(not crossed and nearest>.76*g.MAIN.ACTOR_SCALE and largest<.24,"wall and pair clearance")
	check(passed.size()==40 and spread.y-spread.x>5 and exit.y-exit.x>4,"all passed and spread again")

func _run() -> void:
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for test in [inputs,bodies,speed_test,passage]:
		fort._open_live()
		await process_frame
		g=fort.session
		g.set_physics_process(false)
		g.arcade_horde.due=3600.0 # Each fixture creates its own enemies.
		g._set_play_focus(true)
		test.call()
		fort._leave_live()
		await process_frame
	print("CONTROLS failures=",failures)
	quit(1 if failures else 0)
