extends Node3D
## Specialized raiders use a fixed, readable windup and a detached shot.
## Panels take priority. An exposed hero can be targeted when no panel is available.
const LANG = preload("res://scenes/language.gd")
const HERO_SLOT := "@hero"
var g: Node3D
var s: Node3D
var cfg: Dictionary
var reservations := {}
var shots: Array=[]
var ring: TorusMesh
var paint: StandardMaterial3D

func setup(live: Node3D, siege: Node3D) -> void:
	g=live
	s=siege
	cfg=JSON.parse_string(FileAccess.get_file_as_string("res://data/orc-throwers-v430.json"))
	ring=TorusMesh.new()
	ring.inner_radius=float(cfg.radius)-.12
	ring.outer_radius=float(cfg.radius)
	paint=StandardMaterial3D.new()
	paint.albedo_color=Color(cfg.ink)
	paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material=paint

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
		var center:=Vector2(row.x,row.z)
		var shape: Array=g.build.shape(row)
		var a:=Vector2(shape[0],shape[1])
		var b:=Vector2(shape[2],shape[3])
		if g.build._gap_line(origin,Vector2.ZERO,a,b)>float(shape[4])+.20: continue
		var seat:=Geometry2D.get_closest_point_to_segment(origin,a,b).lerp(center,.22)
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

func _mark(at: Vector2) -> MeshInstance3D:
	if DisplayServer.get_name()=="headless": return null
	var mark:=MeshInstance3D.new()
	mark.mesh=ring
	mark.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mark)
	mark.position=_xyz(at,.105)
	return mark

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
	if is_instance_valid(order.mark): order.mark.queue_free()
	if is_instance_valid(foe.get("rock_prop")): foe.rock_prop.hide()
	foe.erase("throw_order")
	foe.throw_ready=float(s.elapsed)+float(cfg.interrupted)
	g.events.append({"kind":"orcBoulderDrop","target":foe.id,"reason":why})
	g._chips(foe.at,"stone")

func aim(foe: Dictionary, fallback: Vector2) -> Vector2:
	if foe.has("throw_order"):
		var point: Vector2=foe.throw_order.seat
		return (foe.at as Vector2).direction_to(point)
	return fallback

func update(foe: Dictionary) -> bool:
	if not foe.get("thrower",false): return false
	var now: float=s.elapsed
	if foe.has("throw_order"):
		var order: Dictionary=foe.throw_order
		if (not order.hero and not _panel(order.wall)) or foe.at.distance_to(order.origin)>.76:
			abort(foe,"target or stance lost")
			return false
		var beat:=clampf((now-float(order.start))/float(cfg.setup),0,1)
		var prop:=_prop(foe)
		prop.position.y=lerpf(1.02,1.86,smoothstep(0,.66,beat))
		if is_instance_valid(order.mark): order.mark.scale=Vector3.ONE*lerpf(.72,1.0,beat)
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
	choice.mark=_mark(choice.seat)
	foe.throw_order=choice
	reservations[choice.slot]=foe.id
	var prop:=_prop(foe)
	prop.show()
	foe.strike=-5.0
	g.events.append({"kind":"orcBoulderWindup","target":foe.id,"wall":choice.wall.get("id",""),"hero":choice.hero,"at":choice.seat,"ends":choice.end})
	g._say(LANG.t("Камнемет целится в тебя. Выйди из круга!") if choice.hero else LANG.t("Камнемет метит в стену. Сбей замах!"))
	return true

func _release(foe: Dictionary, order: Dictionary) -> void:
	var direction:=aim(foe,Vector2.UP)
	var muzzle: Vector2=(foe.at as Vector2)+direction*float(cfg.reach)
	var projectile: Node3D=g.build.field_model.duplicate(0)
	add_child(projectile)
	projectile.position=_xyz(muzzle,float(cfg.lift))
	projectile.scale*=float(cfg.rockRadius)/float(g.build.field_data.rockRadius)
	shots.append({"model":projectile,"start":float(s.elapsed),"age":0.0,"from":projectile.position,
		"to":_xyz(order.seat,.30 if order.hero else .83),"wall":order.wall,"slot":order.slot,
		"hero":order.hero,"source":foe.id,"mark":order.mark})
	foe.erase("throw_order")
	foe.rock_prop.hide()
	foe.throw_released=s.elapsed
	foe.throw_ready=float(s.elapsed)+float(cfg.cooldown)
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
	var torso:=Vector3(host.x,y+.56,host.y)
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
			reservations.erase(shot.slot)
			if is_instance_valid(shot.mark): shot.mark.queue_free()
			shot.model.queue_free()
			shots.remove_at(i)
		else:
			shot.model.rotate_x((time-float(shot.age))*5.0)
			shot.model.position=last
			shot.age=time

func reset() -> void:
	for foe in s.enemies:
		if foe.has("throw_order"): abort(foe,"wave ended")
	for shot in shots:
		if is_instance_valid(shot.mark): shot.mark.queue_free()
		shot.model.queue_free()
	shots.clear()
	reservations.clear()
