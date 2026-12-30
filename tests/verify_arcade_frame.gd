extends SceneTree
# Run with --disable-vsync --resolution 1440x810 in the same graphics environment.
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var game:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(game)
	await process_frame
	print("FRAME_ENV resolution=",root.size," renderer=",DisplayServer.get_name()," gpu=",RenderingServer.get_video_adapter_name())
	for map in [preload("res://scenes/main_mode.gd").MAP_ID]:
		game._open_live(map,"arcade_horde")
		var g:Node3D=game.session
		g.updating=false
		# Keep the concentrated flank and packet routing identical between samples.
		g.arcade_horde.route_seed=28
		g.engineering.spawn_switch.button_pressed=true
		g.siege.wave=g.arcade_horde.PRESSURE.PEAK_WAVE
		g.siege.fire=100000
		g.recover_at=100000
		g.siege.begin()
		for i in 2000:
			g.tick(.025,Vector2.ZERO)
			if g.siege.enemies.size()>=200: break
		# Measure the same number of live bodies and towers on every build.
		for foe in g.siege.enemies: foe.hp=100000
		g.battle_forge.grant_base("turret",4)
		for pos in [Vector2(4,4),Vector2(-4,4),Vector2(4,-4),Vector2(-4,-4)]:
			g.battle_forge.place_base("turret",pos)
		if g.siege.enemies.size()!=200 or g.build.records.size()!=4:
			push_error("Expected 200 enemies and 4 towers on "+map)
			quit(1)
			return
		# Siege troops can break a basic ballista during these four seconds.
		# Give both sides a large HP pool for this fixed-load benchmark only.
		for tower in g.build.records.values():
			tower.max_hp=100000
			tower.hp=tower.max_hp
		var frames:Array[int]=[]
		var previous:=Time.get_ticks_usec()
		for i in 240:
			g.tick(.01666667,Vector2.ZERO)
			g._update_view(.01666667,true)
			g._update_hud()
			await process_frame
			var stamp:=Time.get_ticks_usec()
			if i>=40: frames.append(stamp-previous)
			previous=stamp
		if g.siege.enemies.size()!=200 or g.build.records.size()!=4 or g.build.records.values().any(func(row): return row.hp<=0):
			push_error("Roster changed during measurement on "+map)
			quit(1)
			return
		# Placing a tower card installs a forge rig. Count its shots as well
		# as the legacy base volley, and reject an idle fixture.
		var shots := 0
		var active_towers := {}
		for event in g.events:
			if event.kind in ["forgeLaunch","arcadeBoltLaunch"] and g.build.records.has(event.source):
				shots+=1
				active_towers[event.source]=true
		if shots==0:
			push_error("No live tower fired on "+map)
			quit(1)
			return
		frames.sort()
		print(map," active=",g.siege.enemies.size()," towers=",g.build.records.size()," median_us=",frames[100],
			" p95_us=",frames[189]," shots=",shots," firing=",active_towers.size())
		game._leave_live()
		await process_frame
	game.queue_free()
	await process_frame
	quit()
