extends RefCounted
## One draw for the slow birch drift and a fixed ring of impact leaves.
## The shader owns the trajectories. No particles or timers per tree.
const Trees=preload("res://scenes/forest/trees.gd")
const PER_BIRCH:=5
const ON_GROUND:=16
const BURST_POOL:=112
var material:ShaderMaterial
var _game:Node3D
var _mesh:MultiMesh
var _first:Dictionary={}
var _next:=0

func setup(parent:Node3D,game:Node3D) -> void:
	_game=game
	var blade:=ArrayMesh.new()
	var a:=[]
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX]=PackedVector3Array([
		Vector3(0.,-.69,0.),Vector3(-.44,-.23,-.14),Vector3(-.37,.15,-.21),
		Vector3(0.,.77,0.),Vector3(.32,.08,-.115),Vector3(.35,-.3,-.17)])
	a[Mesh.ARRAY_INDEX]=PackedInt32Array([0,1,2,0,2,3,3,4,0,4,5,0])
	blade.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	material=ShaderMaterial.new()
	material.shader=preload("res://scenes/forest/leaf_fall.gdshader")
	_mesh=MultiMesh.new()
	_mesh.transform_format=MultiMesh.TRANSFORM_3D
	_mesh.use_custom_data=true
	_mesh.mesh=blade
	_mesh.instance_count=BURST_POOL+(PER_BIRCH+ON_GROUND)*Trees.BIRCHES.size()
	var node:=MultiMeshInstance3D.new()
	node.name="LeafFall"
	node.multimesh=_mesh
	node.material_override=material
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin=6.
	parent.add_child(node)
	for id in Trees.BIRCHES:
		if not game.resources.has(id):continue
		_first[id]=BURST_POOL+_first.size()*(PER_BIRCH+ON_GROUND)
		canopy(id,true)
		# Leaves from previous gusts collect downwind. They remain on
		# the ground even when the crown has just been taken down.
		var row:Dictionary=game.resources[id]
		for j in ON_GROUND:
			var radius:=.49+fposmod(j*.582,1.08)
			var spot:=Vector2(row.x,row.z)+Vector2.from_angle(2.4*j)*radius+Vector2(.44,.19)
			_place(_first[id]+PER_BIRCH+j,id,spot,1.,4.)

func _place(i:int,id:String,at:Vector2,h:float,action:float) -> void:
	var type:=0. if not Trees.BIRCHES.has(id) else (1. if Trees.BIRCHES[id]==0 else 2.)
	var base:=Vector3(at.x,_game.ground(at)+.04,at.y)
	_mesh.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3(1.,h,1.)),base))
	_mesh.set_instance_custom_data(i,Color(_game.now,float(i)*.618034,type,action))

func canopy(id:String,show:bool) -> void:
	if not _first.has(id) or not _game.resources.has(id):return
	var row:Dictionary=_game.resources[id]
	var at:=Vector2(row.x,row.z)
	var h:float=_game.meshes[id].global_basis.y.length()
	for j in PER_BIRCH:
		var i:int=_first[id]+j
		if show:_place(i,id,at,2.77*h,1.)
		else:_mesh.set_instance_custom_data(i,Color(0.,0.,0.,0.))

func scatter(id:String,at:Vector2,height:float,landing:bool) -> void:
	if not _mesh:return
	for i in (21 if landing else 11):
		_place(_next,id,at,height,3. if landing else 2.)
		_next=(_next+1)%BURST_POOL
