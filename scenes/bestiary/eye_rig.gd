@tool
extends RefCounted
## Add socket-local controls to the shared skinned mesh once per species.
## An anchor picks a connected island by position, independent of vertex
## order, split normals and UV seams. No eye meshes or materials per actor.
const CATALOGUE = preload("res://data/bestiary-eyes.json")
const PREFIX := "FrontierEye"
const Look = preload("res://scenes/mob_gaze.gd")
# In socket order. Pair the matriarch's main, upper and lateral eyes
# across the face. The central head leads on the hydra.
const TRACKS := {
	"10-troll":[0,0,1,1],
	"45-necro":[0,0,1,1],
	"49-hydra":[1,1,0,0,2,2],
	"54-gorgon":[0,0,1,1,2,2,3,3,4,4,5,5],
	"B02-matriarch":[0,1,2,0,1,2],
}
const PERIPHERY := {
	"10-troll":[Vector2(-.18,.16)],
	"45-necro":[Vector2(.23,-.27)],
	"49-hydra":[Vector2(.39,.09),Vector2(-.39,.14)],
	"54-gorgon":[Vector2(.43,-.23),Vector2(.22,-.13),Vector2(0.,-.12),Vector2(-.22,-.13),Vector2(-.43,-.23)],
	"B02-matriarch":[Vector2(0.,.32),Vector2(0.,-.19)],
}
const CHANNELS := [&"look_1",&"look_2",&"look_3",&"look_4",&"look_5"]
# CUSTOM0.a stores paint tiles 0..99 on the costume and the track
# number above 100 on secondary eyeballs and their moving brows.
const TRACK_BASE := 100
static var _compiled := {}

class ControlBone:
	var bone: int
	var rest: Vector3
	var travel: Vector2
	var turn: bool
	var track := 0

var eyes: Array[ControlBone] = []
var secondary: Array[Look] = []
var scan: Array = []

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
		# Bind the original island anchors before replacing them with
		# a matte globe. Reuse the same controls on cached imports.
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
		if TRACKS.has(id): joint.track = TRACKS[id][i]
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

func prepare(id: String, serial: int) -> void:
	if not PERIPHERY.has(id): return
	scan = PERIPHERY[id]
	for i in scan.size():
		secondary.append(Look.new(id+"-watch"+str(i),serial))

func advance(rig: Skeleton3D, obj: MeshInstance3D, primary: Look, now: float, dt: float,
		aim: Vector2, focused: bool, hit_age: float) -> void:
	obj.set_instance_shader_parameter(Look.CHANNEL,primary.advance(now,dt,aim,focused,hit_age))
	for i in secondary.size():
		# Several points of interest while prowling, one target on attack.
		var target := aim if focused else (aim+Vector2(scan[i])).limit_length(1.)
		var frame := secondary[i].advance(now,dt,target,focused,hit_age)
		obj.set_instance_shader_parameter(CHANNELS[i],frame)
	apply(rig,primary.gaze*.46,true)

# Never leave a blink suspended when distance culling stops pose updates.
func open_far(obj: MeshInstance3D, primary: Look) -> void:
	if primary.frame.z>0.:
		primary.frame.z=0.
		obj.set_instance_shader_parameter(Look.CHANNEL,primary.frame)
	for i in secondary.size():
		if secondary[i].frame.z>0.:
			secondary[i].frame.z=0.
			obj.set_instance_shader_parameter(CHANNELS[i],secondary[i].frame)

func hold(rig: Skeleton3D, obj: MeshInstance3D, pose: Vector4) -> void:
	obj.set_instance_shader_parameter(Look.CHANNEL,pose)
	for i in secondary.size(): obj.set_instance_shader_parameter(CHANNELS[i],pose)
	apply(rig,Vector2(pose.x,pose.y)*.46)

func apply(rig: Skeleton3D, value: Vector2, split := false) -> void:
	for joint in eyes:
		var aim := secondary[joint.track-1].gaze*.46 if split and joint.track>0 else value
		var step:=aim*joint.travel
		if joint.turn:
			# The fronts of the models face -Z. Rotate about the eyeball,
			# keeping the pupil on its surface instead of sliding through it.
			rig.set_bone_pose_rotation(joint.bone,Quaternion.from_euler(Vector3(step.y,-step.x,0)))
		else:
			rig.set_bone_pose_position(joint.bone,joint.rest+Vector3(step.x,step.y,0))
