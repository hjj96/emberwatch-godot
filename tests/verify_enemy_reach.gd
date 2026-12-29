extends SceneTree
## Real Frontier attack orders. At the damage event measure skinned and
## rigid vertices against the Viking, wall segment and turret footprint.
## -- --sweep measures every tick of the wind-up and follow-through and
## repeats all three styles of the rigid kits. Use --individual-meshes
## when running with a display to keep the rigid vertices accessible.
const Mode = preload("res://scenes/main_mode.gd")
const Roster = preload("res://scenes/bestiary/threat_roster.gd")
const Reach = preload("res://scenes/enemy_reach.gd")
const Melee = preload("res://scenes/enemy_melee.gd")
const PLACE := Vector2(4,-4)
const KITS := [
	{"palette":"Moss"}, {"type":"orc","palette":"Slate"}, {"type":"orc","palette":"Ash"},
	{"palette":"RedAsh"}, {"type":"orc","palette":"CreamCrest"}, {"archer":true},
	{"thrower":true,"palette":"Ash"}, {"thrower":true,"palette":"CreamCrest"},
	{"mage":true,"palette":"CreamCrest"}, {"mage":true,"palette":"Slate"}, {"bone":true},
	{"type":"brute"}, {"type":"guardian"}, {"type":"champion"},
	{"type":"champion","warlord":true}, {"type":"champion","warlord":true,"arcade_elite":true},
]
var g: Node3D
var raid: Node3D
var errors := 0
var tests := 0
var contacts := 0
var worst := Vector2(INF,-INF)
var sweep := OS.get_cmdline_user_args().has("--sweep")
var dt := 1./40. if OS.get_cmdline_user_args().has("--40hz") else 1./60.
var samples := 0
var min_space := INF

func _initialize() -> void: run.call_deferred()

func check(ok: bool, why: String) -> void:
	if ok: return
	errors+=1
	push_error("Reach / "+why)

func spawn(entry: Dictionary) -> Dictionary:
	raid._spawn(entry.merged({"type":"runner","portal":0,"x":PLACE.x,"z":PLACE.y-3.}))
	raid.spawn_index+=1
	var foe: Dictionary=raid.enemies.back()
	# Isolate melee even for casters, archers and stone throwers.
	for key in ["hex_next","ranged_ready","bow_ready","throw_ready"]: foe[key]=INF
	foe.node.rotation.y=0. if foe.family=="guardian" else PI
	foe.goal=PLACE
	g.hp=1000
	g.air=0.
	g.recover_at=-1.
	g.events.clear()
	return foe

func retire(foe: Dictionary) -> void:
	raid.enemies.erase(foe)
	raid.heavy_attacks.interrupt(foe,true)
	foe.node.free()

func tick(foe: Dictionary) -> void:
	raid.elapsed+=dt
	g.now+=dt
	raid._enemy(foe,dt)

func gap(point: Vector3, kind: String, radius: float, center: Vector2) -> float:
	var x:=absf(point.x-center.x)
	var z:=center.y-point.z
	match kind:
		"hero":
			if point.y<0. or point.y>1.77*Mode.ACTOR_SCALE: return INF
			var cap:=maxf(0.,absf(point.y-.885*Mode.ACTOR_SCALE)-.665*Mode.ACTOR_SCALE)
			return sqrt(x*x+z*z+cap*cap)-radius
		"wall":
			if point.y<0. or point.y>1.89: return INF
			x=maxf(0.,x-1.)
		_:
			if point.y<0. or point.y>3.: return INF
	return sqrt(x*x+z*z)-radius

func surface(foe: Dictionary, kind: String, radius: float, center := PLACE) -> float:
	var model: Node3D=foe.node
	if not foe.has("bestiary"):
		var near:=INF
		for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
			# The guardian paints the attack sector on the ground in the
			# graphical client. It must cover the target during the wind-up.
			if foe.family=="guardian" and part==model.tell: continue
			if not part.is_visible_in_tree() or not part.mesh or not part.mesh.get_surface_count(): continue
			var mesh: PackedVector3Array=part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for point: Vector3 in part.global_transform*mesh:
				near=minf(near,gap(point,kind,radius,center))
		return near
	var obj: MeshInstance3D=model._mesh
	var rig: Skeleton3D=model.rig
	var skin:=obj.skin
	var data:=obj.mesh.surface_get_arrays(0)
	var bones: PackedInt32Array=data[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array=data[Mesh.ARRAY_WEIGHTS]
	var points: PackedVector3Array=data[Mesh.ARRAY_VERTEX]
	var xforms: Array[Transform3D]=[]
	for i in skin.get_bind_count():
		var j:=rig.find_bone(skin.get_bind_name(i))
		xforms.append(rig.global_transform*rig.get_bone_global_pose(j)*skin.get_bind_pose(i))
	var smallest:=INF
	for i in points.size():
		var point:=xforms[bones[i*4]]*points[i]
		if weights[i*4]<.9999:
			point*=weights[i*4]
			for j in range(1,4):
				var slot:=i*4+j
				if weights[slot]>0.: point+=(xforms[bones[slot]]*points[i])*weights[slot]
		smallest=minf(smallest,gap(point,kind,radius,center))
	return smallest

func inspect(foe: Dictionary, kind: String, radius: float, tag: String) -> void:
	if foe.node.has_meta(&"crowd_skin"): return
	var distance:=surface(foe,kind,radius)
	min_space=minf(min_space,distance)
	samples+=1
	check(distance>=-.001,tag+" collision "+str(distance))

func strike(entry: Dictionary, label: String, kind: String, row: Dictionary, close := false, serial := 0) -> void:
	var foe:=spawn(entry)
	# The chief's sequence repeats the overhead strike. The march seed
	# also shifts the starting style, so three consecutive orders can miss one.
	if sweep and not foe.has("bestiary"):
		if Melee.uses_weapon(foe):
			for index in 4:
				if Melee.next_style(foe,index)==serial:
					foe.attack_serial=index
					break
		else:
			foe.attack_serial=posmod(serial-int(foe.march_id),3)
	var tag:=label+" "+kind+" #"+str(serial)
	var hero:=kind=="hero"
	g.position_xz=PLACE if hero else Vector2(-7,6)
	var radius:=Reach.HERO if hero else float(g.build.shape(row)[4])
	var distance: float=foe.melee_reach if hero else radius+(foe.wall_reach if kind=="wall" else foe.tower_reach)
	# Walk into range obliquely in the short test. The full sweep also
	# exercises the settling step after the front line compresses.
	var approach:=not sweep and not close
	var axis:=Vector2.UP.rotated(.42 if approach and kind!="wall" else 0.)
	var gap_at_start:=distance+.51 if approach else distance-.062
	if close: gap_at_start=float(foe.body_radius)+.4
	foe.at=PLACE+axis*gap_at_start
	if kind=="turret":
		foe.siege_target=row.id
		foe.goal=PLACE+axis*distance if approach else foe.at
	if not hero: row.hp=1000
	for step in (104 if approach else 1):
		tick(foe)
		if foe.has("wall_order") or foe.has("hero_swing") or foe.has("heavy_order"):
			if approach: check(step>0,tag+" began out of range")
			break
	var order: Dictionary=foe.get("heavy_order",foe.get("hero_swing" if hero else "wall_order",{}))
	check(not order.is_empty(),tag+" no telegraph")
	if not order.is_empty():
		if sweep and not foe.has("bestiary") and foe.has("actor_attack"):
			check(foe.actor_attack.style==serial,tag+" wrong variation")
		if close: check(order.start>raid.elapsed and foe.node.player.current_animation==&"Move",tag+" swung before stepping out")
		for i in 90:
			check((g.hp if hero else row.hp)==1000,tag+" early damage")
			if sweep and raid.elapsed>=order.start: inspect(foe,kind,radius,tag)
			if raid.elapsed+dt+.000001>=order.contact: break
			tick(foe)
		tick(foe)
		check((g.hp if hero else row.hp)<1000,tag+" no damage")
		check(foe.strike+.000001>=order.contact and foe.strike-order.contact<dt,tag+" off beat")
		check(absf(foe.at.distance_to(PLACE)-distance)<.046,tag+" stand-off "+str(foe.at))
		if foe.has("bestiary"):
			var player: AnimationPlayer=foe.node.player
			check(player.current_animation==&"Attack" and absf(player.current_animation_position-foe.node._impact)<.0001,tag+" impact pose")
		if not foe.node.has_meta(&"crowd_skin"):
			var clearance:=surface(foe,kind,radius)
			worst=Vector2(minf(worst.x,clearance),maxf(worst.y,clearance))
			check(clearance>=-.001 and clearance<.09,tag+" contact gap "+str(clearance))
			contacts+=1
		var hp: int=g.hp if hero else row.hp
		for i in (25 if sweep else 6):
			tick(foe)
			if sweep: inspect(foe,kind,radius,tag)
		check((g.hp if hero else row.hp)==hp,tag+" double damage")
		tests+=1
	retire(foe)

# A tower can obstruct a straight backstep. Keep the spring glove
# and winding key clear of the base while the boxer turns to strike.
func pinned() -> void:
	g.position_xz=PLACE
	var tower:=PLACE+Vector2.UP*4.
	var row: Dictionary=g.build.snap("turret",tower,0)
	if g.build._finish_ground(row,false).is_empty():
		check(false,"no rear turret")
		return
	g.build.invalidate_index()
	var radius:=float(g.build.shape(row)[4])
	var foe:=spawn({"bestiary":"41-copper"})
	# Place the rear rim halfway through the backstep, even on smaller platforms.
	var rim:=radius+float(foe.stats.radius)
	var inside:=float(foe.melee_reach)-.20
	var mark:=tower+Vector2.DOWN*(rim+.5*(inside+float(foe.melee_reach)))
	g.position_xz=mark
	var start:=mark+Vector2.UP*inside
	foe.at=start
	check(not g._blocked(start,start,0.,foe.stats.radius,"",false),"blocked start")
	check(g._blocked(start,mark+Vector2.UP*foe.melee_reach,0.,foe.stats.radius),"backstep unobstructed")
	tick(foe)
	check(foe.has("hero_swing") and foe.hero_swing.has("plant"),"no sidestep")
	for i in 75:
		tick(foe)
		check(surface(foe,"turret",radius,tower)>=-.001,"backswing through rear tower")
		if g.hp<1000: break
	var clearance:=surface(foe,"hero",Reach.HERO,mark)
	check(g.hp<1000 and clearance>=-.001 and clearance<.09,"pinned impact gap "+str(clearance))
	retire(foe)
	# Dodge while the feet are still moving. The glove must hit the
	# original mark, without turning to follow the hero.
	foe=spawn({"bestiary":"41-copper"})
	foe.at=start
	tick(foe)
	g.position_xz=mark+Vector2.RIGHT*1.5
	for i in 75:
		tick(foe)
		if g.events.any(func(e): return e.kind=="enemySwingMiss"): break
	clearance=surface(foe,"hero",Reach.HERO,mark)
	check(g.hp==1000 and clearance>=-.001 and clearance<.09,"sidestep chased a dodge")
	retire(foe)
	g.position_xz=PLACE
	g.build.records.erase(row.id)
	row.node.free()
	g.build.invalidate_index()

func dive() -> void:
	var foe:=spawn({"type":"flyer"})
	g.position_xz=PLACE
	var hit:=false
	for i in 100:
		tick(foe)
		if g.hp==1000: continue
		hit=true
		check(foe.has("bat_hunt") and foe.bat_hunt.done,"bat contact without dive")
		check(absf(foe.at.distance_to(PLACE)-foe.melee_reach)<.012,"bat stand-off")
		if not foe.node.has_meta(&"crowd_skin"):
			var clearance:=surface(foe,"hero",Reach.HERO)
			check(clearance>=-.001 and clearance<.09,"bat contact gap "+str(clearance))
			contacts+=1
		var hp:int=g.hp
		for j in 24:
			tick(foe)
			if sweep: inspect(foe,"hero",Reach.HERO,"bat exit")
		check(g.hp==hp,"bat double damage")
		break
	check(hit,"missing bat bite")
	tests+=1
	retire(foe)

func dodge() -> void:
	for id in ["16-snail","B08-minotaur","14-toad","10-troll"]:
		var foe:=spawn({"bestiary":id})
		g.position_xz=PLACE
		foe.at=PLACE+Vector2.UP*foe.melee_reach
		tick(foe)
		check(foe.has("hero_swing"),id+" no windup")
		g.position_xz+=Vector2(1.2,-.6)
		for i in 46: tick(foe)
		check(g.hp==1000 and g.events.any(func(e): return e.kind=="enemySwingMiss"),id+" hit after sidestep")
		retire(foe)

func run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort.menu.mode_buttons[Mode.ID].pressed.emit()
	g=fort.session
	g.updating=false
	g.arcade_horde.auto_spawn=false
	raid=g.siege
	raid.begin()
	dodge()
	dive()
	for id in ["16-snail","10-troll","B09-glacier"]:
		strike({"bestiary":id},id+" point blank","hero",{},true)
	for kind in ["hero","wall","turret"]:
		var row: Dictionary={}
		if kind!="hero":
			g.position_xz=PLACE+Vector2.DOWN*2.7
			row=g.build.snap(kind,PLACE,0)
			if g.build._finish_ground(row,false).is_empty():
				check(false,"no "+kind)
				continue
			g.build.invalidate_index()
		for id: String in Roster.UNITS:
			strike({"bestiary":id},id,kind,row)
		for serial in (3 if sweep else 1):
			for kit in KITS: strike(kit,str(kit),kind,row,false,serial)
		if not row.is_empty():
			g.build.records.erase(row.id)
			row.node.free()
			g.build.invalidate_index()
		await process_frame
	pinned()
	var total:=3*(Roster.UNITS.size()+KITS.size()*(3 if sweep else 1))+4
	check(tests==total and contacts>=3*Roster.UNITS.size()+3,"incomplete catalogue")
	if sweep:
		check(contacts==total and samples>10000,"sweep needs --individual-meshes")
		print("SWEEP frames=",samples," min clearance=",min_space," hz=",roundi(1./dt))
	print("ENEMY REACH ",g.map_id," orders=",tests," measured=",contacts," gap=",worst," errors=",errors)
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	quit(1 if errors else 0)
