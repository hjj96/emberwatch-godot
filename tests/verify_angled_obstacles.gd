extends SceneTree
## Run with the normal crowd kernel, then repeat with -- --script-horde.
const TURNS := 37.0 / 90.0
const STEP := .025
var axis := Vector2.RIGHT.rotated(deg_to_rad(37.0))
var outward := Vector2.DOWN.rotated(deg_to_rad(37.0))
var center := Vector2.ZERO
var errors := 0
var g: Node3D
var siege: Node3D
var mode: Node
var wall: Dictionary

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> bool:
	if not ok:
		errors+=1
		push_error("37° wall / "+what)
	return ok

func place(at: Vector2) -> Dictionary:
	var id: String = mode.place("wall",at,TURNS)
	if not check(not id.is_empty(),"placement %s / %s"%[at,g.message]): return {}
	var row: Dictionary = g.build.records[id]
	var shape: Array = g.build.shape(row)
	var p := Vector2(row.x,row.z)
	check(is_zero_approx(angle_difference(row.yaw,deg_to_rad(37.0))) and
		is_zero_approx(angle_difference(row.node.rotation.y,-row.yaw)),"stored and rendered angle")
	check(Vector2(shape[0],shape[1]).distance_to(p-axis)<.001 and
		Vector2(shape[2],shape[3]).distance_to(p+axis)<.001,"two metre collision segment")
	return row

func clear_shot(at: Vector2, height: float) -> bool:
	return siege.projectile_clear(siege._world(at-outward*.22,height),siege._world(at+outward*.22,height),"")

func headings() -> void:
	# Placement API accepts quarter turns, including fractions. Cover both
	# ends of the full turn and the sign change in the stored yaw.
	for degree in 360:
		var yaw := deg_to_rad(degree)
		for kind in ["wall","turret","catapult","cannon"]:
			var plan: Dictionary = g.build.snap(kind,Vector2(5,4),degree/90.0)
			check(is_zero_approx(angle_difference(plan.yaw,yaw)),kind+" at "+str(degree))
			if kind=="wall":
				var edge: Array = g.build.shape(plan)
				var delta := Vector2(edge[2]-edge[0],edge[3]-edge[1])
				check(delta.distance_to(Vector2.RIGHT.rotated(yaw)*2.0)<.0001,"collision at "+str(degree))

func joints() -> void:
	var sections: int = g.arcade_horde.sections
	var next: Dictionary = g.build.snap("wall",center+axis*2.0+outward*.24,TURNS)
	check(Vector2(next.x,next.z).distance_to(center+axis*2.0)<.001,"endpoint snap")
	var corner: Dictionary = g.build.snap("wall",center+axis+Vector2.RIGHT,0)
	check(Vector2(corner.x,corner.z).distance_to(center+axis+Vector2.RIGHT)<.001,"return to a cardinal heading")
	check(mode.place("wall",center,TURNS+2.0).is_empty(),"reverse duplicate")
	check(mode.place("wall",center+outward*.25,TURNS+1.0).is_empty(),"crossing wall")
	check(g.arcade_horde.sections==sections and g.build.records.size()==1,"rejected wall billed")

func sight() -> void:
	# The real tip lies outside a horizontal wall of the same length.
	var tip := center+axis*.94
	var empty := center+Vector2.RIGHT*.94
	check(not clear_shot(tip,.8) and clear_shot(tip,2.4) and clear_shot(empty,.8),"projectile height and angled tip")
	check(not siege._line_clear(tip-outward,tip+outward,"",.8),"ground line of sight")
	g.position_xz = center+outward*2.4
	for at: Vector2 in [tip,empty]:
		var point: Vector3 = siege._world(at,0.0)
		g.cam.global_position = point+Vector3.UP*4
		g.cam.look_at(point,Vector3.BACK)
		check((g.build._center_target().get("id","")==wall.id)==(at==tip),"reticle at "+str(at))
	g.position_xz = center+axis*6
	var start := center+outward*2.6
	var slot := center-outward*2.6
	var path: PackedVector2Array = mode.targets._path(start,slot-outward,slot,.44)
	check(path.size()>1 and path[-1]==slot,"reachable tower attack position")
	for point in path:
		check(mode._wall_leg(start,point,.44),"tower approach cuts the wall")
		start=point

func spawn(at: Vector2) -> Dictionary:
	siege._spawn({"portal":0,"type":"orc","palette":"Moss","x":at.x,"z":at.y})
	siege.spawn_index+=1
	var foe: Dictionary = siege.enemies.back()
	foe.goal=Vector2.ZERO
	foe.march_axis=at.direction_to(foe.goal)
	foe.march_lane=0.0
	return foe

func clearance(foe: Dictionary) -> float:
	var nearest := Geometry2D.get_closest_point_to_segment(foe.at,center-axis,center+axis)
	return nearest.distance_to(foe.at)-float(foe.stats.radius)-float(g.build.SPECS.wall[1])

func detour() -> void:
	var foe := spawn(center+outward*3.1)
	var gap := INF
	for i in 360:
		g.tick(STEP,Vector2.ZERO)
		gap=minf(gap,clearance(foe))
		if outward.dot(foe.at-center)<-.8: break
	check(gap>=-.001 and outward.dot(foe.at-center)<-.8,"orc did not safely round the end")
	check(wall.hp==wall.max_hp and g.events.any(func(e): return e.kind=="arcadeWallDetour" and e.wall==wall.id),"unnecessary attack")
	foe.node.queue_free()
	siege.enemies.clear()

func breach() -> void:
	var shoulders: Array[Dictionary] = []
	for side in [-1,1]:
		var shoulder := place(center+axis*2*side)
		if shoulder.is_empty(): return
		shoulders.append(shoulder)
		check(Vector2(shoulder.x,shoulder.z).distance_to(center+axis*2*side)<.01,"continuous wall")
	for i in 6:
		spawn(center+outward*(2.1+i*.82)+axis*(.18 if i%2 else -.18))
	var gap := INF
	for i in 2400:
		g.tick(STEP,Vector2.ZERO)
		if wall.hp<=0: break
		for foe in siege.enemies: gap=minf(gap,clearance(foe))
	check(gap>=-.001,"crowd pushed into solid wall by %.4f m" % -gap)
	if not check(wall.hp==0 and g.events.any(func(e): return e.kind=="raidHit" and e.target==wall.id) and
		g.events.any(func(e): return e.kind=="breach" and e.target==wall.id),"pack failed to breach the middle"): return
	check(clear_shot(center,.8) and mode._wall_leg(center+outward,center-outward,.44),"broken wall still blocks")
	var crossed := false
	for i in 480:
		g.tick(STEP,Vector2.ZERO)
		for foe in siege.enemies:
			var offset: Vector2 = foe.at-center
			if outward.dot(offset)<-.65 and absf(axis.dot(offset))<.8: crossed=true
		if crossed: break
	check(crossed and shoulders.all(func(panel): return panel.hp>0),"no passage through one broken section")
	# Wait until the last orc has cleared the wider footprint before rebuilding.
	for i in 480:
		if mode.reason(g.build.snap("wall",center,TURNS)).is_empty(): break
		g.tick(STEP,Vector2.ZERO)
	var rebuilt := place(center)
	if rebuilt.is_empty(): return
	check(not clear_shot(center,.8) and siege.dismantle(rebuilt) and clear_shot(center,.8) and
		mode._wall_leg(center+outward,center-outward,.44),"manual dismantling left an obstacle")

func run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	g=fort.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	siege=g.siege
	mode=g.arcade_horde
	mode.auto_spawn=false
	g.arcade_horde.sections=36
	g.position_xz=Vector2(3,5)
	headings()
	wall=place(outward*7)
	if not wall.is_empty() and errors==0 and check(siege.begin(),"start"):
		center=Vector2(wall.x,wall.z)
		joints()
		sight()
		detour()
		breach()
	print("ANGLED OBSTACLES 37° native=",siege.horde_kernel!=null," errors=",errors)
	fort._leave_live()
	await process_frame
	quit(1 if errors else 0)
