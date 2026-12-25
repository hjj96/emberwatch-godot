extends Node3D
## Ground boulders: exact v430 release and roll curve, with the native
## terrain/fort collision pipeline. No simulation depends on the draw rate.
const LANG = preload("res://scenes/language.gd")
var g: Node3D
var siege: Node3D
var shots: Array=[]
var dust_at := 0.0

func setup(s: Node3D, game: Node3D) -> void:
	siege=s
	g=game

func _at(row: Dictionary) -> Vector2:
	return Vector2(row.x,row.z)

func _fitting(row: Dictionary) -> Dictionary:
	return g.build.boulder_spec.branches.get(row.get("branch",""),g.build.boulder_spec.base)

func _loaded(row: Dictionary) -> Node3D:
	return row.node.find_child("RollLoaded*",true,false)

func prepare() -> void:
	for shot in shots:
		if is_instance_valid(shot.model): shot.model.queue_free()
	shots.clear()
	dust_at=0.0
	for row in g.build.records.values():
		if row.type!="rollstone" or row.hp<=0: continue
		var loaded:=_loaded(row)
		if loaded: loaded.visible=int(row.get("rolled_wave",-1))!=int(siege.wave)
		var lever: Node3D=row.node.find_child("RollLever*",true,false)
		if lever: lever.rotation.x=0.0

func _reach(row: Dictionary, from: Vector2, height: float) -> bool:
	var target:=_at(row)
	var deck: float=g.ground(target)
	var feet: float=g.ground(from)+height
	if absf(feet-deck)>.65: return false
	return siege.projectile_clear(Vector3(from.x,feet+.56,from.y),Vector3(target.x,deck+.56,target.y),row.id)

func nearby() -> Dictionary:
	var from: Vector2=g.position_xz
	var best: float=g.build.boulder_spec.base.reach
	var selected := {}
	for row in g.build.nearby(from):
		if row.type!="rollstone" or row.hp<=0 or row.has("mount"): continue
		var distance := _at(row).distance_to(from)
		if distance>best or not _reach(row,from,g.air): continue
		best=distance
		selected=row
	return selected

func hint(row: Dictionary) -> String:
	if siege.phase!="wave": return LANG.t("Осадный валун · рычаг доступен во время волны")
	if int(row.get("rolled_wave",-1))==int(siege.wave): return LANG.t("Осадный валун · зарядится к следующей волне")
	return LANG.t("L · Потянуть рычаг валуна (1 на волну)")

func pull() -> bool:
	var row:=nearby()
	if row.is_empty(): return false
	if siege.phase!="wave" or int(row.get("rolled_wave",-1))==int(siege.wave):
		g._say(hint(row))
		return false
	var p:=_at(row)
	var spec := _fitting(row)
	row.rolled_wave=siege.wave
	var lever: Node3D=row.node.find_child("RollLever*",true,false)
	if lever:
		if DisplayServer.get_name()=="headless": lever.rotation.x=-.8
		else: create_tween().tween_property(lever,"rotation:x",-.80,float(spec.releaseDelay))
	shots.append({"rig":row,"origin":p,"direction":Vector2.UP.rotated(float(row.yaw)),"spec":spec,"start":float(siege.elapsed)+float(spec.releaseDelay),"last":0.0,"hit":{},"model":null,"launched":false})
	g.events.append({"kind":"rollingLever","target":row.id,"wave":siege.wave})
	g._say(LANG.t("Камень пошёл!"))
	return true

func _point(origin: Vector2,direction: Vector2,spec: Dictionary, t: float) -> Vector2:
	var u:=clampf(t/float(spec.seconds),0,1)
	return origin+direction*float(spec.travel)*(u+.39*u*(1-u))

func obstruction(from: Vector2,to: Vector2,radius: float) -> String:
	if maxf(absf(to.x),absf(to.y))>float(g.data.meta.limit)-radius: return "boundary"
	if g.map_id=="frontier" and g._surface(to,g.data.wet)>.30 and not g.build.boardwalk.has(Vector2i(to.round())): return "water"
	return "cover" if g._blocked(from,to,0.0,radius*.85,"",false) else ""

func _finish(shot: Dictionary,at: Vector2,reason: String) -> void:
	var model: Node3D=shot.model
	if model:
		if DisplayServer.get_name()=="headless": model.queue_free()
		else:
			var tween:=create_tween()
			tween.tween_property(model,"scale",Vector3.ONE*.15,.20)
			tween.tween_callback(model.queue_free)
	if reason!="cancelled":
		g._chips(at,"stone")
		g.events.append({"kind":"rollingStop","target":shot.rig.id,"blocked":reason!="","why":reason,"count":shot.hit.size(),"at":at})

func _bowl(shot: Dictionary,from: Vector2,to: Vector2) -> void:
	var spec: Dictionary=shot.spec
	for e in siege.enemies:
		if e.hp<=0 or e.family=="flyer" or e.has("gust") or float(e.lift)>.22 or shot.hit.has(e.id): continue
		if g.build._point_gap(e.at,from,to)>float(spec.radius)+float(e.stats.radius)*.68: continue
		var a:=Vector3(to.x,g.ground(to)+.59,to.y)
		var p: Vector2=e.at
		var b:=Vector3(p.x,g.ground(p)+.59,p.y)
		if not siege.projectile_clear(a,b,shot.rig.id): continue
		shot.hit[e.id]=true
		var heavy: bool=e.family=="champion"
		siege._damage(e,int(spec.heavyDamage if heavy else spec.damage),to,false)
		if e.hp>0:
			e.stun=.34 if heavy else .49
			e.push=shot.direction*(2.5 if heavy else 4.1+float(spec.push)*1.8)
		g.events.append({"kind":"rollingContact","rig":shot.rig.id,"target":e.id,"hp":e.hp})

func tick() -> void:
	for i in range(shots.size()-1,-1,-1):
		var shot: Dictionary=shots[i]
		var t:=float(siege.elapsed)-float(shot.start)
		if t<0.0: continue
		var spec: Dictionary=shot.spec
		if not shot.launched:
			if shot.rig.hp<=0:
				shots.remove_at(i)
				continue
			shot.launched=true
			var loaded:=_loaded(shot.rig)
			if loaded: loaded.hide()
			var model: Node3D=g.build.boulder_ammo.get(shot.rig.get("branch",""),g.build.boulder_ammo.base).duplicate(0)
			add_child(model)
			shot.model=model
			g.events.append({"kind":"rollingLaunch","target":shot.rig.id,"wave":siege.wave})
		var end:=minf(t,float(spec.seconds))
		var start: float=shot.last
		var from:=_point(shot.origin,shot.direction,spec,start)
		var steps:=maxi(1,ceili((end-start)/float(spec.step)))
		var stop := ""
		for j in range(1,steps+1):
			var to:=_point(shot.origin,shot.direction,spec,lerpf(start,end,float(j)/steps))
			stop=obstruction(from,to,float(spec.radius))
			if stop!="": break
			_bowl(shot,from,to)
			from=to
		shot.last=end
		var rock: Node3D=shot.model
		rock.position=Vector3(from.x,g.ground(from)+float(spec.radius),from.y)
		var axis: Vector2=shot.direction.orthogonal()
		rock.rotation=Vector3.ZERO
		rock.rotate(Vector3(axis.x,0,axis.y),from.distance_to(shot.origin)/float(spec.radius))
		if DisplayServer.get_name()!="headless" and siege.elapsed>=dust_at:
			dust_at=siege.elapsed+.10
			g._chips(from,"stone")
		if stop!="" or end>=float(spec.seconds):
			_finish(shot,from,stop)
			shots.remove_at(i)
