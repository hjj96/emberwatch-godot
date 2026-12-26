extends SceneTree
## Measure the real cutting vertex in the attacker's frame. In particular
## HandR is not at the same bind angle on the skeleton and the two orc blades.
const Trails=preload("res://scenes/enemy_swing_trails.gd")
const STEP:=1.0/60.0
var errors:=0
var lateral:=0.0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok:bool, message:String) -> void:
	if ok: return
	errors+=1
	push_error(message)

func _test(b:Node3D, family:String, palette:String) -> void:
	b._spawn({"type":"runner" if family=="bone" else family,"bone":family=="bone","palette":palette,
		"hp":1000,"x":1.0,"z":-7.0,"portal":0})
	var foe:Dictionary=b.enemies.back()
	_check(foe.family==family,"Wrong family in contact fixture")
	var actor:Node3D=foe.node
	var hand:Node3D=foe.parts.HandR[0]
	var edge:=Trails.blade_edge(foe)
	for style in 3:
		var facing:=Vector2.UP.rotated(style*.79)
		actor.rotation.y=b._yaw(facing)
		var time:float=1.0+style
		foe.actor_attack={"armed":true,"style":style,"start":time-.35,"contact":time,"end":time+.25}
		var anchor:Vector2=foe.at
		b.elapsed=time-.12
		b._pose(foe,facing,0.0,STEP)
		var wind:=hand.to_global(edge)
		b.elapsed=time
		b._pose(foe,facing,0.0,STEP)
		var point:=hand.to_global(edge)
		var strike:=actor.to_local(point)
		lateral=maxf(lateral,absf(strike.x))
		_check(absf(strike.x)<.14 and strike.z< -1.14 and strike.z> -1.57 and strike.y>.78 and strike.y<1.38,
			"%s %s contact %s"%[family,style,strike])
		_check(wind.distance_to(point)>.4 and anchor==foe.at,"Static blade or root drift")
		b.elapsed=time+.26
		b._pose(foe,facing,0.0,STEP)
		_check(not foe.has("actor_attack"),"Pose did not clear on recovery")

func _run() -> void:
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	var g:Node3D=fort.session
	g.updating=false
	g.position_xz=Vector2(0,-5)
	for key in ["_runner_orc__Moss","_runner_orc__RedAsh","_champion_orc__"]:
		var source:Node3D=g.siege.cast[key]
		var wrist:=source.find_child("HandR*",true,false) as Node3D
		var fist:=wrist.find_child("HandMeshR*",true,false) as MeshInstance3D
		var palm:=wrist.to_local(fist.to_global(fist.get_aabb().get_center()))
		_check(palm.distance_to(Vector3(-.03,-.03,.38))<.10,"Handle missed the palm on "+key)
	_test(g.siege,"orc","Moss")
	_test(g.siege,"runner","RedAsh")
	_test(g.siege,"champion","Moss")
	_test(g.siege,"bone","Moss")
	print("ENEMY EDGES 4 rigs x 3 cuts, max lateral offset=",lateral,", errors=",errors)
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	quit(0 if errors==0 else 1)
