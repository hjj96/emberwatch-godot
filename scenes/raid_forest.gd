extends Node3D
## Spruce groves and preflighted approaches. The trees use the
## same harvest/solid records as the existing frontier forest.
const SIDES := [Vector2.UP,Vector2.LEFT,Vector2.RIGHT,Vector2.DOWN]
const OFFSETS := [0.0,-.8,.4,-.4,.8]
var gates: Array[Dictionary]=[]
const WIND=preload("res://scenes/camp_life.gd")
const TREASURE=preload("res://scenes/guarded_treasure.gd")
const STEMS:="RaidForestSpruce"
const ROCKS:="RaidForestOutcrops"
const STUMPS:="RaidForestStumps"
const MAX_PER_GROVE:=21
const WIDTH:=.90 # room for the champion, not just for light orcs
const LOW_WATER:=.44
const MAX_POCKETS:=13
const TREE_REST:=120.0
const ORE_REST:=175.0
const BUILD_EDGE:=26.5
const FOREST_MIN:=14.85
# Overlapping lobes create crowns of different ages and irregular outer edges,
# not a belt of single silhouette trees around a square.
const WOODLANDS: Array = [
	[Vector2(-16,-13),Vector2(9.2,8.5),-.40,22],
	[Vector2(-24,-21),Vector2(11.9,10.2),.34,17],
	[Vector2(11,-19),Vector2(9.8,10.1),-.27,20],
	[Vector2(23,-22),Vector2(10.2,9.3),.40,13],
	[Vector2(-17,15),Vector2(12.1,8.8),.54,20],
	[Vector2(-24,24),Vector2(10.0,9.3),-.14,12],
	[Vector2(7,22),Vector2(10.5,8.6),-.55,17],
	[Vector2(18,26),Vector2(8.7,10.3),.37,13],
]
var game: Node3D
var groves: Array[Dictionary]=[]
var trees: Array[String]=[]
var clearing: Array[String]=[]
var growth_reserves: Array[Vector3]=[]
var treasure_reserves: Array[Vector3]=[]
var fall_mesh: Mesh
var fall_count:=0
var outcrops: Array[String]=[]
var renewable: Dictionary={}
var depleted_at: Dictionary={}
var next_refresh:=0.0

func setup(live: Node3D) -> void:
	game=live
	# These positions are read before treasure art is instantiated, from
	# the same authored source the encounter uses. Reserve only the real
	# chest entrance and sentry footing, not the whole attraction.
	for encounter: Array in TREASURE.SITES.get(game.map_id,[]):
		var chest:Vector2=encounter[2]
		treasure_reserves.append(Vector3(chest.x,chest.y,2.95))
		for post: Vector2 in encounter[4]:
			treasure_reserves.append(Vector3(post.x,post.y,1.52))
	var plan:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/live-build.json"))
	for entry: Array in plan.maps[game.map_id].finds:
		# The authored early caches include walking room for their optional
		# encounter; the forest never writes into those encounter footprints.
		growth_reserves.append(Vector3(entry[0],entry[1],7.35 if Vector2(entry[0],entry[1]).length_squared()<750 else 3.65))
	for row: Dictionary in plan.landmarks:
		growth_reserves.append(Vector3(row.x,row.z,float(row.radius)+2.0))
	for meta in ["chest","workbench"]:
		var at: Dictionary=game.data.meta[meta]
		growth_reserves.append(Vector3(at.x,at.z,4.35))
	for kind in ["ruin","tower"]:
		var row: Dictionary=plan[kind]
		growth_reserves.append(Vector3(row.x,row.z,float(row.get("radius",2.5))+1.8))
	for i in live.data.meta.portals.size():
		var p: Dictionary=live.data.meta.portals[i]
		var at:=Vector2(p.x,p.z)
		var outward:=at.normalized()
		var right:=Vector2(-outward.y,outward.x)
		var group={"center":at,"out":outward,"right":right,"pockets":_pockets(at,outward,right,i),"trees":[]}
		groves.append(group)
	_fill_groves()
	_fill_outcrops()
	_prepare_gates()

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
	var radius_squared:=point.distance_squared_to(center)
	if radius_squared<4.0*4.0: return true
	# All approach polylines, including width margins, are inside this
	# radius. Live blueprint previews needn't rescan distant portal paths.
	if radius_squared>17.0*17.0: return false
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

func _plant(id: String, at: Vector2, y: float, index: int, rng: RandomNumberGenerator, for_clearing := false) -> Transform3D:
	var scale:=rng.randf_range(.70,1.18) if for_clearing else rng.randf_range(.66,1.075)
	var turn:=rng.randf_range(-PI,PI)
	var spot:=Vector3(at.x,y,at.y)
	var tf:=Transform3D(Basis(Vector3.UP,turn).scaled(Vector3(scale,scale*rng.randf_range(.93,1.12),scale)),spot)
	var stump_size:=Vector3(scale,scale*(.29 if for_clearing else 1.0),scale)
	var root_transform:=Transform3D(Basis(Vector3.UP,turn).scaled(stump_size),spot+Vector3.UP*(.038 if for_clearing else .13))
	_register_resource(id,"tree",at,2,.36*scale,index,STEMS,_flat(root_transform))
	if for_clearing:
		renewable.erase(id)
		clearing.append(id)
		game.resources[id].clearing=true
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
		if maxf(absf(at.x),absf(at.y))<17.3 or _in_approach(at) or _treasure_reserved(at) or not _clear(at,reach): continue
		var y:float=game.ground(at)
		if game._surface(at,game.data.wet)>.065 or absf(float(game.ground(at+Vector2(.86,.42)))-y)>.57: continue
		var access:=0
		for side in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
			if _clear(at+side*2.15,.42): access+=1
		if access>=2: return at
	return Vector2.INF


func _treasure_reserved(at: Vector2) -> bool:
	for disk in treasure_reserves:
		if at.distance_squared_to(Vector2(disk.x,disk.y))<disk.z*disk.z: return true
	return false

func _edge_reserved(at: Vector2) -> bool:
	if _in_approach(at) or _treasure_reserved(at): return true
	for island in growth_reserves:
		if at.distance_squared_to(Vector2(island.x,island.y))<island.z*island.z: return true
	return false

func _woodline_score(at: Vector2, lobe: Array) -> float:
	var local:Vector2=(at-(lobe[0] as Vector2)).rotated(-float(lobe[2]))
	return (local/(lobe[1] as Vector2)).length_squared()

func extension_allowed(at: Vector2) -> bool:
	if at.length_squared()>BUILD_EDGE*BUILD_EDGE or _edge_reserved(at): return false
	# All inner lobes reach the original 14m courtyard. Don't open isolated
	# outposts further out or intrude on approaches/chests/caches.
	for index in [0,2,4,6]:
		if _woodline_score(at,WOODLANDS[index])<1.38: return true
	return false

func _fill_woodline(strikes: Array[Transform3D], wind_parts: Array, transforms: Array) -> void:
	for bank in WOODLANDS.size():
		var lobe:Array=WOODLANDS[bank]
		var rng:=RandomNumberGenerator.new()
		rng.seed=12131+bank*8137+int(game.data.meta.limit)*191
		var canopy:=0
		for i in 235:
			if canopy>=int(lobe[3]): break
			var spin:=rng.randf_range(-PI,PI)
			var radius:=sqrt(rng.randf())*(.94+.14*sin(spin*3.0+bank))
			var scatter:=Vector2.from_angle(spin)*(lobe[1] as Vector2)*radius
			var at:Vector2=lobe[0]+scatter.rotated(float(lobe[2]))
			# The inner lobes have denser shade just beyond camp. Keep the
			# outer lobes open enough near the edges to blend into the map.
			if bank%2==0 and canopy<ceili(float(lobe[3])*.72) and at.length_squared()>BUILD_EDGE*BUILD_EDGE: continue
			if at.length_squared()<FOREST_MIN*FOREST_MIN or _edge_reserved(at) or not _clear(at,1.39): continue
			if game._surface(at,game.data.wet)>.065: continue
			var y:float=game.ground(at)
			if absf(float(game.ground(at+Vector2(.86,.43)))-y)>.59: continue
			# Players can loop around groves, rather than catch
			# an unbroken wall of closely spaced colliders.
			var approaches:=0
			for turn in [Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT]:
				if _clear(at+turn*1.72,.60): approaches+=1
			if approaches<2: continue
			var index:=strikes.size()
			var id:="forest-clearing-%d-%02d"%[bank,canopy]
			# Inner pines stay felled. Patches well beyond the largest player
			# courtyard remain renewable, like the outer portal woods.
			var stay_clear:=at.length_squared()<=BUILD_EDGE*BUILD_EDGE
			_woodline_plant(id,at,y,index,rng,stay_clear,strikes,wind_parts,transforms)
			canopy+=1
	# Clumps of younger spruce fill the uneven inner shoulders. More
	# open spaces remain on approach axes and in front of camp services.
	var shoulders: Array[Vector2]=[Vector2(-12,-12),Vector2(11,-12),Vector2(-12,11),Vector2(15,9)]
	for section in shoulders.size():
		var rng:=RandomNumberGenerator.new()
		rng.seed=401053+section*5903+int(game.data.meta.limit)*67
		var spruces:=0
		for i in 145:
			if spruces>=7: break
			var angle:=rng.randf_range(-PI,PI)
			var radius:=sqrt(rng.randf())*6.4
			var at:=shoulders[section]+Vector2.from_angle(angle)*radius
			if at.length_squared()<FOREST_MIN*FOREST_MIN or not extension_allowed(at) or not _clear(at,1.16): continue
			if game._surface(at,game.data.wet)>.065: continue
			var y:float=game.ground(at)
			if absf(float(game.ground(at+Vector2(.86,.43)))-y)>.57: continue
			var id:="forest-shoulder-%d-%02d"%[section,spruces]
			_woodline_plant(id,at,y,strikes.size(),rng,true,strikes,wind_parts,transforms)
			spruces+=1

func _woodline_plant(id: String,at: Vector2,y: float,index: int,rng: RandomNumberGenerator,stays: bool,
		strikes: Array[Transform3D],wind_parts: Array,transforms: Array) -> void:
	var tf:=_plant(id,at,y,index,rng,stays)
	strikes.append(tf)
	wind_parts.append([index,at])
	transforms.append_array(_flat(tf))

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
			if not _clear(at,1.28) or game._surface(at,game.data.wet)>.065 or _reserved(at,group) or _treasure_reserved(at): continue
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
	_fill_woodline(strikes,wind_parts,transforms)
	if strikes.is_empty(): return
	fall_mesh=spruce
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
				if _clear(guess,1.7) and not _reserved(guess,group) and not _treasure_reserved(guess) and game._surface(guess,game.data.wet)<.065:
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

func fell_tree(id: String) -> void:
	if DisplayServer.get_name()=="headless" or fall_count>=5 or not is_instance_valid(fall_mesh): return
	var parts:Array=game.data.slots.get(id,{}).get("parts",[])
	if parts.is_empty() or parts[0][0]!=STEMS: return
	var node:=MeshInstance3D.new()
	node.mesh=fall_mesh
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	var rest:Transform3D=game._matrix(game.batch_matrices[STEMS],int(parts[0][1])*16)
	node.transform=rest
	var point:=Vector2(rest.origin.x,rest.origin.z)
	var away:Vector2=(point-game.position_xz).normalized()
	if away.is_zero_approx(): away=point.normalized()
	var axis:=Vector3(away.y,0,-away.x)
	fall_count+=1
	var fall:=create_tween()
	fall.tween_method(func(t:float): node.basis=rest.basis.rotated(axis,t),0.0,1.47,.54).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	fall.tween_property(node,"scale",Vector3.ZERO,.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	fall.tween_callback(func():
		fall_count-=1
		node.queue_free())

func depleted(id: String) -> void:
	var row:Dictionary=game.resources.get(id,{})
	if row.get("clearing",false):
		game.events.append({"kind":"forestCleared","id":id,"at":Vector2(row.x,row.z)})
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
		# Only connected players and actual buildings reserve space.
		if game.position_xz.distance_squared_to(at)<64.0 or (game.crew.local_player and game.crew.at.distance_squared_to(at)<64.0) or not _clear(at,.94) or _reserved_for_building(at): continue
		row.hp=row.maxHp
		game._restore_resource(id)
		depleted_at.erase(id)
		game.events.append({"kind":"forestRenew","id":id,"type":row.type,"at":at})
		budget-=1

# Gate IDs interleave N/W/E/S. The first four are centred on the
# respective sides. Search only inside the chosen fifth of the edge.
func _approach(gate: int) -> Dictionary:
	var axis:Vector2=SIDES[gate%4]
	var right:=Vector2(-axis.y,axis.x)
	var limit:=float(game.data.meta.limit)
	var lateral:float=OFFSETS[gate/4]*limit
	for inset in [2.6,4.2,5.8,7.4]:
		for shift in [0.0,1.4,-1.4,2.8,-2.8,4.2,-4.2,5.6,-5.6,7.0,-7.0]:
			var start:=axis*(limit-float(inset))+right*(lateral+float(shift))
			if not _clear(start,WIDTH): continue
			for turn in [0.0,.38,-.38,.73,-.73]:
				var direction:=(-start.normalized()).rotated(float(turn))
				var leave:=start+direction*5.2
				if not _link(start,leave,WIDTH): continue
				return {"start":start,"neck":leave,"leave":leave,"path":PackedVector2Array([leave])}
	return {}

func _prepare_gates() -> void:
	for gate in SIDES.size()*OFFSETS.size():
		var path:=_approach(gate)
		if path.is_empty():
			push_error("No clear perimeter gate %d on %s"%[gate,game.map_id])
		gates.append(path)

func departure(entry: Dictionary) -> Dictionary:
	var index:=int(entry.portal)
	var gate:=int(entry.get("gate",-1))
	if gate>=0 and gate<gates.size() and gate%SIDES.size()==index:
		# A blocked mouth may switch to another mouth on the same side.
		# Reserve the nearby grove pockets for entries without an edge gate.
		for mouth in OFFSETS.size():
			var alternative := index+SIDES.size()*posmod(gate/SIDES.size()+mouth,OFFSETS.size())
			var site := gates[alternative]
			if site.is_empty() or not _link(site.start,site.leave,WIDTH):
				site=_approach(alternative)
				if site.is_empty(): continue
				gates[alternative]=site
			return site.merged({"gate":alternative})
		return {}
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
