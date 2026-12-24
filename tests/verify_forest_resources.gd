extends SceneTree
# Playable harvest and construction, using the ordinary battle entry point.
const FORT=preload("res://scenes/fort.tscn")
const BASELINE:Dictionary={"compact":{"tree":[64,44],"rock":[35,24]},"frontier":{"tree":[523,48],"rock":[44,23]}}
var failures: Array[String]=[]

func _initialize()->void:
	_run.call_deferred()

func _expect(condition: bool, message: String)->void:
	if not condition: failures.append(message)

func _run()->void:
	var menu: Node3D=FORT.instantiate()
	root.add_child(menu)
	await process_frame
	for map in BASELINE:
		menu._open_live(map,"normal",true)
		var g:Node3D=menu.session
		g.updating=false
		_check(g,map)
		await process_frame
	for failure in failures: push_error(failure)
	quit(0 if failures.is_empty() else 1)

func _check(g: Node3D, map: String)->void:
	var forest:Node3D=g.raid_forest
	var counted:Dictionary={"tree":[0,0],"rock":[0,0]}
	var near:Dictionary={"tree":[],"rock":[]}
	var sections:={0:false,1:false,2:false,3:false}
	for row in g.resources.values():
		if not counted.has(row.type): continue
		var at:=Vector2(row.x,row.z)
		var inside:=at.length_squared()<=31.0*31.0
		counted[row.type][0]+=1
		if inside: counted[row.type][1]+=1
		if not forest.renewable.has(row.id): continue
		_expect(maxf(absf(at.x),absf(at.y))>=17.3,map+" revised resource occupies central construction area")
		for group in forest.groves: _expect(not forest._reserved(at,group),map+" revised resource blocks a forest route")
		if inside:
			near[row.type].append(row)
			sections[int(at.x>0.0)+2*int(at.y>0.0)]=true
	_expect(sections.values().all(func(b):return b),map+" missing accessible supply quadrant")
	_expect(counted.tree[0]>=BASELINE[map].tree[0]+90 and counted.tree[1]>=BASELINE[map].tree[1]+12,map+" low spruce count")
	_expect(counted.rock[0]>=BASELINE[map].rock[0]+10 and counted.rock[1]>=BASELINE[map].rock[1]+6,map+" low quarry count")
	_expect(near.rock.all(func(row): return not g.field_stones.sources.any(func(field):return field.id==row.id)),map+" mining confused with hand-thrown stones")
	print("SUPPLY ",map," baseline=",BASELINE[map]," now=",counted," timber=",forest.trees.size()," outcrops=",forest.outcrops.size())
	if near.tree.is_empty() or near.rock.is_empty():
		failures.append(map+" missing harvest targets")
		return
	var before_stock:Dictionary=g.stock.duplicate()
	g.bag.wood=0
	g.bag.stone=0
	var tree:Dictionary=_pick_nearest_clear(g,near.tree,map)
	var ore:Dictionary=_pick_nearest_clear(g,near.rock,map)
	if tree.is_empty() or ore.is_empty(): return
	var mined := _harvest(g,ore,map)
	var felled := _harvest(g,tree,map)
	var tree_at:=Vector2(tree.x,tree.z)
	var ore_at:=Vector2(ore.x,ore.z)
	_expect(mined and felled and g.bag.wood==4 and g.bag.stone==4,map+" actual swings did not deliver 4 timber and 4 stone to bag")
	_expect(g.stock.wood==before_stock.wood and g.stock.stone==before_stock.stone,map+" forest harvest bypassed bag and chest")
	var chest:Dictionary=g.data.meta.chest
	g.position_xz=Vector2(chest.x,chest.z)
	_expect(g.deposit() and g.stock.wood==before_stock.wood+4 and g.stock.stone==before_stock.stone+4,map+" harvested supplies unavailable to chest")
	var workbench:Dictionary=g.data.meta.workbench
	g.position_xz=Vector2(workbench.x,workbench.z)
	var bill:Dictionary=g.build.price("fence")
	var stored:int=g.stock.wood
	_expect(g.build.craft("fence") and g.stock.wood==stored-int(bill.wood),map+" chest wood not accepted at workbench")
	_expect(forest.depleted_at.size()==2,map+" harvested sites not tracked for renewal")
	g.now+=121.0
	g.position_xz=tree_at
	forest.renew()
	_expect(tree.hp==0 and ore.hp==0,map+" attempted renewal while player nearby or too soon for stone")
	# Place real transparent draft after felling. Test both recovery guards
	# without affecting the wall/navigation experiments in the other suite.
	var plan:String=""
	for bd in [Vector2.ZERO,Vector2(.6,0.0),Vector2(-.6,0.0),Vector2(0.0,.6),Vector2(0.0,-.6)]:
		for turns in [0,1]:
			var snap:Dictionary=g.build.snap("fence",tree_at+bd,turns)
			var sh:Array=g.build.shape(snap)
			var a:=Vector2(sh[0],sh[1])
			var b:=Vector2(sh[2],sh[3])
			if tree_at.distance_to(Geometry2D.get_closest_point_to_segment(tree_at,a,b))>=float(sh[4])+.93: continue
			plan=g.build.stake_blueprint("fence",tree_at+bd,turns)
			if not plan.is_empty(): break
		if not plan.is_empty(): break
	_expect(not plan.is_empty(),map+" could not create protected forest blueprint fixture")
	g.position_xz=Vector2(chest.x,chest.z)
	g.crew.at=ore_at # An unused seat cannot prevent a resource from regrowing.
	g.now+=58.0
	g.siege.phase="wave"
	forest.renew()
	_expect(tree.hp==0 and ore.hp==0,map+" restored resource during active wave")
	g.siege.phase="prep"
	forest.renew()
	_expect(ore.hp==ore.maxHp and g._blocked(ore_at,ore_at,0.0,.05,"",false),map+" mined resource/collision not restored")
	if not plan.is_empty():
		_expect(tree.hp==0,map+" tree grew through blueprint")
		_expect(g.build.cancel_near_blueprint(tree_at),map+" could not cancel the protected blueprint")
	g.now+=1.3
	forest.renew()
	_expect(tree.hp==tree.maxHp and g._blocked(tree_at,tree_at,0.0,.05,"",false),map+" tree/collision not restored after construction cancelled")
	_expect(forest.depleted_at.is_empty(),map+" renewal did not retire pending sites")
	print("HARVEST ",map," bag wood+4 stone+4, deposit then craft; renewal=",
		g.events.filter(func(e):return e.kind=="forestRenew").size()," plan-protected=",not plan.is_empty())

func _pick_nearest_clear(g:Node3D,rows:Array,map:String)->Dictionary:
	for row in rows:
		var at:=Vector2(row.x,row.z)
		for index in 8:
			var start:=at+Vector2.from_angle(float(index)*TAU/8.0)*2.09
			g.position_xz=start
			if not g._blocked(start,start,0.0,.42,"",false) and g._line_clear(at,row.id):
				return row
	failures.append(map+" none of the near supplies approachable by hand")
	return {}

func _harvest(g: Node3D,row:Dictionary,map:String)->bool:
	var item:Dictionary=_pick_nearest_clear(g,[row],map)
	if item.is_empty(): return false
	var at:=Vector2(row.x,row.z)
	if not g._blocked(at,at,0.0,.05,"",false): return false
	for hit in range(int(row.maxHp)):
		if not g.attack(row.id): return false
		for i in 20: g.tick(.025,Vector2.ZERO)
	return row.hp==0 and not g._blocked(at,at,0.0,.05,"",false)
