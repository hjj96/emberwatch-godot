extends SceneTree
## The same stride can be sampled twice, interrupted, or paused by a crowd.
## Measure local joints so world movement, eye tracking and camera cannot pass.
const Actor = preload("res://scenes/bestiary/bestiary_actor.gd")
const Roster = preload("res://scenes/bestiary/threat_roster.gd")
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if ok: return
	errors+=1
	push_error(message)

func joints(rig: Skeleton3D) -> PackedVector3Array:
	var pts:=PackedVector3Array()
	for i in rig.get_bone_count():
		var bone:=rig.get_bone_name(i)
		if "Eye" in bone or "Gaze" in bone: continue
		var m:=rig.get_bone_pose(i)
		pts.append(m.origin)
		pts.append(m.basis.x)
		pts.append(m.basis.z)
	return pts

func change(a: PackedVector3Array, b: PackedVector3Array) -> float:
	var delta:=0.0
	for i in a.size():
		delta=maxf(delta,a[i].distance_to(b[i]))
	return delta

# Mallet centres and drum radius are in unscaled local mesh metres.
# The hands alternate rather than lowering both sticks simultaneously.
func drum(model: Actor) -> void:
	var rig:=model.rig
	for beat in 2:
		model._sample(&"Move",(.05+.5*beat)*.8)
		var inverse:=rig.get_bone_global_pose(rig.find_bone(&"Drum")).affine_inverse()
		for hand in 2:
			var grip:=rig.get_bone_global_pose(rig.find_bone(&"GripR" if hand==0 else &"GripL"))
			var tip:=inverse*(grip*Vector3(.072 if hand==0 else -.072,.427,-.126))
			if hand==beat:
				check(absf(tip.y-.30)<.025 and Vector2(tip.x,tip.z).length()<.30,"stick missed drum")
			else:
				check(tip.y>.42,"second stick should be lifted")

func examine(id: String) -> void:
	var model:=Actor.new(id,1)
	root.add_child(model)
	var foe:={"strike":-8.0}
	var phase:=model._stride
	var walk:=joints(model.rig)
	model._sample(&"Move",phase)
	check(change(walk,joints(model.rig))<.0001,id+" offset accumulated on resample")
	for frame in 60:
		model.pose(foe,Vector2.ZERO,0,1.0/60,frame/60.0)
	check(model._stride==phase,id+" idle advanced travel")
	check(change(walk,joints(model.rig))>.005,id+" fully frozen on a long pause")
	model.hurt(1.0)
	# Let the recovery blend finish before comparing the resumed stride.
	for frame in range(1,39):
		model.pose(foe,Vector2.ZERO,0,1.0/60,1.0+frame/60.0)
	check(change(walk,joints(model.rig))<.0001,id+" idle or flinch leaked into stride")
	if id=="01-drummer": drum(model)
	model.free()

func run() -> void:
	for id in Roster.UNITS: examine(id)
	print("BESTIARY CARRIAGE models=",Roster.UNITS.size()," errors=",errors)
	quit(1 if errors else 0)
