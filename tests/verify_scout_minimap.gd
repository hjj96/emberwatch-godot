extends SceneTree
# Set EMBERWATCH_CAPTURE_DIR for the alert and active wave views.
var failed := false

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, detail: String) -> void:
	if not ok:
		failed = true
		push_error("Minimap / "+detail)

func capture(tag: String) -> void:
	var dir := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name()=="headless": return
	for i in 3: await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(dir.path_join("map-"+tag+".png"))==OK, tag)

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	var g: Node3D = fort.session
	g.updating = false
	var mode: Node = g.arcade_horde
	var radar: Control = mode.minimap
	check(is_equal_approx(radar.domain,52.0),"cropped projection radius")
	# The compass rim is 52 m from the fire. The imported coverage still
	# spans 208 m, so the four road ends lie halfway to its texture edges.
	for direction in [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]:
		var world: Vector2=direction*radar.domain
		check(radar.to_map(world).is_equal_approx(radar.MID+direction*radar.RADIUS),"road projection reaches rim")
		for step in 5:
			var uv: Vector2=(radar.to_map(direction*step*13)-radar.MID)/radar.RADIUS
			var pixel: Vector2i=radar._coverage_at(uv,Vector2i(1024,1024))
			var expected := Vector2i(512,512)+Vector2i(direction)*(step*64)
			check(pixel.distance_to(expected)<=1.0,"marker and terrain agree along the road")
	check(radar.is_visible_in_tree() and radar.mouse_filter==Control.MOUSE_FILTER_IGNORE,"passive and always on")
	check(radar.contacts.is_empty() and radar.fronts.size()==2 and
		radar.fronts.values().all(func(f): return f.level==2),"two incoming fronts before the first spawn")
	for p in [Vector2(5,-9), Vector2(-85,20), Vector2(102,-103), Vector2(-8,-16)]:
		var offset: Vector2 = radar.to_map(p)-radar.MID
		check(offset.length()<=radar.RADIUS+.01 and absf(p.angle_to(offset))<.001,"bearing and rim")
	g.engineering.spawn_switch.button_pressed = true
	g.now = mode.due-.7
	mode.hud()
	check(mode.approaches.cues.size()==2 and radar.fronts.size()==2,"two opening fronts")
	for warning in mode.approaches.cues:
		check(radar.fronts.values().any(func(f): return f.level==2 and f.dir.is_equal_approx(warning.at.normalized())), "warning bearing")
	await capture("incoming")
	g.siege.wave = 5
	g.siege.begin()
	g.now += .1 # Allow the next HUD sample.
	mode.hud()
	check(mode.approaches.cues.size()==4 and radar.fronts.size()==4,"four fronts from wave five")
	for side in 4:
		for i in 7:
			var at := Vector2.UP.rotated(side*PI*.5+sin(i*1.3)*.10)*(10.0+side*5.0+i*6.0)
			g.siege._spawn({"portal":side,"type":"orc","x":at.x,"z":at.y,"hp":42})
			g.siege.spawn_index+=1
	var boss: Dictionary = g.siege.enemies.back()
	boss.warlord = true
	g.now+=.2
	mode.hud()
	check(radar.contacts.size()==27 and radar.chiefs.size()==1 and radar.urgent,"all enemies and chief")
	check(radar.chiefs[0].is_equal_approx(radar.to_map(boss.at)),"chief pin")
	var represented: int = radar.pins.size()
	for pack: Dictionary in radar.groups: represented+=pack.count
	check(represented==27 and not radar.groups.is_empty(),"far lanes are grouped without losing contacts")
	if radar.markers: check(radar.markers.visible_instance_count==radar.pins.size(),"old contacts drawn behind groups")
	await capture("battle")
	g.siege.enemies[0].hp=0
	boss.at = Vector2(-7,6)
	radar.sample([])
	check(radar.contacts.size()==26 and radar.chiefs[0].is_equal_approx(radar.to_map(boss.at)),"motion and removal")
	# The hero has left the camp. A mob on top of the hero, a lone scout
	# at the fire and a boss inside a distant column must each stand out.
	g.position_xz=Vector2(23,0)
	var column:=Vector2(-39,12)
	for i in 28: g.siege.enemies[i].at=column+Vector2(i%4,i%3)*.42
	g.siege.enemies[1].at=Vector2(24,0)
	g.siege.enemies[2].at=Vector2(-1,4)
	radar.sample([])
	check(radar.pins.size()==2 and radar.nearest.is_equal_approx(radar.to_map(Vector2(24,0))),"hero and fire retain their own pins")
	check(radar.chiefs.size()==1 and radar.groups.size()==1 and radar.groups[0].count==24,"one group excludes boss, dead and close enemies")
	check(radar.groups[0].center.distance_to(radar.to_map(column))<2.,"group displaced")
	check(not radar.groups[0].box.grow(7.).has_point(radar.chiefs[0]),"boss hides its own escort count")
	# A damaged squad retains one pin but contributes only surviving fighters.
	for i in range(3,27): g.siege.enemies[i].units=10
	g.siege.enemies[3].units=7
	g.siege.enemies[0].units=10 # This squad is dead.
	g.siege.enemies[1].lab=true
	radar.sample([])
	check(radar.groups.size()==1 and radar.groups[0].count==237,"survivors in the distant column")
	mode.signals.sample(g)
	check(mode.signals.alive==239,"field count includes chief but excludes lab actor")
	g.engineering.refresh()
	check(g.engineering.headline.text.contains("240"),"engineer includes lab actor")
	mode.signals.record(1,g.now,10)
	mode.signals.record(1,g.now,11)
	check(mode.signals.pulse.get("count",0)==21,"two defeated squads in one pulse")
	await capture("column")
	g.siege.phase="lose"
	mode.hud()
	check(radar.contacts.is_empty() and radar.chiefs.is_empty() and radar.fronts.is_empty() and not radar.urgent and radar.groups.is_empty() and radar.pins.is_empty() and not radar.nearest.is_finite(),"end of run")
	fort._leave_live()
	await process_frame
	print("SCOUT MINIMAP two to four fronts, bearing, 28 contacts, chief, alert and cleanup ok=",not failed)
	quit(1 if failed else 0)
