extends SceneTree
# godot --headless --path . --script res://tests/verify_enemy_melee.gd
const STEP := 1.0/60.0
const STYLES := [&"side",&"overhead",&"rising"]
var host: Node3D
var g: Node3D
var siege: Node3D
var errors: Array[String]=[]

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(g.map_id+" "+message)
		printerr(errors[-1])

func open_ground() -> Vector2:
	for z in range(-23,25,3):
		for x in range(-23,25,3):
			var p:=Vector2(x,z)
			if not g._blocked(p,p,0.0,4.0,"",false) and g._surface(p,g.data.wet)<.04: return p
	return Vector2(0,6)

func spawn(family: String, at: Vector2, palette: String="Moss") -> Dictionary:
	var entry={"type":family,"portal":1,"rank":0,"palette":palette,"hp":220}
	if family=="bone":
		entry.type="runner"
		entry.bone=true
	if family=="mage":
		entry.type="runner"
		entry.mage=true
	if family=="thrower":
		entry.type="runner"
		entry.thrower=true
	siege._spawn(entry)
	siege.spawn_index+=1
	var foe: Dictionary=siege.enemies[-1]
	foe.at=at
	foe.goal=at+Vector2.UP*17.0
	foe.node.rotation.y=0.0
	siege._pose(foe,Vector2.UP,0.0,STEP)
	return foe

func tick(foe: Dictionary, n: int) -> void:
	for i in n:
		siege.elapsed+=STEP
		g.now+=STEP
		siege._enemy(foe,STEP)

func count_event(kind: String,id: String) -> int:
	return g.events.filter(func(e): return e.kind==kind and (e.get("source","")==id or e.get("id","")==id)).size()

func test_poses(at: Vector2, family: String) -> void:
	var foe:=spawn(family,at)
	g.position_xz=at+Vector2.UP*1.07
	g.air=0.0
	var wrist: Node3D=foe.parts.HandR[0]
	var rest: Vector3=foe.parts.HandR[1]
	var seen: Dictionary={}
	for i in 4:
		foe.next=siege.elapsed
		g.hp=100
		g.recover_at=-1.0
		foe.erase("hero_follow_until")
		foe.at=at
		var n_hits:=count_event("enemyMeleeContact",foe.id)
		check(siege._hero_attack(foe),family+" enemy never wound up")
		if not foe.has("hero_swing"): return
		var order: Dictionary=foe.hero_swing
		var style: StringName=order.get("style",&"")
		check(STYLES.has(style),family+" invalid named style")
		var planned: float=order.contact
		var span: float=planned-siege.elapsed
		var initial_hp: int=g.hp
		var carry: int=siege.damage_remainders.get("host",0)
		var hit := floori((carry+foe.stats.damage*400*(115+5*foe.threat))/40000.0)
		tick(foe,floori(span*.65/STEP))
		var prep:=wrist.position-rest
		check(g.hp==initial_hp and n_hits==count_event("enemyMeleeContact",foe.id),family+" hit during telegraph")
		while siege.elapsed+STEP<planned: tick(foe,1)
		tick(foe,1)
		var contact:=wrist.position-rest
		check(g.hp==initial_hp-hit,family+" real strike damage didn't land on contact")
		var captured: Array=g.events.filter(func(e): return e.kind=="enemyMeleeContact" and e.source==foe.id)
		check(captured.size()==n_hits+1 and captured[-1].hit and absf(float(captured[-1].at)-planned)<=STEP+.00001,family+" duplicate or late contact")
		tick(foe,5)
		var follow:=wrist.position-rest
		seen[style]=[prep,contact,follow]
		check(count_event("enemyMeleeContact",foe.id)==n_hits+1,family+" repeat during follow-through")
		tick(foe,18)
		check(not foe.has("actor_attack"),family+" stale attack overlay after follow through")
	check(seen.size()==3,family+" didn't play three unique attacks")
	if seen.size()==3:
		check(float(seen[&"side"][0].x)<-.10 and float(seen[&"side"][2].x)>.40,family+" lacked width of cut")
		check(float(seen[&"overhead"][0].y)>.86 and float(seen[&"overhead"][2].y)<.12,family+" lacked overhead downward swing")
		check(float(seen[&"rising"][0].y)<-.21 and float(seen[&"rising"][2].y)>.52,family+" lacked rising drive")
		print("ENEMY WRIST ",g.map_id," ",family," ",seen)
	# Move out after the next telegraph: no homing damage.
	g.hp=100
	g.recover_at=-1.0
	foe.next=siege.elapsed
	foe.at=at
	g.position_xz=at+Vector2.UP*1.07
	check(siege._hero_attack(foe),family+" failed dodge setup")
	g.position_xz=at+Vector2.RIGHT*2.9
	tick(foe,32)
	check(g.hp==100 and count_event("enemySwingMiss",foe.id)>0,family+" locked swing chased a dodge")
	foe.hp=0

func test_recoil(at: Vector2) -> void:
	var lifted: Dictionary={}
	for i in STYLES.size():
		var style: StringName=STYLES[i]
		var foe:=spawn("runner",at)
		g.hp=100
		g.recover_at=-1.0
		g.position_xz=at+Vector2.UP*1.12
		check(siege._hero_attack(foe),String(style)+" failed interrupt fixture")
		check(siege.axe(0.0,style)==0 and siege.last_axe_impacts.is_empty(),String(style)+" hit backwards")
		var before: int=foe.hp
		var hits: int=siege.axe(PI,style)
		check(hits==1 and foe.hp==before-44 and not foe.has("hero_swing") and foe.has("axe_recoil"),String(style)+" took unexpected damage or didn't interrupt")
		if not foe.has("axe_recoil"): continue
		var snapshot: Array=siege.last_axe_impacts
		check(snapshot.size()==1 and snapshot[0].at==at and snapshot[0].remaining_hp==foe.hp,"feedback snapshot missing actual target HP/position")
		var height:=0.0
		var last_height:=0.0
		var landed_at:=at
		# A route behind the victim makes the crowd solver bend the very
		# last part of the recoil. That sideways travel must not steer the head.
		foe.route=PackedVector2Array([at+Vector2(2,6)])
		foe.point=0
		siege.planning_steps=true
		for j in 35:
			siege.motion.begin([foe])
			tick(foe,1)
			height=maxf(height,foe.node.position.y-g.ground(foe.at))
			if not foe.has("axe_recoil"):
				last_height=foe.node.position.y-g.ground(foe.at)
				landed_at=foe.at
				check(landed_at.x>at.x and absf(foe.node.rotation.y)<.02,String(style)+" facing changed to the recoil direction on landing")
				break
		siege.planning_steps=false
		var distance:=landed_at.distance_to(at)
		lifted[style]=[height,distance]
		check(distance>.45 and distance<1.40 and landed_at.y>at.y and absf(last_height)<.001 and count_event("enemyRecoilLand",foe.id)==1,String(style)+" bad travel, landing or direction")
		check(g.hp==100,String(style)+" canceled enemy strike still hit")
		foe.hp=0
	if lifted.size()==3:
		check(float(lifted[&"rising"][0])>.43 and float(lifted[&"rising"][0])>float(lifted[&"side"][0])*2.4 and float(lifted[&"overhead"][0])<.14,"axe profiles share identical bounce")
		print("AXE RECOIL ",g.map_id," ",lifted)
	# Put a real obstacle behind the victim. The arcing root does not travel
	# through walls even though the strike itself came from the other side.
	g.position_xz=Vector2(6,-6)
	g.arcade_horde.grant_sections(1)
	var wall_id:String=g.arcade_horde.place("wall",Vector2(1,-6))
	var panel:Dictionary=g.build.records.get(wall_id,{})
	check(not panel.is_empty(),"missing stone wall in recoil fixture")
	if not panel.is_empty():
		var center:=Vector2(panel.x,panel.z)
		var edges: Array=g.build.shape(panel)
		var along:=Vector2(float(edges[2])-float(edges[0]),float(edges[3])-float(edges[1])).normalized()
		var normal:=Vector2(-along.y,along.x) if not along.is_zero_approx() else Vector2.DOWN
		var pos:=center+normal*(float(edges[4])+.52)
		var outside:=normal
		if g._blocked(pos,pos,.0,.35,"",false):
			pos=center-normal*(float(edges[4])+.52)
			outside=-normal
		var wall_foe:=spawn("runner",pos)
		g.position_xz=pos+outside*1.10
		var dir: Vector2=g.position_xz.direction_to(pos)
		siege.axe(atan2(-dir.x,-dir.y),&"rising")
		check(wall_foe.has("axe_recoil"),"wall recoil fixture didn't get a hit")
		var bounds_ok:=true
		for j in 18:
			tick(wall_foe,1)
			if (wall_foe.at-center).dot(outside)<float(edges[4])-.001: bounds_ok=false
		check(bounds_ok,"recoil passed through a real wall")
		wall_foe.hp=0

func run() -> void:
	host=(load("res://scenes/fort.tscn") as PackedScene).instantiate()
	root.add_child(host)
	await process_frame
	host._open_live()
	g=host.session
	siege=g.siege
	g.updating=false
	await process_frame
	siege.phase="wave"
	siege.elapsed=10.0
	g.now=10.0
	var at:=open_ground()
	test_poses(at,"runner")
	test_poses(at,"bone")
	test_poses(at,"champion")
	test_recoil(at)
	for family in ["mage","thrower","flyer","brute","bow"]:
		var foe:=spawn("runner" if family=="bow" else family,at,"Crest" if family=="bow" else "Moss")
		check(not siege.EnemyMelee.uses_weapon(foe),family+" special attacks overridden")
		foe.hp=0
	print("ENEMY MELEE ",g.map_id,": ",errors.is_empty())
	quit(0 if errors.is_empty() else 1)
