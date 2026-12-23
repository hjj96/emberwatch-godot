extends SceneTree
# Run with --disable-vsync --resolution 1440x810 in the same graphics environment.
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var game:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(game)
	await process_frame
	for map in ["compact","frontier"]:
		game._open_live(map,"arcade_horde")
		var g:Node3D=game.session
		g.updating=false
		g.siege.wave=8
		g.siege.fire=100000
		g.recover_at=100000
		g.siege.begin()
		for i in 2000:
			g.tick(.025,Vector2.ZERO)
			if g.siege.enemies.size()>=150: break
		g.progress.coins=200
		for pos in [Vector2(4,4),Vector2(-4,4),Vector2(4,-4),Vector2(-4,-4)]:
			g.arcade_horde.place("turret",pos)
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
		frames.sort()
		print(map," active=",g.siege.enemies.size()," towers=",g.build.records.size()," median_us=",frames[100]," p95_us=",frames[189])
	quit()
