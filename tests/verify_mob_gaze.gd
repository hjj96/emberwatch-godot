extends SceneTree
## Real skinned models. Run both after a clean import and with the previous
## imported cache. Both paths must reuse one surface and one skin per species.
const ACTOR=preload("res://scenes/bestiary/bestiary_actor.gd")
const LOOK=preload("res://scenes/mob_gaze.gd")
const STEP:=1.0/60
var failures:=0
var count:=0
var turns:=0
var lights:=0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if ok: return
	failures+=1
	push_error("Mob gaze: "+message)

func _test(id: String) -> void:
	var mob:=ACTOR.new(id,1)
	var other:=ACTOR.new(id,8)
	root.add_child(mob)
	root.add_child(other)
	var rig:=mob.rig
	var mesh: MeshInstance3D=mob.actor.find_children("*","MeshInstance3D",true,false)[0]
	var twin: MeshInstance3D=other.actor.find_children("*","MeshInstance3D",true,false)[0]
	_check(mesh.mesh==twin.mesh and mesh.skin==twin.skin and mesh.mesh.get_surface_count()==1,id+" batching")
	var a:=mesh.mesh.surface_get_arrays(0)
	var joints: PackedInt32Array=a[Mesh.ARRAY_BONES]
	_check(ImporterMesh.from_mesh(mesh.mesh).get_surface_lod_count(0)>0,id+" missing LODs")
	_check(mob.eyes.eyes.size()>0,id+" no eyes")
	var poses: Array[Transform3D]=[]
	for eye in mob.eyes.eyes:
		var b: int=eye.bone
		var idx:=mesh.skin.get_bind_count()-mob.eyes.eyes.size()+poses.size()
		_check(rig.get_bone_name(b)==mesh.skin.get_bind_name(idx) and joints.has(idx),id+" invalid binding")
		var neutral:=rig.get_bone_global_rest(b)*mesh.skin.get_bind_pose(idx)
		_check(neutral.origin.length()<.0001 and neutral.basis.is_equal_approx(Basis.IDENTITY),id+" changed rest")
		poses.append(rig.get_bone_pose(b))
		if eye.turn: turns+=1
		else: lights+=1
	mob.eyes.apply(rig,Vector2(.86,.43))
	for i in mob.eyes.eyes.size():
		var b: int=mob.eyes.eyes[i].bone
		_check(not rig.get_bone_pose(b).is_equal_approx(poses[i]),id+" fixed control")
		_check(other.rig.get_bone_pose(b).is_equal_approx(poses[i]),id+" coupled another actor")
	var foe: Dictionary={"strike":-1.0}
	var low:=1.0
	var high:=-1.0
	for tick in range(0,181,3):
		mob.pose(foe,Vector2.UP,.04,STEP*3,tick*STEP)
		low=minf(low,mob._gaze.x)
		high=maxf(high,mob._gaze.x)
		_check(mob._gaze.is_finite() and mob._gaze.length_squared()<=1.0001,id+" gaze range")
	_check(high-low>.3,id+" idle variation")
	var prior:=mob._gaze
	mob.pose(foe,Vector2.RIGHT,0,0,3.0)
	_check(mob._gaze==prior,id+" changed on pause")
	foe.hero_swing={"start":3.0,"contact":3.7}
	for tick in range(1,11): mob.pose(foe,Vector2.RIGHT,0,STEP,3.0+tick*STEP)
	_check(mob._gaze.x>.24 and mob.player.current_animation==&"Attack",id+" track swing")
	mob.hurt(3.21)
	mob.pose(foe,Vector2.UP,0,STEP,3.23)
	_check(mob.player.current_animation==&"Hurt",id+" lost hurt clip")
	mob.die()
	for i in mob.eyes.eyes.size():
		var b: int=mob.eyes.eyes[i].bone
		_check(rig.get_bone_pose(b).is_equal_approx(poses[i]),id+" death reset")
	mob.free()
	other.free()
	count+=1

func _run() -> void:
	_check(LOOK.offset(1,1,Vector2.ZERO,false)!=LOOK.offset(1,2,Vector2.ZERO,false),"same crowd phase")
	for key in ACTOR.ROSTER.UNITS:
		_test(key)
		if count%7==0: await process_frame
	_check(count==70 and turns==77 and lights==82,"coverage of pupils and glowing eyes")
	print("MOB GAZE models=",count," pupils=",turns," light eyes=",lights," failures=",failures)
	quit(0 if failures==0 else 1)
