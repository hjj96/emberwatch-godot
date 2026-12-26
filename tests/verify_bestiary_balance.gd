extends SceneTree
## Measure local joints at matched distances. The root turn, eyes and stride
## phase cannot count as leaning or settling.
const Actor = preload("res://scenes/bestiary/bestiary_actor.gd")
const Carriage = preload("res://scenes/bestiary/bestiary_carriage.gd")
const STEP:=1.0/60
var errors:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool, why:String) -> void:
	if ok: return
	errors+=1
	push_error(why)

func compare(a:Skeleton3D,b:Skeleton3D,id:String) -> float:
	var peak:=0.0
	for i in a.get_bone_count():
		var bone:=a.get_bone_name(i)
		if "Eye" in bone or "Gaze" in bone: continue
		var m:=a.get_bone_pose(i)
		var n:=b.get_bone_pose(i)
		check(m.is_finite() and n.is_finite(),id+" non-finite steering")
		peak=maxf(peak,maxf(m.basis.x.distance_to(n.basis.x),m.basis.y.distance_to(n.basis.y)))
	return peak

func examine(id:String) -> void:
	var a:=Actor.new(id,9)
	var b:=Actor.new(id,9)
	root.add_child(a)
	root.add_child(b)
	var foe:={"strike":-8.0}
	var speed:float=Actor.ROSTER.UNITS[id].speed
	for f in 20:
		var step:=speed*STEP
		var heading:=Vector2.UP.rotated(smoothstep(3,14,f)*1.7)
		a.pose(foe,heading,step,STEP,f*STEP)
		b.pose(foe,Vector2.UP,step,STEP,f*STEP)
	check(compare(a.rig,b.rig,id)>.045,id+" missing turn")
	check(is_equal_approx(a._stride,b._stride),id+" altered travel")
	for joint in a._gait._bones:
		check(a.rig.get_bone_global_pose(joint).is_equal_approx(b.rig.get_bone_global_pose(joint)),id+" displaced support")
	# Reset heading before testing the stop on a straight path.
	for f in range(20,99):
		a.pose(foe,Vector2.UP,speed*STEP,STEP,f*STEP)
		b.pose(foe,Vector2.UP,speed*STEP,STEP,f*STEP)
	check(compare(a.rig,b.rig,id)<.001,id+" lingering turn")
	var held:=a._stride
	for f in range(99,108):
		a.pose(foe,Vector2.UP,0,STEP,f*STEP)
	check(a._stride==held and compare(a.rig,b.rig,id)>.018,id+" no braking response")
	for f in range(108,186):
		a.pose(foe,Vector2.UP,speed*STEP,STEP,f*STEP)
		b.pose(foe,Vector2.UP,speed*STEP,STEP,f*STEP)
	check(compare(a.rig,b.rig,id)<.001,id+" accumulated drift after restart")
	if Carriage.HOVER.has(id):
		var wing:=a.rig.find_bone(Carriage.HOVER[id][0])
		var start:=a.rig.get_bone_pose_rotation(wing)
		var flap:=0.0
		for f in range(186,197):
			a.pose(foe,Vector2.UP,0,STEP,f*STEP)
			flap=maxf(flap,start.angle_to(a.rig.get_bone_pose_rotation(wing)))
		check(flap>.15,id+" froze wings on stopping")
		var hover:=a.rig.get_bone_pose_rotation(wing)
		a.pose(foe,Vector2.UP,.0008,STEP,197*STEP)
		check(hover.angle_to(a.rig.get_bone_pose_rotation(wing))<.055,id+" jumped to flying pose")
	a.free()
	b.free()

func run() -> void:
	for id in Actor.ROSTER.UNITS: examine(id)
	print("BESTIARY BALANCE models=",Actor.ROSTER.UNITS.size()," errors=",errors)
	quit(1 if errors else 0)
