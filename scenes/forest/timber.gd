extends RefCounted
## Transient forest art. Never move a resource, change its slots or use the
## simulation RNG. Every piece of a tree pivots around the same saw cut.
const Trees = preload("res://scenes/forest/trees.gd")
const LANDING = .62
const LIFETIME = 1.12
const LIMIT = 5
var falling:Dictionary={}
var stump_ink:ShaderMaterial
var leaves:=preload("res://scenes/forest/leaf_fall.gd").new()
var _forest:Node3D
var _game:Node3D
var _stumps:Dictionary={}
var _next_hit:=0

func setup(parent:Node3D,game:Node3D) -> void:
	_forest=parent
	_game=game
	stump_ink=Trees.material({},Trees.Piece.STUMP)
	# Reuse every authored stump transform, including the low, passable
	# cuts inside the clearings. Individual trees do not have stump slots.
	var known:Dictionary={}
	for id in game.data.slots:
		var slot:Dictionary=game.data.slots[id]
		if not slot.has("stump") or game.resources[id].type!="tree": continue
		var key:String=slot.stump[0]
		if known.has(key):continue
		known[key]=true
		var batch:MultiMeshInstance3D=game.batches[key]
		if key!=_forest.STUMPS: batch.multimesh.mesh=Trees.stump()
		batch.material_override=stump_ink
	if DisplayServer.get_name()!="headless": leaves.setup(parent,game)

func _away(at:Vector2) -> Vector2:
	var from:Vector2=_game.position_xz
	if _game.crew.local_player and at.distance_squared_to(_game.crew.at)<at.distance_squared_to(from):
		from=_game.crew.at
	return from.direction_to(at) if not from.is_equal_approx(at) else Vector2.RIGHT

func strike(id:String) -> void:
	var r:Dictionary=_game.resources[id]
	var at:=Vector2(r.x,r.z)
	var hit:=Vector4(at.x,at.y,_game.now,_away(at).angle())
	var name:=&"cut_a" if _next_hit==0 else &"cut_b"
	_next_hit=1-_next_hit
	for mat:ShaderMaterial in _game.arcade_horde.lighting.landscape.trees:
		mat.set_shader_parameter(name,hit)
	leaves.scatter(id,at,float(r.hit_height)*.55,false)

# The 60 standalone trees share two small, lazily allocated stump batches.
# Keep the visible prefix packed, even if an old stump is restored out of order.
func _standing_stump(id:String,show:bool) -> void:
	var silver:=Trees.BIRCHES.has(id)
	if not _stumps.has(silver):
		if not show:return
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=Trees.stump(Vector3(.29,.284,.29),silver)
		mm.instance_count=_game.meshes.size()
		mm.visible_instance_count=0
		var node:=MultiMeshInstance3D.new()
		node.name="BirchStumps" if silver else "PineStumps"
		node.multimesh=mm
		node.material_override=stump_ink
		_forest.add_child(node)
		_stumps[silver]={"mesh":mm,"positions":{}}
	var cuts:Dictionary=_stumps[silver].positions
	if show:
		var frame:Transform3D=_game.meshes[id].global_transform
		cuts[id]=_forest.global_transform.affine_inverse()*frame.translated_local(Vector3.UP*.116)
	elif not cuts.erase(id):return
	var batch:MultiMesh=_stumps[silver].mesh
	var i:=0
	for tf:Transform3D in cuts.values():
		batch.set_instance_transform(i,tf)
		i+=1
	batch.visible_instance_count=i

# Preserve the resting XZ for the pigments. Y is the height of the cut
# measured above this part's own origin. All roots stay below that plane.
func _copy(pivot:Node3D,mesh:Mesh,ink:Material,pose:Transform3D) -> void:
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_colors=true
	batch.use_custom_data=true
	batch.mesh=mesh
	batch.instance_count=1
	batch.set_instance_transform(0,Transform3D.IDENTITY)
	batch.set_instance_color(0,Color.WHITE)
	var height:=pivot.global_position.y-pose.origin.y
	batch.set_instance_custom_data(0,Color(pose.origin.x,height,pose.origin.z,2.))
	var piece:=MultiMeshInstance3D.new()
	piece.multimesh=batch
	piece.material_override=ink
	piece.extra_cull_margin=.75
	pivot.add_child(piece)
	piece.global_transform=pose

func _direction(at:Vector2,id:String,length:float) -> Vector2:
	var straight:=_away(at)
	var best:=straight
	var score:=-INF
	# Try the shortest turn first. Probe both the trunk and the wider
	# crown, avoiding stone, the hearth, buildings and the next tree.
	for turn:float in [0.,.31,-.31,.62,-.62,.93,-.93,1.24,-1.24]:
		var side:=straight.rotated(turn)
		var clearance:=1.
		for i in range(2,11):
			var t:=float(i)*.1
			var p:=at+side*length*t
			var radius:=.24+.62*smoothstep(.22,.62,t)
			if _game._blocked(p,p,0.,radius,id,false):
				clearance=t-.1
				break
		if clearance==1.:return side
		var value:=clearance-absf(turn)*.12
		if value>score:
			score=value
			best=side
	return best

func _cut(id:String,holder:Node3D) -> Vector2:
	# Top and radius of the remaining stump in world units.
	if holder:
		var size:=holder.global_basis.get_scale()
		return Vector2(holder.global_position.y+size.y*.258,size.x*.255)
	var bit:Array=_game.data.slots[id].stump
	var node:MultiMeshInstance3D=_game.batches[bit[0]]
	var tf:Transform3D=node.global_transform*_game._matrix(bit[2],0)
	var box:=node.multimesh.mesh.get_aabb()
	return Vector2((tf*box).end.y,tf.basis.x.length()*box.size.x*.35)

func fell(id:String,animate:=true) -> void:
	if DisplayServer.get_name()=="headless" or falling.has(id):return
	if Trees.BIRCHES.has(id):leaves.canopy(id,false)
	if not animate:return
	var holder:Node3D=_game.meshes.get(id)
	if holder:_standing_stump(id,true)
	if falling.size()>=LIMIT:return
	var row:Dictionary=_game.resources[id]
	var at:=Vector2(row.x,row.z)
	var dir:=_direction(at,id,row.hit_height)
	var cut:=_cut(id,holder)
	var foot:=cut.x
	var pivot:=Node3D.new()
	pivot.name="Timber_"+id
	_forest.add_child(pivot)
	pivot.global_position=Vector3(at.x,foot,at.y)
	if holder:
		for part:MeshInstance3D in holder.find_children("*","MeshInstance3D",true,false):
			if part.has_meta("spruce_wind"):
				_copy(pivot,part.mesh,part.material_override,part.global_transform)
	for part in _game.data.slots.get(id,{}).get("parts",[]):
		var source:MultiMeshInstance3D=_game.batches[part[0]]
		var rest:Transform3D=_game._matrix(_game.batch_matrices[part[0]],int(part[1])*16)
		_copy(pivot,source.multimesh.mesh,source.material_override,source.global_transform*rest)
	var end:=Transform3D(Basis.from_scale(Vector3.ONE*cut.y),pivot.global_position+Vector3.UP*.004)
	_copy(pivot,Trees.cut_end(),stump_ink,end)
	var span:float=maxf(row.hit_height*.72,1.)
	var contact:=at+dir*span
	var slope:=atan2(_game.ground(contact)+.54-foot,span)
	falling[id]={"pivot":pivot,"start":float(_game.now),"axis":Vector3(dir.y,0.,-dir.x),
			"base":foot,"contact":contact,"tilt":clampf(PI*.5-slope,1.04,1.77),"landed":false}
	leaves.scatter(id,at,span*.68,false)

func advance(now:float) -> void:
	for id in falling.keys():
		var entry:Dictionary=falling[id]
		var t:float=maxf(0.,now-entry.start)
		if t>=LIFETIME:
			_finish(id)
			continue
		var pivot:Node3D=entry.pivot
		var u:=minf(1.,t/LANDING)
		var angle:float=entry.tilt*(.075*u+.925*u*u*u)
		if t>=LANDING:
			if not entry.landed:
				entry.landed=true
				leaves.scatter(id,entry.contact,.72,true)
			var bounce:=t-LANDING
			angle-=absf(sin(bounce*18.))*.107*exp(-8.*bounce)
		pivot.basis=Basis(entry.axis,angle)
		var fade:=smoothstep(.795,LIFETIME,t)
		if fade<=0.:continue
		pivot.global_position.y=entry.base-.61*fade
		for piece:MultiMeshInstance3D in pivot.get_children():
			var data:=piece.multimesh.get_instance_custom_data(0)
			data.a=2.+fade
			piece.multimesh.set_instance_custom_data(0,data)

func _finish(id:String) -> void:
	var pivot:Node3D=falling[id].pivot
	pivot.hide()
	pivot.queue_free()
	falling.erase(id)

func restore(id:String) -> void:
	if falling.has(id):_finish(id)
	if _game.meshes.has(id):_standing_stump(id,false)
	if Trees.BIRCHES.has(id):leaves.canopy(id,true)
