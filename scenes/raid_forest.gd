extends Node3D
## Normal-only spruce groves and preflighted approaches. The trees use the
## same harvest/solid records as the existing frontier forest.
const WIND=preload("res://scenes/camp_life.gd")
const STEMS:="RaidForestSpruce"
const ROCKS:="RaidForestOutcrops"
const STUMPS:="RaidForestStumps"
const MAX_PER_GROVE:=21
const WIDTH:=.90 # room for the champion, not just for light orcs
const LOW_WATER:=.44
const MAX_POCKETS:=13
const TREE_REST:=120.0
const ORE_REST:=175.0
var game: Node3D
var groves: Array[Dictionary]=[]
var trees: Array[String]=[]
var outcrops: Array[String]=[]
var renewable: Dictionary={}
var depleted_at: Dictionary={}
var next_refresh:=0.0

func setup(live: Node3D) -> void:
	game=live
	for i in live.data.meta.portals.size():
		var p: Dictionary=live.data.meta.portals[i]
		var at:=Vector2(p.x,p.z)
		var outward:=at.normalized()
		var right:=Vector2(-outward.y,outward.x)
		var group={"center":at,"out":outward,"right":right,"pockets":_pockets(at,outward,right,i),"trees":[]}
		groves.append(group)
	_fill_groves()
	_fill_outcrops()

func _clear(at: Vector2, width: float) -> bool:
	var edge:=float(game.data.meta.limit)-1.0-width
	return maxf(absf(at.x),absf(at.y))<edge and game._surface(at,game.data.wet)<LOW_WATER and not game._blocked(at,at,0.0,width,"",false)

func _link(from: Vector2, to: Vector2, width: float) -> bool:
	var steps:=maxi(1,ceili(from.distance_to(to)/.45))
	for i in range(steps+1):
		if not _clear(from.lerp(to,float(i)/steps),width): return false
	return true

func _pockets(center: Vector2, outward: Vector2, right: Vector2, index: int) -> Array[Dictionary]:
	var selected:Array[Dictionary]=[]
	var turn:=1.0 if index%2==0 else -1.0
	# Stagger ranks and leave both shoulders of the original portal intact.
	var lanes: Array[float]=[-3.1,2.4,-5.1,4.7,.0,1.05,-1.34,6.42,-6.72,-2.16,3.54,-4.04,5.62]
	for desired in lanes:
		for depth in [8.7,10.15,7.2,5.8,11.4,4.8]:
			var entry:=center+outward*float(depth)+right*(desired+.24*turn*sin(float(index)+desired))
			if selected.any(func(row): return (row.start as Vector2).distance_squared_to(entry)<1.02): continue
			if not _clear(entry,WIDTH): continue
			var preferred:=signf(desired) if absf(desired)>.20 else turn
			var chosen:Dictionary={}
			var preferred_lane:=clampf(2.40+absf(desired)*.65,2.6,6.5)
			for side in [preferred,-preferred]:
				for lane in [preferred_lane,preferred_lane+.81,preferred_lane-.69,3.15,4.36,5.58,2.30,6.67,1.05]:
					var neck:=center+outward*1.80+right*float(side)*float(lane)
					var leave:=center-outward*5.7+right*float(side)*(float(lane)+.42+.18*sin(desired))
					if not _link(entry,neck,WIDTH) or not _link(neck,leave,WIDTH): continue
					# Reject a beautiful opening that sends the rank right
					# into a dead-end after the first steps in the clearing.
					var after:=leave-outward*2.15+right*float(side)*.35
					if not _link(leave,after,WIDTH): continue
					chosen={"start":entry,"neck":neck,"leave":leave,"path":PackedVector2Array([neck,leave,after])}
					break
				if not chosen.is_empty(): break
			if not chosen.is_empty():
				selected.append(chosen)
				break
		if selected.size()>=MAX_POCKETS: break
	return selected

func _reserved(point: Vector2, group: Dictionary) -> bool:
	var center:Vector2=group.center
	if point.distance_squared_to(center)<4.0*4.0: return true
	for pocket in group.pockets:
		var from:Vector2=pocket.start
		for node in pocket.path:
			if point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point,from,node))<2.10*2.10: return true
			from=node
	return false

func _art_tree() -> Mesh:
	var sample: Node3D=game.meshes.get("tree-0")
	if not is_instance_valid(sample): return null
	for part in sample.find_children("*","MeshInstance3D",true,false):
		if is_instance_valid(part.mesh) and part.mesh.get_aabb().size.y>2.0 and part.mesh.get_surface_count()==1:
			return part.mesh
	return null

func _flat(tf: Transform3D) -> Array:
	var b:=tf.basis
	var p:=tf.origin
	return [b.x.x,b.x.y,b.x.z,0.0,b.y.x,b.y.y,b.y.z,0.0,b.z.x,b.z.y,b.z.z,0.0,p.x,p.y,p.z,1.0]

func _batch(mesh: Mesh, count: int, name: String, painted: bool) -> MultiMeshInstance3D:
	var resource:=MultiMesh.new()
	resource.transform_format=MultiMesh.TRANSFORM_3D
	resource.use_colors=painted
	resource.use_custom_data=painted
	resource.mesh=mesh
	resource.instance_count=count
	var node:=MultiMeshInstance3D.new()
	node.name=name
	node.multimesh=resource
	node.extra_cull_margin=.26
	add_child(node)
	game.batches[name]=node
	return node

func _register_resource(id: String, kind: String, at: Vector2, hp: int, radius: float, index: int, batch: String, stump: Array=[]) -> void:
	var record:Dictionary={"id":id,"type":kind,"x":at.x,"z":at.y,"hp":hp,"maxHp":hp,"campSupply":false}
	var solid:Array=[at.x,at.y,at.x,at.y,radius,100 if kind=="tree" else .93,id,kind]
	game.resources[id]=record
	game.data.resources.append(record)
	game.data.solids.append(solid)
	game._index_one_solid(solid)
	var slot: Dictionary={"parts":[[batch,index]]}
	if not stump.is_empty(): slot.stump=[STUMPS,index,stump]
	game.data.slots[id]=slot
	renewable[id]=TREE_REST if kind=="tree" else ORE_REST

func _plant(id: String, at: Vector2, y: float, index: int, rng: RandomNumberGenerator) -> Transform3D:
	var scale:=rng.randf_range(.66,1.075)
	var turn:=rng.randf_range(-PI,PI)
	var spot:=Vector3(at.x,y,at.y)
	var tf:=Transform3D(Basis(Vector3.UP,turn).scaled(Vector3(scale,scale*rng.randf_range(.93,1.12),scale)),spot)
	var root_transform:=Transform3D(Basis(Vector3.UP,turn).scaled(Vector3.ONE*scale),spot+Vector3.UP*.13)
	_register_resource(id,"tree",at,2,.36*scale,index,STEMS,_flat(root_transform))
	trees.append(id)
	return tf

func _in_approach(point: Vector2) -> bool:
	# Leave main approach axes open even where supply clusters flank the yard.
	for group in groves:
		var forward:Vector2=group.out
		if point.dot(forward)>0.0 and absf(point.dot(group.right))<5.7: return true
		if _reserved(point,group): return true
	return false

func _supply_spot(rng: RandomNumberGenerator, section: int, reach: float, tries: int) -> Vector2:
	# Diagonal pockets around the outside of the yard. Prefer reachable
	# slopes with more than one side open instead of rows lining the path.
	for i in tries:
		var angle:float=(float(section)+.5)*PI*.5+rng.randf_range(-.46,.46)
		var at:=Vector2.from_angle(angle)*rng.randf_range(20.8,30.9)
		if maxf(absf(at.x),absf(at.y))<17.3 or _in_approach(at) or not _clear(at,reach): continue
		var y:float=game.ground(at)
		if game._surface(at,game.data.wet)>.065 or absf(float(game.ground(at+Vector2(.86,.42)))-y)>.57: continue
		var access:=0
		for side in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
			if _clear(at+side*2.15,.42): access+=1
		if access>=2: return at
	return Vector2.INF


func _fill_groves() -> void:
	var spruce:=_art_tree()
	if not is_instance_valid(spruce): return
	var strikes:Array[Transform3D]=[]
	var wind_parts:Array=[]
	var transforms:= []
	for index in groves.size():
		var group:Dictionary=groves[index]
		var center:Vector2=group.center
		var outward:Vector2=group.out
		var right:Vector2=group.right
		var rng:=RandomNumberGenerator.new()
		rng.seed=15747+index*3527+int(game.data.meta.limit)*61
		# Two staggered banks of full spruce, not a row of identical props.
		for tries in range(180):
			if group.trees.size()>=MAX_PER_GROVE: break
			var side:=1.0 if tries%2==0 else -1.0
			var depth:=rng.randf_range(-6.25,12.85)
			var lateral:=rng.randf_range(3.75,11.55)+sin(depth*.43+index)*1.12
			var at:=center+outward*depth+right*lateral*side
			if not _clear(at,1.28) or game._surface(at,game.data.wet)>.065 or _reserved(at,group): continue
			if at.length_squared()<24.0*24.0: continue
			var y:float=game.ground(at)
			if absf(float(game.ground(at+Vector2(.75,.35)))-y)>.61: continue
			var i:=strikes.size()
			var id:="forest-gate-%d-%02d"%[index,group.trees.size()]
			var tf:=_plant(id,at,y,i,rng)
			strikes.append(tf)
			wind_parts.append([i,at])
			transforms.append_array(_flat(tf))
			group.trees.append(id)
	var rng:=RandomNumberGenerator.new()
	rng.seed=184159+int(game.data.meta.limit)
	for section in 4:
		for i in 3:
			var at:=_supply_spot(rng,section,1.36,44)
			if not at.is_finite(): continue
			var index:=strikes.size()
			var tf:=_plant("forest-supply-%d-%d"%[section,i],at,game.ground(at),index,rng)
			strikes.append(tf)
			wind_parts.append([index,at])
			transforms.append_array(_flat(tf))
	if strikes.is_empty(): return
	var forest:=_batch(spruce,strikes.size(),STEMS,true)
	var cylinder:=CylinderMesh.new()
	cylinder.radial_segments=7
	cylinder.rings=1
	cylinder.top_radius=.196
	cylinder.bottom_radius=.245
	cylinder.height=.30
	var bark:=StandardMaterial3D.new()
	bark.albedo_color=Color("#695039")
	bark.roughness=1.0
	cylinder.material=bark
	var stumps:=_batch(cylinder,strikes.size(),STUMPS,false)
	stumps.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in strikes.size():
		forest.multimesh.set_instance_transform(i,strikes[i])
		forest.multimesh.set_instance_color(i,Color.WHITE)
		stumps.multimesh.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))
	game.batch_matrices[STEMS]=transforms
	WIND.sway_batched(forest,wind_parts,game,{})

func _fill_outcrops() -> void:
	var source:Node3D=game.meshes.get("rock-1")
	if not is_instance_valid(source): return
	var original:MeshInstance3D=source.find_child("RockMesh*",true,false)
	if not is_instance_valid(original) or not is_instance_valid(original.mesh): return
	var authored:=source.global_transform.affine_inverse()*original.global_transform
	var poses:Array[Transform3D]=[]
	var matrices:= []
	var rng:=RandomNumberGenerator.new()
	rng.seed=284239+int(game.data.meta.limit)
	for index in 10:
		var at:=Vector2.INF
		if index<6:
			at=_supply_spot(rng,index%4,1.65,60)
		else:
			var group:Dictionary=groves[index-6]
			for i in 60:
				var side:=1.0 if i%2==0 else -1.0
				var across:Vector2=group.right
				var outward:Vector2=group.out
				var guess:Vector2=group.center+across*side*rng.randf_range(6.7,11.0)-outward*rng.randf_range(6.9,12.5)
				if _clear(guess,1.7) and not _reserved(guess,group) and game._surface(guess,game.data.wet)<.065:
					at=guess
					break
		if not at.is_finite(): continue
		var scale:=rng.randf_range(.82,1.07)
		var root:=Transform3D(Basis(Vector3.UP,rng.randf_range(-PI,PI)).scaled(Vector3(scale,scale*.86,scale)),Vector3(at.x,game.ground(at),at.y))
		var tf:=root*authored
		var id:="forest-outcrop-%02d"%index
		_register_resource(id,"rock",at,4,.72*scale,poses.size(),ROCKS)
		outcrops.append(id)
		poses.append(tf)
		matrices.append_array(_flat(tf))
	if poses.is_empty(): return
	var node:=_batch(original.mesh,poses.size(),ROCKS,false)
	for i in poses.size(): node.multimesh.set_instance_transform(i,poses[i])
	game.batch_matrices[ROCKS]=matrices

func depleted(id: String) -> void:
	if not renewable.has(id): return
	depleted_at[id]=float(game.now)+float(renewable[id])

func _reserved_for_building(at: Vector2) -> bool:
	# Blueprints and floor traps don't block walking, but they must block
	# new growth. The finished-parts query is local; drafts are capped at 24.
	for row in game.build.nearby(at)+game.build.blueprints.values():
		if row.get("hp",1)<=0:
			continue
		var shape:Array=game.build.shape(row)
		var a:=Vector2(shape[0],shape[1])
		var b:=Vector2(shape[2],shape[3])
		var closest:=a if a==b else Geometry2D.get_closest_point_to_segment(at,a,b)
		if closest.distance_to(at)<float(shape[4])+.93: return true
	return false

func renew() -> void:
	if depleted_at.is_empty() or game.now<next_refresh or game.siege.phase!="prep": return
	next_refresh=float(game.now)+1.2
	var budget:=4
	for id in depleted_at.keys():
		if budget<=0: break
		if game.now<float(depleted_at[id]): continue
		var row:Dictionary=game.resources[id]
		var at:=Vector2(row.x,row.z)
		# Don't regrow in front of a player, on an NPC, or through their
		# buildings. Deferred deposits keep their place; nothing respawns mid-wave.
		if game.position_xz.distance_squared_to(at)<64.0 or game.crew.at.distance_squared_to(at)<64.0 or not _clear(at,.94) or _reserved_for_building(at): continue
		row.hp=row.maxHp
		game._restore_resource(id)
		depleted_at.erase(id)
		game.events.append({"kind":"forestRenew","id":id,"type":row.type,"at":at})
		budget-=1

func departure(entry: Dictionary) -> Dictionary:
	var index:=int(entry.portal)
	if index<0 or index>=groves.size(): return {}
	var pockets:Array=groves[index].pockets
	var slot:=int(entry.raid_slot)
	var packet:=int(entry.raid_pack)
	# Each member has a distinct pocket within a packet. Alternate the lead
	# on repeat assaults; check legal start in case a player built in the woods.
	for j in pockets.size():
		var row: Dictionary=pockets[posmod(slot+packet*3+j,pockets.size())]
		if _clear(row.start,WIDTH): return row
	return {}
