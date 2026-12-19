extends Node3D
## Three local watch actors, not additional multiplayer seats.
const BODY := .32
const LEASH := 6.3
var g: Node3D
var guards: Array=[]
var normal:=true

func setup(live: Node3D) -> void:
	g=live
	# Let builders edit an empty yard. Their trial gets the same living watch.
	if not g.creator: muster()

func muster() -> void:
	if not guards.is_empty(): return
	normal=not is_instance_valid(g.fort_test)
	var models: Node3D=load("res://assets/garrison-v430.glb").instantiate()
	add_child(models)
	models.hide()
	var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/garrison-v430.json"))
	var roster: Array=data.normal if normal else data.fort
	if is_instance_valid(g.fort_test) and g.fort_test.orc_tide:
		roster=roster.duplicate()
		roster.append({"id":"astrid","name":"Astrid","source":"bruna","weapon":"hammer",
			"post":{"x":1.0,"z":10.2},"route":[{"x":3.0,"z":10.6},{"x":1.0,"z":10.45},{"x":1.0,"z":13.6},{"x":-1.6,"z":10.7}]})
	for def in roster:
		var template: Node3D=models.find_child("Watch_"+str(def.get("source",def.id)),true,false)
		var art: Node3D=template.duplicate(0)
		add_child(art)
		var steps: Array[Vector2]=[]
		for p in def.route: steps.append(_point(p))
		var parts: Dictionary={}
		for key in ["FootL","FootR","HandL","HandR","BodyPivot","HeadPivot"]:
			var v: Node3D=art.find_child(key+"*",true,false)
			if v: parts[key]=[v,v.position,v.rotation]
		var at:=_clear_spawn(steps[0],_point(def.post))
		var row: Dictionary={"id":def.id,"name":def.name,"weapon":def.weapon,"node":art,"parts":parts,"at":at,
			"post":_point(def.post),"route":steps,"index":1,"look":at.direction_to(steps[1]),"stride":float(guards.size())*.9,
			"scan":0.0,"watch":0.0,"target":{},"swing":{},"next":0.0,"wait":0.0,"duty":"patrol"}
		guards.append(row)
		_pose(row,0.0,1.0)
	models.free()

func dismiss() -> void:
	for guard in guards:
		guard.node.hide()
		guard.node.queue_free()
	guards.clear()

func _point(row: Dictionary) -> Vector2:
	return Vector2(row.x,row.z)

func _clear_spawn(preferred: Vector2,post: Vector2) -> Vector2:
	for p in [preferred,post]:
		if not g._blocked(p,p,0.0,BODY,"",false): return p
		for ring in range(1,7):
			for n in range(12):
				var q: Vector2=p+Vector2.from_angle(n*TAU/12)*float(ring)*.4
				if not g._blocked(q,q,0.0,BODY,"",false): return q
	return preferred

func _clear(a: Vector2,b: Vector2) -> bool:
	var steps:=maxi(1,ceili(a.distance_to(b)/.29))
	var last:=a
	for i in range(1,steps+1):
		var next:=a.lerp(b,float(i)/steps)
		if g._blocked(last,next,0.0,BODY): return false
		last=next
	return true

func _hit_clear(from: Vector2,to: Vector2) -> bool:
	return g.siege.projectile_clear(Vector3(from.x,g.ground(from)+.69,from.y),Vector3(to.x,g.ground(to)+.69,to.y),"")

func _eligible(row: Dictionary, target: Dictionary) -> bool:
	if target.is_empty() or target.hp<=0 or target.family=="flyer" or target.has("gust") or float(target.lift)>.32: return false
	return (row.at as Vector2).distance_squared_to(target.at)<=5.4*5.4 and (row.post as Vector2).distance_squared_to(target.at)<=6.8*6.8

func _approach(row: Dictionary, target: Dictionary) -> Vector2:
	var here: Vector2=row.at
	if _clear(here,target.at): return target.at
	for i in [2,1]:
		var waypoint: Vector2=row.route[i]
		if here.distance_squared_to(waypoint)<.10 or waypoint.distance_squared_to(target.at)>5.4*5.4: continue
		if _clear(here,waypoint) and _clear(waypoint,target.at): return waypoint
	return Vector2.INF

func _choose(row: Dictionary, reserved: Dictionary) -> Dictionary:
	var best:=INF
	var found: Dictionary={}
	for target in g.siege.enemies:
		if (reserved.has(target.id) and reserved[target.id]!=row.id) or not _eligible(row,target): continue
		var distance: float=(row.at as Vector2).distance_to(target.at)
		if distance<1.6:
			if not _hit_clear(row.at,target.at): continue
		elif _approach(row,target)==Vector2.INF: continue
		var score:=distance-(2.45 if target.has("throw_order") or target.hex_end>=0 else 0.0)
		if score<best:
			best=score
			found=target
	return found

func _land(row: Dictionary) -> void:
	var target: Dictionary=row.target
	var at: Vector2=row.at
	var heavy: bool=row.weapon=="hammer"
	var range_m:=1.93 if heavy else 1.75
	if not _eligible(row,target) or at.distance_to(target.at)>range_m or at.direction_to(target.at).dot(row.look)<.76 or not _hit_clear(at,target.at): return
	var nominal: int=(8 if heavy else 6) if normal else (9 if heavy else 7)
	var damage:=mini(nominal,int(target.hp)-1)
	var threat: String="boulder" if target.has("throw_order") else "hex" if target.hex_end>=0 else ""
	if target.has("throw_order"): g.siege.throwers.abort(target,"guard")
	g.siege.interrupt_hex(target)
	if damage>0: g.siege._damage(target,damage,at,false)
	if threat!="" or not normal or g.siege.wave>1:
		target.stun=maxf(float(target.stun),.14 if normal else .28)
	target.push=Vector2.ZERO
	g.events.append({"kind":"garrisonHit","guard":row.id,"target":target.id,"damage":damage,"interrupted":threat})

func _move(row: Dictionary,goal: Vector2,speed: float,dt: float) -> float:
	var old: Vector2=row.at
	var along:=old.direction_to(goal)
	var step:=minf(old.distance_to(goal),speed*dt)
	if step<.0001: return 0.0
	for radians in [0.0,.48,-.48,.9,-.9]:
		var forward:=along.rotated(radians)
		var next:=old+forward*step
		if (row.post as Vector2).distance_squared_to(next)>LEASH*LEASH or g._blocked(old,next,0.0,BODY): continue
		var occupied:=false
		for ally in guards:
			if ally.id!=row.id and next.distance_squared_to(ally.at)<.84*.84 and next.distance_squared_to(ally.at)<old.distance_squared_to(ally.at):
				occupied=true
				break
		if occupied: continue
		row.at=next
		row.look=forward
		row.stride+=step*6.0
		return step/maxf(dt,.001)
	return 0.0

func tick(dt: float) -> void:
	var active: bool=g.siege.phase=="wave"
	var reserved: Dictionary={}
	for row in guards:
		if active and not row.swing.is_empty() and _eligible(row,row.target): reserved[row.target.id]=row.id
	for row in guards:
		var at: Vector2=row.at
		var now: float=g.now
		if not active:
			row.target={}
			row.swing={}
		if not row.swing.is_empty():
			if not row.swing.landed and now>=float(row.swing.contact):
				row.swing.landed=true
				_land(row)
			if now<float(row.swing.end):
				_pose(row,0,dt)
				continue
			row.swing={}
			row.target={}
		if active and now>=float(row.scan):
			row.scan=now+.25
			row.target=_choose(row,reserved)
			if not row.target.is_empty(): reserved[row.target.id]=row.id
		if not _eligible(row,row.target): row.target={}
		var target: Dictionary=row.target
		var heavy: bool=row.weapon=="hammer"
		var melee:=1.93 if heavy else 1.75
		if not target.is_empty() and at.distance_to(target.at)<=melee-.16 and _hit_clear(at,target.at):
			row.look=at.direction_to(target.at)
			row.duty="hold"
			if now>=float(row.next):
				row.swing={"start":now,"contact":now+(.28 if heavy else .19),"end":now+(.68 if heavy else .49),"landed":false}
				row.next=now+(2.36 if heavy else 1.95)
				row.duty="strike"
			_pose(row,0,dt)
			continue
		var goal:=Vector2.INF if target.is_empty() else _approach(row,target)
		var chasing:=goal!=Vector2.INF
		if not chasing:
			goal=row.route[int(row.index)]
			if at.distance_squared_to(goal)<.19*.19:
				row.index=(int(row.index)+1)%row.route.size()
				row.watch=now+(.7 if normal else .4)
				goal=row.route[int(row.index)]
			if now<float(row.watch):
				row.look=at.normalized().rotated(sin(now*3.2)*.24)
				row.duty="watch"
				_pose(row,0,dt)
				continue
		var moved:=_move(row,goal,2.45 if chasing else 1.52,dt)
		if moved==0.0:
			row.wait+=dt
			if not chasing and float(row.wait)>.47:
				row.index=(int(row.index)+1)%row.route.size()
				row.wait=0.0
		else: row.wait=0.0
		row.duty="intercept" if chasing else "patrol"
		_pose(row,moved,dt)

func _pose(row: Dictionary,speed: float,dt: float) -> void:
	var model: Node3D=row.node
	var at: Vector2=row.at
	model.position=Vector3(at.x,g.ground(at),at.y)
	var look: Vector2=row.look
	if look.length_squared()>.001: model.rotation.y=lerp_angle(model.rotation.y,-atan2(look.x,-look.y),1-exp(-14.0*dt))
	model.visible=at.distance_squared_to(g.position_xz)<34.0*34.0
	if not model.visible: return
	var run:=clampf(speed/2.5,0,1)
	var strength:=0.0
	if not row.swing.is_empty():
		var length:=float(row.swing.end)-float(row.swing.start)
		var age:=clampf((float(g.now)-float(row.swing.start))/length,0,1)
		strength=sin(PI*age)
	for name in row.parts:
		var base: Array=row.parts[name]
		var part: Node3D=base[0]
		var p: Vector3=base[1]
		var r: Vector3=base[2]
		var pulse: float=float(row.stride)+(PI if String(name).ends_with("R") else 0.0)
		if String(name).begins_with("Foot"):
			p.y+=maxf(0,sin(pulse))*.21*run
			p.z+=cos(pulse)*.25*run
		elif String(name).begins_with("Hand"):
			p.z-=cos(pulse)*.19*run
			if name=="HandR":
				p.z+=.48*strength
				r.x+=strength*1.13
		elif name=="BodyPivot":
			r.y-=strength*.46
			p.y+=absf(sin(pulse))*.067*run
		part.position=part.position.lerp(p,1.0-exp(-25.0*dt))
		part.rotation=r
