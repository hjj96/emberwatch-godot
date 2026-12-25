extends SceneTree
## Measure the travel of actual skinned vertices near the ground in a
## straight approach. Root movement or a fast animation alone cannot pass.
const Actor = preload("res://scenes/bestiary/bestiary_actor.gd")
const Roster = preload("res://scenes/bestiary/threat_roster.gd")
const SUPPORT := ["Foot","Boot","Shoe","Paw","RearPaw","FrontPaw","Tibia","Roots","Hock","Hoof","Pillar","Knee","Spike","Armrest"]
const STEP := 1.0/60.0
var errors := 0
var walkers := 0
var wheels := 0
var total := 0.0
var worst := 0.0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, why: String) -> void:
	if ok: return
	errors+=1
	push_error(why)

func supporting(name: String) -> bool:
	for prefix in SUPPORT:
		if name.begins_with(prefix): return true
	return false

# Find each sole from the bind mesh independently of the stride profiles.
func soles(model: Node3D) -> Dictionary:
	var mesh: MeshInstance3D=model._mesh
	var skin:=mesh.skin
	var data:=mesh.mesh.surface_get_arrays(0)
	var xyz: PackedVector3Array=data[Mesh.ARRAY_VERTEX]
	var slots: PackedInt32Array=data[Mesh.ARRAY_BONES]
	var joints:={}
	var lowest:={}
	for j in skin.get_bind_count():
		var joint:=skin.get_bind_name(j)
		if supporting(joint):
			joints[j]=model.rig.find_bone(joint)
			lowest[j]=INF
	for i in xyz.size():
		var j:=slots[4*i]
		if joints.has(j): lowest[j]=minf(lowest[j],xyz[i].y)
	var centres:={}
	var counts:={}
	for i in xyz.size():
		var j:=slots[4*i]
		if not joints.has(j) or lowest[j]*model.body_scale>.23 or xyz[i].y>=lowest[j]+.03: continue
		var b: int=joints[j]
		centres[b]=centres.get(b,Vector3.ZERO)+skin.get_bind_pose(j)*xyz[i]
		counts[b]=counts.get(b,0)+1
	for b in centres: centres[b]/=float(counts[b])
	return centres

func examine(id: String) -> void:
	var model:=Actor.new(id,0)
	root.add_child(model)
	var rig:=model.rig
	var points:=soles(model)
	var prev:={}
	var slip:=0.0
	var distance:=0.0
	var foe:={"strike":-8.0,"march_id":0}
	var speed: float=Roster.UNITS[id].speed
	var height:=.034*maxf(1.0,model.body_scale)
	var wheel:=rig.find_bone("Wheel0" if id=="55-grinder" else "Wheel-1Z-1")
	var radius:=(.245 if id=="55-grinder" else .303)*model.body_scale
	var rotation_sum:=0.0
	var advance:=0.0
	for i in 240:
		var d:=speed*STEP*(.55 if i>=120 and i<180 else 1.0)
		var prev_angle:=rig.get_bone_pose_rotation(wheel) if wheel>=0 else Quaternion.IDENTITY
		model.position.z-=d
		model.pose(foe,Vector2.UP,d,STEP,i*STEP)
		advance+=d
		if wheel>=0:
			rotation_sum+=prev_angle.angle_to(rig.get_bone_pose_rotation(wheel))
		for b in points:
			var p: Vector3=rig.global_transform*(rig.get_bone_global_pose(b)*points[b])
			if prev.has(b) and maxf(p.y,prev[b].y)<height:
				slip+=Vector2(p.x,p.z).distance_to(Vector2(prev[b].x,prev[b].z))
				distance+=d
			prev[b]=p
	if not points.is_empty():
		walkers+=1
		var fraction:=slip/maxf(.001,distance)
		total+=fraction
		worst=maxf(worst,fraction)
		check(distance>.2 and fraction<.21,"%s support slip %.3f over %.2f m"%[id,fraction,distance])
	if wheel>=0:
		wheels+=1
		check(absf(rotation_sum*radius-advance)<advance*.03,id+" wheel slip")
	var stopped:=model._stride
	model.pose(foe,Vector2.ZERO,0.0,STEP,4.0)
	check(stopped==model._stride,id+" stepping in place")
	model.hurt(4.0)
	check(model.player.current_animation==&"Hurt",id+" flinch")
	model.pose(foe,Vector2.ZERO,0.0,STEP,4.6)
	check(model.player.current_animation==&"Move" and model._stride==stopped,id+" lost gait phase after hit")
	model.free()

func run() -> void:
	for id in Roster.UNITS: examine(id)
	check(walkers==46 and wheels==2,"support coverage changed")
	print("BESTIARY STRIDE walkers=",walkers," wheeled=",wheels," mean_slip=",total/maxi(1,walkers)," max_slip=",worst," errors=",errors)
	quit(1 if errors else 0)
