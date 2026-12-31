extends "res://tests/verify_forge_abilities.gd"
## Live placement, focus, upgrades and all weapon profiles on Frontier.
## Set EMBERWATCH_CAPTURE_DIR and use a graphics driver for screenshots.

func _capture(tag: String) -> void:
	var dir:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name()=="headless": return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(dir.path_join("tower-range-"+tag+".png"))==OK,"capture "+tag)

func _view(distance: float,yaw:=0.) -> void:
	g.position_xz=HOME+Vector2.DOWN*distance
	g.pitch=.68
	g.yaw=yaw
	g._update_view(.016,true)
	g._update_hud()

func _cover_at(p: Vector2) -> float:
	var ring: Node3D=g.build.tower_range
	var tile:=Vector2i(((p-ring.center)*ring.TEXELS+Vector2.ONE*ring.width*.5).floor())
	return ring.heights[tile.y*ring.width+tile.x]

func _clear_scenery(kind: String) -> void:
	for prop: Dictionary in g.resources.values():
		if prop.type!=kind or prop.hp<=0 or not prop.has("hit_height"): continue
		var at:=Vector2(prop.x,prop.z)
		if at.distance_to(HOME)>g.build.tower_range.reach or _cover_at(at)>=0.: continue
		for i in int(prop.hp): g.scenery.hit(prop,"hero")
		g._update_hud()
		check(_cover_at(at)==0.,"destroyed "+kind+" still masks the shot")
		return
	check(false,"no nearby "+kind+" in cover map")

func _field() -> void:
	var b: Node3D=g.build
	var f: Node=g.battle_forge
	var ring: Node3D=b.tower_range
	f.clear_hand()
	_view(3)
	for id in f.LEVELS.BASES:
		f.grant_card(id)
		f.select_card(id)
		b.preview()
		g._update_hud()
		check(ring.visible and b.ghost.visible and ring.center==HOME and ring.reach>0.0,"preview %d"%id)
		check(f.card_count(id)==1 and not paused,"free, live preview")
		if id==2:
			check(is_equal_approx(ring.minimum,raid.heavy.CONFIG.catapult.min),"catapult dead zone")
			await _capture("preview")
		b.hide_selection()
		check(not ring.visible,"cancel preview")
	b.choose("wall")
	b.preview()
	check(not ring.visible,"barriers have no firing radius")
	b.hide_selection()
	var key: String=f.place_card(1,HOME)
	check(not key.is_empty(),"place first card")
	if key.is_empty(): return
	rig=b.records[key]
	_view(2)
	check(b.focused_id==key and ring.visible and ring.center==HOME and is_equal_approx(ring.reach,10.5),"center focus")
	check(_cover_at(Vector2.ZERO)==0.,"campfire masks the firing range")
	_view(2,PI*.5)
	check(not ring.visible,"looking away")
	_view(2)
	g.arcade_horde.grant_sections(1)
	var wall_id: String=g.arcade_horde.place("wall",HOME+Vector2(1,-2))
	check(not wall_id.is_empty(),"place cover")
	if not wall_id.is_empty():
		var wall: Dictionary=b.records[wall_id]
		var at: Vector2=b._at(wall)
		g._update_hud()
		check(_cover_at(at)>ring.TOP_OFFSET,"wall blocks bolts")
		g.pitch=.43
		g._update_view(.016,true)
		g._update_hud()
		check(ring.visible and b.focused_id==key,"third-person aim across the wall")
		await _capture("focus")
		g.canvas.hide()
		g.cam.position=Vector3(HOME.x,34,HOME.y+22)
		g.cam.look_at(Vector3(HOME.x,0,HOME.y))
		await _capture("overview")
		g.canvas.show()
		_view(2)
		check(raid.dismantle(wall),"remove cover")
		g._update_hud()
		check(_cover_at(at)==0.,"dismantling clears the line of fire")
	check(not g.resources.values().any(func(prop): return prop.type=="rock"),"removed rock masks range")
	var card:={"stat":"range","percent":50}
	f.grant_boost(card)
	check(f.apply_boost(key,card),"apply range modifier")
	g._update_hud()
	check(ring.visible and is_equal_approx(ring.reach,15.75),"in-place upgrade")
	rig.eclipse_until=raid.elapsed+1.
	g._update_hud()
	check(is_equal_approx(ring.reach,11.8125),"temporary eclipse")
	rig.erase("eclipse_until")
	check(preload("res://tests/tower_fixture.gd").upgrade(f,key),"level")
	g._update_hud()
	check(ring.visible and is_equal_approx(ring.reach,c.reach(b.records[key],16)),"level keeps bonus")
	# The nearest tree lies outside the starter's 15.75 m boosted radius.
	var extra:={"stat":"range","percent":100}
	f.grant_boost(extra)
	check(f.apply_boost(key,extra),"extend coverage to the forest")
	g._update_hud()
	_clear_scenery("tree")

func _all() -> void:
	var ring: Node3D=g.build.tower_range
	for id in range(1,96):
		reset(id)
		ring.present(g.build,rig,rig.node)
		check(ring.visible and ring.reach>ring.minimum and ring.indirect==(id in c.INDIRECT),"live targeting profile")
		if id>3: check(is_equal_approx(ring.reach,c.reach(rig,id)),"forge distance")
		var authored: float = c.ATTACKS[id][3] if id>3 else [0.,15.,14.,13.5][id]
		check(is_equal_approx(ring.reach,authored*.70),"70%% range for tower %d"%id)
		var muzzle: Vector3=ring.MOTION.muzzle(rig,Vector2.UP)
		check((ring.global_position+ring.muzzle).distance_to(muzzle)<.001,"muzzle matches combat")
		var forge: Node=g.battle_forge
		forge.armed={"target":rig.id,"card":{"stat":"size","percent":60},"info":{"total":60}}
		ring.present(g.build,rig,rig.node)
		if id in [1,6,16,23,26,33,39,40,58]:
			check(ring.footprints.x==0 and is_equal_approx(ring.footprints.y,raid.arcade_volley.graze_radius(1.6,id)),"single-projectile graze %d"%id)
		else: check(ring.footprints.y>ring.footprints.x,"growing attack footprint %d"%id)
		if id in [18,19,31,54,68]: check(ring.sample_shape==ring.Sample.STRIP,"line preview %d"%id)
		if id==57: check(ring.sample_shape==ring.Sample.PULSE,"volcanic pulse")
		forge.armed.clear()
		if id%12==0: await process_frame

func _across_camp() -> void:
	axis = -HOME.normalized()
	check(not raid.projectile_clear(raid._world(HOME,1.),raid._world(-HOME,1.),""),"ordinary sight crosses campfire")
	for id in [1,2,3,4,26,31]:
		reset(id)
		rig.last_shot = -100.
		# The cannon reaches 9.45 m. Both targets are beyond the fire.
		var target := enemy(9.)
		enemy(9.,.5) # Catapults need a group.
		check(AIM.wait_for_shot(raid,rig),"no shot across campfire")
		for i in 40:
			raid.elapsed += STEP
			raid.arcade_volley.tick(STEP)
			raid.heavy.tick(STEP)
			c.tick()
		check(target.hp<HP,"shot stopped at campfire")

func run() -> void:
	fort=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	g=fort.session
	g.set_physics_process(false)
	g.set_process_unhandled_input(false)
	g._set_play_focus(true)
	g.distance=5.2
	raid=g.siege
	c=g.battle_forge.combat
	await _field()
	await _all()
	_across_camp()
	fort._leave_live()
	fort.queue_free()
	await process_frame
	print("TOWER RANGE Frontier checks=",checks," errors=",failures)
	quit(0 if failures==0 else 1)
