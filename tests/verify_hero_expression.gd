extends SceneTree
## Compare the same live rig at both real Frontier speeds, then let it rest.
const DT:=1.0/60.0
var errors:=0

func _initialize()->void:
	run.call_deferred()

func check(ok:bool,reason:String)->void:
	if ok: return
	errors+=1
	push_error(reason)

func gait(g:Node3D,running:bool)->Vector3:
	var body:Node3D=g.motion_keys.BodyPivot[0]
	var wrist:Node3D=g.motion_keys.HandR[0]
	var beard:=g.actor.find_child("BeardLobe2",true,false) as Node3D
	var profile:=Vector3.ZERO
	for frame in 36:
		g.tick(DT,Vector2.RIGHT,running)
		g._update_view(DT)
		if frame>=20:
			profile+=Vector3(body.rotation.x,wrist.position.z,beard.rotation.x)
	return profile/16.0

func run()->void:
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	var g:Node3D=fort.session
	g.updating=false
	g.arcade_horde.due=INF
	g.position_xz=Vector2(-6.0,5.6)
	g.yaw=-PI*.5
	var walk:=gait(g,false)
	var sprint:=gait(g,true)
	check(sprint.x-walk.x>.17,"Walking already uses the sprint lean")
	check(walk.y-sprint.y>.11,"The axe did not trail on the sprint")
	check(sprint.z-walk.z>.045,"Beard stayed rigid")
	var eye:=g.actor.find_child("EyeL",true,false) as Node3D
	var head:Node3D=g.motion_keys.HeadPivot[0]
	var wrist:Node3D=g.motion_keys.HandR[0]
	var blink:=1.0
	var glance:=0.0
	var start:Vector2=g.position_xz
	for frame in 350:
		g.tick(DT,Vector2.ZERO)
		g._update_view(DT)
		blink=minf(blink,eye.scale.y)
		if frame>60: glance=maxf(glance,head.rotation.y)
	check(start.distance_to(g.position_xz)<.14,"Idle gesture moved the player")
	check(blink<.2 and eye.scale.y>.9 and glance>.19,"No blink, recovery or glance")
	check(wrist.position.y>g.motion_keys.HandR[1].y+.19,"No weapon check while idle")
	check(g.attack(""),"Idle gesture prevented the attack")
	for frame in 8:
		g.tick(DT,Vector2.ZERO)
		g._update_view(DT)
	check(wrist.position.z>g.motion_keys.HandR[1].z+.32 and absf(g.hero_motion.grip)<.08,"Gesture leaked into the strike")
	check_guest(fort,g)
	print("HERO EXPRESSION walk=",walk," sprint=",sprint," glance=",glance," blink=",blink," errors=",errors)
	fort.queue_free()
	await process_frame
	quit(1 if errors else 0)

func check_guest(fort: Node3D, g: Node3D) -> void:
	g.siege.phase="wave"
	var guest: Node3D=g.crew
	guest.set_local(true)
	guest.at=Vector2(1,6)
	guest.look=Vector2.UP
	var enemy: Dictionary=fort._rune_fixture(g,guest.at+Vector2.UP*1.72,"runner")
	enemy.hp=90
	var hand: Node3D=guest.parts.HandR[0]
	var rest: Vector3=guest.parts.HandR[1]
	guest.local_input(Vector2.ZERO,true)
	guest.tick(DT)
	var start: float=guest.wound_at
	g.now=start+.078
	guest.tick(.078)
	check(hand.position.y>rest.y+.26 and enemy.hp==90,"guest hit during wind-up")
	g.now=start+.15
	guest.tick(.072)
	check(hand.position.z>rest.z+.40 and enemy.hp==67,"guest blade missed contact frame")
	g.now=start+.8
	guest.tick(.1)
	check(hand.position.z<rest.z+.21 and enemy.hp==67,"guest stayed extended or hit twice")
	guest.set_local(false)
