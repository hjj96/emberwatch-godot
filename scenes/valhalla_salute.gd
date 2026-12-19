extends Node3D
## Manual once-per-wave rune barrage. Wind-up and three beats use the combat
## clock, not frame callbacks. Other buildings still use their original code.
const KIND:="salute"
const COST:={"wood":8,"stone":4,"shard":2}
const REACH:=2.45
const RANGE:=[4.0,6.8,9.6]
const IMPACT:=[1.06,1.40,1.74]
const RADIUS:=2.05
const MAX_ACTIVE:=4
const FX=preload("res://scenes/valhalla_salute_fx.gd")
var g:Node3D
var b:Node3D
var shots:Array=[]
var pools:Array=[]
var last_phase:=""
var last_wave:=-1

func setup(build:Node3D,game:Node3D) -> void:
	b=build
	g=game

func nearby() -> Dictionary:
	var best:=REACH*REACH
	var found:={}
	for row:Dictionary in b.nearby(g.position_xz):
		if row.type!=KIND or row.hp<=0: continue
		var at:=Vector2(row.x,row.z)
		var gap:float=g.position_xz.distance_squared_to(at)
		if gap>best or absf(g.ground(at)-g.ground(g.position_xz)-g.air)>.85: continue
		if not g.siege.projectile_clear(_world(g.position_xz,.66),_world(at,.66),row.id): continue
		best=gap
		found=row
	return found

func hint(row:Dictionary) -> String:
	if g.siege.phase!="wave": return "Салют Вальхаллы · заряд готов к осаде"
	if int(row.get("salute_wave",-1))==int(g.siege.wave): return "Салют отгремел · новый заряд к следующей волне"
	return "L · Салют Вальхаллы · один залп на волну"

func _world(pt:Vector2,h:float) -> Vector3:
	return Vector3(pt.x,g.ground(pt)+h,pt.y)

func _loaded(row:Dictionary,visible_charge:bool) -> void:
	if not is_instance_valid(row.get("node")): return
	var mark:Node3D=row.node.get_node_or_null("Loaded")
	if mark: mark.visible=visible_charge

func fire(row:Dictionary) -> bool:
	if row.is_empty() or row.get("type")!=KIND or row.hp<=0: return false
	if g.siege.phase!="wave" or int(row.get("salute_wave",-1))==int(g.siege.wave):
		g._say(hint(row))
		return false
	if shots.size()>=MAX_ACTIVE:
		g._say("Подожди, предыдущий салют ещё гремит")
		return false
	var origin:=Vector2(row.x,row.z)
	var front:=Vector2.UP.rotated(float(row.yaw))
	var spots:Array[Vector3]=[]
	for dist:float in RANGE:
		var p:=origin+front*dist
		if maxf(absf(p.x),absf(p.y))>float(g.data.meta.limit)-.5: break
		spots.append(_world(p,.08))
	if spots.is_empty():
		g._say("Залп направлен за пределы поля")
		return false
	row.salute_wave=int(g.siege.wave)
	var shot:={"rig":row,"wave":int(g.siege.wave),"age":0.0,"next":0,"seen":{},"front":front,"spots":spots,"pool":-1}
	if DisplayServer.get_name()!="headless":
		var idx:=_acquire()
		shot.pool=idx
		pools[idx].stage(_world(origin,1.60),spots,front)
	shots.append(shot)
	g.events.append({"kind":"saluteRelease","rig":row.id,"wave":g.siege.wave})
	g._say("За Вальхаллу!")
	return true

func _acquire() -> int:
	for i in pools.size():
		if not pools[i].visible: return i
	var next:=FX.new()
	add_child(next)
	next.setup()
	pools.append(next)
	return pools.size()-1

func _strike(s:Dictionary,index:int) -> void:
	var spot:Vector3=s.spots[index]
	var center:=Vector2(spot.x,spot.z)
	var pops:=0
	for foe:Dictionary in g.siege.enemies:
		if foe.hp<=0 or s.seen.has(foe.id) or foe.family=="flyer": continue
		if center.distance_squared_to(foe.at)>RADIUS*RADIUS: continue
		s.seen[foe.id]=true
		g.siege._damage(foe,30,center,false)
		if foe.hp>0 and not foe.has("gust"):
			var heavy:bool=foe.family=="champion"
			foe.stun=maxf(foe.stun,.23 if heavy else .45)
			foe.push=(s.front+center.direction_to(foe.at)*.52).normalized()*(2.5 if heavy else 4.7)
			# Reuse the game's native collision-checked flight + landing pose. Only two
			# flyers per beat; the remainder stagger instead of all jumping together.
			if not heavy and pops<2:
				var pos:Vector2=foe.at
				foe.gust={"center":pos,"angle":0.0,"radius":0.0,"turn":0.0,"apex":0.0,"end":pos+s.front*.60,"at":g.siege.elapsed,"seconds":.43+.06*pops,"height":.78+.22*pops,"source":s.rig.id}
				pops+=1
	g.events.append({"kind":"saluteBeat","rig":s.rig.id,"index":index,"at":center})

func tick(dt:float) -> void:
	var phase:String=g.siege.phase
	var wave:int=g.siege.wave
	if phase!=last_phase or wave!=last_wave:
		last_phase=phase
		last_wave=wave
		for row:Dictionary in b.records.values():
			if row.type==KIND: _loaded(row,phase!="wave" or int(row.get("salute_wave",-1))!=wave)
	for i in range(shots.size()-1,-1,-1):
		var s:Dictionary=shots[i]
		var rig:Dictionary=s.rig
		var cancel:bool=phase!="wave" or wave!=int(s.wave) or not is_instance_valid(rig.node) or rig.hp<=0 or not b.records.has(rig.id)
		if not cancel:
			s.age+=dt
			if s.age>=.42: _loaded(rig,false)
			while int(s.next)<s.spots.size() and s.age>=float(IMPACT[s.next]):
				_strike(s,s.next)
				s.next+=1
			if s.pool>=0: pools[s.pool].pose(s.age)
		if cancel or s.age>=2.40:
			if s.pool>=0: pools[s.pool].hide()
			shots.remove_at(i)
