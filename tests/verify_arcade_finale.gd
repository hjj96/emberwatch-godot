extends SceneTree

var errors:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool,what:String) -> void:
	if not ok:
		errors+=1
		push_error(what)

func run() -> void:
	var game:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(game)
	await process_frame
	for map in ["compact","frontier"]:
		game._open_live(map,"arcade_horde")
		var g:Node3D=game.session
		g.set_physics_process(false)
		g._set_play_focus(true)
		var mode:Node=g.arcade_horde
		check(mode.clock_text()=="Босс через 15:00","clock")
		for i in 270: g.tick(.025,Vector2.ZERO)
		var raid:Node=g.siege
		var wave:int=raid.wave
		check(raid.enemies.size()>0,"empty wave")
		for index in [1,0]:
			var panel:Control=g.engineering
			var before:float=g.now
			panel.toggle()
			panel.picks.camera.select(index)
			panel.picks.camera.item_selected.emit(index)
			await process_frame
			check(paused and g.now==before,"pause")
			panel.toggle()
			check(g.tactical_siege()==(index==0) and g.crosshair.visible==(index==1),"camera")
			check(g.cam.projection==(Camera3D.PROJECTION_PERSPECTIVE if index else Camera3D.PROJECTION_ORTHOGONAL),"projection")
			var count:int=g.build.records.size()
			g.build.choose("fence")
			for x in range(-9,10,2):
				g.position_xz=Vector2(x,7)
				g.yaw=0
				g.pitch=.43
				g._update_view(.025,true)
				if index==0:
					var pixel:Vector2=g.cam.unproject_position(Vector3(x,g.ground(Vector2(x,4)),4))
					root.warp_mouse(pixel)
					await process_frame
					g._tactical_aim()
				var p:Vector2=g.build.aim_point()
				if not mode.reason(g.build.snap("fence",p,0)).is_empty(): continue
				var click:=InputEventMouseButton.new()
				click.pressed=true
				click.button_index=MOUSE_BUTTON_LEFT
				g._unhandled_input(click)
				break
			check(g.build.records.size()==count+1 and raid.wave==wave,"placement "+str(index))
			await process_frame
		mode.boss_at=g.now+.1
		for i in 12: g.tick(.025,Vector2.ZERO)
		g._update_hud()
		await process_frame
		check(g.events.filter(func(e): return e.kind=="arcadeBoss").size()==1,"boss count")
		check(mode.banner.text.contains("ВОЖДЬ"),"boss HUD")
		raid._damage(mode.boss,2000,Vector2.ZERO)
		g.tick(.025,Vector2.ZERO)
		check(raid.phase=="win" and raid.fire>0,"victory")
		for final in [false,true]:
			game._open_live(map,"arcade_horde")
			g=game.session
			g.set_physics_process(false)
			check(g.arcade_horde.boss.is_empty() and g.arcade_horde.boss_at==900,"restart")
			if final: g.arcade_horde.boss_at=.01
			g.tick(.025,Vector2.ZERO)
			check(g.arcade_horde.boss.is_empty()!=final,"prep boss")
			g.siege.fire=0
			g.tick(.025,Vector2.ZERO)
			check(g.siege.phase=="lose","defeat")
		print("Finale ",map," errors=",errors)
	quit(1 if errors else 0)
