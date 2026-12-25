@tool
extends RefCounted
## Add socket-local controls to the shared skinned mesh once per species.
## An anchor picks a connected island by position, independent of vertex
## order, split normals and UV seams. No eye meshes or materials per actor.
const CATALOGUE = preload("res://data/bestiary-eyes.json")
const PREFIX := "FrontierEye"
static var _compiled := {}

class ControlBone:
	var bone: int
	var rest: Vector3
	var travel: Vector2
	var turn: bool

var eyes: Array[ControlBone] = []

static func _point(v: Array) -> Vector3:
	return Vector3(v[0],v[1],v[2])

static func _root(links: PackedInt32Array, i: int) -> int:
	while links[i]!=i:
		links[i]=links[links[i]]
		i=links[i]
	return i

static func _islands(verts: PackedVector3Array, indices: PackedInt32Array) -> PackedInt32Array:
	# A pupil may have duplicate vertices at its UV seam. Weld for lookup
	# only, leaving the original textured geometry and LODs untouched.
	var first := {}
	var links := PackedInt32Array()
	links.resize(verts.size())
	for i in verts.size():
		var v:=verts[i]
		if not first.has(v): first[v]=i
		links[i]=first[v]
	for t in range(0,indices.size(),3):
		var a:=_root(links,indices[t])
		var b:=_root(links,indices[t+1])
		var c:=_root(links,indices[t+2])
		if a!=b: links[b]=a
		if a!=c: links[c]=a
	for i in links.size(): links[i]=_root(links,i)
	return links

static func _compile(obj: MeshInstance3D, rows: Array) -> Dictionary:
	var source := ImporterMesh.from_mesh(obj.mesh)
	var arrays := source.get_surface_arrays(0)
	var verts: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var links:=_islands(verts,arrays[Mesh.ARRAY_INDEX])
	var joints: PackedInt32Array=arrays[Mesh.ARRAY_BONES]
	var skin:=obj.skin.duplicate() as Skin
	var first_bind:=skin.get_bind_count()
	var selected: Dictionary={}
	for i in rows.size():
		var row: Array=rows[i]
		var pivot:=_point(row[2])
		skin.add_named_bind(PREFIX+str(i),Transform3D(Basis.IDENTITY,-pivot))
		# Both the dark pupil and the separate glint use one control.
		for k in range(4,row.size()):
			var anchor:=_point(row[k])
			var found:=false
			for v in verts.size():
				if verts[v].distance_squared_to(anchor)>1e-10: continue
				if skin.get_bind_name(joints[v*4])!=StringName(row[0]): continue
				selected[links[v]]=i
				found=true
				break
			if not found: return {}
	for v in verts.size():
		if selected.has(links[v]): joints[v*4]=first_bind+int(selected[links[v]])
	arrays[Mesh.ARRAY_BONES]=joints
	var lods: Dictionary={}
	for lod in source.get_surface_lod_count(0):
		lods[source.get_surface_lod_size(0,lod)]=source.get_surface_lod_indices(0,lod)
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(source.get_surface_primitive_type(0),arrays,[],lods,source.get_surface_format(0))
	mesh.surface_set_material(0,source.get_surface_material(0))
	mesh.surface_set_name(0,source.get_surface_name(0))
	return {"mesh":mesh,"skin":skin}

func bind(id: String, rig: Skeleton3D, obj: MeshInstance3D, importing:=false) -> void:
	var rows: Array=CATALOGUE.data.get(id,[])
	if rows.is_empty(): return
	# Fresh imports are ready to animate. Existing projects can still have
	# the previous .scn in the editor cache until Godot reimports the GLB.
	var baked:=rig.find_bone(PREFIX+"0")>=0
	if not baked:
		var shared: Dictionary={} if importing else _compiled.get(id,{})
		if shared.is_empty():
			shared=_compile(obj,rows)
			if shared.is_empty():
				push_warning("Unmatched eye anchors for "+id)
				return
			if not importing: _compiled[id]=shared
		obj.mesh=shared.mesh
		obj.skin=shared.skin
	for i in rows.size():
		var row: Array=rows[i]
		var joint:=ControlBone.new()
		var parent:=rig.find_bone(row[0])
		joint.bone=rig.find_bone(PREFIX+str(i)) if baked else rig.add_bone(PREFIX+str(i))
		joint.travel=Vector2(row[3][0],row[3][1])
		joint.turn=row[1]=="turn"
		if not baked:
			var pivot:=Transform3D(Basis.IDENTITY,_point(row[2]))
			rig.set_bone_parent(joint.bone,parent)
			rig.set_bone_rest(joint.bone,rig.get_bone_global_rest(parent).affine_inverse()*pivot)
			rig.reset_bone_pose(joint.bone)
		joint.rest=rig.get_bone_rest(joint.bone).origin
		eyes.append(joint)

func apply(rig: Skeleton3D, value: Vector2) -> void:
	for joint in eyes:
		var step:=value*joint.travel
		if joint.turn:
			# The fronts of the models face -Z. Rotate about the eyeball,
			# keeping the pupil on its surface instead of sliding through it.
			rig.set_bone_pose_rotation(joint.bone,Quaternion.from_euler(Vector3(step.y,-step.x,0)))
		else:
			rig.set_bone_pose_position(joint.bone,joint.rest+Vector3(step.x,step.y,0))
