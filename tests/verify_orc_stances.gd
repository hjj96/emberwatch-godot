extends SceneTree
## Compare the same stretch of terrain, pace and initial phase on real rigs.
const STEP := 1.0/60.0
const AT := Vector2(0,11)
var errors := 0

func _initialize() -> void: run.call_deferred()

func check(ok: bool, why: String) -> void:
	if not ok:
		errors+=1
		push_error(why)

func turns(foe:Dictionary)->void:
	var stance=foe.orc_stance
	var start:Vector2=foe.at
	foe.node.rotation.y=0.0
	foe.route=PackedVector2Array([start+Vector2.UP*.71,start+Vector2.UP*.71+Vector2.LEFT*2.0])
	foe.point=0
	for i in 12:
		stance.steer(foe,Vector2.UP,STEP*1.6,STEP,4.0+STEP*i,3.0)
	check(stance.inside>.40 and stance.ready>.62,"No look ahead at a corner near the hero")
	var glance:Vector2=stance.steer(foe,Vector2.RIGHT,.02,STEP,4.2,2.0)
	check(glance.dot(Vector2.UP)>.80,"Side contact spun the entire fighter in one frame")
	stance.steer(foe,Vector2.UP,0.0,STEP,4.2+STEP,2.0)
	check(stance.brace>.5 and foe.at==start,"Brake did not load the stance in place")
	foe.hero_swing={"aim":Vector2.LEFT}
	check(stance.steer(foe,Vector2.LEFT,.025,STEP,4.2+2*STEP,1.0)==Vector2.LEFT,"Attack aim inherited turn smoothing")
	foe.erase("hero_swing")
	foe.route=PackedVector2Array()

# A reach correction can move the root as quickly as normal travel.
# While a strike is locked the extra marching sway must still settle.
func brace(foe:Dictionary)->void:
	var stance=foe.orc_stance
	for key in ["wall_order","hero_swing"]:
		foe[key]={"aim":Vector2.UP}
		for i in 16:
			stance.restore()
			stance.sample(foe,.025,STEP,5.+i*STEP,1.)
		check(stance.pace<.04,key+" started a second shoulder swing")
		foe.erase(key)
		for i in 16:
			stance.restore()
			stance.sample(foe,.025,STEP,5.3+i*STEP,1.)
		check(stance.pace>.94,key+" held back the next step")
	stance.restore()

func run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	var g: Node3D=fort.session
	g.updating=false
	g.position_xz=AT+Vector2.UP*6.0
	var s: Node3D=g.siege
	var poses: Dictionary={}
	for entry in [{"type":"runner"},{"type":"orc"},{"type":"champion"},{"mage":true},{"thrower":true},{"archer":true}]:
		s._spawn(entry.merged({"type":"runner","portal":0,"x":AT.x,"z":AT.y,"hp":100,"palette":"Moss"}))
		var foe: Dictionary=s.enemies.back()
		foe.node.rotation.y=0.0
		var palm: Node3D=foe.parts.HandL[0]
		var weapon: Node3D=foe.parts.HandR[0]
		var body: Node3D=foe.parts.BodyPivot[0]
		var mean:=Vector4.ZERO
		for i in 120:
			s.elapsed=float(i)*STEP
			foe.at=AT+Vector2.UP*(i*.025)
			s._pose(foe,Vector2.UP,.025,STEP)
			if i>=30: mean+=Vector4(body.rotation.x,palm.position.y,weapon.rotation.x,weapon.position.z)/90.0
		check(foe.hp==100 and foe.at==AT+Vector2.UP*(119*.025),"acting moved the actor")
		var role: String=foe.orc_stance.role
		for other in poses:
			check(mean.distance_to(poses[other])>.09,"%s and %s share a marching pose"%[role,other])
		poses[role]=mean
		if role=="champion": brace(foe)
		if role!="archer": continue
		foe.bow_order={"start":2.0,"contact":2.71}
		var locked:=Quaternion.IDENTITY
		for i in 42:
			s.elapsed=2.0+i*STEP
			s._pose(foe,Vector2.UP,0,STEP)
			if i==36: locked=palm.quaternion
		check(palm.global_position.z<weapon.global_position.z-.32,"draw aims behind the shoulder")
		check(palm.quaternion.angle_to(locked)<.002,"held bow keeps rotating")
		var release:=weapon.position
		foe.erase("bow_order")
		foe.bow_release=2.71
		s.elapsed=2.76
		s._pose(foe,Vector2.UP,0,STEP)
		check(weapon.position.z<release.z-.1,"release lacks hand follow-through")
	check(poses.size()==6,"missing orc roles")
	# Common infantry can leave the close-up layer in a dense wave. A
	# second local player at their position must still get the full pose.
	var runner: Dictionary=s.enemies[0]
	var archer: Dictionary=s.enemies.back()
	g.position_xz=runner.at+Vector2.RIGHT*16.0
	s.planning_steps=true
	s._detail_scale2=7.5
	s._pose(runner,Vector2.UP,0,STEP)
	s._pose(archer,Vector2.UP,0,STEP)
	check(not runner.orc_stance.applied and archer.orc_stance.applied,"crowd detail took away ranged cues")
	g.crew.set_local(true)
	g.crew.at=runner.at+Vector2.LEFT*2.0
	s._pose(runner,Vector2.UP,0,STEP)
	check(runner.orc_stance.applied,"missing close gait near player two")
	s._detail_edge=Vector2.ONE
	s._view_space=Transform3D(Basis.IDENTITY,Vector3.RIGHT*40)
	s._pose(runner,Vector2.UP,0,STEP)
	check(not runner.orc_stance.applied,"off-screen gesture still active")
	s.planning_steps=false
	turns(runner)
	g.crew.set_local(false)
	print("ORC STANCES ",poses," errors=",errors)
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	quit(int(errors>0))
