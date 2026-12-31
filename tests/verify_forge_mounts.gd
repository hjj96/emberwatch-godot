extends SceneTree
## The v430 deck fixture with blueprint supports and a card-funded weapon.
## A separate session for each gun keeps every launch and collapse isolated.
const AIM = preload("res://tests/aim_fixture.gd")
const MOTION = preload("res://scenes/forge_motion.gd")
const PLATFORM = preload("res://scenes/forge_platform.gd")
const LIFT := {"turret":1.49,"catapult":1.51,"cannon":1.26}
const AMMO := {"turret":6,"catapult":3,"cannon":4}
var failures := PackedStringArray()
var tag := ""

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, why: String) -> bool:
	if not ok:
		failures.append(tag+" "+why)
		push_error(failures[-1])
	return ok

func _build(g: Node3D, kind: String, p: Vector2, turn: int) -> String:
	var b: Node3D = g.build
	var plan: String = b.stake_blueprint(kind,p,turn)
	if not _check(plan!="","cannot stake "+kind+" "+g.message): return ""
	var count: int = b.records.size()
	var inventory := {"wood":90,"stone":90,"shard":90}
	var cost := 0
	for n in b.blueprint_remaining(plan).values(): cost += int(n)
	if cost>1:
		b.contribute_blueprint(plan,inventory,1)
		_check(b.records.size()==count and b.blueprints.has(plan),"partial funding activated "+kind)
	b.contribute_blueprint(plan,inventory,99)
	if not _check(b.records.size()==count+1 and not b.blueprints.has(plan),"unfinished "+kind+" "+str(b.blueprints.get(plan,{}).get("blocked",""))):
		return ""
	return b.records.keys()[-1]

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	var reserveen: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/parity/web-v430.json"))
	for entry in reserveen.cases:
		var map := String(entry.map).to_lower()
		if map != "frontier": continue
		for kind in LIFT:
			tag = map+" "+kind
			fort._open_live(map)
			var g: Node3D = fort.session
			g.updating = false
			_verify(g,entry.collapse,kind)
			fort._leave_live()
			await process_frame
	print("Forge mounts | scenarios=3 failures=",failures.size())
	quit(0 if failures.is_empty() else 1)

func _first_squad(s: Node3D, rig: Dictionary, origin: Vector2) -> void:
	var target := origin + Vector2.UP*7.
	s._spawn({"portal":0,"type":"orc","x":target.x,"z":target.y,"hp":100})
	s.spawn_index += 1
	var foe: Dictionary = s.enemies.back()
	_check(s.heavy.closest_target(rig).is_empty(),"wasted stone on a solo foe")
	foe.reward = 10
	foe.squad = s.Infantry.new()
	foe.squad.deploy(s,foe,10)
	foe.max_hp = foe.hp
	_check(foe.get("units",1)==10,"missing squad")
	for distance in [4.6,9.9]:
		foe.at = origin + Vector2.UP*distance
		_check(s.heavy.closest_target(rig).is_empty(),"catapult ignored min or max range")
	foe.at = target
	_check(AIM.wait_for_shot(s,rig),"catapult waited for another squad")
	for i in 32:
		s.elapsed += .025
		s.heavy.tick(.025)
	_check(foe.hp<foe.max_hp,"missed lone squad")
	# Track a lone squad while reloading. A tighter group enters before launch.
	foe.at = origin + Vector2.UP*5.
	s.elapsed += .1
	s.heavy.tick(.025)
	_check(rig.get("heavy_tracking",[])==[foe],"did not track lone squad")

func _verify(g: Node3D, fixture: Dictionary, kind: String) -> void:
	var b: Node3D = g.build
	var s: Node3D = g.siege
	var h: Node3D = s.heavy
	var claim: Dictionary = fixture.mounted.input
	var origin := Vector2(claim.x,claim.z)
	g.progress.camp_level = 3
	g.arcade_horde.sections = 90
	g.position_xz = origin + Vector2(-3,0)
	for resource in g.resources.values():
		if Vector2(resource.x,resource.z).distance_to(origin+Vector2(0,4))<1.83: resource.hp = 0
	var matched := {}
	var stock: Dictionary = g.stock.duplicate()
	var kits: Dictionary = b.items.duplicate()
	for piece in fixture.placements:
		var p: Dictionary = piece.input
		# Keep the second floor and blocked landing for the original
		# cannon case. The catapult needs the sky clear for its high arc.
		if kind!="cannon" and int(p.story)>1: continue
		b.storeys.story = int(p.story)
		var key := "edge_wall" if p.kind=="wall" else str(p.kind)
		matched[piece.id] = _build(g,key,Vector2(p.x,p.z),int(p.turn))
		if matched[piece.id]=="": return
		if key=="edge_wall":
			var wall: Dictionary=b.records[matched[piece.id]]
			var body: MeshInstance3D=b.MASONRY.part(wall.node,wall)
			var original:=body.mesh
			var wall_pose:=body.global_transform
			wall.hp=floori(wall.max_hp*.17)
			g.arcade_horde.defense.sync_stones(wall)
			_check(body.mesh==b.MASONRY.layout(wall,3).mesh and body.mesh!=original,"upper wall fracture")
			wall.hp=wall.max_hp
			g.arcade_horde.defense.sync_stones(wall)
			_check(body.mesh==original and body.global_transform==wall_pose,"upper wall bond or datum")
	var deck: Dictionary = b.records[matched[claim.mountId]]
	b.storeys.story = 1
	b.mounts.enabled = true
	g.battle_forge.clear_hand() # Deliberately test the no-card case.
	_check(b.stake_blueprint(kind,origin,0)=="","blueprint bypassed the card requirement")
	_check(b.place(kind,origin,0)=="","mounted without card")
	# Level a mounted gun in place. Its deck and firing height must survive.
	var reward: int = {"turret":65,"catapult":61,"cannon":48}[kind]
	var sections: float = g.arcade_horde.sections
	var placed := preload("res://tests/tower_fixture.gd").deploy(g.battle_forge,reward,origin)
	if not _check(placed!="" and g.battle_forge.cards.is_empty(),"mount and upgrade to level V"): return
	var drawn: Dictionary = b.records[placed]
	_check(drawn.type==kind and drawn.forge_id==reward and drawn.mount==deck.id and
		is_equal_approx(drawn.node.get_node("TimberPlatform").global_position.y,deck.top),"reward chassis and deck")
	_check(s.dismantle(drawn) and not s.dismantle(drawn) and g.battle_forge.cards.is_empty() and
		g.arcade_horde.sections==sections,"dismantled chassis never creates wall stock")
	g.battle_forge.grant_base(kind)
	var id: String = b.place(kind,origin,0)
	if not _check(id!="" and g.battle_forge.base_count(kind)==0,"mount using one card"): return
	var rig: Dictionary = b.records[id]
	var timber := rig.node.get_node_or_null("TimberPlatform") as MeshInstance3D
	var healthy:=timber.mesh
	rig.hp=floori(rig.max_hp*.42)
	g.arcade_horde.defense.sync_stones(rig)
	_check(timber.mesh!=healthy and is_equal_approx(timber.global_position.y,deck.top),"damaged plinth moved")
	rig.hp=rig.max_hp
	g.arcade_horde.defense.sync_stones(rig)
	_check(timber.mesh==healthy,"deck repair failed to restore mesh")
	_check(timber!=null and is_equal_approx(timber.global_position.y,deck.top),"platform not seated on deck")
	_check(rig.get("mount","")==deck.id and rig.ammo==AMMO[kind],"wrong mount or ammo")
	_check(absf(float(rig.get("mount_y",-99))-g.ground(origin)-float(claim.mountLift))<.02,"mount datum")
	g.battle_forge.grant_base("catapult")
	_check(b.place("catapult",origin,0)=="","occupied socket")
	_check(b.place("catapult",origin+Vector2.RIGHT*4,0)=="","mounted on thin air")
	if kind=="cannon":
		_check(b.place("catapult",origin+Vector2.DOWN*4,0)=="","blocked landing")
	_check(g.battle_forge.base_count("catapult")==1,"blocked placement spent a card")
	_check(g.stock==stock and b.items==kits,"blueprint consumed extra kits or stock")
	var former: Dictionary = b.records[matched[fixture.placements[0].id]]
	s._structure_hit(former,{"id":"testOrc","stats":{"damage":400}})
	_check(rig.hp>0 and deck.hp>0,"gun lost while alternate supports still stand")
	s.phase = "wave"
	var aim := origin + Vector2.UP*5.0
	if kind=="catapult":
		_first_squad(s,rig,origin)
		aim = origin + Vector2.UP*8.5
		s.elapsed += 4.
	for i in 2:
		var at := aim + Vector2(.6*i,0)
		s._spawn({"portal":0,"type":"orc" if i==0 else "runner","x":at.x,"z":at.y,"hp":100})
		s.spawn_index += 1
	var first: Dictionary = s.enemies[-2]
	var second: Dictionary = s.enemies[-1]
	var base: Transform3D = rig.node.transform
	var muzzle := MOTION.muzzle(rig,Vector2.UP)
	_check(absf(muzzle.y-deck.top-PLATFORM.HEIGHT-LIFT[kind]*.7)<.003,"wrong muzzle height")
	if kind=="turret":
		_check(AIM.wait_for_shot(s,rig),"no mounted bolt launch")
		_check(first.hp==100 and second.hp==100,"damage before bolt arrival")
		var shots: Array = g.events.filter(func(e): return e.kind=="arcadeBoltLaunch" and e.source==id)
		_check(shots.size()==1 and shots[0].at.is_equal_approx(origin),"wrong firing tower")
		var bolts: Array = s.arcade_volley.bolts
		_check(bolts.size()==1 and bolts[0].pos.distance_to(muzzle.move_toward(bolts[0].goal,.12))<.003,"wrong bolt origin")
		for i in 30: s.arcade_volley.tick(.025)
		_check(first.hp==55 and second.hp==100 and rig.ammo==AMMO[kind],"single bolt damage or ammo")
	else:
		_check(AIM.wait_for_shot(s,rig),"no mounted artillery launch")
		if not _check(h.in_flight.size()==1,"no heavy projectile"): return
		var shot: Dictionary = h.in_flight[0]
		_check(rig.ammo==AMMO[kind] and first.hp==100 and second.hp==100,"early damage or ammo")
		_check(absf(shot.src.y-muzzle.y)<.003,"wrong heavy launch height")
		if kind=="catapult":
			_check(shot.aim.is_equal_approx(first.at.lerp(second.at,.5)),"chose nearer lone squad over new group")
			_check(is_equal_approx(shot.duration,.72),"wrong stone flight")
		for i in range(1,21):
			s.elapsed = float(shot.start)+float(shot.duration)*i/20.0+.0001
			h.tick(.025)
		_check(first.hp<100 and second.hp<100 and h.in_flight.is_empty(),"no splash on impact")
		if kind=="catapult":
			_check(first.hp==20 and second.hp==50,"catapult damage vs orc and runner")
		elif kind=="cannon":
			_check(first.hp==25 and second.hp==25,"cannon damage")
			for victim in [first,second]:
				_check(victim.has("axe_recoil") and victim.axe_recoil.speed>0 and victim.stun>0,"direct or splash recoil")
	var pivot: Node3D = MOTION.fit(rig).head
	var yaw := pivot.rotation.y
	rig.aim_to = yaw+rig.node.rotation.y+PI
	for i in ceili(AIM.MAX_TURN_SECONDS/.025):
		if kind=="turret": MOTION.track(rig,Vector2.DOWN,.025)
		else: h._pose(rig,.025)
	_check(absf(wrapf(pivot.rotation.y-yaw,-PI,PI))>2.8 and rig.node.transform==base,"traverse moved foundation")
	s._structure_hit(deck,{"id":"testOrc","stats":{"damage":400}})
	_check(rig.hp<=0 and g.events.any(func(e): return e.kind=="mountCollapse" and e.target==id),"survived deck collapse")
	print(tag," launch_y=",muzzle.y," damage=",100-first.hp,"/",100-second.hp," ammo=",rig.ammo)
