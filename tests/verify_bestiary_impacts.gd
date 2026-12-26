extends SceneTree
## Full roster. Compare actual skeleton poses against each unmodified glTF
## at contact, reverse the incoming blow and resample to catch pose drift.
const Actor = preload("res://scenes/bestiary/bestiary_actor.gd")
const Socket = preload("res://scenes/bestiary/melee_socket.gd")
var errors := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, message: String) -> void:
	if ok: return
	errors+=1
	push_error(message)

func snapshot(rig: Skeleton3D) -> Array[Transform3D]:
	var result: Array[Transform3D]=[]
	for i in rig.get_bone_count():
		result.append(rig.get_bone_pose(i))
	return result

func difference(a: Array[Transform3D], b: Array[Transform3D]) -> float:
	var delta:=0.0
	for i in a.size():
		if not b[i].is_finite(): return INF
		delta=maxf(delta,a[i].origin.distance_to(b[i].origin))
		for axis in 3: delta=maxf(delta,a[i].basis[axis].distance_to(b[i].basis[axis]))
	return delta

func examine(id: String) -> void:
	var model:=Actor.new(id,19)
	root.add_child(model)
	var rig:=model.rig
	var foe:={"bestiary":id,"node":model,"strike":-1.0,
		"actor_attack":{"start":.5,"contact":1.0,"end":1.39}}
	var start:=snapshot(rig)
	model.pose(foe,Vector2.ZERO,0,0,.5)
	var torso:=rig.get_bone_children(rig.find_bone(&"Motion"))[0]
	check(start[torso].is_equal_approx(rig.get_bone_pose(torso)),id+" snapped at wind-up")
	model.pose(foe,Vector2.ZERO,0,0,.81)
	var load_pose:=snapshot(rig)
	model.pose(foe,Vector2.ZERO,0,0,.81)
	check(difference(load_pose,snapshot(rig))<.0001,id+" accumulating wind-up")
	foe.strike=1.0
	model.pose(foe,Vector2.ZERO,0,0,1.0)
	var contact:=Socket.sample(foe)
	model.player.seek(model._impact,true)
	check(contact.distance_to(Socket.sample(foe))<.0001,id+" changed contact")
	model.rotation.y=PI/2
	var world:=model.transform
	model.hurt(1.12,Vector2.UP,1.0)
	model.pose(foe,Vector2.ZERO,0,0,1.21)
	var left:=snapshot(rig)
	model.pose(foe,Vector2.ZERO,0,0,1.21)
	check(difference(left,snapshot(rig))<.0001,id+" accumulating recoil")
	model.hurt(1.5,Vector2.DOWN,1.0)
	model.pose(foe,Vector2.ZERO,0,0,1.59)
	check(difference(left,snapshot(rig))>.07,id+" missing directional reaction")
	model.pose(foe,Vector2.ZERO,0,0,2.0)
	model.pose(foe,Vector2.ZERO,0,0,2.2)
	check(model.transform==world,id+" displaced gameplay root")
	check(difference(start,snapshot(rig))<.0001,id+" incomplete recovery")
	model.free()

func run() -> void:
	for id: String in Actor.ROSTER.UNITS: examine(id)
	print("BESTIARY IMPACTS models=",Actor.ROSTER.UNITS.size()," errors=",errors)
	quit(1 if errors else 0)
