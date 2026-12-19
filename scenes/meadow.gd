extends RefCounted
## Low opaque leaf groups, pooled by spatial tile. Geometry does not tick or collide.
const GROUND=preload("res://scenes/meadow_ground.gdshader")
const TIPS=preload("res://scenes/meadow_tips.gdshader")
const BRUSH=preload("res://assets/meadow/brush-field.png")
const COMPACT=preload("res://assets/meadow/compact-coverage.png")
const FRONTIER=preload("res://assets/meadow/frontier-coverage.png")
const TILE=16.0

static func apply(root:Node3D,id:String)->void:
	var surface: MeshInstance3D
	for node in root.find_children("*","MeshInstance3D",true,false):
		if String(node.name).replace("_"," ")=="Stoneborn worn earth":
			surface=node
			break
	if not surface: return
	# Supersede the old pointed ground spikes, not the flowers or gatherable resources.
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
	var packed_root:=Node3D.new()
	packed_root.name="Meadow"
	root.add_child(packed_root)
	var mat:=ShaderMaterial.new()
	mat.shader=TIPS
	mat.set_shader_parameter("brush",BRUSH)
	var mesh:=_leaf_fan(mat)
	var samples:=FileAccess.open("res://assets/meadow/"+id+"-tufts.resbin",FileAccess.READ)
	if not samples: return
	var stream:=samples.get_buffer(samples.get_length()).to_float32_array()
	var groups:Dictionary={}
	for i in range(0,stream.size(),5):
		var pos:=Vector3(stream[i],stream[i+1],stream[i+2])
		var key:=Vector2i(floori(pos.x/TILE),floori(pos.z/TILE))
		if not groups.has(key):groups[key]=[]
		pos-=Vector3(key.x*TILE,0,key.y*TILE)
		var scale_uniform:float=stream[i+4]
		var basis:=Basis(Vector3.UP,stream[i+3]).scaled(Vector3.ONE*scale_uniform)
		groups[key].append(Transform3D(basis,pos))
	for key:Vector2i in groups:
		var transforms:Array=groups[key]
		var batch:=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.mesh=mesh
		batch.instance_count=transforms.size()
		for i in transforms.size():batch.set_instance_transform(i,transforms[i])
		var inst:=MultiMeshInstance3D.new()
		inst.name="Tufts_%d_%d"%[key.x,key.y]
		inst.position=Vector3(key.x*TILE,0,key.y*TILE)
		inst.multimesh=batch
		inst.extra_cull_margin=.22
		inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inst.visibility_range_end=52.0
		packed_root.add_child(inst)

static func _leaf_fan(mat:Material)->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	# Connected broad tapered leaves; visible as one brush gesture at normal play distance.
	for spec in [[-.24,.03,-.54,.29,.090],[-.07,.04,-.28,.42,.103],[.065,-.02,.16,.34,.092],[.21,.025,.44,.255,.086]]:
		var x:float=spec[0];var z:float=spec[1];var lean:float=spec[2];var h:float=spec[3]*.54;var w:float=spec[4]*.83
		var a:=Vector3(x-w,-.026,z)
		var b:=Vector3(x+w,-.026,z+.012)
		var c:=Vector3(x+lean*.20+w*.60,h*.64,z+.052)
		var d:=Vector3(x+lean*.20-w*.54,h*.64,z+.052)
		var e:=Vector3(x+lean*.35+w*.22,h*.96,z+.084)
		var f:=Vector3(x+lean*.37-w*.12,h,z+.09)
		for p:Vector3 in [a,b,c,a,c,d,d,c,e,d,e,f]:
			st.set_uv(Vector2(0,clampf(p.y/h,0,1)))
			st.set_normal(Vector3.UP)
			st.add_vertex(p)
	st.index()
	return st.commit()
