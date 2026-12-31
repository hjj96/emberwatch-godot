extends SceneTree
## Main mode on Frontier. Stable evidence for warning accuracy and two-bolt discipline.
const AIM = preload("res://tests/aim_fixture.gd")
const SIGNS = preload("res://scenes/arcade_approaches.gd")
var failures: PackedStringArray=[]
func _initialize() -> void: _run.call_deferred()
func check(ok: bool, what: String) -> void:
	if not ok:
		failures.append(what)
		push_error(what)

func targets(g: Node3D, first: Dictionary, second: Dictionary) -> Array:
	var a:=Vector2(first.x,first.z)
	var b:=Vector2(second.x,second.z)
	var near: Array[Vector2]=[]
	var center:=a.lerp(b,.5)
	for arm in 24:
		var angle:=Vector2.RIGHT.rotated(TAU*arm/24.0)
		var short:=center+angle*3.0
		var far:=center+angle*5.8
		var valid:=true
		for p in [short,far]:
			if g._blocked(p,p,0,.4):
				valid=false
				break
			for r in [first,second]:
				if not g.siege._can_shoot(r,Vector2(r.x,r.z),{"at":p,"lift":0.0}): valid=false
		if valid and a.distance_to(short)<a.distance_to(far) and b.distance_to(short)<b.distance_to(far):
			return [short,far]
	return []

func test(fort: Node3D, map_id: String) -> void:
	var start:=failures.size()
	fort.menu.mode_buttons["arcade_horde"].pressed.emit()
	var g: Node3D=fort.session
	g.updating=false
	g.engineering.spawn_switch.button_pressed=true
	var h: Node=g.arcade_horde
	var b: Node3D=g.siege
	var sign_node: Control=h.approaches
	var middle:=Vector2(640,360)
	var limit:=Vector2(990,218)
	for rim: Vector2 in [Vector2(1240,140),Vector2(1050,115),Vector2(1240,500)]:
		var point:=SIGNS.clear_dial(rim,middle,limit)
		check(point.x<=limit.x+.001 or point.y>=limit.y-.001,"front clear of minimap alert")
		check(middle.direction_to(rim).is_equal_approx(middle.direction_to(point)),"portal bearing preserved")
	check(is_instance_valid(sign_node) and sign_node.mouse_filter==Control.MOUSE_FILTER_IGNORE,map_id+" interactive HUD path")
	check(b.opening.queue.size()==40,map_id+" prep plan matches Arcade")
	check(g.raid_forest.gates.size()==20,map_id+" five gates per side")
	var edge: float=g.data.meta.limit-7.5
	for gate in g.raid_forest.gates.size():
		var site: Dictionary=g.raid_forest.gates[gate]
		var side: Vector2=g.raid_forest.SIDES[gate%4]
		var mouth: Vector2=site.get("start",Vector2.ZERO)
		check(mouth.dot(side)>=edge and g.raid_forest._link(mouth,site.get("leave",mouth),.88),
			map_id+" gate %d near its boundary, with a dry departure" % gate)
	# Enter the forecast horizon without dispatching the first pack.
	g.now=h.due-.8
	var signs: Array=SIGNS.forecast(h)
	var first: Dictionary=b.opening.queue[0]
	check(signs.size()==2 and int(signs[0].gate)==int(first.gate) and signs[0].eta>.8 and signs[0].at==g.raid_forest.gates[first.gate].start,map_id+" early cues must use real forest gate & ETA")
	for cue in signs:
		check(cue.side in b.opening.routes, map_id+" warning on inactive side")
	sign_node.sample()
	check(sign_node.cues==signs,map_id+" actual HUD sample")
	b.wave=8
	b.begin()
	var fronts: Array=SIGNS.forecast(h)
	check(fronts.size()==4,map_id+" late opening shows all four current fronts")
	var sides:={}
	for f: Dictionary in fronts:
		sides[f.side]=true
		check(f.at==g.raid_forest.gates[f.gate].start,map_id+" mark placed on wrong gate")
	check(sides.size()==4,map_id+" duplicate side")
	b.departure_delay=10.0
	check(SIGNS.forecast(h).is_empty(),map_id+" deferred spawns must not show warnings too early")
	b.departure_delay=0.0
	var allowed: int=b.opening.cap
	b.opening.cap=0
	check(SIGNS.forecast(h).is_empty(),map_id+" stalled cap must not promise incoming enemies")
	b.opening.cap=allowed
	# Use the same card deployment path as the quick slots.
	g.battle_forge.grant_base("turret",2)
	var rigs: Array[Dictionary]=[]
	var locations: Array=[]
	for p0 in [Vector2(4,4),Vector2(-4,4),Vector2(4,-4),Vector2(-4,-4)]:
		var id: String=g.battle_forge.place_base("turret",p0)
		if id!="":
			rigs.append(g.build.records[id])
			break
	if not rigs.is_empty():
		for p1 in [Vector2(6,4),Vector2(4,6),Vector2(6,2),Vector2(2,4),Vector2(4,2),Vector2(8,4)]:
			var id: String=g.battle_forge.place_base("turret",p1)
			if id!="":
				rigs.append(g.build.records[id])
				break
	if rigs.size()==2: locations=targets(g,rigs[0],rigs[1])
	check(locations.size()==2,map_id+" fixture: two sighted ballistas and two clear targets")
	if locations.size()==2:
		var foes: Array[Dictionary]=[]
		var lethal: int = g.build.upgrades.profile("turret").damage
		for p in locations:
			b._spawn({"portal":0,"type":"orc","x":p.x,"z":p.y,"hp":lethal})
			b.spawn_index+=1
			foes.append(b.enemies.back())
		for rig in rigs: check(b._target(rig).get("id","")==foes[0].id,map_id+" same initially preferred grunt")
		# Both releases must fit in one tick so reservations can be checked before either impact.
		for i in rigs.size(): check(AIM.face(rigs[i],foes[i]),map_id+" aim for simultaneous split")
		b._turrets(.016)
		var shots: Array=b.arcade_volley.bolts
		check(shots.size()==2 and shots[0].foe.id!=shots[1].foe.id,map_id+" simultaneous lethal bolts should split")
		check(foes[0].hp==lethal and foes[1].hp==lethal,map_id+" premature damage")
		for i in 45: b.arcade_volley.tick(.016)
		check(foes[0].hp==0 and foes[1].hp==0 and b.arcade_volley.promised.is_empty(),map_id+" both contacts settle and release reservations")
		b._spawn({"portal":0,"type":"champion","x":locations[0].x,"z":locations[0].y,"hp":100})
		b.spawn_index+=1
		var champ: Dictionary=b.enemies.back()
		for rig in rigs:
			rig.last_shot=-10.0
			check(AIM.face(rig,champ),map_id+" aim for simultaneous focus")
		b._turrets(.016)
		check(shots.size()==2 and shots[0].foe.id==champ.id and shots[1].foe.id==champ.id,map_id+" stronger targets can attract multiple bolts")
		b.arcade_volley.reset()
		check(shots.is_empty() and b.arcade_volley.promised.is_empty() and not b.arcade_volley.covered(champ),map_id+" no stale promise after reset")
	b.phase="lose"
	check(SIGNS.forecast(h).is_empty(),map_id+" lingering warnings after defeat")
	print("ARCADE FRONTS ",map_id," prep_fronts=",signs.size()," late_fronts=",fronts.size()," coordinated_rigs=",rigs.size()," ok=",start==failures.size())

func _run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for map_id: String in [preload("res://scenes/main_mode.gd").MAP_ID]:
		test(fort,map_id)
		fort._leave_live()
		await process_frame
	quit(0 if failures.is_empty() else 1)
