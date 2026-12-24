extends SceneTree
## Controlled game-runtime rehearsal; only the timing/placement of the test orcs is staged.
var bad := 0
func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for map_id in ["compact","frontier"]:
		fort.menu.map_buttons[map_id].pressed.emit()
		fort.menu.mode_buttons["arcade_horde"].pressed.emit()
		var g: Node3D=fort.session
		g.updating=false
		var b: Node3D=g.siege
		var spot:=Vector2.INF
		var fence:=""
		for z in [-6,6,-8,8,10,-10]:
			var p:=Vector2(1,z)
			g.position_xz=p+Vector2.RIGHT*5
			if g.build._placement(g.build.snap("fence",p+Vector2(2,0),0),"",false)!="": continue
			if g.build._placement(g.build.snap("fence",p-Vector2(2,0),0),"",false)!="": continue
			var out:=Vector2(0,signf(z))
			if g._blocked(p+out*2.9,p+out*2.9,0,.4): continue
			fence=g.arcade_horde.place("fence",p)
			if fence!="": spot=p; break
		if not spot.is_finite(): push_error(map_id+" no test slot"); bad+=1; continue
		var out:=Vector2(0,signf(spot.y))
		var spawn:=spot+out*2.7
		b.begin()
		b.opening.queue=[]
		b._spawn({"portal":0,"type":"orc","x":spawn.x,"z":spawn.y})
		var enemy: Dictionary=b.enemies.back()
		enemy.goal=Vector2.ZERO
		for i in 180:
			g.tick(.025,Vector2.ZERO)
			if out.dot(enemy.at-spot)<-.52: break
		var detoured: bool=out.dot(enemy.at-spot)<-.52 and g.build.records[fence].hp==100 and g.events.any(func(e): return e.kind=="arcadeFenceDetour")
		# Close the two near shoulders, then send a new pack straight at the middle.
		enemy.node.queue_free()
		b.enemies.clear()
		g.progress.coins=18
		var left: String=g.arcade_horde.place("fence",spot-Vector2(2,0))
		var right: String=g.arcade_horde.place("fence",spot+Vector2(2,0))
		for i in 4:
			var start:=spot+out*(1.9+float(i)*.78)+Vector2((i%2)*.42,0)
			b.spawn_index=i+1
			b._spawn({"portal":0,"type":"orc","x":start.x,"z":start.y})
			b.enemies.back().goal=Vector2.ZERO
		b.spawn_index=0
		for i in 1100:
			g.tick(.025,Vector2.ZERO)
			if int(g.build.records.get(fence,{"hp":0}).hp)==0: break
			if i%45==0: await process_frame
		var broken: bool=left!="" and right!="" and int(g.build.records.get(fence,{"hp":0}).hp)==0 and g.events.any(func(e): return e.kind=="breach" and e.target==fence)
		var crossed:=false
		for i in 200:
			g.tick(.025,Vector2.ZERO)
			for foe in b.enemies:
				if out.dot(foe.at-spot)<-.52: crossed=true
			if crossed: break
		if not crossed: bad+=1
		var gold: int=g.progress.coins
		var replace: String=g.arcade_horde.place("fence",spot)
		var rebuilt: bool=replace!="" and replace!=fence and g.progress.coins==gold-5
		print("ARCADE FENCES ",map_id," detour=",detoured," breach=",broken," replace=",rebuilt)
		if not (detoured and broken and rebuilt): bad+=1
		fort._leave_live()
		await process_frame
	quit(0 if bad==0 else 1)
