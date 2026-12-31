extends "res://tests/verify_forge_abilities.gd"
## Exercise automatic acquisition and the normal flight/impact path on Frontier.

func _fire_once() -> void:
	rig.last_shot = -100.0
	check(AIM.wait_for_shot(raid,rig,STEP),"tower did not acquire the airborne target")
	rig.last_shot = 9000.0

func _step() -> void:
	raid.elapsed += STEP
	raid.arcade_volley.tick(STEP)
	raid.heavy.tick(STEP)
	c.tick()

# Pure fire and ice must make contact without inflicting direct damage.
# The drakkar's first pass is its ice path, before the independent volley.
func _contact(foe: Dictionary, id: int) -> bool:
	if id in c.ICE_TOWERS or id==62:
		return foe.hp==HP and foe.get("forge_ice",0.0)>raid.elapsed
	if id in c.FIRE_TOWERS:
		return foe.hp==HP and foe.get("forge_burn",0.0)>raid.elapsed
	return foe.hp<HP

func _catalogue(id: int, alt := false) -> void:
	reset(id,alt)
	if rig.is_empty():
		check(false, "unknown tower %d" % id)
		return
	enemy(4.8 if id==57 else 5.5,0,"flyer")
	if id == 43 or (alt and id in [18,22]):
		enemy(5.5,1.62,"flyer")
	_fire_once()
	var contact:=false
	for i in 84:
		_step()
		if not contact: contact=raid.enemies.any(func(foe): return _contact(foe,id))
	check(contact,"missing expected airborne impact, alternate=%s" % alt)

func _moving(id: int, branch := "") -> void:
	reset(id)
	rig.branch=branch
	var bat := enemy(9,0,"flyer")
	var body: Vector3 = raid.arcade_volley.aim_point(bat)
	check(body.is_equal_approx(raid._world(bat.at,bat.lift)), "aim above the bat's head")
	_fire_once()
	for i in 40:
		bat.at = point(9,STEP*i*5)
		bat.lift = maxf(.45,2.5-STEP*i*3)
		_step()
	check(_contact(bat,id),"missed crossing flyer during dive")
	check(raid.arcade_volley.bolts.is_empty() and raid.heavy.in_flight.is_empty(),"projectile never expired")

func _live_flight(id: int) -> void:
	reset(id)
	var bat := enemy(10,0,"flyer")
	rig.last_shot = -100.0
	var travel := 0.0
	var fired := false
	for i in ceili((AIM.MAX_TURN_SECONDS + 1.0)/STEP):
		var before: Vector2 = bat.at
		raid.tick(STEP)
		travel += before.distance_to(bat.at)
		if not fired and rig.last_shot >= 0.0:
			fired = true
			rig.last_shot = 9000.0 # Only count the first volley against this moving bat.
		if travel>1.0 and _contact(bat,id): break
	check(travel>1.0,"live bat didn't move")
	check(fired and _contact(bat,id),"auto-fire missed a live bat approaching the hearth")

func _minimum_range(id: int) -> void:
	reset(id)
	var near := enemy(.5,0,"flyer")
	near.lift = 1.1
	check(raid.heavy.closest_target(rig).is_empty(),"heavy artillery ignored minimum range")
	var farther := enemy(8,0,"flyer")
	_fire_once()
	for i in 40: _step()
	check(near.hp==HP and farther.hp<HP,"out-of-range bat blocked a valid target")

func _cover_and_range(id: int) -> void:
	reset(id)
	var bat := enemy(35,0,"flyer")
	rig.last_shot = -100.0
	check(not AIM.wait_for_shot(raid,rig,STEP) and rig.last_shot < 0, "fired outside maximum range")
	bat.at = point(7)
	bat.lift = 1.65
	rig.aim_again = 0.0
	rig.forge_probe = 0.0
	_fire_once()
	var cover := tower(point(4),4)
	cover.top = 10.0
	g.build.invalidate_index()
	for i in 40: _step()
	check(bat.hp == HP and not bat.has("forge_ice") and not bat.has("forge_burn"),"fired through cover placed during flight")
	check(raid.arcade_volley.assigned.is_empty() and raid.arcade_volley.promised.is_empty(),"blocked shot kept a damage reservation")

func _axe() -> void:
	reset(4)
	g.position_xz = point(3)
	g.yaw = raid._yaw(axis)
	var bat := enemy(3.6,0,"flyer")
	var behind := enemy(1.5,0,"flyer")
	var distant := enemy(7,0,"flyer")
	var high := enemy(4,0,"flyer")
	high.lift = 5.0
	check(g.attack(""),"could not start normal hero attack")
	check(bat.hp==HP,"axe hit before contact frame")
	g.tick(float(g.contact_at)-g.now+.001,Vector2.ZERO)
	check(bat.hp<HP and raid.last_axe_impacts.size()==1,"axe did not hit the flying bat")
	check(behind.hp==HP and distant.hp==HP and high.hp==HP,"axe ignored arc, height or range")
	reset(4)
	g.air=1.0
	bat=enemy(4.3,0,"flyer")
	var orc:=enemy(4,0)
	check(raid.axe(g.yaw)==1 and orc.hp==HP and bat.hp<HP,"jump strike failed to isolate air target")
	g.air=0.0
	reset(4)
	g.position_xz=point(-.88)
	bat=enemy(.88,0,"flyer")
	bat.lift=1.0
	check(raid.axe(g.yaw)==0 and bat.hp==HP,"axe crossed a tower")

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
	axis = Vector2(1,1).normalized()
	for id in range(1,96):
		_catalogue(id)
		if id in [18,22,28]: _catalogue(id,true)
		if id%12==0: await process_frame
	for id in [1,2,3,4,8,16,18,26,54]:
		_moving(id)
		_cover_and_range(id)
		_live_flight(id)
	for id in [2,3]: _minimum_range(id)
	for branch in ["control","power"]: _moving(1,branch)
	_axe()
	print("AIR COMBAT ",g.map_id," checks=",checks," errors=",failures)
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	quit(0 if failures==0 else 1)
