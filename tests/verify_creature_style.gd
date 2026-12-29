extends SceneTree
## Verify the actual Frontier skin at every imported LOD.
## Add -- --expect-baked after a clean import to require zero runtime remeshing.
const Actor = preload("res://scenes/bestiary/bestiary_actor.gd")
const Finish = preload("res://scenes/bestiary/style/finish.gd")
const Gaze = preload("res://scenes/bestiary/eye_rig.gd")
const Fade = preload("res://scenes/enemy_departure.gd")
var errors := 0
var count := 0
var baked := 0
var sockets := 0
var levels := 0
var before := 0
var after := 0
var id := ""

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> bool:
	if not ok:
		errors += 1
		push_error("Creature / "+id+" "+message)
	return ok

func inspect_level(stream: PackedInt32Array, eyes: PackedInt32Array, total: int) -> void:
	var visible := {}
	for i in stream:
		if i<0 or i>=eyes.size():
			check(false,"vertex index out of bounds")
			return
		if eyes[i]>=0: visible[eyes[i]] = true
	check(stream.size()%3==0 and visible.size()==total,"incomplete eye geometry")
	levels += 1

func inspect(obj: MeshInstance3D, total: int) -> void:
	var mesh := obj.mesh
	if not check(mesh.get_surface_count()==1,"split draw"): return
	var paint := obj.get_active_material(0) as ShaderMaterial
	if not check(paint!=null and paint.shader==Finish.PAINT,"missing paint shader"): return
	var colour := paint.get_shader_parameter(&"paint") as Texture2D
	var orm := paint.get_shader_parameter(&"orm") as Texture2D
	check(colour and orm and colour!=orm,"missing paint or ORM atlas")
	var fade := Fade.surface(paint,false)
	check(fade.get_shader_parameter(&"paint")==colour and fade.get_shader_parameter(&"carved"),"lost atlas at death")
	var source := ImporterMesh.from_mesh(mesh)
	var a := source.get_surface_arrays(0)
	var xyz: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var joints: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var mark: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
	var eyes := PackedInt32Array()
	eyes.resize(xyz.size())
	eyes.fill(-1)
	var binds := obj.skin.get_bind_count()
	var powered := {}
	for b in binds:
		if String(obj.skin.get_bind_name(b)).begins_with(Gaze.PREFIX): powered[b] = true
	if not check(mark.size()==xyz.size() and joints.size()==4*xyz.size(),"vertex layout"): return
	for i in xyz.size():
		if not check(xyz[i].is_finite() and normals[i].is_finite() and mark[i].is_finite(),"nonfinite geometry"): return
		var sum := 0.
		for k in range(i*4,i*4+4):
			if not check(joints[k]>=0 and joints[k]<binds,"unknown bone"): return
			sum += weights[k]
		if not check(absf(sum-1.)<.001,"skin weight"): return
		var bone := joints[4*i]
		if not check(powered.has(bone)==(mark[i].x>2.),"socket painted as body or vice versa"): return
		if mark[i].x>2.: eyes[i] = bone
	inspect_level(a[Mesh.ARRAY_INDEX],eyes,total)
	after += a[Mesh.ARRAY_INDEX].size()
	check(source.get_surface_lod_count(0)>0,"no LOD")
	for lod in source.get_surface_lod_count(0):
		inspect_level(source.get_surface_lod_indices(0,lod),eyes,total)

func run() -> void:
	for key: String in Actor.ROSTER.UNITS:
		id = key
		var actor := Actor.new(id,1)
		var base := (load(Actor._model_path(id)) as PackedScene).instantiate()
		var raw := base.find_child("Model",true,false) as MeshInstance3D
		check(raw.mesh!=actor._mesh.mesh and raw.mesh.get_aabb()==actor._body_bounds,"altered collision bounds")
		before += raw.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()
		if raw.has_meta(Finish.BAKED):
			baked += 1
			check(actor._mesh.mesh==raw.get_meta(Finish.BAKED),"rebuilt imported skin")
		inspect(actor._mesh,actor.eyes.eyes.size())
		sockets += actor.eyes.eyes.size()
		count += 1
		base.free()
		actor.free()
	id = "Frontier"
	check(after<=before,"combined triangle budget exceeded")
	if OS.get_cmdline_user_args().has("--expect-baked"):
		check(baked==count and Finish._cache.is_empty(),"runtime build after clean import")
	print("CREATURE STYLE models=",count," baked=",baked," eyes=",sockets," levels=",levels,
			" triangles=",before/3,"->",after/3," errors=",errors)
	quit(1 if errors else 0)
