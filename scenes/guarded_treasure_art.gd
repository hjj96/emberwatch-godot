extends RefCounted
## Site art uses the game's own bone rig and a small hand-built timber coffer.
const GOLD := Color("#ffc66b")
const BONE := Color("#d6dad0")
const FIRE := Color("#e88b64")
const WATCH := Color("#b6c4ac")

static func material(color: Color, metallic := .0, glow := .0, veil := false) -> StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=color
	m.roughness=.72
	m.metallic=metallic
	if glow>0:
		m.emission_enabled=true
		m.emission=color
		m.emission_energy_multiplier=glow
	if veil:
		m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		m.cull_mode=BaseMaterial3D.CULL_DISABLED
	return m

static func block(parent: Node3D, at: Vector3, size: Vector3, paint: Material, trim := .03) -> MeshInstance3D:
	# Two bevels produce the same clean, chunky silhouette as timber forts.
	var node:=MeshInstance3D.new()
	if trim<=0:
		var box:=BoxMesh.new()
		box.size=size
		node.mesh=box
	else:
		var outline:=PackedVector2Array([Vector2(-size.x*.5+trim,-size.y*.5),Vector2(size.x*.5-trim,-size.y*.5),Vector2(size.x*.5,-size.y*.5+trim),Vector2(size.x*.5,size.y*.5-trim),Vector2(size.x*.5-trim,size.y*.5),Vector2(-size.x*.5+trim,size.y*.5),Vector2(-size.x*.5,size.y*.5-trim),Vector2(-size.x*.5,-size.y*.5+trim)])
		var emit:=SurfaceTool.new()
		emit.begin(Mesh.PRIMITIVE_TRIANGLES)
		for face in [-1,1]:
			for i in range(1,7):
				for index in ([0,i+1,i] if face>0 else [0,i,i+1]):
					var q:=outline[index]
					emit.add_vertex(Vector3(q.x,q.y,size.z*.5*face))
		for i in range(8):
			var a:=outline[i]
			var b:=outline[(i+1)%8]
			var u:=Vector3(a.x,a.y,size.z*.5)
			var v:=Vector3(b.x,b.y,size.z*.5)
			var w:=Vector3(b.x,b.y,-size.z*.5)
			var t:=Vector3(a.x,a.y,-size.z*.5)
			for p in [u,v,w,u,w,t]: emit.add_vertex(p)
		emit.generate_normals()
		node.mesh=emit.commit()
	node.material_override=paint
	parent.add_child(node)
	node.position=at
	return node

static func forge(chest: Node3D, cold: bool) -> Dictionary:
	var dark:=material(Color("#554031"))
	var planks: Array[Material]=[material(Color("#a67244")),material(Color("#b9804c")),material(Color("#94613f"))]
	var harness:=material(Color("#495654"),.20)
	var brass:=material(GOLD,.42,.18)
	var lock_red:=material(Color("#bc6553"),.16,.33)
	var floor_paint:=material(Color("#889a9d") if cold else Color("#7d8378"))
	var base:=block(chest,Vector3(0,.15,0),Vector3(1.58,.29,1.10),floor_paint,.09)
	base.rotation.y=.075
	block(chest,Vector3(0,.42,0),Vector3(1.32,.56,.81),dark,.065)
	for k in range(3):
		var y:=.21+k*.17
		block(chest,Vector3(0,y,-.398),Vector3(1.27,.147,.10),planks[k],.032)
		block(chest,Vector3(0,y,.398),Vector3(1.27,.147,.10),planks[(k+1)%3],.032)
	for x in [-.58,.58]:
		for z in [-.446,.446]:
			block(chest,Vector3(x,.41,z),Vector3(.132,.53,.065),harness,.025)
			block(chest,Vector3(x,.31,z*1.093),Vector3(.052,.057,.032),brass,.016)
	var hinge:=Node3D.new()
	chest.add_child(hinge)
	hinge.position=Vector3(0,.70,.41)
	block(hinge,Vector3(0,.037,-.41),Vector3(1.41,.21,.92),dark,.070)
	block(hinge,Vector3(0,.15,-.41),Vector3(1.32,.14,.76),planks[1],.064)
	block(hinge,Vector3(0,.217,-.41),Vector3(1.11,.066,.57),planks[2],.03)
	for x in [-.50,.50]:
		block(hinge,Vector3(x,.17,-.41),Vector3(.104,.163,.85),harness,.036)
		block(hinge,Vector3(x,.057,-.859),Vector3(.104,.148,.073),brass,.024)
	var escutcheon:=block(hinge,Vector3(0,.032,-.883),Vector3(.27,.26,.055),brass,.041)
	escutcheon.rotation.z=PI*.25
	var rune:=block(hinge,Vector3(0,.032,-.922),Vector3(.087,.084,.022),lock_red,.019)
	rune.rotation.z=PI*.25
	var glow:=OmniLight3D.new()
	glow.light_color=Color("#efab58")
	glow.omni_range=3.0
	glow.light_energy=0.0
	chest.add_child(glow)
	glow.position=Vector3(0,.96,0)
	var stack:=Node3D.new()
	chest.add_child(stack)
	stack.position=Vector3(0,.49,0)
	# Open coffers show the actual salvage from this site.
	var stone:=material(Color("#acbccd"),.1)
	var crystal:=material(Color("#5be3fc"),.12,.8)
	for i in 3:
		var chunk:=block(stack,Vector3(.32*(i-1),.08,.10),Vector3(.26,.19,.20),stone,.055)
		chunk.rotation.y=.4*i
	if cold:
		var shard:=block(stack,Vector3(.06,.19,-.14),Vector3(.17,.4,.16),crystal,.055)
		shard.rotation.z=.47
	else:
		for i in 2:
			block(stack,Vector3(0,.08+.11*i,-.16),Vector3(.83,.105,.15),planks[i],.019)
	stack.hide()
	return {"lid":hinge,"rune":rune,"brass":brass,"glow":glow,"stack":stack}

static func marker(parent: Node3D, offset: Vector3, color: Color) -> Label3D:
	var label:=Label3D.new()
	label.position=offset
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size=.0057
	label.font_size=40
	label.outline_size=14
	label.outline_modulate=Color("#141917ef")
	label.modulate=color
	label.no_depth_test=false
	parent.add_child(label)
	return label

static func pose_parts(v: Node3D) -> Dictionary:
	var out: Dictionary={}
	for name in ["Pelvis","Chest","Head","ArmR","ArmL","HandR","HandL","FootR","FootL","Jaw"]:
		var joint:Node3D=v.find_child(name,true,false)
		if joint==null: joint=v.find_child(name+"*",true,false)
		if joint!=null: out[name]=[joint,joint.position,joint.rotation]
	return out

static func _surface_joint(at: Vector3) -> String:
	# The original exporter bakes these detached parts in two meshes. Bind
	# complete anatomical islands to their retained, correctly placed pivots.
	if at.y>=1.48: return "Head"
	if at.y<.37: return "FootL" if at.x>0 else "FootR"
	if absf(at.x)>.64: return "HandL" if at.x>0 else "HandR"
	if at.y<.79: return "Pelvis"
	return "Chest"

static func bind_baked_rig(v: Node3D) -> void:
	var joints:=pose_parts(v)
	if joints.size()<8: return
	for pattern in ["Skeleton bone and cloth*","Skeleton ember eyes*"]:
		var baked:MeshInstance3D=v.find_child(pattern,true,false)
		if not baked or not baked.mesh: continue
		var buckets: Dictionary={}
		for j in baked.mesh.get_surface_count():
			var a:Array=baked.mesh.surface_get_arrays(j)
			var index:PackedInt32Array=a[Mesh.ARRAY_INDEX]
			var xyz:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
			var normal:PackedVector3Array=a[Mesh.ARRAY_NORMAL]
			var count:=index.size() if not index.is_empty() else xyz.size()
			for i in range(0,count,3):
				var side:=PackedInt32Array([index[i],index[i+1],index[i+2]]) if not index.is_empty() else PackedInt32Array([i,i+1,i+2])
				var at:Vector3=(xyz[side[0]]+xyz[side[1]]+xyz[side[2]])/3.0
				var which:=_surface_joint(at)
				if not buckets.has(which):
					var tool:=SurfaceTool.new()
					tool.begin(Mesh.PRIMITIVE_TRIANGLES)
					tool.set_material(baked.mesh.surface_get_material(j))
					var target:Node3D=joints[which][0]
					var adjust:=target.global_transform.affine_inverse()*baked.global_transform
					buckets[which]=[tool,target,adjust,adjust.basis.inverse().transposed()]
				var batch: Array=buckets[which]
				var writer:SurfaceTool=batch[0]
				for k in side:
					if not normal.is_empty(): writer.set_normal((batch[3]*normal[k]).normalized())
					if a[Mesh.ARRAY_COLOR]!=null: writer.set_color(a[Mesh.ARRAY_COLOR][k])
					if a[Mesh.ARRAY_TEX_UV]!=null: writer.set_uv(a[Mesh.ARRAY_TEX_UV][k])
					writer.add_vertex(batch[2]*xyz[k])
		for which in buckets:
			var batch: Array=buckets[which]
			var writer:SurfaceTool=batch[0]
			writer.index()
			var n:=MeshInstance3D.new()
			n.mesh=writer.commit()
			n.name="Bind"+which
			batch[1].add_child(n)
		baked.hide()
