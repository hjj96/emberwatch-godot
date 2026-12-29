extends SceneTree
## Measure the visible pieces, not the empty pivots that used to move on
## their own. Both the individual meshes and crowd batches must walk.
const Rig = preload("res://scenes/skeleton_rig.gd")
const Batch = preload("res://scenes/horde_render.gd")
const Portrait = preload("res://scenes/bestiary/style/rigid_faces.gd")
const STEP := 1.0/60
var errors := 0
var game: Node3D
var battle: Node3D

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, why: String) -> void:
	if ok: return
	errors+=1
	push_error(why)

func surfaces(template: Node3D) -> Dictionary:
	var raw: Node3D=load("res://assets/enemy-cast.glb").instantiate()
	var baked: MeshInstance3D=raw.find_child("Skeleton bone and cloth*",true,false)
	var result:={}
	var indices:=0
	var vertices:=0
	var enamel: ShaderMaterial
	for key in Rig.JOINTS:
		var part:=template.find_child("Skeleton"+key,true,false) as MeshInstance3D
		check(part!=null,"Missing skeleton geometry "+key)
		if not part: continue
		var mesh:=part.mesh as ArrayMesh
		indices+=mesh.surface_get_array_index_len(0)
		vertices+=mesh.surface_get_array_len(0)
		check(mesh.surface_get_material(0)==baked.get_active_material(0),"Base material "+key)
		var finish := part.get_active_material(0) as ShaderMaterial
		if not enamel: enamel = finish
		check(finish and finish==enamel and finish.shader==Portrait.HIDE and
			finish.get_shader_parameter(&"surface")==Portrait.Surface.SKELETON and
			finish.get_shader_parameter(&"painted"),"Shared skeleton finish "+key)
		check(mesh.surface_get_format(0)&Mesh.ARRAY_FORMAT_COLOR!=0,"Vertex colors "+key)
		check(ImporterMesh.from_mesh(mesh).get_surface_lod_count(0)>0,"Missing LOD "+key)
		result[key]=mesh
	check(indices==baked.mesh.surface_get_array_index_len(0),"Lost or duplicated triangles")
	check(vertices==baked.mesh.surface_get_array_len(0),"Lost or duplicated vertices")
	raw.free()
	return result

# Use the actual per-detail mesh, batch joint index and bind transform.
func render_parts(model: Node3D, meshes: Dictionary) -> Dictionary:
	var parts:={}
	if model.has_meta(&"crowd_skin"):
		var skin=model.get_meta(&"crowd_skin")
		var joints: Array=model.get_meta(&"crowd_joints")
		for i in skin.meshes.size():
			var key=meshes.find_key(skin.meshes[i].mesh)
			if key==null: continue
			check(skin.names[skin.indices[i]-1]==key and skin.indices[i]>0,"Wrong pivot "+key)
			parts[key]=[joints[skin.indices[i]],skin.offsets[i],meshes[key].get_aabb().get_center()]
	else:
		for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
			var key=meshes.find_key(part.mesh)
			if key!=null and part.is_visible_in_tree():
				parts[key]=[part,Transform3D.IDENTITY,part.mesh.get_aabb().get_center()]
	return parts

func sample(model: Node3D, parts: Dictionary) -> Dictionary:
	var inv:=model.global_transform.affine_inverse()
	var positions:={}
	for key in parts:
		var p: Array=parts[key]
		positions[key]=inv*p[0].global_transform*p[1]*p[2]
	return positions

func walk(meshes: Dictionary, batch: bool) -> void:
	battle._spawn({"type":"runner","bone":true,"x":0.0,"z":-26.0,"portal":0,"lab_tag":1})
	var foe: Dictionary=battle.enemies.back()
	foe.goal=Vector2.ZERO
	foe.march_axis=Vector2.DOWN
	foe.march_lane=0.0
	var model: Node3D=foe.node
	var start: Vector2=foe.at
	check(model.has_meta(&"crowd_skin")==batch,"Unexpected renderer")
	var parts:=render_parts(model,meshes)
	check(parts.has_all(Rig.JOINTS),"Incomplete skeleton")
	if parts.has_all(Rig.JOINTS):
		var bounds:={}
		var left_leads:=false
		var right_leads:=false
		for i in 100:
			game.tick(STEP,Vector2.ZERO)
			if batch: battle.horde_render._draw_skins()
			if i<12: continue
			var pose:=sample(model,parts)
			for key in pose:
				if not bounds.has(key): bounds[key]=AABB(pose[key],Vector3.ZERO)
				bounds[key]=bounds[key].expand(pose[key])
			var feet: float=pose.FootL.z-pose.FootR.z
			var hands: float=pose.HandL.z-pose.HandR.z
			if feet>.42 and hands<-.22: left_leads=true
			if feet<-.42 and hands>.22: right_leads=true
		check(start.distance_to(foe.at)>1.0 and left_leads and right_leads,"No alternating steps and counter-swing")
		for side in ["FootL","FootR"]: check(bounds[side].size.y>.12,"Boot never lifted "+side)
		for key in ["Chest","Head"]: check(bounds[key].size.length()>.025,"Rigid "+key)
		var rest: Dictionary
		for i in 90:
			battle.elapsed+=STEP
			battle._pose(foe,Vector2.ZERO,0.0,STEP)
			if i==74: rest=sample(model,parts)
		var stopped:=sample(model,parts)
		for key in rest:
			check(rest[key].distance_to(stopped[key])<.003,"Walking in place "+key)
		print("SKELETON batch=",batch," native=",foe.has("native_gait")," boot travel=",bounds.FootL.size)
	battle.enemies.clear()
	model.free()

func run() -> void:
	var host: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._open_live()
	game=host.session
	game.set_physics_process(false)
	game.position_xz=Vector2(12,5)
	battle=game.siege
	battle.begin()
	game.arcade_horde.auto_spawn=false
	var template: Node3D=battle.cast[Rig.KEY]
	var meshes:=surfaces(template)
	var group: Node3D=battle.horde_render
	if not group:
		group=Batch.new()
		group.accelerated=battle.horde_kernel!=null
		battle.add_child(group)
		group.prepare(template,template.get_parent(),battle._motion_parts(template))
	battle.horde_render=null
	walk(meshes,false)
	battle.horde_render=group
	walk(meshes,true)
	print("SKELETON MOTION errors=",errors)
	host.queue_free()
	await process_frame
	quit(1 if errors else 0)
