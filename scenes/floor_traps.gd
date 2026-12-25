extends Node
## Original v430 trap geometry, pressure timings and rates.
## Gust is deliberately also offered in the native Normal sandbox.
var siege: Node3D
var g: Node3D

func setup(session_siege: Node3D, game: Node3D) -> void:
	siege=session_siege
	g=game

func _model(row: Dictionary, prefix: String) -> Node3D:
	if not row.has("trap_models"):
		var parts := {}
		for key in ["Teeth","Rails","Halo","Funnel"]:
			parts[key]=row.node.find_child("Trap"+key+"*",true,false)
		row.trap_models=parts
	return row.trap_models[prefix]

func _show(row: Dictionary, part: String, on: bool) -> void:
	var model := _model(row,part)
	if is_instance_valid(model): model.visible=on

func reset() -> void:
	for row in g.build.records.values():
		if row.hp<=0 or not g.build.traps.has(row.type): continue
		row.erase("cycle")
		for part in ["Teeth","Rails","Halo","Funnel"]: _show(row,part,false)

func _clear(from: Vector2,to: Vector2, radius: float) -> bool:
	var steps:=maxi(1,ceili(from.distance_to(to)/.19))
	var last:=from
	for i in range(1,steps+1):
		var at:=from.lerp(to,float(i)/steps)
		if g._blocked(last,at,0.0,radius,"",false): return false
		last=at
	return true

func _candidates(row: Dictionary, range_m: float, gust: bool) -> Array:
	var at := Vector2(row.x,row.z)
	var candidates := []
	for e in siege.enemies:
		if e.hp<=0 or e.family=="flyer" or e.has("gust") or float(e.lift)>.22: continue
		var point: Vector2=e.at
		var offset:=point-at
		if gust:
			if e.family!="runner" or float(e.get("gust_recover",0.0))>siege.elapsed or float(e.get("gust_until",0.0))>siege.elapsed or offset.length_squared()>range_m*range_m: continue
		else:
			if offset.length_squared()>2.0*range_m*range_m: continue
			var local := offset.rotated(float(row.yaw))
			if maxf(absf(local.x),absf(local.y))>=range_m: continue
		if _clear(at,point,.04): candidates.append(e)
	candidates.sort_custom(func(a,b): return at.distance_squared_to(a.at)<at.distance_squared_to(b.at))
	return candidates

func _ease(t: float) -> float:
	var u:=clampf(t,0,1)
	return u*u*(3.0-2.0*u)

func _flight_at(order: Dictionary,t: float) -> Vector2:
	var angle: float=order.angle+float(order.turn)*_ease(t/.79)
	var radius:=lerpf(order.radius,order.apex,_ease(t/.41))
	var point: Vector2=order.center+Vector2.from_angle(angle)*radius
	return point.lerp(order.end,_ease((t-.53)/.47))

func _order(row: Dictionary, e: Dictionary, slot: int) -> Dictionary:
	var center:=Vector2(row.x,row.z)
	var offset: Vector2=e.at-center
	var head: float=row.yaw-PI/2
	var angle: float=offset.angle()
	var spread: float=[0.0,.60,-.67,1.07][slot]
	for opt in [[head+spread,1.08+slot*.14,1.55],[head+spread+PI*.73,1.03,-1.28],[angle,.97,.82],[angle,.64,-.42],[angle,offset.length(),0.0]]:
		var radius:=offset.length()
		var order: Dictionary={"center":center,"angle":angle,"radius":radius,"turn":opt[2],
			"apex":radius if opt[2]==0.0 else clampf(radius*.48,.30,.81),
			"end":center+Vector2.from_angle(opt[0])*float(opt[1]),
			"at":siege.elapsed,"seconds":.90+slot*.056,"height":1.57+(slot%3)*.29,"source":row.id}
		var last: Vector2=e.at
		var valid:=true
		for n in range(1,17):
			var at:=_flight_at(order,n/16.0)
			if maxf(absf(at.x),absf(at.y))>=float(g.data.meta.limit)-float(e.stats.radius) or not _clear(last,at,e.stats.radius):
				valid=false
				break
			if g.map_id=="frontier" and (g._surface(at,g.data.wet)>.22 or g.build.boardwalk.has(Vector2i(at))):
				valid=false
				break
			last=at
		if valid: return order
	return {}

func flight(e: Dictionary,dt: float) -> bool:
	if not e.has("gust"):
		var recovery:=float(e.get("gust_recover",0.0))-float(siege.elapsed)
		if recovery<=0: return false
		e.node.rotation.z=.82*clampf(recovery/.49,0.0,1.0)
		return true
	var order: Dictionary=e.gust
	var t:=clampf((float(siege.elapsed)-float(order.at))/float(order.seconds),0,1)
	var before: Vector2=e.at
	var next:=_flight_at(order,t)
	if _clear(before,next,e.stats.radius): e.at=next
	else: t=1.0
	e.lift=float(order.height)*sin(PI*pow(t,.73))
	var move: Vector2=e.at-before
	siege._pose(e,move.normalized(),0.0,dt)
	e.node.rotation.z=TAU*t if t<1.0 else 0.0
	e.node.rotation.x=sin(PI*t)*.46
	if t>=1.0:
		e.lift=0.0
		e.node.rotation.x=0.0
		e.node.position=siege._world(e.at,0.0)
		e.gust_recover=siege.elapsed+.49
		e.next=maxf(float(e.next),siege.elapsed+.64)
		e.erase("gust")
		e.route=PackedVector2Array()
		e.point=0
		g._chips(e.at,"stone")
		g.events.append({"kind":"gustLanding","target":e.id,"source":order.source,
			"at":e.at,"family":e.family,"bestiary":e.get("bestiary","")})
	return true

func tick() -> void:
	var now: float=siege.elapsed
	for row in g.build.records.values():
		if row.hp<=0 or not g.build.traps.has(row.type): continue
		var spec: Dictionary=g.build.traps[row.type]
		var at:=Vector2(row.x,row.z)
		var gust: bool=row.type=="gustplate"
		var cycle: Dictionary=row.get("cycle",{})
		if cycle.is_empty():
			if _candidates(row,spec.trigger if gust else spec.range,gust).is_empty(): continue
			cycle={"at":now,"hit":-1.0,"ready":INF,"count":0}
			row.cycle=cycle
			g.events.append({"kind":"gustWarn" if gust else "spikeWarn","source":row.id})
			_show(row,"Halo" if gust else "Rails",true)
		var age:=now-float(cycle.at)
		if cycle.hit<0 and age+.000001>=float(spec.tell if gust else spec.wind):
			var candidates:=_candidates(row,spec.radius if gust else spec.range,gust)
			for e in candidates:
				if cycle.count>=int(spec.cap): break
				if gust:
					var order:=_order(row,e,cycle.count)
					if order.is_empty(): continue
					e.gust=order
					e.gust_until=now+float(spec.foeRest)
					e.stun=0.0
					e.push=Vector2.ZERO
				else:
					siege._damage(e,9 if e.family=="champion" else 13 if e.family=="brute" else 23,at,false)
					if e.hp>0 and e.family!="champion":
						e.slow_until=maxf(float(e.get("slow_until",0.0)),now+.26)
						e.next=maxf(float(e.next),now+.29)
				cycle.count+=1
			cycle.hit=now
			cycle.ready=(now+(float(spec.rearm) if cycle.count>0 else .62)) if gust else float(cycle.at)+float(spec.cooldown)
			g.events.append({"kind":"gustCast" if gust else "spikeContact","source":row.id,"count":cycle.count})
		if gust:
			var live_age:=now-float(cycle.hit)
			var live: bool=cycle.hit>=0.0 and cycle.count>0 and live_age<float(spec.live)
			_show(row,"Halo",cycle.hit<0 or live)
			_show(row,"Funnel",live)
			if live:
				var fx:=_model(row,"Funnel")
				if fx:
					fx.rotation.y=live_age*7.7
					fx.scale.y=.35+.65*_ease(live_age/.17)*_ease((float(spec.live)-live_age)/.32)
		else:
			var t:=age-float(spec.wind)
			var raised:=clampf(t/float(spec.rise),0,1) if t<float(spec.rise)+float(spec.hold) else 1.0-clampf((t-float(spec.rise)-float(spec.hold))/float(spec.drop),0,1)
			_show(row,"Rails",t<float(spec.rise)+float(spec.hold))
			_show(row,"Teeth",raised>.04)
			if raised>.04:
				var teeth:=_model(row,"Teeth")
				if teeth: teeth.position.y=-.19+raised*.43
		if now>=float(cycle.ready): row.erase("cycle")
