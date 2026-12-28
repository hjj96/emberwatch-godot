extends Node3D
## Short, readable siege spell. The wall is chosen once; the spell never
## changes targets after release, and the marker follows the cast lifecycle.
const ARC := .38
const FLIGHT := .42
const Reach = preload("res://scenes/enemy_reach.gd")
var g: Node3D
var siege: Node3D
var shots: Array[Dictionary]=[]
var reserved := {}

func setup(live: Node3D, raid: Node3D) -> void:
	g=live
	siege=raid

func _target(foe: Dictionary) -> Dictionary:
	var origin: Vector2=foe.at
	var chosen := {}
	var best: float=siege.db.mage.reach
	for row in g.build.records.values():
		if row.hp<=0 or not g.build.is_panel(row.type) or g.build.is_passable(row) or reserved.has(row.id) or siege.throwers.reservations.has(row.id): continue
		var point:=Vector2(row.x,row.z)
		var distance:=origin.distance_to(point)
		if distance>=best or distance<=1.75: continue
		var start: Vector3=siege._world(origin+origin.direction_to(point)*.36,1.30)
		var end: Vector3=siege._world(Reach.face(g.build.shape(row),origin),.78)
		if not siege.projectile_clear(start,end,row.id,"",ARC): continue
		best=distance
		chosen={"wall":row,"from":start,"to":end}
	return chosen

func clear_order(foe: Dictionary) -> void:
	if foe.has("hex_order"):
		var order: Dictionary=foe.hex_order
		siege.enemy_fx.stop(order)
		reserved.erase(order.wall.id)
		foe.erase("hex_order")
	foe.hex_target={}
	foe.hex_end=-1.0

func update(foe: Dictionary) -> bool:
	var now: float=siege.elapsed
	if foe.has("hex_order"):
		var order: Dictionary=foe.hex_order
		if order.wall.hp<=0 or g.build.is_passable(order.wall):
			clear_order(foe)
			foe.hex_next=now+1.0
			return true
		if now+.000001>=float(foe.hex_end):
			foe.hex_aim=Vector2(foe.at).direction_to(Vector2(order.to.x,order.to.z))
			if foe.has("bestiary"):
				order.from=foe.node.release_cast(foe,foe.hex_aim,now)
			else:
				foe.node.rotation.y=siege._yaw(foe.hex_aim)
				pose(foe)
			order.launch=now
			siege.enemy_fx.release(order,order.kind)
			order.source=foe.id
			order.damage=foe.stats.damage if foe.has("bestiary") else siege.db.mage.damage
			order.last=order.from
			shots.append(order)
			foe.erase("hex_order")
			foe.hex_end=-1.0
			foe.hex_target={}
			foe.hex_next=now+float(siege.db.mage.rest)
			# A spell has its own recovery. Writing the melee marker here
			# could replay the end of Attack after the cast was already over.
			foe.cast_release=now
			g.events.append({"kind":"hexLaunch","target":order.wall.id,"source":foe.id,"origin":foe.at})
		return true
	if now<float(foe.hex_next) or now<float(foe.get("hex_probe",0.0)): return false
	foe.hex_probe=now+.25
	var order:=_target(foe)
	if order.is_empty(): return false
	order.start=now
	foe.hex_order=order
	foe.hex_target=order.wall
	foe.hex_aim=Vector2(foe.at).direction_to(Vector2(order.to.x,order.to.z))
	foe.hex_end=now+float(siege.db.mage.wind)
	order.contact=foe.hex_end
	order.kind="hex"
	if foe.has("bestiary"): order.kind=siege.ranged.PROFILES[foe.bestiary][0]
	order.arc=ARC
	order.duration=FLIGHT
	siege.enemy_fx.aim(siege,order,order.kind,.68)
	reserved[order.wall.id]=foe.id
	g.events.append({"kind":"hexWindup","target":order.wall.id,"wave":siege.wave,"source":foe.id})
	return true

func tick() -> void:
	for i in range(shots.size()-1,-1,-1):
		var shot: Dictionary=shots[i]
		var beat:=clampf((float(siege.elapsed)-float(shot.launch))/FLIGHT,0,1)
		var from: Vector3=shot.from
		var to: Vector3=shot.to
		var at:=from.lerp(to,beat)+Vector3.UP*sin(beat*PI)*ARC
		var blocked: bool=not siege.projectile_clear(shot.last,at,shot.wall.id)
		if not blocked and beat<1.0:
			shot.last=at
			continue
		var hit: bool=not blocked and shot.wall.hp>0 and not g.build.is_passable(shot.wall)
		if hit:
			siege._structure_hit(shot.wall,{"id":shot.source},int(shot.damage))
			g.events.append({"kind":"hexHit","target":shot.wall.id,"wave":siege.wave})
		g.events.append({"kind":"hexImpact","source":shot.source,"target":shot.wall.id,"at":Vector2(at.x,at.z),"blocked":blocked,"hit":hit})
		siege.enemy_fx.hit(shot,shot.kind,at)
		_discard(shot)
		shots.remove_at(i)

func pose(foe: Dictionary) -> void:
	if not foe.parts.has_all(["HandL","HandR"]): return
	var holding := foe.has("hex_order")
	var age := float(siege.elapsed)-float(foe.get("cast_release",-10.))
	if not holding and age>.34: return
	var t := 1.
	if holding: t=clampf(inverse_lerp(foe.hex_order.start,foe.hex_end,siege.elapsed),0.,1.)
	var gather := smoothstep(.02,.68,t)
	var thrust := smoothstep(.78,1.,t)
	var influence := gather if holding else 1.-smoothstep(.055,.34,age)
	var flick := 0. if holding else sin(PI*age/.34)
	var wand: Node3D=foe.parts.HandR[0]
	var offhand: Node3D=foe.parts.HandL[0]
	var grip:=Vector3(-.38+.19*thrust,1.78-.44*thrust,.12+.73*thrust)
	var roll:=Vector3(-.85+.97*thrust+.18*flick,.25,.19)
	var palm:=Vector3(.24+.32*thrust,1.24-.16*thrust,.61-.42*thrust)
	if foe.get("sweep_staff",false):
		# Trace an arc outside the right shoulder, with the empty hand
		# guiding the aim. Settle into the same socket on the release key.
		var sweep:=1.-smoothstep(.64,1.,t)
		grip+=Vector3(-.40,-.65,.34)*sweep
		roll+=Vector3(.87,-.46,.90)*sweep
		palm+=Vector3(.27,.31,.27)*sweep
	wand.position=wand.position.lerp(grip,influence)
	wand.rotation=wand.rotation.lerp(roll,influence)
	offhand.position=offhand.position.lerp(palm,influence)
	if holding: foe.hex_order.from=wand.to_global(Vector3(-.17,1.3,.54))

func _discard(shot: Dictionary) -> void:
	siege.enemy_fx.stop(shot)
	reserved.erase(shot.wall.id)

func reset() -> void:
	for foe in siege.enemies:
		if foe.has("hex_order"): clear_order(foe)
	for shot in shots: _discard(shot)
	shots.clear()
	reserved.clear()
