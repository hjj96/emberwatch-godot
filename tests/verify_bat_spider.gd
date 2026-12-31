extends "res://tests/verify_mob_combat.gd"
## Follow the real hinges under both a committed attack and a cancelled one.
const DT:=1.0/60

func _flight() -> void:
	var a:=_spawn({"type":"flyer"},Vector2(0,-7))
	var b:=_spawn({"type":"flyer"},Vector2(2,-7))
	var different:=0
	var bank:=0.0
	for f in [a,b]: f.node.rotation.y=PI
	for i in 60:
		raid.elapsed+=DT
		var forward:=Vector2.DOWN.rotated(.035*i)
		for f in [a,b]:
			f.at+=forward*DT*2.0
			raid._pose(f,forward,DT*2.0,DT)
		bank=maxf(bank,absf(a.node.rotation.z))
		if absf(a.parts.WingL[0].rotation.z-b.parts.WingL[0].rotation.z)>.25: different+=1
	_check(different>15 and bank>.1,"bats march in lockstep or do not bank")
	var origin:Vector2=a.at
	var heading:=Vector2.DOWN
	var lift:float=a.lift
	a.bat_hunt={"start":raid.elapsed,"done":false}
	raid.elapsed+=raid.BAT_TELEGRAPH
	raid._pose(a,heading,0,DT)
	_check(a.parts.WingR[0].rotation.z>.90,"bat did not draw up its wings")
	for i in 15:
		raid.elapsed+=DT
		raid._pose(a,heading,0,DT)
	_check(a.parts.WingR[0].rotation.y<-.57 and a.node.rotation.x<-.27,"bat did not sweep wings back")
	_check(a.at==origin and a.lift==lift,"bat animation displaced target")
	var wing:Transform3D=a.parts.WingL[0].transform
	raid._pose(a,heading,0,0.0)
	_check(wing.is_equal_approx(a.parts.WingL[0].transform),"wing moved during pause")
	a.bat_hunt.done=true
	a.bat_hunt.climb=raid.elapsed
	for i in 20:
		raid.elapsed+=DT
		raid._pose(a,heading,0,DT)
	_check(a.node.rotation.x>.19,"no pull-up after dive")

func _guarded_fire() -> void:
	_clear_actors()
	g.position_xz=Vector2(8,6)
	var bat:=_spawn({"type":"flyer"},Vector2(0,-4))
	var panel:Dictionary=g.build.snap("wall",Vector2(0,-2),0)
	var key: String=g.build._finish_ground(panel,false)
	g.build.invalidate_index()
	_check(not key.is_empty(),"cannot place bat obstacle")
	if key.is_empty(): return
	var old:int=raid.fire
	bat.next=raid.elapsed
	# Only the flight to the opening takes longer. Keep the .80 s dive.
	for i in ceili((2.3/MAIN.MOVE_SPEED_SCALE+.80)/DT):
		raid.elapsed+=DT
		raid._bat(bat,DT)
		if bat.lift<1.6:
			_check(not g.build.blocking(bat.at,bat.at,maxf(0.,bat.lift-.17),bat.stats.radius,false),"bat dived into the wall")
		if raid.fire<old: break
	_check(raid.fire<old and absf(bat.at.length()-bat.hearth_reach)<.055,"bat did not bank into an open approach")
	g.build.records[key].node.queue_free()
	g.build.records.erase(key)
	g.build.invalidate_index()
	_clear_actors()

func _claws() -> void:
	var spider:=_spawn({"type":"brute"},Vector2(1,-6))
	spider.node.rotation.y=PI
	raid.elapsed=3.0
	var home:Vector2=spider.at
	raid._pose(spider,Vector2.DOWN,0.0,DT)
	var back:Node3D=spider.parts.Leg3[0]
	var front:Node3D=spider.parts.Leg0[0]
	var anchor:=back.global_transform
	spider.heavy_order={"start":3.0,"contact":3.50,"marker":null}
	raid.elapsed=3.35
	raid._pose(spider,Vector2.DOWN,0.0,DT)
	_check(spider.node.rotation.x>.3 and absf(front.rotation.z)>.7,"missing raised foreleg")
	_check(anchor.is_equal_approx(back.global_transform),"spider dragged its rear claws")
	raid.heavy_attacks.interrupt(spider,true)
	raid._pose(spider,Vector2.DOWN,0.0,DT)
	_check(absf(front.rotation.z)<.03,"cancelled spider still attacking")
	spider.strike=raid.elapsed
	raid._pose(spider,Vector2.DOWN,0.0,DT)
	_check(front.position.z<-.72 and spider.node.rotation.x<0,"claws did not close at contact")
	_check(spider.at==home,"spider animation moved hitbox")

func _run() -> void:
	fort=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	_open()
	raid.begin()
	g.arcade_horde.auto_spawn=false
	_flight()
	_guarded_fire()
	_claws()
	_clear_actors()
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	print("BAT SPIDER flight, dive, supports, lunge, interruption errors=",errors.size())
	quit(0 if errors.is_empty() else 1)
