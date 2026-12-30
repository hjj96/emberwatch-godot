extends SceneTree
## Frontier movement at each camera sampling distance. Track real skin vertices,
## excluding the eyes and world transform, so just sliding cannot pass.
const ROSTER = preload("res://scenes/bestiary/threat_roster.gd")
const STEP := 1.0/60.0
const RANGES := [58.0, 34.0, 8.0]
var game: Node3D
var battle: Node3D
var errors := 0
var min_frames := [60,60,60]
var min_travel := INF

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, why: String) -> void:
	if ok: return
	errors+=1
	push_error(why)

# Use a real vertex for each rigid joint. A change of position relative to
# a second joint distinguishes limb motion from a single rigid body bob.
func samples(model: Node3D, coarse := false) -> Dictionary:
	var mesh: MeshInstance3D=model._mesh
	var skin:=mesh.skin
	var data:=mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array=data[Mesh.ARRAY_VERTEX]
	var joints: PackedInt32Array=data[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array=data[Mesh.ARRAY_WEIGHTS]
	var result: Dictionary[int,Vector3]={}
	var indices:=PackedInt32Array()
	if coarse:
		var lod:=ImporterMesh.from_mesh(mesh.mesh)
		indices=lod.get_surface_lod_indices(0,lod.get_surface_lod_count(0)-1)
	for i in (indices.size() if coarse else vertices.size()):
		var v:=indices[i] if coarse else i
		if weights[4*v]<.999: continue
		var slot:=joints[4*v]
		var joint:=skin.get_bind_name(slot)
		if "Eye" in joint or "Gaze" in joint: continue
		var bone: int=model.rig.find_bone(joint)
		if bone<0: continue
		var offset:=skin.get_bind_pose(slot)*vertices[v]
		if not result.has(bone) or offset.length_squared()>result[bone].length_squared():
			result[bone]=offset
	return result

func points(model: Node3D, samples_by_bone: Dictionary) -> PackedVector3Array:
	var pts:=PackedVector3Array()
	var rig: Skeleton3D=model.rig
	var local:=model.global_transform.affine_inverse()*rig.global_transform
	for bone in samples_by_bone:
		pts.append(local*(rig.get_bone_global_pose(bone)*samples_by_bone[bone]))
	return pts

func shift(a: PackedVector3Array,b: PackedVector3Array) -> float:
	var d:=0.0
	for i in a.size():
		d=maxf(d,a[i].distance_squared_to(b[i]))
	return sqrt(d)

func examine(id: String, serial: int) -> void:
	battle._spawn({"portal":0,"type":ROSTER.UNITS[id].type,"bestiary":id,"x":0.0,"z":-26.0,"lab_tag":serial})
	var foe: Dictionary=battle.enemies.back()
	foe.goal=Vector2.ZERO
	foe.march_axis=Vector2.DOWN
	foe.march_lane=0.0
	var model: Node3D=foe.node
	var full:=samples(model)
	var far:=samples(model,true)
	check(full.size()>=2 and not far.is_empty() and model._mesh.is_visible_in_tree(),id+" missing skinned limbs")
	var cam: Camera3D=game.cam
	for i in RANGES.size():
		# Stress the most reduced geometry even when the renderer would
		# normally use a more detailed LOD at this distance.
		var anchors:=far if i==0 else full
		cam.global_position=model.global_position+Vector3(0,2,RANGES[i])
		cam.look_at(model.global_position+Vector3.UP)
		# Allow the camera distance poll to pick up each new range.
		for frame in 24: battle.tick(STEP)
		var prev:=points(model,anchors)
		var start:=prev
		var changed:=0
		var travel:=0.0
		var flex:=0.0
		var from: Vector2=foe.at
		for frame in 60:
			battle.tick(STEP)
			var current:=points(model,anchors)
			if shift(prev,current)>.0001: changed+=1
			travel=maxf(travel,shift(start,current))
			for j in range(1,start.size()):
				flex=maxf(flex,absf(start[j].distance_to(start[0])-current[j].distance_to(current[0])))
			prev=current
		var label:="%s %.0f m" % [id,RANGES[i]]
		check(model.player.current_animation==&"Move" and from.distance_to(foe.at)>.5,label+" approach interrupted")
		# At 34 m the actor is still in the overhead frame. A distant
		# sampling cadence there would freeze the legs every other tick.
		check(changed>=[6,55,55][i] and travel>.02,label+" frozen body, samples=%d travel=%.4f" % [changed,travel])
		# The coarsest LOD may keep just one rigid piece of the body.
		if i>0: check(flex>.002,label+" no articulation")
		min_frames[i]=mini(min_frames[i],changed)
		min_travel=minf(min_travel,travel)
	var last:=points(model,full)
	for frame in 15:
		battle.elapsed+=STEP
		battle._pose(foe,Vector2.ZERO,0.0,STEP)
	check(shift(last,points(model,full))<.0001,id+" walking in place")
	# Pan back to a walking enemy before its offscreen timer expires.
	# Its clock must keep counting distance during the skipped sample.
	if not model.skill:
		cam.global_position=model.global_position+Vector3(72.,2.,0.)
		var now:float=battle.elapsed+.5
		var distance:=.02
		for i in 3:
			now+=STEP
			model.position.z-=distance
			model.pose(foe,Vector2.UP,distance,STEP,now,i==2)
			var current:=is_equal_approx(model.player.current_animation_position,model._stride)
			check(current==(i!=1),id+" lost phase on camera re-entry at tick "+str(i))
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
	game.cam.make_current()
	battle=game.siege
	battle.begin()
	game.arcade_horde.auto_spawn=false
	var count:=0
	for id in ROSTER.UNITS:
		examine(id,count)
		count+=1
	check(count>=70,"incomplete roster")
	print("BESTIARY MOTION models=",count," min moving frames at ",RANGES," m=",min_frames," smallest movement=",min_travel," errors=",errors)
	host.queue_free()
	await process_frame
	quit(1 if errors else 0)
