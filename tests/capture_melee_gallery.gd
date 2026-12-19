extends SceneTree

var Ember = load("res://scenes/fort.tscn")
var out := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
var sample_count := 42
var physics := 1.0/60
var names := ["side","rising","overhead","orc","bone"]

func _initialize() -> void:
	run.call_deferred()

func _layout(game: Node3D) -> Node3D:
	game._open_live("frontier","normal")
	var g: Node3D=game.session
	g.updating=false
	g.canvas.hide()
	g.position_xz=Vector2(4.0,-5.7)
	g.crew.at=Vector2(-12.0,13.5)
	# Leave nodes alive and merely move test actors outside the action.
	for row in g.garrison.guards:
		row.at=Vector2(-14.0,11.0)
		row.home=row.at
	g.yaw=0.0
	g.siege.wave=2
	g.siege.begin()
	var last: Dictionary=g.siege.opening.queue.front().duplicate()
	last.startAt=99.0
	g.siege.opening={"queue":[last],"cap":20}
	return g

func foe(g: Node3D, at: Vector2, bone: bool, dangerous: bool) -> Dictionary:
	var s: Node3D=g.siege
	var entry: Dictionary={"type":"runner","portal":0,"x":at.x,"z":at.y,"rank":2 if bone else 0,"hp":170}
	if bone: entry.bone=true
	s._spawn(entry)
	s.spawn_index+=1
	var f: Dictionary=s.enemies.back()
	# Fixed starting distance and deterministic entry; impact, movement and
	# damage are still processed by production physics and animation.
	f.stats=f.stats.duplicate()
	f.stats.speed=0.0
	f.next=0.0 if dangerous else 90.0
	f.march_id=2 if bone else 0
	f.node.rotation.y=PI
	return f

func cam_frame(game: Node3D,g: Node3D,i: int,mode: int) -> void:
	g._update_view(physics*2)
	var camera: Camera3D=game.cam
	var at: Vector2=g.position_xz
	var height: float=g.ground(at)
	var focus:=Vector3(at.x,height+1.025,at.y-.88)
	var angle: float=.96+float(i)*.0018
	var radius: float=4.8 if mode<=2 else 4.3
	camera.fov=49.0
	camera.position=focus+Vector3(sin(angle)*radius,2.0,cos(angle)*radius)
	camera.look_at(focus,Vector3.UP)

func run() -> void:
	var game: Node3D=Ember.instantiate()
	root.add_child(game)
	await process_frame
	if out.is_empty() or not DirAccess.dir_exists_absolute(out):
		push_error("Set EMBERWATCH_CAPTURE_DIR to an existing folder."); quit(1); return
	for take in range(names.size()):
		var g: Node3D=_layout(game)
		await process_frame
		var s: Node3D=g.siege
		for _prep in range(mini(2,take) if take<=2 else 0):
			if not g.attack(""):
				push_error("Warmup strike rejected"); quit(1); return
			while g.now<g.attack_at+.046:
				g.tick(physics,Vector2.ZERO)
				g._update_view(physics)
		var primary: Dictionary=foe(g,g.position_xz+Vector2(-.12,-2.14 if take<=2 else -1.02),take==4,take>2)
		if take<=2:
			foe(g,g.position_xz+Vector2(.94,-2.48),false,false)
			foe(g,g.position_xz+Vector2(-.90,-2.68),true,false)
		var first:=primary.at as Vector2
		var biggest := 0.0
		var lift := 0.0
		var before_hp: int=g.hp
		for i in range(sample_count):
			if i==5 and take<=2:
				if not g.attack(""):
					push_error("Recorded strike rejected"); quit(1); return
				var style:=String(g.hero_motion.get("strike_style"))
				if style!=names[take]:
					push_error("Expected %s, got %s"%[names[take],style]); quit(1); return
				print("TAKE ",names[take]," style ",style," contact=",g.contact_at-g.now)
			g.tick(physics,Vector2.ZERO)
			g.tick(physics,Vector2.ZERO)
			biggest=maxf(biggest,first.distance_to(primary.at))
			lift=maxf(lift,primary.node.position.y-g.ground(primary.at))
			cam_frame(game,g,i,take)
			await RenderingServer.frame_post_draw
			var img: Image=root.get_texture().get_image()
			if not img or img.is_empty(): push_error("No gameplay frame"); quit(2); return
			if img.save_jpg(out.path_join("%s-%04d.jpg"%[names[take],i]),.92)!=OK:
				push_error("Failed write frame"); quit(3); return
		var marks: Array=g.events.filter(func(e): return e.kind in ["axeHit","enemyMeleeContact"])
		if (take<=2 and not marks.any(func(e): return e.kind=="axeHit" and e.target==primary.id)) or (take>=3 and not marks.any(func(e): return e.kind=="enemyMeleeContact" and e.source==primary.id and e.hit)):
			push_error("No gameplay contact recorded for %s"%names[take]); quit(1); return
		print("TAKE ",names[take]," hits=",marks," displacement=",biggest," lift=",lift," player_damage=",before_hp-g.hp)
		game._leave_live()
		await process_frame
	quit(0)
