extends RefCounted
## Only the meshes on the existing gather nodes and MultiMeshes change.
## Keep all transforms, indices, and the original top plane used by Scenery.
const Fir = preload("res://scenes/forest/conifer.gd")
const Birch = preload("res://scenes/forest/birch.gd")
const Pine = preload("res://scenes/forest/pine.gd")
const Ridge = preload("res://scenes/forest/woodline.gd")
const Cells = preload("res://scenes/forest/forest_cells.gd")
const WIND = preload("res://scenes/spruce_wind.gdshader")
enum Piece { TREE, BOLE, CROWN, OUTER_BOLE, OUTER_CROWN, GROVE, STUMP, BIRCH, PINE }
# Pale stems mark openings beside the four paths. Reuse the same three
# branch structures on compatible sites, independent of order or locale.
const BIRCHES := {
	"tree-1":0, "tree-8":1, "tree-10":2, "tree-14":2, "tree-16":0,
	"tree-24":1, "tree-35":0, "tree-39":2, "tree-43":1,
	"fort-edge-tree-143":2, "fort-edge-tree-146":0,
}
const PINES := ["tree-2","tree-5","tree-17","tree-19","tree-25","tree-40",
		"fort-edge-tree-130","fort-edge-tree-135","fort-edge-tree-142"]
static var _meshes:Dictionary={}

static func _stand(bounds:Vector2,key:int) -> ArrayMesh:
	var top:=bounds.y
	var pattern:=Fir.Form.SPRUCE
	var radius:=1.225
	if top<3.8:
		pattern=Fir.Form.SAPLING
		radius=.851
	elif top<4.7:
		pattern=Fir.Form.CROOKED
		radius=1.42
	elif top>5.85:
		pattern=Fir.Form.FIR
		radius=1.19
	var fir:=Fir.new()
	fir.soil=bounds.x
	fir.configure(top,radius,pattern,key)
	fir.trunk(.211)
	fir.crown_mesh()
	return fir.finish()

static func _build(piece:Piece,bounds:Vector2,key:int) -> ArrayMesh:
	var top:=bounds.y
	match piece:
		Piece.TREE, Piece.GROVE: return _stand(bounds,key)
		Piece.BIRCH: return Birch.new().build(bounds,key)
		Piece.PINE: return Pine.new().build(bounds,key)
		Piece.OUTER_CROWN: return Ridge.new().branch_tier(bounds)
		Piece.OUTER_BOLE: return Ridge.new().log_mesh(top,false)
	var fir:=Fir.new()
	if piece==Piece.BOLE:
		fir.configure(top/.969,1.08,Fir.Form.SPRUCE,0)
		fir.curve=Vector3.ZERO
		fir.trunk(.219)
	else:
		var tall:=key==1
		var length:=6.5 if tall else 5.7
		var r:float=[.925,.738,.835][key]
		fir.configure(length,1.39,Fir.Form.FIR if tall else Fir.Form.SPRUCE,key)
		fir.curve*=.45
		fir.shape=Vector3(r/1.39,top/length,r/1.39)
		fir.trunk(.217,false,true)
		fir.crown_mesh()
		fir.fit_height(bounds.x,top)
	return fir.finish()

static func mesh(piece:Piece,box:AABB,key:=0) -> ArrayMesh:
	var bounds:=Vector2(box.position.y,box.end.y)
	var id:=[piece,bounds,key]
	if not _meshes.has(id):_meshes[id]=_build(piece,bounds,key)
	return _meshes[id]

static func stump(size:Vector3=Vector3.ONE,silver:=false) -> ArrayMesh:
	var key:=[Piece.STUMP,size,silver]
	if not _meshes.has(key):
		var ridge:=Ridge.new()
		ridge.shape=size
		_meshes[key]=ridge.log_mesh(.5,true,silver)
	return _meshes[key]

static func cut_end() -> ArrayMesh:
	if not _meshes.has(&"sawcut"):
		var end:=Ridge.new()
		end.cut(Vector3.ZERO,Vector3.DOWN,1.,Vector3.RIGHT,10,.041)
		_meshes[&"sawcut"]=end.finish()
	return _meshes[&"sawcut"]

static func material(cache:Dictionary,piece:Piece) -> ShaderMaterial:
	if not cache.has(piece):
		var mat:=ShaderMaterial.new()
		mat.shader=WIND
		mat.set_shader_parameter("woodcut",preload("res://scenes/forest/woodcut.svg"))
		mat.set_shader_parameter("batched",piece!=Piece.TREE and piece!=Piece.STUMP)
		mat.set_shader_parameter("outer",piece==Piece.OUTER_CROWN or piece==Piece.OUTER_BOLE)
		mat.set_shader_parameter("grove",piece==Piece.GROVE)
		mat.set_shader_parameter("stump",piece==Piece.STUMP)
		mat.set_shader_parameter("vertex_tint",true)
		cache[piece]=mat
	return cache[piece]

static func standing(tree:MeshInstance3D,id:String,cache:Dictionary) -> void:
	var piece:=Piece.BIRCH if BIRCHES.has(id) else Piece.TREE
	if id in PINES:piece=Piece.PINE
	tree.mesh=mesh(piece,tree.mesh.get_aabb(),BIRCHES.get(id,id.hash()%3))
	tree.material_override=material(cache,Piece.TREE)
	tree.extra_cull_margin=maxf(tree.extra_cull_margin,.54)
	tree.set_meta("spruce_wind",true)

static func stand_batch(node:MultiMeshInstance3D,parts:Array,live:Node3D,cache:Dictionary) -> void:
	if parts.is_empty():return
	var batch:=node.multimesh
	var box:=batch.mesh.get_aabb()
	var piece:Piece
	var key:=0
	# Split meshes in the middle distance have their origin at ground
	# level. Each of the outer tier meshes has its own centred pivot.
	if node.name=="RaidForestSpruce":
		piece=Piece.GROVE
		key=29
	elif box.position.y<-.4:
		piece=Piece.OUTER_CROWN if batch.use_colors else Piece.OUTER_BOLE
	elif batch.use_colors:
		piece=Piece.CROWN
		key=0 if box.size.x>1.63 else 1 if box.size.x<1.46 else 2
	else:
		piece=Piece.BOLE
	batch.mesh=mesh(piece,box,key)
	# The backdrop shares the outer batches. Its trees keep rigid trunks
	# and use the same pigment ramps as the active trees on the map.
	for i in batch.instance_count:
		batch.set_instance_custom_data(i,Color(0,0,0,0))
		if batch.use_colors:batch.set_instance_color(i,Color.WHITE)
	for part in parts:
		var xz:Vector2=part[1]
		var phase:=xz.dot(Vector2(.13,.18))
		batch.set_instance_custom_data(part[0],Color(live.ground(xz),5.35,phase,1.))
	node.material_override=material(cache,piece)
	node.extra_cull_margin=maxf(node.extra_cull_margin,.56)
	node.set_meta("spruce_wind_parts",parts.size())
	if piece==Piece.OUTER_CROWN or piece==Piece.OUTER_BOLE:
		node.extra_cull_margin=1.2
		Cells.build(node,true)
	elif piece==Piece.BOLE:
		Cells.build(node,false)
