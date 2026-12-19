extends SceneTree
## Deterministic plan + live campaign throughput smoke, not the separate Orc Tide scenario.
const Director=preload("res://scenes/horde_director.gd")
const FORT=preload("res://scenes/fort.tscn")
var warnings: Array[String]=[]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game: Node3D=FORT.instantiate()
	root.add_child(game)
	await process_frame
	if OS.get_cmdline_user_args().has("--capture-campaign"):
		await _capture(game)
		return
	for map in ["compact","frontier"]:
		game._open_live(map)
		var g: Node3D=game.session
		g.updating=false
		var raid: Node3D=g.siege
		var data_before:=JSON.stringify(raid.campaign.waves)
		for number in range(2,75):
			var plan: Dictionary=raid._wave_plan(number)
			var packets := {}
			var styles := {}
			var routes := {}
			var specials := {}
			var last: float=-1.0
			for i in range(plan.queue.size()):
				var row: Dictionary=plan.queue[i]
				var id: int=row.raid_pack
				styles[row.raid_style]=true
				routes[row.portal]=true
				if packets.has(id) and packets[id]!=row.portal: warnings.append(map+": packet split across portals")
				packets[id]=row.portal
				if row.startAt<last or row.portal<0 or row.portal>3: warnings.append(map+": unordered or invalid arrival")
				last=row.startAt
				for role in ["bone","thrower","mage","shard"]:
					if row.get(role,false): specials[role]=true
				specials[row.type]=true
			var flank: Dictionary=plan.get("flank",{})
			if flank.is_empty() or int(plan.queue[flank.warnAfter-1].portal)==int(flank.index):
				warnings.append(map+": flank warning does not precede first arrival")
			if plan.queue.size()!=Director.total(number) or plan.cap!=Director.budget(number) or plan.cap>84 or routes.size()<(4 if number>=7 else 2) or styles.size()<3 or packets.size()<8:
				warnings.append(map+": size/cap/packets/role mix not scaled on wave "+str(number))
			if number>=7 and (not specials.has("mage") or not specials.has("thrower") or not specials.has("bone") or not specials.has("flyer") or not specials.has("brute") or not specials.has("shard")):
				warnings.append(map+": late group lost specialist or shard")
			if number in [2,7,11,65]:
				if JSON.stringify(plan)!=JSON.stringify(raid._wave_plan(number)): warnings.append(map+": nondeterministic plan")
				print("GROUP PLAN ",map," wave ",number," total=",plan.queue.size()," liveCap=",plan.cap,
					" groups=",packets.size()," fronts=",plan.fronts," forms=",styles.keys()," time=",last," roster=",specials.keys())
		if data_before!=JSON.stringify(raid.campaign.waves): warnings.append(map+": authored wave mutation")
		raid.wave=10
		raid.begin()
		var launched := {}
		var previous := 0
		var burst := 0
		var peak := 0
		var seen := {}
		var travel := {}
		var times: Array[int]=[]
		for frame in range(1000):
			var begin:=Time.get_ticks_usec()
			g.tick(.025,Vector2.ZERO)
			var active: Array=raid.enemies
			var us:=Time.get_ticks_usec()-begin
			if active.size()>=54: times.append(us)
			peak=maxi(peak,active.size())
			burst=maxi(burst,raid.spawn_index-previous)
			previous=raid.spawn_index
			for foe in active:
				if not launched.has(foe.id):
					launched[foe.id]=foe.at
					seen[foe.raid.portal]=true
				if launched[foe.id].distance_squared_to(foe.at)>16.0: travel[foe.id]=true
			if raid.phase!="wave" or raid.departure_delay>.22: break
		times.sort()
		var p95:=0 if times.is_empty() else times[floori(.95*(times.size()-1))]
		print("GROUP LIVE ",map," peak=",peak," tickSpawnMax=",burst," realRoutes=",seen.size(),
			" moved4m=",travel.size()," sampled=",times.size()," p95TickUs=",p95," queued=",raid.opening.queue.size()-raid.spawn_index)
		if peak>raid.opening.cap or peak<54 or burst>4 or seen.size()!=4 or travel.size()<32:
			warnings.append(map+": live arrival cap or four-front behavior not verified")
		game._leave_live()
		await process_frame
	for warning in warnings: print("FAIL ",warning)
	quit(0 if warnings.is_empty() else 1)

func _capture(game: Node3D) -> void:
	var args:=OS.get_cmdline_user_args()
	var map: String="compact" if args.has("--compact") else "frontier"
	game._open_live(map)
	var g: Node3D=game.session
	g.updating=false
	var raid: Node3D=g.siege
	var preset: Node=preload("res://scenes/fort_test.gd").new()
	g.add_child(preset)
	preset.setup(g,false)
	# Install the existing fort layout for this reproducible diagnostic run,
	# without switching the wave planner or enemy logic to the drill.
	raid.wave=10
	raid.begin()
	var dir:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	var clip:=args.has("--campaign-clip")
	for frame in range(1400):
		g.tick(1.0/30.0,Vector2.ZERO)
		var time: float=raid.elapsed
		var sample: bool=frame in [480,560,630,680,715,750,790,840] or clip and frame>=668 and frame<773
		if sample:
			g._update_view(1.0/30.0,true)
			g._update_hud()
			var cam: Camera3D=game.cam
			cam.projection=Camera3D.PROJECTION_ORTHOGONAL
			cam.size=53
			cam.position=Vector3(0,49,26)
			cam.look_at(Vector3(0,0,2.1),Vector3.UP)
			await RenderingServer.frame_post_draw
			var img: Image=root.get_texture().get_image()
			if img==null or img.is_empty(): warnings.append("invalid native viewport")
			else:
				if frame in [480,560,630,680,715,750,790,840]:
					img.save_png(dir.path_join("campaign-%04d.png"%frame))
					print("CAMPAIGN CAPTURE frame=",frame," time=",time," active=",raid.enemies.size()," finished=",raid.kills)
				if clip and frame>=668 and frame<773:
					img.save_jpg(dir.path_join("campaign-%04d.jpg"%(frame-668)),.94)
		if raid.phase!="wave" or frame>845: break
	game._leave_live()
	await process_frame
	quit(0 if warnings.is_empty() else 1)
