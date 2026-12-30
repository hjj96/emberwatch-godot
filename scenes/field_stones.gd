extends Node3D
## Hand-thrown stones, distinct from stone resources, artillery and lever rigs.
const LANG = preload("res://scenes/language.gd")
var g: Node3D
var cfg: Dictionary
var sources: Array=[]
var projectiles: Array=[]
var carried := 0
var windup := {}
var released_at := -5.0
var prop: Node3D

func setup(live: Node3D) -> void:
	g=live
	cfg=g.build.field_data
	var mode := "normal"
	for record in cfg.maps[g.map_id][mode]:
		var row: Dictionary=record.duplicate()
		var p := Vector2(row.x,row.z)
		var rock:=_mesh()
		rock.position=Vector3(p.x,g.ground(p)+float(cfg.rockRadius)*.35,p.y)
		rock.scale*=.53
		rock.rotation.y=float(row.seed)*.068
		row.mesh=rock
		row.ready=true
		row.used=-1
		sources.append(row)
	prop=_mesh()
	prop.hide()

func _mesh() -> Node3D:
	var mesh: Node3D=g.build.field_model.duplicate(0)
	add_child(mesh)
	return mesh

func _xyz(at: Vector2, height: float) -> Vector3:
	return Vector3(at.x,g.ground(at)+height,at.y)

func near() -> Dictionary:
	if g.air>.57 or not windup.is_empty(): return {}
	var player: Vector2=g.position_xz
	var best:=INF
	var found: Dictionary={}
	for row in sources:
		if not row.ready: continue
		var point:=Vector2(row.x,row.z)
		var distance:=point.distance_to(player)
		if distance>float(cfg.pickup) or distance>=best: continue
		if not g.siege.projectile_clear(_xyz(player,g.air+.62),_xyz(point,.30),""): continue
		found=row
		best=distance
	for row in g.build.nearby(player):
		if row.type!="stoneBasket" or row.hp<=0: continue
		var point:=Vector2(row.x,row.z)
		var distance:=point.distance_to(player)
		if distance>float(cfg.pickup)+.30 or distance>=best: continue
		if not g.siege.projectile_clear(_xyz(player,g.air+.62),_xyz(point,.62),row.id): continue
		found=row
		best=distance
	return found

func hint(row: Dictionary) -> String:
	if row.is_empty(): return ""
	if row.get("type","")=="stoneBasket":
		if int(row.ammo)<=0:
			return LANG.t("Корзина пуста · I пополнить за 1 камень между волнами")
		return LANG.t("N · Взять камень из корзины (%d осталось)")%int(row.ammo)
	return LANG.t("N · Поднять метательный камень")

func take() -> bool:
	var row:=near()
	if row.is_empty():
		g._say(LANG.t("Подойди к метательному камню"))
		return false
	if carried>=int(cfg.capacity):
		g._say(LANG.t("Обе руки заняты · Y бросить"))
		return false
	var basket: bool=row.get("type","")=="stoneBasket"
	if basket:
		if row.ammo<=0:
			g._say(hint(row))
			return false
		row.ammo-=1
		g.build.draw_basket(row)
	else:
		row.ready=false
		row.used=g.siege.wave
		row.mesh.hide()
	carried+=1
	g.events.append({"kind":"fieldStoneTake","source":row.id,"basket":basket,"count":carried})
	g._say(LANG.t("Камни %d/2 · Y бросить")%carried)
	return true

func refill() -> bool:
	var row:=near()
	if row.get("type","")!="stoneBasket" or row.ammo>0 or g.siege.phase!="prep" or g.stock.stone<1:
		g._say(LANG.t("Нужна пустая корзина и 1 камень в сундуке между волнами"))
		return false
	g.stock.stone-=1
	row.ammo=2
	g.build.draw_basket(row)
	g.events.append({"kind":"fieldBasketRefill","id":row.id,"count":2})
	g._say(LANG.t("Корзина пополнена"))
	return true

func renew() -> void:
	var left:=14
	for row in sources:
		if left<=0: break
		if row.ready or row.used>=g.siege.wave: continue
		row.ready=true
		row.mesh.show()
		left-=1

func begin(aim: Vector2) -> bool:
	if not g.siege.phase in ["prep","wave"] or carried<1 or g.air>.10 or g.now<g.attack_at or not g.rune_hammer.flight.is_empty() or not windup.is_empty(): return false
	var at: Vector2=g.position_xz
	var v:=aim-at
	if v.length_squared()<.18*.18: return false
	var end:=at+v.normalized()*clampf(v.length(),float(cfg.near),float(cfg.range))
	if maxf(absf(end.x),absf(end.y))>float(g.data.meta.limit): return false
	windup={"origin":at,"end":end,"direction":v.normalized(),"start":g.now,"release":g.now+float(cfg.setup)}
	g.contact_at=-1
	return true

func heading() -> float:
	var v: Vector2=windup.get("direction",Vector2.UP)
	return atan2(-v.x,-v.y)

func pose() -> void:
	if not is_instance_valid(prop): return
	# A stone occupies HandR. Restore the selected tool on release or
	# cancellation, leaving the repair system in control of PalmR itself.
	if prop.visible and windup.is_empty(): g.rune_hammer._sync_mesh()
	prop.visible=not windup.is_empty()
	if prop.visible:
		if g.rune_hammer.axe_mesh: g.rune_hammer.axe_mesh.hide()
		g.rune_hammer.carried.hide()
		var hand: Array=g.motion_keys.get("HandR",[])
		var at: Vector2=g.position_xz
		prop.position=(hand[0] as Node3D).global_position+Vector3.UP*.15 if not hand.is_empty() else _xyz(at,1.3)

func _fly(a: Vector3,b: Vector3,u: float) -> Vector3:
	return a.lerp(b,u)+Vector3.UP*(4.0*1.62*u*(1.0-u))

func _launch() -> void:
	var end: Vector2=windup.end
	var at: Vector2=g.position_xz
	var direction: Vector2=windup.direction
	var p:=at+direction*.67
	projectiles.append({"from":Vector3(p.x,g.ground(at)+1.74,p.y),"to":_xyz(end,float(cfg.rockRadius)),
		"duration":.51+at.distance_to(end)*.019,"age":0.0,"model":_mesh(),"direction":direction})
	windup.clear()
	carried-=1
	released_at=g.now
	g.attack_at=g.now+float(cfg.recovery)
	g.events.append({"kind":"crewStoneLaunch","count":carried,"ground":end,"origin":at})

func _impact(shot: Dictionary, point: Vector3, covered: bool) -> void:
	var at:=Vector2(point.x,point.z)
	var hits:=0
	if not covered and g.siege.phase=="wave":
		for foe in g.siege.enemies:
			if foe.hp<=0 or foe.family=="flyer" or foe.has("gust") or float(foe.lift)>.22: continue
			var target: Vector2=foe.at
			var fraction:=at.distance_to(target)/float(cfg.radius)
			if fraction>1.0 or not g.siege.projectile_clear(point,_xyz(target,.62),""): continue
			var hit:=roundi(lerpf(float(cfg.center),float(cfg.splash),fraction))
			g.siege.tower_hit(foe,hit,at,false)
			if foe.hp>0:
				foe.stun=maxf(float(foe.stun),.26+.2*(1-fraction))
				foe.push=(at.direction_to(target) if at.distance_squared_to(target)>.045*.045 else shot.direction)*(7.0-3.1*fraction)
			hits+=1
	g._chips(at,"stone")
	g.events.append({"kind":"crewStoneImpact","covered":covered,"count":hits,"at":at})
	shot.model.queue_free()

func tick(dt: float) -> void:
	if not windup.is_empty():
		if g.air>.16 or g.position_xz.distance_to(windup.origin)>.76 or not g.siege.phase in ["prep","wave"]:
			windup.clear()
		elif g.now>=float(windup.release): _launch()
	for i in range(projectiles.size()-1,-1,-1):
		var shot: Dictionary=projectiles[i]
		var time:=minf(float(shot.age)+dt,float(shot.duration))
		var a: Vector3=shot.from
		var b: Vector3=shot.to
		var last:=_fly(a,b,float(shot.age)/float(shot.duration))
		var blocked:=false
		var steps:=maxi(1,ceili((time-float(shot.age))/.03))
		for j in range(1,steps+1):
			var u:=lerpf(float(shot.age),time,float(j)/steps)/float(shot.duration)
			var pt:=_fly(a,b,u)
			if not g.siege.projectile_clear(last,pt,""):
				blocked=true
				break
			last=pt
		if blocked or time>=float(shot.duration):
			_impact(shot,last,blocked)
			projectiles.remove_at(i)
		else:
			shot.age=time
			shot.model.position=last
			shot.model.rotate_x(dt*6.4)
