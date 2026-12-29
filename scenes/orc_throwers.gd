extends Node3D
## Specialized raiders use a fixed, readable windup and a detached shot.
## Panels take priority. An exposed hero can be targeted when no panel is available.
const LANG = preload("res://scenes/language.gd")
const HERO_SLOT := "@hero"
const Reach = preload("res://scenes/enemy_reach.gd")
var g: Node3D
var s: Node3D
var cfg: Dictionary
var reservations := {}
var shots: Array=[]

func setup(live: Node3D, siege: Node3D) -> void:
	g=live
	s=siege
	cfg=JSON.parse_string(FileAccess.get_file_as_string("res://data/orc-throwers-v430.json"))

func _xyz(at: Vector2, height: float) -> Vector3:
	return Vector3(at.x,g.ground(at)+height,at.y)

func _panel(row: Dictionary) -> bool:
	return row.hp>0 and g.build.is_panel(row.type) and not g.build.is_passable(row) and row.type!="parapet" and float(row.get("bottom",-100.0))<g.build.storeys.datum+.1

func _target(foe: Dictionary) -> Dictionary:
	var origin: Vector2=foe.at
	var chosen := {}
	var best := INF
	var eye := _xyz(origin,.72)
	for row in g.build.along(origin,Vector2.ZERO):
		if not _panel(row) or reservations.has(row.id): continue
		if s.hexes.reserved.has(row.id): continue
		var shape: Array=g.build.shape(row)
		var a:=Vector2(shape[0],shape[1])
		var b:=Vector2(shape[2],shape[3])
		if g.build._gap_line(origin,Vector2.ZERO,a,b)>float(shape[4])+.20: continue
		var seat:=Reach.face(shape,origin)
		var distance:=origin.distance_to(seat)
		if distance<float(cfg.near) or distance>float(cfg.far) or distance>=best: continue
		if not s.projectile_clear(eye,_xyz(seat,.72),row.id): continue
		if not _has_arc(origin,seat,row.id): continue
		chosen={"wall":row,"seat":seat,"slot":row.id,"hero":false}
		best=distance
	return chosen

func _exposed_hero(foe: Dictionary) -> Dictionary:
	if g.hp<=0 or g.air>.72 or reservations.has(HERO_SLOT): return {}
	var origin: Vector2=foe.at
	var seat: Vector2=g.position_xz
	var distance:=origin.distance_to(seat)
	if distance<float(cfg.near) or distance>float(cfg.far): return {}
	# Do not choose the hero through a wall, even if the arc could clear it.
	if not s.projectile_clear(_xyz(origin,.72),_xyz(seat,.72),""): return {}
	if not _has_arc(origin,seat,"",.30): return {}
	return {"wall":{},"seat":seat,"slot":HERO_SLOT,"hero":true}

func _has_arc(origin: Vector2,seat: Vector2,ignore: String, landing_height := .83) -> bool:
	var start:=_xyz(origin+origin.direction_to(seat)*float(cfg.reach),float(cfg.lift))
	var flight: Dictionary={"from":start,"to":_xyz(seat,landing_height)}
	var n:=ceili(float(cfg.flight)/.014)
	var last:=start
	for i in range(1,n+1):
		var next:=_at(flight,float(i)*float(cfg.flight)/n)
		if not s.projectile_clear(last,next,ignore): return false
		last=next
	return true

func _prop(foe: Dictionary) -> Node3D:
	if not foe.has("rock_prop"):
		var fresh: Node3D=g.build.field_model.duplicate(0)
		foe.node.add_child(fresh)
		fresh.scale*=float(cfg.rockRadius)/float(g.build.field_data.rockRadius)
		fresh.position=Vector3(0,1.30,-.46)
		foe.rock_prop=fresh
	return foe.rock_prop

func abort(foe: Dictionary,why: String) -> void:
	if not foe.has("throw_order"): return
	var order: Dictionary=foe.throw_order
	reservations.erase(order.slot)
	s.enemy_fx.stop(order)
	if is_instance_valid(foe.get("rock_prop")): foe.rock_prop.hide()
	foe.erase("throw_order")
	foe.throw_ready=float(s.elapsed)+float(cfg.interrupted)
	g.events.append({"kind":"orcBoulderDrop","target":foe.id,"reason":why})
	g._chips(foe.at,"stone")

func aim(foe: Dictionary, fallback: Vector2) -> Vector2:
	if foe.has("throw_order"):
		var point: Vector2=foe.throw_order.seat
		return (foe.at as Vector2).direction_to(point)
	return foe.get("throw_aim",fallback)

func update(foe: Dictionary) -> bool:
	if not foe.get("thrower",false): return false
	var now: float=s.elapsed
	if foe.has("throw_order"):
		var order: Dictionary=foe.throw_order
		if (not order.hero and not _panel(order.wall)) or foe.at.distance_to(order.origin)>.76:
			abort(foe,"target or stance lost")
			return false
		if now+.000001>=float(order.end): _release(foe,order)
		return true
	if now<float(foe.get("throw_released",-5.0))+float(cfg.recovery): return true
	if now<float(foe.get("throw_ready",0.0)) or now<float(foe.next) or (foe.at as Vector2).length()>25.0: return false
	if now<float(foe.get("throw_probe",0.0)): return false
	foe.throw_probe=now+.26
	var host: Vector2=g.position_xz
	if g.air<1.2 and host.distance_to(foe.at)<2.06 and s.projectile_clear(_xyz(host,.72),_xyz(foe.at,.72),""): return false
	var choice:=_target(foe)
	if choice.is_empty(): choice=_exposed_hero(foe)
	if choice.is_empty(): return false
	choice.origin=foe.at
	choice.start=now
	choice.end=now+float(cfg.setup)
	choice.to=_xyz(choice.seat,.30 if choice.hero else .83)
	choice.from=_xyz(foe.at,1.3)
	choice.contact=choice.end
	s.enemy_fx.aim(s,choice,"rock",cfg.radius)
	foe.throw_order=choice
	reservations[choice.slot]=foe.id
	var prop:=_prop(foe)
	prop.show()
	foe.strike=-5.0
	g.events.append({"kind":"orcBoulderWindup","target":foe.id,"wall":choice.wall.get("id",""),"hero":choice.hero,"at":choice.seat,"ends":choice.end})
	g._say(LANG.t("Камнемет целится в тебя. Выйди из круга!") if choice.hero else LANG.t("Камнемет метит в стену. Сбей замах!"))
	return true

func pose(foe: Dictionary) -> void:
	if not foe.parts.has_all(["HandL","HandR"]): return
	var holding := foe.has("throw_order")
	var age := float(s.elapsed)-float(foe.get("throw_released",-10.))
	if not holding and age>=float(cfg.recovery): return
	var t := 1.
	if holding:
		t=clampf(inverse_lerp(foe.throw_order.start,foe.throw_order.end,s.elapsed),0.,1.)
	var load := smoothstep(.09,.68,t)
	var sling := smoothstep(.78,1.,t)
	var follow := 0. if holding else smoothstep(0.,.14,age)
	var recover := 1. if holding else 1.-smoothstep(.14,cfg.recovery,age)
	var carry: Vector3
	var bank:=0.
	if foe.get("shoulder_throw",false):
		# Load beside the right pauldron. Turn the grip around the stone
		# as it sweeps forwards, following through across the chest.
		bank=load*(1.-sling)
		var arc:=sling*PI*.5
		carry=Vector3(-.98*load*cos(arc)+.44*follow,1.03+.44*load+.20*sling-.58*follow,
			.89-.45*load*(1.-sin(arc))+.13*sin(PI*load)+.08*follow)
	else:
		# Lift in front of the face before taking the weight overhead.
		# Lead with the hands on the way down, clearing the helmet rim.
		var back:=smoothstep(.68,1.,load)*(1.-smoothstep(0.,.68,sling))
		carry=Vector3(0,1.08+1.59*load-1.0*sling-.63*follow,
			.89-.78*back+.13*sin(PI*load)+.12*follow)
	for side in [-1,1]:
		var joint: Node3D=foe.parts.HandL[0] if side>0 else foe.parts.HandR[0]
		var grip:=carry+Vector3(side*(.29+.16*follow),-.04+.10*side*bank,0).rotated(Vector3.UP,-.78*bank)
		joint.position=joint.position.lerp(grip,recover)
		joint.rotation=joint.rotation.lerp(Vector3(-1.4*load+1.52*sling+.54*follow+.86*bank,-side*.43-.78*bank,side*.26),recover)
	if holding:
		var left: Node3D=foe.parts.HandL[0]
		var right: Node3D=foe.parts.HandR[0]
		var center:=left.global_position.lerp(right.global_position,.5)+Vector3.UP*.12
		foe.rock_prop.global_position=center
		foe.throw_order.from=center

func _release(foe: Dictionary, order: Dictionary) -> void:
	foe.throw_aim=Vector2(foe.at).direction_to(order.seat)
	foe.node.rotation.y=s._yaw(foe.throw_aim)
	pose(foe)
	var projectile: Node3D=foe.rock_prop
	# Reparent the held object without changing its transform.
	projectile.reparent(self,true)
	foe.erase("rock_prop")
	order.model=projectile
	order.start=float(s.elapsed)
	order.launch=order.start
	order.from=projectile.position
	order.last=order.from
	order.source=foe.id
	order.age=0.
	order.duration=float(cfg.flight)
	order.arc=float(cfg.apex)
	shots.append(order)
	s.enemy_fx.release(order,"rock")
	foe.erase("throw_order")
	foe.throw_released=s.elapsed
	foe.throw_ready=float(s.elapsed)+float(cfg.cooldown)
	var muzzle:=Vector2(projectile.position.x,projectile.position.z)
	g.events.append({"kind":"orcBoulderLaunch","target":foe.id,"wall":order.wall.get("id",""),"hero":order.hero,"origin":muzzle,"family":foe.family})

func _at(shot: Dictionary,age: float) -> Vector3:
	var t:=clampf(age/float(cfg.flight),0,1)
	var a: Vector3=shot.from
	var b: Vector3=shot.to
	return a.lerp(b,t)+Vector3.UP*sin(PI*t)*float(cfg.apex)

func _hero_at_impact(point: Vector3, source: String) -> bool:
	var landing:=Vector2(point.x,point.z)
	var host: Vector2=g.position_xz
	if landing.distance_squared_to(host)>pow(float(cfg.radius),2): return false
	var y: float=g.ground(host)+g.air
	if absf(y-g.ground(landing))>.75: return false
	var torso:=Vector3(host.x,y+.56*g.MAIN.ACTOR_SCALE,host.y)
	if not s.projectile_clear(point+Vector3.UP*.13,torso,""): return false
	return g.hurt_hero(int(cfg.damage),source)

func tick() -> void:
	for i in range(shots.size()-1,-1,-1):
		var shot: Dictionary=shots[i]
		var time:=clampf(float(s.elapsed)-float(shot.start),0,float(cfg.flight))
		var last:=_at(shot,float(shot.age))
		if g.battle_forge and not g.battle_forge.combat.time_fields.is_empty() and g.battle_forge.combat.time_frozen(Vector2(last.x,last.z)):
			# Retain the trajectory's local clock and the reserved landing slot.
			shot.start = float(s.elapsed)-float(shot.age)
			shot.launch = shot.start
			continue
		var blocked:=false
		var n:=maxi(1,ceili((time-float(shot.age))/.03))
		for j in range(1,n+1):
			var to:=_at(shot,lerpf(float(shot.age),time,float(j)/n))
			if not s.projectile_clear(last,to,shot.wall.get("id","")):
				blocked=true
				break
			last=to
		if blocked or time>=float(cfg.flight)-.000001:
			var hit:=false
			if not blocked:
				if shot.hero:
					hit=_hero_at_impact(last,shot.source)
				elif _panel(shot.wall):
					s._structure_hit(shot.wall,{"id":shot.source},int(cfg.panelDamage))
					hit=true
			var ground:=Vector2(last.x,last.z)
			if shot.hero or not hit: g._chips(ground,"stone")
			g.events.append({"kind":"orcBoulderImpact","target":shot.source,"wall":shot.wall.get("id",""),"hero":shot.hero,"blocked":blocked,"hit":hit,"at":ground})
			s.enemy_fx.hit(shot,"rock",last)
			discard(i)
		else:
			shot.model.rotate_x((time-float(shot.age))*5.0)
			shot.model.position=last
			shot.last=last
			shot.age=time

func discard(i: int) -> void:
	var shot: Dictionary=shots[i]
	s.enemy_fx.stop(shot)
	reservations.erase(shot.slot)
	if is_instance_valid(shot.model): shot.model.queue_free()
	shots.remove_at(i)

func reset() -> void:
	for foe in s.enemies:
		if foe.has("throw_order"): abort(foe,"wave ended")
	for i in range(shots.size()-1,-1,-1): discard(i)
	reservations.clear()
