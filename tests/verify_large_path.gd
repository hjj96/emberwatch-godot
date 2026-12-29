extends SceneTree
# Replay the Frontier warlord's historical tree contact at normal physics steps.
const AT := Vector2(-28.14767,-31.47704)
const GOAL := Vector2(-2.852244,-1.410958)
const TREE := "forest-clearing-1-03"
var errors := 0
var g: Node3D
var siege: Node3D

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		errors+=1
		push_error(message)

func obstacle(foe: Dictionary, row: Dictionary) -> void:
	var center := Vector2(row.x,row.z)
	var at := Vector2.INF
	for shape: Array in g.buckets.get(Vector2i((center/5.0).floor()),[]):
		if shape[6]!=row.id: continue
		for i in 16:
			var candidate := center+Vector2.RIGHT.rotated(TAU*i/16.0)*(float(shape[4])+float(foe.stats.radius)+.003)
			var rear:=candidate+center.direction_to(candidate)*.12
			if not g._blocked(candidate,rear,0.0,foe.stats.radius,"",false) and not g._blocked(candidate,candidate,0.0,foe.stats.radius,"",false):
				at=candidate
				break
		break
	check(at.is_finite(),"missing contact for "+row.id)
	if not at.is_finite(): return
	foe.at=at
	foe.next=siege.elapsed
	var axis := at.direction_to(center)
	var hp := int(row.hp)
	foe.stuck=1.99
	check(not siege._clear_blocker(foe,axis),"premature attack")
	foe.stuck=2.1
	check(not siege._clear_blocker(foe,-axis) and row.hp==hp,"attacked behind actor")
	for i in hp:
		check(siege._clear_blocker(foe,axis) and row.hp==hp-i,"premature damage on "+row.id)
		check(foe.has("wall_order"),"no wind-up on "+row.id)
		if not foe.has("wall_order"): return
		siege.elapsed=foe.wall_order.contact
		siege._wall_resolve(foe)
		check(row.hp==hp-i-1,"expected one contact on "+row.id)
		check(not siege._clear_blocker(foe,axis),"ignored attack cooldown")
		siege.elapsed=foe.next+.001
	check(foe.at==at and foe.stuck==0.0 and foe.route.is_empty(),"no route refresh")
	check(not siege._static_at(center,.01),"obstacle still solid")

func run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	g=fort.session
	g.set_physics_process(false)
	g.position_xz=Vector2(12,12)
	siege=g.siege
	siege.begin()
	g.engineering.spawn_switch.button_pressed=false
	siege._spawn({"portal":0,"gate":4,"type":"champion","warlord":true,"hp":1800,
		"raid_pack":6000,"raid_slot":0,"raid_lane":0.0,"raid_hook":0.0,"raid_depth":0.0,"raid_pace":1.0})
	var foe: Dictionary=siege.enemies.back()
	foe.at=AT
	foe.goal=GOAL
	foe.erase("forest_edge")
	foe.march_axis=AT.direction_to(GOAL)
	foe.route=PackedVector2Array()
	var ordinary: PackedVector2Array=siege._route(AT,GOAL)
	var wide: PackedVector2Array=siege._march_route(foe)
	check(not wide.is_empty() and not siege._static_at(wide[0],foe.stats.radius),"warlord waypoint not clear")
	check(siege._route(AT,GOAL)==ordinary,"shared navigation changed")
	var tree: Dictionary=g.resources[TREE]
	var hp := int(tree.hp)
	var max_step := 0.0
	for frame in 60*95:
		var before: Vector2=foe.at
		g.tick(1.0/60,Vector2.ZERO)
		max_step=maxf(max_step,before.distance_to(foe.at))
		if foe.at.length()<7.0: break
	check(foe.at.length()<7.0,"stuck near "+str(foe.at))
	check(max_step<.08,"warlord jumped")
	check(tree.hp==hp,"destroyed a tree despite clear detour")
	print("FRONTIER APPROACH seconds=",snappedf(siege.elapsed,.01)," max_step=",max_step," hp=",tree.hp)
	obstacle(foe,tree)
	obstacle(foe,g.resources[g.raid_forest.groves.front().trees.front()])
	fort._leave_live()
	await process_frame
	print("LARGE PATH clearance, shared grid, detour, clearing and grove contacts, errors=",errors)
	quit(1 if errors else 0)
