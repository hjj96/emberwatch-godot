extends SceneTree
## Controlled game-runtime rehearsal; only the timing/placement of the test orcs is staged.
var bad := 0
func _initialize() -> void: _run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		bad+=1
		push_error(message)

func _perimeter(fort: Node3D,kind: String,price: int,free: bool) -> void:
	fort._open_live()
	var g: Node3D=fort.session
	g.updating=false
	var mode: Node=g.arcade_horde
	var build: Node3D=g.build
	mode.infinite_sections=free
	var tag:="%s free=%s "%[kind,free]
	g.arcade_horde.sections=0 if free else price*24
	g.position_xz=Vector2(0,4)
	check(mode.reason(build.snap(kind,Vector2(1,-8),0))=="",tag+"nearest end within 12 m")
	check(not mode.reason(build.snap(kind,Vector2(1,-10),0)).is_empty(),tag+"reach limit")
	g.position_xz=Vector2(-7,6)
	check(mode.reason(build.snap(kind,Vector2(-3,12),0))=="",tag+"trunk has clearance")
	check(mode.reason(build.snap(kind,Vector2(-11,2),0))=="",tag+"old trunk still blocks the glade")
	g.position_xz=Vector2(-16,13)
	var tree: Dictionary=g.resources["tree-1"]
	check(mode.place(kind,Vector2(tree.x,tree.z))=="" and g.message=="Мешает дерево",tag+"cannot build through a tree")
	g.position_xz=Vector2(0,2)
	check(mode.reason(build.snap(kind,Vector2(11,4),0))=="",tag+"removed rock still blocks construction")
	check(mode.place(kind,Vector2(1,0))=="",tag+"camp protected")
	var ring:Array[Vector2]=[]
	for v in range(-5,6,2): ring.append(Vector2(v,-6))
	for v in range(-5,6,2): ring.append(Vector2(6,v))
	for v in range(5,-6,-2): ring.append(Vector2(v,6))
	for v in range(5,-6,-2): ring.append(Vector2(-6,v))
	for i in ring.size():
		var id: String=mode.place(kind,ring[i],floori(i/6.0))
		check(id!="",tag+"section %d at %s: %s"%[i+1,ring[i],g.message])
	check(build.records.size()==24 and g.arcade_horde.sections==0,tag+"full ring and cost")
	g._update_hud()
	check(g.readout.text.contains("∞" if free else "×0"),tag+"stock on last placement")
	print("PERIMETER ",tag,"sections=",build.records.size()," balance=",g.arcade_horde.sections)
	var dir:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if not free and not dir.is_empty() and DisplayServer.get_name()!="headless":
		g._update_view(.025,true)
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(dir.path_join(kind+"-perimeter.png"))==OK,tag+"capture")
	fort._leave_live()
	await process_frame

func _run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	preload("res://scenes/language.gd").select("ru")
	await process_frame
	for map_id in [preload("res://scenes/main_mode.gd").MAP_ID]:
		fort.menu.mode_buttons["arcade_horde"].pressed.emit()
		var g: Node3D=fort.session
		g.updating=false
		var b: Node3D=g.siege
		for player: Dictionary in g.data.meta.players.values():
			check(not player.items.has("fence"),"retired kit in player inventory")
		check(not g.build.SPECS.has("fence") and not g.build.models.has("fence") and
			not g.build.items.has("fence") and not g.build.find_child("Kit_fence",true,false),"retired kit in scene")
		g.build.choose("fence")
		check(g.build.selected=="" and not g.build.is_barrier("fence"),"retired build mode")
		g.arcade_horde.grant_sections(4)
		var spot:=Vector2.INF
		var wall:=""
		for z in [-6,6,-8,8,10,-10]:
			var p:=Vector2(1,z)
			g.position_xz=p+Vector2.RIGHT*5
			if g.build._placement(g.build.snap("wall",p+Vector2(2,0),0),"",false)!="": continue
			if g.build._placement(g.build.snap("wall",p-Vector2(2,0),0),"",false)!="": continue
			var out:=Vector2(0,signf(z))
			if g._blocked(p+out*2.9,p+out*2.9,0,.4): continue
			wall=g.arcade_horde.place("wall",p)
			if wall!="": spot=p; break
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
		var detoured: bool=out.dot(enemy.at-spot)<-.52 and g.build.records[wall].hp==g.build.records[wall].max_hp and g.events.any(func(e): return e.kind=="arcadeWallDetour")
		# Close the two near shoulders, then send a new pack straight at the middle.
		enemy.node.queue_free()
		b.enemies.clear()
		var left: String=g.arcade_horde.place("wall",spot-Vector2(2,0))
		var right: String=g.arcade_horde.place("wall",spot+Vector2(2,0))
		for i in 4:
			var start:=spot+out*(1.9+float(i)*.78)+Vector2((i%2)*.42,0)
			b.spawn_index=i+1
			b._spawn({"portal":0,"type":"orc","x":start.x,"z":start.y})
			b.enemies.back().goal=Vector2.ZERO
		b.spawn_index=0
		for i in 1800:
			g.tick(.025,Vector2.ZERO)
			if int(g.build.records.get(wall,{"hp":0}).hp)==0: break
			if i%45==0: await process_frame
		var broken: bool=left!="" and right!="" and int(g.build.records.get(wall,{"hp":0}).hp)==0 and g.events.any(func(e): return e.kind=="breach" and e.target==wall)
		var crossed:=false
		for i in 200:
			g.tick(.025,Vector2.ZERO)
			for foe in b.enemies:
				if out.dot(foe.at-spot)<-.52: crossed=true
			if crossed: break
		if not crossed: bad+=1
		var reserve: int=g.arcade_horde.sections
		var site: Dictionary=g.build.snap("wall",spot,0)
		check(g.build.wall_seconds_at(site)==3.0,"breach is contested")
		check(g.arcade_horde.place("wall",spot)=="" and g.arcade_horde.sections==reserve,"occupied breach must stay open")
		for foe: Dictionary in b.enemies:
			if foe.hp>0: b._damage(foe,foe.hp,foe.at,false)
		check(g.build.wall_seconds_at(site)==1.0,"dead enemies do not delay rebuilding")
		var replace: String=g.arcade_horde.place("wall",spot)
		var rebuilt: bool=replace!="" and replace!=wall and g.arcade_horde.sections==reserve-1
		print("ARCADE WALLS ",map_id," detour=",detoured," breach=",broken," replace=",rebuilt)
		if not (detoured and broken and rebuilt): bad+=1
		fort._leave_live()
		await process_frame
	for free in [false,true]:
		await _perimeter(fort,"wall",1,free)
	quit(0 if bad==0 else 1)
