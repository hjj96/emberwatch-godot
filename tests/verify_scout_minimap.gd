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
	await capture("battle")
	g.siege.enemies[0].hp=0
	boss.at = Vector2(-7,6)
	radar.sample([])
	check(radar.contacts.size()==26 and radar.chiefs[0].is_equal_approx(radar.to_map(boss.at)),"motion and removal")
	g.siege.phase="lose"
	mode.hud()
	check(radar.contacts.is_empty() and radar.chiefs.is_empty() and radar.fronts.is_empty() and not radar.urgent,"end of run")
	fort._leave_live()
	await process_frame
	print("SCOUT MINIMAP two to four fronts, bearing, 28 contacts, chief, alert and cleanup ok=",not failed)
	quit(1 if failed else 0)
