@tool
extends EditorScenePostImport
## Bake adjacent opaque, solid-colour rigid pieces ON IMPORT, never on a frame
## or at spawn. Keep both rig pivots and future face-/weapon-animation targets.
## Keep full-detail triangles and their material response; regenerate distance LODs.
## Untouched: source GLB, lighting, textures, material flags,
## individual weapons/hands/feet/eyes/eyebrows, alpha effects, non-orcs.
const HEAD := ["HeroHeadSkull","Nose","Orc lower jaw","Orc compressed mouth","Orc lower lip","Orc pointed ear","Orc ear fold","Orc tusk"]
const BODY := ["Body","Shorts","HeroBeltBuckleMount","HeroBeltgold","HeroBeltLeatherBand","HeroDetailsBodyCastDetail"]
const SKIP_PROPS := ["script","albedo_color","resource_local_to_scene","resource_name","resource_path","resource_scene_unique_id"]
var states:Dictionary={}
var groups_done:=0

func _post_import(scene:Node)->Object:
	if not scene.find_children("*","AnimationPlayer",true,false).is_empty(): return scene
	states.clear()
	groups_done=0
	for rig:Node in scene.find_children("Foe_*","Node3D",true,false):
		if not (String(rig.name).begins_with("Foe__runner_orc") or String(rig.name).begins_with("Foe__champion_orc")): continue
		for prefix in ["BodyPivot","HeadPivot"]:
			var pivot:Node3D=rig.find_child(prefix+"*",true,false)
			if not pivot: continue
			var groups:Dictionary={}
			_collect(pivot,Transform3D.IDENTITY,HEAD if prefix=="HeadPivot" else BODY,groups)
			for key in groups:
				if groups[key].size()>1: _combine(groups[key],pivot,scene)
	print("Crowd import: baked ",groups_done," rigid groups; animated joints retained.")
	return scene

func _collect(parent:Node3D,basis:Transform3D,allow:Array,groups:Dictionary)->void:
	for child in parent.get_children():
		if not child is Node3D or not child.visible: continue
		var part:=String(child.name)
		if part.begins_with("HeadPivot") or part.begins_with("Hand") or part.begins_with("Foot"): continue
		var tr:Transform3D=basis*child.transform
		if child is MeshInstance3D and _name_allowed(part,allow):
			var node:=child as MeshInstance3D
			if _eligible(node):
				var material:=node.get_active_material(0) as StandardMaterial3D
				var signature:String=states.get(material,"")
				if signature.is_empty():
					signature=_signature(material)
					states[material]=signature
				if not groups.has(signature): groups[signature]=[]
				groups[signature].append([node,tr,material])
		_collect(child,tr,allow,groups)

func _name_allowed(n:String,allow:Array)->bool:
	for prefix:String in allow:
		if n.rstrip("0123456789")==prefix: return true
		if prefix in ["HeroDetailsBodyCastDetail","Orc pointed ear","Orc ear fold","Orc tusk"] and n.begins_with(prefix): return true
	return false

func _eligible(node:MeshInstance3D)->bool:
	if not node.mesh is ArrayMesh or node.mesh.get_surface_count()!=1 or node.mesh.get_blend_shape_count()>0 or node.skin!=null: return false
	if node.mesh.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES or node.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_ON: return false
	if node.material_override or node.material_overlay or node.get_surface_override_material(0): return false
	if node.layers!=1 or node.lod_bias!=1.0 or node.transparency>0.0 or node.visibility_range_begin>0.0 or node.visibility_range_end>0.0: return false
	if node.custom_aabb!=AABB() or node.extra_cull_margin!=0.0 or node.ignore_occlusion_culling or not node.visibility_parent.is_empty(): return false
	var mat:=node.get_active_material(0) as StandardMaterial3D
	if not mat or mat.vertex_color_use_as_albedo or mat.next_pass or mat.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or mat.albedo_color.a<.99999: return false
	for i in BaseMaterial3D.TEXTURE_MAX:
		if mat.get_texture(i): return false
	return true

func _signature(mat:StandardMaterial3D)->String:
	var fields:Array=[]
	for p in mat.get_property_list():
		var key:=String(p.name)
		if not (int(p.usage)&PROPERTY_USAGE_STORAGE) or key in SKIP_PROPS or key.begins_with("metadata/"): continue
		fields.append([key,mat.get(key)])
	# Full values, not just a hash: never accidentally alias a different BRDF.
	return var_to_str(fields)

func _combine(group:Array,pivot:Node3D,owner:Node)->void:
	var verts:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var colors:=PackedColorArray()
	var indices:=PackedInt32Array()
	for record:Array in group:
		var node:MeshInstance3D=record[0]
		var tr:Transform3D=record[1]
		var mat:StandardMaterial3D=record[2]
		var arr:=node.mesh.surface_get_arrays(0)
		if node.gi_mode!=group[0][0].gi_mode: return
		var v:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
		var n:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
		var idx:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
		if v.is_empty() or n.size()!=v.size() or idx.is_empty() or tr.basis.determinant()<=.00000001: return
		var normal_xf:=tr.basis.inverse().transposed()
		var base:=verts.size()
		for j in v.size():
			verts.append(tr*v[j])
			normals.append((normal_xf*n[j]).normalized())
			colors.append(mat.albedo_color)
		for j in idx: indices.append(base+j)
	var channels:Array=[]
	channels.resize(Mesh.ARRAY_MAX)
	channels[Mesh.ARRAY_VERTEX]=verts
	channels[Mesh.ARRAY_NORMAL]=normals
	channels[Mesh.ARRAY_COLOR]=colors
	channels[Mesh.ARRAY_INDEX]=indices
	var material:StandardMaterial3D=group[0][2].duplicate()
	material.albedo_color=Color.WHITE
	material.vertex_color_use_as_albedo=true
	material.vertex_color_is_srgb=true
	var builder:=ImporterMesh.new()
	builder.add_surface(Mesh.PRIMITIVE_TRIANGLES,channels,[],{},material)
	builder.generate_lods(25.0,60.0,[])
	var baked:=MeshInstance3D.new()
	baked.name="RigidCrowdGroup"+str(groups_done)
	baked.mesh=builder.get_mesh()
	if not baked.mesh: baked.free(); return
	var original:MeshInstance3D=group[0][0]
	baked.gi_mode=original.gi_mode
	baked.layers=original.layers
	baked.cast_shadow=original.cast_shadow
	pivot.add_child(baked)
	baked.owner=owner
	for rec:Array in group: rec[0].mesh=null
	groups_done+=1
