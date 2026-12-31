extends "res://tests/verify_forge_abilities.gd"
## Exercise automatic fire, including the first frame, on the actual Frontier rigs.
const MOTION = preload("res://scenes/forge_motion.gd")

func _bearing(model: Dictionary) -> Vector2:
	var v: Vector3 = model.head.global_basis * Vector3.FORWARD.rotated(Vector3.UP,-model.bias)
	return Vector2(v.x,v.z).normalized()

func _step() -> void:
	raid.elapsed += STEP
	raid._turrets(STEP)
	raid.heavy.tick(STEP)
	c.tick()

func _arm(id: int, alt := false) -> Dictionary:
	reset(id,alt)
	axis = Vector2(1,1).normalized()
	var model := MOTION.fit(rig)
	# In XZ the positive angle of a Vector2 is a negative yaw in 3D.
	rig.node.rotation.y += (-axis).angle_to(_bearing(model))
	check(_bearing(model).dot(axis)<-.99999,"fixture not facing away")
	rig.last_shot = -100.0
	c.last_tick = raid.elapsed
	return model

func _behind(id: int, alt := false) -> void:
	var model := _arm(id,alt)
	enemy(4.8 if id==57 else 5.5,0,"flyer")
	if id==43 or (alt and id in [18,22]): enemy(5.5,1.62,"flyer")
	var installed: Transform3D = rig.node.global_transform
	var base: Node3D = model.get("Base",rig.node)
	var fixed := base.global_transform
	var travel := 0.0
	var max_step := 0.0
	var premature := false
	for i in 60:
		var yaw: float = model.head.rotation.y
		_step()
		var delta := absf(angle_difference(yaw,model.head.rotation.y))
		if i==0: check(delta>0.0 and delta<PI*STEP*.5,"did not ease into traverse")
		travel += delta
		max_step = maxf(max_step,delta)
		if rig.last_shot>0: break
		if not (raid.heavy.in_flight.is_empty() and raid.arcade_volley.bolts.is_empty() and
				raid.arcade_volley.assigned.is_empty() and c.pending.is_empty() and model.shot<0):
			premature = true
	check(not premature,"projectile or damage reserved during traverse")
	check(max_step<=PI*STEP+.00001,"jumped during automatic traverse")
	check(travel>2.8 and travel<=PI+.0001,"long way round or early launch")
	check(rig.last_shot==raid.elapsed and model.shot==raid.elapsed,"automatic launch missing")
	check(base.global_transform.is_equal_approx(fixed) and rig.node.global_transform==installed,"base moved")
	var forward := _bearing(model)
	check(raid.enemies.any(func(foe):
		return absf(forward.angle_to(foe.at-HOME))<.00001
	),"no enemy under weapon at release")

func _switch(id: int) -> void:
	var model := _arm(id)
	var distance := 4. if id==57 else 5.5 if id==19 else 7.
	var lost := enemy(minf(6.,distance),0,"flyer")
	for i in 12: _step()
	lost.hp = 0
	var replacement := enemy(distance,-3,"flyer")
	for i in 70:
		var yaw: float = model.head.rotation.y
		replacement.at = point(distance,-3+.06*i)
		_step()
		check(absf(angle_difference(yaw,model.head.rotation.y))<=PI*STEP+.00001,"snapped on retarget")
		if rig.last_shot>0: break
	check(rig.last_shot==raid.elapsed and absf(_bearing(model).angle_to(replacement.at-HOME))<.00001,
		"did not follow replacement through release")
	var released: float = rig.last_shot
	for i in 3: _step()
	check(released==rig.last_shot,"cooldown skipped")

func _packs(id: int) -> void:
	var model := _arm(id)
	# Two competing packs exchange which is nearest during one traverse.
	# Catapults should keep the moving centroid, other rigs the first orc.
	var first := enemy(6)
	var second := enemy(6,.65)
	var other := enemy(7,-3)
	var last := enemy(7,-3.65)
	for i in 65:
		first.at = point(6,.02*i)
		second.at = point(6,.65+.02*i)
		other.at = point(7 if i%8<4 else 5,-3)
		last.at = point(7 if i%8<4 else 5,-3.65)
		_step()
		if rig.last_shot>0: break
	var aim: Vector2 = first.at.lerp(second.at,.5) if id==2 else first.at
	check(rig.last_shot==raid.elapsed and absf(_bearing(model).angle_to(aim-HOME))<.00001,
		"oscillated between packs or fired using an old position")

func _lost_cluster() -> void:
	_arm(2)
	enemy(6)
	var second := enemy(6,.65)
	for i in 14: _step()
	second.at=point(10)
	for i in 65: _step()
	check(rig.last_shot<0 and raid.heavy.in_flight.is_empty(),"catapult fired at dispersed pack")
	# A single formation also stops qualifying if only one fighter survives.
	_arm(2)
	var formation := enemy(6)
	formation.units=2
	for i in 14: _step()
	check(rig.get("heavy_tracking",[])==[formation],"did not track a two-fighter squad")
	formation.units=1
	for i in 65: _step()
	check(rig.last_shot<0 and raid.heavy.in_flight.is_empty(),"catapult fired at the last survivor")

func _seam() -> void:
	var model := _arm(1)
	model.head.rotation.y = deg_to_rad(179)
	var destination := _bearing(model).rotated(deg_to_rad(-2))
	var start: float = model.head.rotation.y
	check(not MOTION.track(rig,destination,0.0) and start==model.head.rotation.y,"moved at zero delta")
	for i in 4: MOTION.track(rig,destination,STEP)
	check(_bearing(model).dot(destination)>.999999,"failed to cross the yaw seam")

func run() -> void:
	fort = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live(preload("res://scenes/main_mode.gd").MAP_ID,"arcade_horde")
	g = fort.session
	g.updating = false
	g.position_xz = Vector2(-2,1)
	raid = g.siege
	c = g.battle_forge.combat
	raid.begin()
	for id in range(1,96):
		_behind(id)
		if id in [18,22,28]: _behind(id,true)
		if id%12==0: await process_frame
	for id in [1,2,3,4,16,19,57,65]: _switch(id)
	for id in [1,2,3,4]: _packs(id)
	_lost_cluster()
	_seam()
	print("AUTOMATIC TRAVERSE ",g.map_id," checks=",checks," errors=",failures)
	fort._leave_live()
	await process_frame
	quit(0 if failures==0 else 1)
