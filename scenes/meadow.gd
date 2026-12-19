extends RefCounted
## Low 3D grass. The player view keeps small frustum-culled tiles; the fort's
## overhead view shows one bounded near-fort batch and hides all those tiles.
const GROUND=preload("res://scenes/meadow_ground.gdshader")
const TIPS=preload("res://scenes/meadow_tips.gdshader")
const BRUSH=preload("res://assets/meadow/brush-field.png")
const COMPACT=preload("res://assets/meadow/compact-coverage.png")
const FRONTIER=preload("res://assets/meadow/frontier-coverage.png")
const TILE=16.0
const NEAR_LIMIT=53.0
const OVERVIEW_RADIUS_SQ=55.0*55.0

class MeadowTiles extends Node3D:
	var projection_state:=-1
	var overview: MultiMeshInstance3D
	var overview_poses: Array[Transform3D]=[]
	var grass_mesh: ArrayMesh

	func _process(_dt:float)->void:
		var camera:=get_viewport().get_camera_3d()
		if not is_instance_valid(camera) or camera.projection==projection_state: return
		projection_state=camera.projection
		var elevated:=projection_state==Camera3D.PROJECTION_ORTHOGONAL
		if elevated and not is_instance_valid(overview) and not overview_poses.is_empty():
			overview=MeadowRenderer.make_batch(grass_mesh,overview_poses)
			overview.name="TacticalMeadow"
			add_child(overview)
			overview_poses.clear()
		for batch:MultiMeshInstance3D in get_children():
			batch.visible=(batch==overview) if elevated else (batch!=overview)

class MeadowRenderer extends RefCounted:
	static func make_batch(mesh:ArrayMesh,transforms:Array[Transform3D])->MultiMeshInstance3D:
		var batch:=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.mesh=mesh
		batch.instance_count=transforms.size()
		for i in transforms.size(): batch.set_instance_transform(i,transforms[i])
		var inst:=MultiMeshInstance3D.new()
		inst.multimesh=batch
		inst.extra_cull_margin=.26
		inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return inst

static func apply(root:Node3D,id:String)->void:
	var surface: MeshInstance3D
	for node in root.find_children("*","MeshInstance3D",true,false):
		if String(node.name).replace("_"," ")=="Stoneborn worn earth":
			surface=node
			break
	if not surface: return
	# Supersede the old pointed ground spikes, not flowers or gatherable resources.
	for group in root.find_children("*","Node3D",true,false):
		if String(group.name).replace("_"," ") in ["Connected field cover","Frontier living turf"]:
			group.hide()
	var span:=208.0 if id=="frontier" else 104.0
	var coverage:Texture2D=FRONTIER if id=="frontier" else COMPACT
	var soil:=ShaderMaterial.new()
	soil.shader=GROUND
	soil.set_shader_parameter("brush",BRUSH)
	soil.set_shader_parameter("coverage",coverage)
	soil.set_shader_parameter("span",span)
	surface.material_override=soil
	var packed_root:=MeadowTiles.new()
	packed_root.name="Meadow"
	root.add_child(packed_root)
	var mat:=ShaderMaterial.new()
	mat.shader=TIPS
	mat.set_shader_parameter("brush",BRUSH)
	var mesh:=_leaf_fan(mat)
	packed_root.grass_mesh=mesh
	var samples:=FileAccess.open("res://assets/meadow/"+id+"-tufts.resbin",FileAccess.READ)
	if not samples: return
	var stream:=samples.get_buffer(samples.get_length()).to_float32_array()
	var groups:Dictionary={}
	for i in range(0,stream.size(),5):
		var pos:=Vector3(stream[i],stream[i+1],stream[i+2])
		var key:=Vector2i(floori(pos.x/TILE),floori(pos.z/TILE))
		if not groups.has(key):
			var entries:Array[Transform3D]=[]
			groups[key]=entries
		var scale_uniform:float=stream[i+4]
		var basis:=Basis(Vector3.UP,stream[i+3]).scaled(Vector3.ONE*scale_uniform)
		# Tactical camera has a bounded fort-centred focus even at max zoom.
		# Store only poses potentially visible before the shader's lateral fade.
		if Vector2(pos.x,pos.z-2.0).length_squared()<=OVERVIEW_RADIUS_SQ:
			packed_root.overview_poses.append(Transform3D(basis,pos))
		pos-=Vector3(key.x*TILE,0,key.y*TILE)
		groups[key].append(Transform3D(basis,pos))
	for key:Vector2i in groups:
		var inst:=MeadowRenderer.make_batch(mesh,groups[key])
		inst.name="Tufts_%d_%d"%[key.x,key.y]
		inst.position=Vector3(key.x*TILE,0,key.y*TILE)
		inst.visibility_range_end=NEAR_LIMIT
		packed_root.add_child(inst)

static func _leaf_fan(mat:Material)->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	# Broad, rounded tips lean out in four directions: a dense low patch even
	# overhead. Keep exactly the old 16 triangles per four-leaf group.
	for spec in [[Vector2(-.21,-.055),2.89,.322,.48,.137],
			[Vector2(-.055,.052),.86,.365,.41,.145],
			[Vector2(.16,.05),-.50,.311,.46,.136],
			[Vector2(.05,-.10),-1.79,.290,.45,.124]]:
		var base:Vector2=spec[0]
		var along:=Vector2.from_angle(float(spec[1]))
		var across:=Vector2(-along.y,along.x)
		var height:float=spec[2]
		var reach:float=spec[3]
		var width:float=spec[4]
		var a:=base-across*width*.61
		var b:=base+across*width*.59
		var mid:=base+along*reach*.52
		var c:=mid+across*width*.70
		var d:=mid-across*width*.76
		var e:=base+along*reach+across*width*.19
		var f:=base+along*reach*.92-across*width*.15
		var verts: Array[Vector3]=[Vector3(a.x,-.075,a.y),Vector3(b.x,-.075,b.y),Vector3(c.x,height*.59,c.y),
			Vector3(d.x,height*.61,d.y),Vector3(e.x,height,e.y),Vector3(f.x,height*.96,f.y)]
		for j in [0,1,2,0,2,3,3,2,4,3,4,5]:
			var p:Vector3=verts[j]
			st.set_uv(Vector2(.5 if j==4 or j==5 else .18 if j==1 or j==2 else .85,clampf(p.y/height,0,1)))
			st.set_normal(Vector3.UP)
			st.add_vertex(p)
	st.index()
	return st.commit()
