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
		var woodland:Node3D=g.raid_forest
		var pockets: Array=[]
		for group in woodland.groves:
			pockets.append(group.pockets.size())
			if group.pockets.size()<9 or group.trees.size()<16: warnings.append(map+": thin grove or cramped approach")
			for choice in group.pockets:
				var previous:Vector2=choice.start
				for point in choice.path:
					if not woodland._link(previous,point,woodland.WIDTH): warnings.append(map+": proposed approach blocked by new scenery")
					previous=point
		print("FOREST ROUTES ",map," pockets=",pockets," cuttable firs=",woodland.trees.size())
		for number in range(1,75):
			var plan: Dictionary=raid._wave_plan(number)
			var gates := {}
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
				if packets.has(id) and packets[id]!=row.gate: warnings.append(map+": packet split across gates")
				packets[id]=row.gate
				gates[row.gate]=gates.get(row.gate,0)+1
				if row.gate<0 or row.gate>=20 or row.portal!=row.gate%4: warnings.append(map+": invalid gate")
				if row.startAt<last or row.portal<0 or row.portal>3: warnings.append(map+": unordered or invalid arrival")
				last=row.startAt
				for role in ["bone","thrower","mage","shard"]:
					if row.get(role,false): specials[role]=true
				specials[row.type]=true
			var flank: Dictionary=plan.get("flank",{})
			if number>1 and (flank.is_empty() or int(plan.queue[flank.warnAfter-1].portal)==int(flank.index)):
				warnings.append(map+": flank warning does not precede first arrival")
			if gates.size()!=20 or gates.values().any(func(n): return n!=20) or plan.fronts!=[100,100,100,100]:
				warnings.append(map+": wrong perimeter allocation on wave "+str(number))
			if plan.queue.size()!=400 or plan.cap!=400 or routes.size()!=4 or styles.size()<3 or packets.size()!=80:
				warnings.append(map+": size/cap/packets/role mix not scaled on wave "+str(number))
			if number>=7 and (not specials.has("mage") or not specials.has("thrower") or not specials.has("bone") or not specials.has("flyer") or not specials.has("brute") or not specials.has("shard")):
				warnings.append(map+": late group lost specialist or shard")
			if number in [1,2,7,11,65]:
				if JSON.stringify(plan)!=JSON.stringify(raid._wave_plan(number)): warnings.append(map+": nondeterministic plan")
				print("GROUP PLAN ",map," wave ",number," total=",plan.queue.size()," liveCap=",plan.cap,
					" groups=",packets.size()," fronts=",plan.fronts," forms=",styles.keys()," time=",last," roster=",specials.keys())
		if data_before!=JSON.stringify(raid.campaign.waves): warnings.append(map+": authored wave mutation")
		var starts:={}
		for i in woodland.gates.size():
			var site:Dictionary=woodland.gates[i]
			if site.is_empty() or not woodland._link(site.start,site.leave,woodland.WIDTH):
				warnings.append(map+": blocked perimeter gate "+str(i))
				continue
			var axis:Vector2=Director.SIDES[i%4]
			if axis.dot(site.start)<float(g.data.meta.limit)-8.0: warnings.append(map+": gate too far inland")
			starts[site.start]=true
		if starts.size()!=20: warnings.append(map+": perimeter gates are not distinct")
		raid.begin()
		var approached:={}
		var burst:=0
		var previous:=0
		for frame in range(5200): # Half-speed travel on the same maps.
			g.tick(.025,Vector2.ZERO)
			burst=maxi(burst,raid.spawn_index-previous)
			previous=raid.spawn_index
			if frame%10==0:
				for foe in raid.enemies:
					if foe.at.length_squared()<100.0: approached[foe.raid.gate]=true
			if raid.phase!="wave" or (approached.size()==20 and raid.fire<300 and raid.spawn_index==400): break
		var early: Array=g.events.filter(func(e): return e.kind=="spawn")
		var reached: Array=g.events.filter(func(e): return e.kind=="hearthHit")
		var entrances := {}
		for event in early:
			entrances[event.at]=entrances.get(event.at,0)+1
			if not starts.has(event.at) or event.at!=woodland.gates[event.gate].start:
				warnings.append(map+": dispatched to wrong position")
		if early.size()!=400 or entrances.size()!=20 or entrances.values().any(func(n): return n!=20) or burst>4:
			warnings.append(map+": failed 20 x 20 dispatch")
		if approached.size()!=20 or reached.is_empty() or raid.fire!=300-int(reached.size()*6*18/400):
			warnings.append(map+": missing approach or incorrect accumulated hearth damage")
		if not early.is_empty() and raid.phase=="wave": _check_damage(g,early.front().id, map)
		print("FIRST RAID ",map," total=",early.size()," gates=",entrances.size()," approaches=",approached.size()," hits=",reached.size()," fire=",raid.fire)
		game._open_live(map)
		g=game.session
		g.updating=false
		raid=g.siege
		raid.wave=10
		raid.begin()
		# A late raid uses its own former population and starts with no carry.
		if not raid.damage_remainders.is_empty() or Director.baseline(raid.wave)!=128:
			warnings.append(map+": late-wave scale or remainder reset")
		var launched := {}
		previous=0
		burst=0
		var peak := 0
		var seen := {}
		var travel := {}
		var times: Array[int]=[]
		# Keep the real attackers alive for all four approaches and real hearth
		# contacts. Only this diagnostic gives the hearth extra HP.
		raid.fire=5000
		var by_front: Dictionary={}
		var forest_entries := {}
		var first_contact := {}
		for frame in range(5200): # Half-speed travel on the same maps.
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
				if foe.at.length_squared()<121.0:
					by_front[foe.id]=foe.raid.portal
			if frame%40==0 and frame>2050:
				for event in g.events:
					if event.kind=="hearthHit" and by_front.has(event.source):
						first_contact[by_front[event.source]]=true
				if first_contact.size()==4: break
			if frame>4100 or raid.phase!="wave": break
		for e in g.events:
			if e.kind=="spawn" and e.forest: forest_entries[e.id]=true
			if e.kind=="hearthHit" and by_front.has(e.source):
				first_contact[by_front[e.source]]=true
		times.sort()
		if not launched.is_empty():
			var total:=0
			var source: String=launched.keys()[0]
			for i in 400: total+=raid.incoming_damage(source,"probe",6)
			if total!=768: warnings.append(map+": wave 10 damage scale")
		var p95:=0 if times.is_empty() else times[floori(.95*(times.size()-1))]
		print("GROUP LIVE ",map," peak=",peak," tickSpawnMax=",burst," realRoutes=",seen.size(),
			" moved4m=",travel.size()," forest=",forest_entries.size()," hearthFrom=",first_contact.size(),
			" sampled=",times.size()," p95TickUs=",p95," queued=",raid.opening.queue.size()-raid.spawn_index)
		if peak>raid.opening.cap or peak<350 or launched.size()!=400 or burst>4 or seen.size()!=4 or travel.size()<350 or forest_entries.size()!=launched.size() or first_contact.size()!=4:
			warnings.append(map+": live arrival cap or four-front behavior not verified")
		game._leave_live()
		await process_frame
	for warning in warnings: print("FAIL ",warning)
	quit(0 if warnings.is_empty() else 1)

func _check_damage(g: Node3D, source: String, map: String) -> void:
	var raid: Node3D=g.siege
	# 400 ordinary contacts should add up to the former 18 at six HP each.
	var total:=0
	for i in 400: total+=raid.incoming_damage(source,"probe",6)
	if total!=108 or raid.incoming_damage("chest-guard","probe",6)!=6:
		warnings.append(map+": first wave damage budget or unrelated damage changed")
	if is_instance_valid(g.companion) or is_instance_valid(g.crew.model) or g.events.any(func(e): return e.kind in ["garrisonHit","crewCover","builderHired"]):
		warnings.append(map+": NPC allies in campaign")
	# Only a deliberately joined player can take damage alongside the hero.
	g.crew.set_local(true)
	g.hp=100
	g.crew.hp=100
	g.recover_at=0.0
	g.crew.recover_at=0.0
	raid.damage_remainders.clear()
	var wall:Dictionary={"id":"test-panel","type":"fence","hp":100,"x":0.0,"z":-9.0}
	for i in 3:
		g.hurt_hero(6,source)
		g.crew.hurt(6,source)
		raid._structure_hit(wall,{"id":source},6)
	if g.hp!=100 or g.crew.hp!=100 or wall.hp!=100:
		warnings.append(map+": fractional damage crossed targets or rounded up")
	g.hurt_hero(6,source)
	g.crew.hurt(6,source)
	raid._structure_hit(wall,{"id":source},6)
	if g.hp!=99 or g.crew.hp!=99 or wall.hp!=99:
		warnings.append(map+": lost fractional damage on heroes or projectiles")
	g.crew.set_local(false)
	if is_instance_valid(g.companion) or is_instance_valid(g.crew.model):
		warnings.append(map+": disconnected player turned into an NPC")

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
