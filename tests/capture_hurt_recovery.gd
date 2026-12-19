extends SceneTree
## Close gameplay views of actual enemy attacks. No animation offsets, impact
## flags or event payloads are injected by this capture.

const FORT=preload("res://scenes/fort.tscn")
var out:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
var dt:=1.0/60.0
var require_reaction:=OS.get_environment("EMBERWATCH_REQUIRE_REACTION")=="1"

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if out.is_empty() or not DirAccess.dir_exists_absolute(out):
		push_error("Set EMBERWATCH_CAPTURE_DIR to an existing folder."); quit(1); return
	var game:Node3D=FORT.instantiate()
	root.add_child(game)
	await process_frame
	for take:Dictionary in [
		{"name":"side","style":&"side","family":"runner","offset":Vector2(-1.04,-.35),"angle":2.04},
		{"name":"rising","style":&"rising","family":"bone","offset":Vector2(.91,-.44),"angle":-2.08},
		{"name":"heavy","style":&"overhead","family":"champion","offset":Vector2(-.36,-1.05),"angle":2.23}
	]:
		game._open_live("frontier","normal")
		var g:Node3D=game.session
		g.updating=false
		g.canvas.hide()
		g.position_xz=Vector2(4.0,-5.7)
		g.crew.at=Vector2(-12.0,13.5)
		for guard in g.garrison.guards:
			guard.at=Vector2(-14.0,11.0)
			guard.home=guard.at
		g.yaw=0.0
		var siege:Node3D=g.siege
		siege.wave=2
		siege.begin()
		var future:Dictionary=siege.opening.queue.front().duplicate()
		future.startAt=99.0
		siege.opening={"queue":[future],"cap":2}
		var loc:Vector2=g.position_xz+take.offset
		var entry:Dictionary={"type":take.family,"portal":0,"x":loc.x,"z":loc.y,"rank":0,"hp":170}
		if take.family=="bone": entry.bone=true
		siege._spawn(entry)
		siege.spawn_index+=1
		var unit:Dictionary=siege.enemies.back()
		unit.stats=unit.stats.duplicate()
		unit.stats.speed=0.0
		unit.next=.28
		unit.node.rotation.y=atan2(take.offset.x,take.offset.y)
		var hp:int=g.hp
		var trace:Array=[]
		var dust_peak:=0
		for i in range(55):
			g.tick(dt,Vector2.ZERO)
			g.tick(dt,Vector2.ZERO)
			if g.hp<hp: unit.next=60.0
			g._update_view(dt*2.0)
			if is_instance_valid(g.melee_fx): dust_peak=maxi(dust_peak,g.melee_fx.dust.size())
			_close_up(game,g,float(take.angle),i)
			await RenderingServer.frame_post_draw
			var img:Image=root.get_texture().get_image()
			if not img or img.is_empty(): push_error("No gameplay frame"); quit(2); return
			if img.save_jpg(out.path_join("%s-%04d.jpg"%[take.name,i]),.94)!=OK:
				push_error("Could not save gameplay frame"); quit(3); return
			trace=g.events.filter(func(e): return e.kind in ["heroHit","heroContact","enemyMeleeContact"])
		if g.hp>=hp or not trace.any(func(e): return e.kind=="enemyMeleeContact" and e.get("hit",false) and e.get("style")==take.style):
			push_error("Real enemy contact missing for %s: %s"%[take.name,trace]); quit(1); return
		if require_reaction and (trace.filter(func(e): return e.kind=="heroContact").size()!=1 or dust_peak<1):
			push_error("Expected one visual impact and at least one footfall: %s, dust=%d"%[trace,dust_peak]); quit(1); return
		print("HURT CAPTURE ",take.name," hp=",hp,"→",g.hp," peak ground FX=",dust_peak," contacts=",trace)
		game._leave_live()
		await process_frame
	quit(0)

func _close_up(game:Node3D,g:Node3D,angle:float,frame:int) -> void:
	var cam:Camera3D=game.cam
	var at:Vector2=g.position_xz
	var y:float=g.ground(at)
	var focus:=Vector3(at.x-.43,y+1.00,at.y-.46)
	var radius:=4.45-.18*minf(1.0,float(frame)/42.0)
	cam.fov=49.0
	cam.position=focus+Vector3(sin(angle)*radius,1.31,cos(angle)*radius)
	cam.look_at(focus,Vector3.UP)
