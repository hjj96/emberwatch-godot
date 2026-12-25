extends RefCounted
## The forest skeleton GLB retains the joints, but packs the hands, boots,
## ribs and skull in one rigid surface. Bind these pieces once on the hidden
## cast template, before either duplicating it or preparing the MultiMeshes.
const KEY := "forest_skeleton_orc___"
const JOINTS := ["FootL","FootR","HandL","HandR","Head","Chest"]

# Empty gaps in the baked mesh's local coordinates, before its 180° turn.
# Check every triangle below so a changed asset cannot silently tear.
static func _piece(p: Vector3) -> int:
	if p.y<.37: return 0 if p.x>0 else 1
	if absf(p.x)>.645: return 2 if p.x>0 else 3
	return 4 if p.y>1.49 else 5

static func _indices(src: PackedInt32Array, groups: PackedByteArray, remap: PackedInt32Array) -> Array:
	var result := []
	for i in JOINTS.size(): result.append(PackedInt32Array())
	for i in range(0,src.size(),3):
		var group := groups[src[i]]
		if groups[src[i+1]]!=group or groups[src[i+2]]!=group: return []
		var part: PackedInt32Array=result[group]
		part.append(remap[src[i]])
		part.append(remap[src[i+1]])
		part.append(remap[src[i+2]])
	return result

static func _split(mesh: ArrayMesh) -> Array[ArrayMesh]:
	var pieces: Array[ArrayMesh]=[]
	if mesh.get_surface_count()!=1: return pieces
	var data:=mesh.surface_get_arrays(0)
	for slot in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TANGENT,Mesh.ARRAY_INDEX]:
		if data[slot]==null: return pieces
	var xyz: PackedVector3Array=data[Mesh.ARRAY_VERTEX]
	var groups:=PackedByteArray()
	var remap:=PackedInt32Array()
	var arrays: Array[Array]=[]
	var levels: Array[Dictionary]=[]
	for i in JOINTS.size():
		var a: Array=[]
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX]=PackedVector3Array()
		a[Mesh.ARRAY_NORMAL]=PackedVector3Array()
		a[Mesh.ARRAY_COLOR]=PackedColorArray()
		a[Mesh.ARRAY_TANGENT]=PackedFloat32Array()
		arrays.append(a)
		levels.append({})
	for i in xyz.size():
		var group:=_piece(xyz[i])
		var out:=arrays[group]
		groups.append(group)
		remap.append(out[Mesh.ARRAY_VERTEX].size())
		out[Mesh.ARRAY_VERTEX].append(xyz[i])
		out[Mesh.ARRAY_NORMAL].append(data[Mesh.ARRAY_NORMAL][i])
		out[Mesh.ARRAY_COLOR].append(data[Mesh.ARRAY_COLOR][i])
		for j in 4: out[Mesh.ARRAY_TANGENT].append(data[Mesh.ARRAY_TANGENT][4*i+j])
	var full:=_indices(data[Mesh.ARRAY_INDEX],groups,remap)
	if full.is_empty(): return pieces
	var original:=ImporterMesh.from_mesh(mesh)
	for lod in original.get_surface_lod_count(0):
		var indices:=_indices(original.get_surface_lod_indices(0,lod),groups,remap)
		if indices.is_empty(): continue
		var distance:=original.get_surface_lod_size(0,lod)
		for j in JOINTS.size():
			# The last two whole-body LODs discard hands or boots. Retain
			# the coarsest intact silhouette for each moving piece.
			if indices[j].size()>=24: levels[j][distance]=indices[j]
	for i in JOINTS.size():
		if full[i].is_empty(): return []
		arrays[i][Mesh.ARRAY_INDEX]=full[i]
		var piece:=ArrayMesh.new()
		piece.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays[i],[],levels[i])
		piece.surface_set_material(0,mesh.surface_get_material(0))
		pieces.append(piece)
	return pieces

static func prepare(model: Node3D) -> void:
	var body:=model.find_child("Skeleton bone and cloth*",true,false) as MeshInstance3D
	var eyes:=model.find_child("EyeGlow",true,false) as Node3D
	if not body or not eyes:
		push_error("Missing forest skeleton body or eye pivot")
		return
	var joints: Array[Node3D]=[]
	for key in JOINTS:
		var joint:=model.find_child(key+"*",true,false) as Node3D
		if not joint:
			push_error("Missing forest skeleton joint "+key)
			return
		joints.append(joint)
	var pieces:=_split(body.mesh)
	if pieces.size()!=joints.size():
		push_error("Unexpected forest skeleton surface layout")
		return
	for i in joints.size():
		var piece:=body.duplicate(0) as MeshInstance3D
		piece.name="Skeleton"+JOINTS[i]
		piece.mesh=pieces[i]
		piece.transform=joints[i].global_transform.affine_inverse()*body.global_transform
		joints[i].add_child(piece)
	eyes.reparent(joints[JOINTS.find("Head")],true)
	body.free()
	model.set_meta(&"articulated_skeleton",true)

# Expose the parent transforms to the batch renderer. The native gait
# continues to own exactly the four original extremities.
static func render_joints(model: Node3D, parts: Dictionary) -> void:
	for key in ["Chest","Head"]:
		var joint:=model.find_child(key,true,false) as Node3D
		parts[key]=[joint,joint.position,joint.rotation]

var chest: Node3D
var skull: Node3D
var chest_rest: Transform3D
var head_rest: Transform3D
var bind_to_body: Transform3D
var feet: Array[Node3D]=[]
var hands: Array[Node3D]=[]
var arm_axes: Array[Basis]=[]
var step_scale: Vector3
var weight := 0.0

func _init(model: Node3D, parts: Dictionary) -> void:
	chest=parts.Chest[0]
	skull=parts.Head[0]
	parts.erase("Chest")
	parts.erase("Head")
	chest_rest=chest.transform
	head_rest=skull.transform
	bind_to_body=chest.global_transform.affine_inverse()*model.global_transform
	for side in ["L","R"]:
		feet.append(parts["Foot"+side][0])
		hands.append(parts["Hand"+side][0])
		arm_axes.append(hands[-1].get_parent_node_3d().global_basis.inverse()*chest.global_basis)
	step_scale=feet[0].get_parent_node_3d().global_basis.get_scale().inverse()

# Both gait backends advance stride in radians per metre. Hold the supporting
# foot on the ground over half the stride, then swing it forward in the air.
const RAD_PER_METRE := 5.25
func pose(foe: Dictionary, travel: float, dt: float) -> void:
	var stagger: bool=foe.stun>0 or foe.has("axe_recoil") or foe.has("gust")
	var target:=0.0 if stagger else smoothstep(0,.6,travel/maxf(dt,.001))
	weight=lerpf(weight,target,1.0-exp(-22.0*dt))
	if weight<.001: weight=0.0
	var phase:=fposmod(float(foe.stride)/TAU,1.0)
	var rock:=sin(phase*TAU)*weight
	var twist:=cos(phase*TAU)*weight
	var body:=chest_rest
	body.origin+=Vector3(-rock*.041,absf(rock)*.058,0)
	body.basis*=Basis.from_euler(Vector3(-.064*weight,-twist*.10,rock*.061))
	chest.transform=body
	var head:=head_rest
	head.basis*=Basis.from_euler(Vector3(.047*weight,-.018*rock+.075*twist,-.049*rock))
	skull.transform=head
	if stagger or weight==0.0: return
	var swinging:=foe.has("actor_attack") or foe.has("hero_swing")
	for i in 2:
		var u:=fposmod(phase+.5*i,1.0)
		var lift:=maxf(0.0,sin(u*TAU))
		var reach:=smoothstep(.0,.5,u)-.5 if u<.5 else 1.5-2.0*u
		var forward:=reach*PI/RAD_PER_METRE*weight
		var foot: Array=foe.parts.FootL if i==0 else foe.parts.FootR
		feet[i].position=foot[1]+Vector3(0,lift*.20*weight,forward)*step_scale
		feet[i].basis=Basis(Vector3.RIGHT,-lift*forward)*Basis.from_euler(foot[2])
		if not swinging:
			var hand: Array=foe.parts.HandL if i==0 else foe.parts.HandR
			hands[i].position=hand[1]+arm_axes[i]*Vector3(0,absf(forward)*.20,-forward*.78)
