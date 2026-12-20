extends Node3D
## Three local watch actors, not additional multiplayer seats.
const BODY := .32
const LEASH := 6.3
const AllyPose = preload("res://scenes/ally_performance.gd")
var g: Node3D
var guards: Array=[]
var normal:=true
var baked_guard_count:=0

func setup(live: Node3D) -> void:
	g=live
	# Web parity scenery contains still photos of the roster as actual
	# meshes. The live roster replaces them; keep preview exports intact.
	for node in g.terrain.find_children("Camp watch*","Node3D",true,false):
		node.hide()
		baked_guard_count+=1
	# Creator editing has an empty yard; trial combat uses the same rig.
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
		var art: Node3D=models.find_child("Watch_"+str(def.get("source",def.id)),true,false).duplicate(0)
		var steps: Array[Vector2]=[]
		for p in def.route: steps.append(_point(p))
		add_guard(art,def.id,def.name,def.weapon,_point(def.post),steps)
	models.free()

func add_guard(art: Node3D,id: String,title: String,weapon: String,post: Vector2,steps: Array[Vector2]) -> Dictionary:
	add_child(art)
	var parts: Dictionary={}
	for key in ["FootL","FootR","HandL","HandR","BodyPivot","HeadPivot"]:
		var v: Node3D=art.find_child(key+"*",true,false)
		if v: parts[key]=[v,v.position,v.rotation]
	var at:=_clear_spawn(steps[0],post)
	var row: Dictionary={"id":id,"name":title,"weapon":weapon,"node":art,"parts":parts,"at":at,
		"post":post,"route":steps,"index":1,"look":at.direction_to(steps[1]),"stride":float(guards.size())*.9,
		"scan":0.0,"watch":0.0,"target":{},"swing":{},"next":0.0,"wait":0.0,"duty":"patrol",
		"lap":0,"slot":guards.size(),"patrol_speed":0.0,"curve":Vector2.INF,
		"sight":Vector2.ZERO,"watch_kind":&"scan","watch_start":0.0,"watch_heading":Vector2.ZERO}
	var rig:=AllyPose.new()
	rig.setup(art,parts,11+guards.size()*23,{},row.weapon=="hammer")
	row.anim=rig
	guards.append(row)
	_curve(row,at)
	_pose(row,0.0,0.0)
	return row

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
		# A support guard must not reserve a one-HP enemy from a lethal sentry.
		if target.hp==1 and g.journey and not row.get("sentry",false): continue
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
	# Assigned clan sentries can clear their lane. Never let them kill the champion.
	var finish: bool=row.get("sentry",false) and target.family in ["runner","orc"]
	var damage:=mini(15,int(target.hp)) if finish else mini(nominal,int(target.hp)-1)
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
		if (row.post as Vector2).distance_squared_to(next)>LEASH*LEASH and not row.has("march"): continue
		if g._blocked(old,next,0.0,BODY): continue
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

func _curve(row:Dictionary,at:Vector2)->void:
	var to:Vector2=row.route[int(row.index)]
	var base:=to-at
	row.curve=Vector2.INF
	if base.length_squared()<1.25*1.25: return
	var side:=1.0 if (int(row.index)+int(row.slot)+int(row.lap))%2==0 else -1.0
	var bow:=side*(.43+.11*float(posmod(int(row.lap)+int(row.slot),4)))
	var point:=at.lerp(to,.54)+base.normalized().orthogonal()*bow
	# Bookend two visible segments with a curved knee in open ground; only
	# probe the detour once per leg, leaving the collision-safe old fallback.
	if point.distance_squared_to(row.post)<LEASH*LEASH and _clear(at,point) and _clear(point,to):
		row.curve=point

func _next_post(row:Dictionary,at:Vector2,now:float,allow_pause:bool)->void:
	var stop:=int(row.index)
	var next:int=(stop+1)%row.route.size()
	if next==0: row.lap+=1
	row.index=next
	_curve(row,at)
	# Not a looping march: some corners are continuous, some are checks.
	# Phase offset is along the route, not a global idle timer.
	var character:=int(row.slot)
	var kind:=posmod(stop+character*2+int(row.lap),4)
	if allow_pause and kind!=2:
		row.watch_kind=&"grip" if kind==3 else &"scan"
		row.watch_start=now
		var duration:=1.23 if kind==3 else 1.49
		row.watch=now+duration-float(g.siege.phase=="wave")*.36
		row.watch_heading=row.look
		row.patrol_speed=0.0

func _patrol(row:Dictionary,at:Vector2,now:float,dt:float)->float:
	var goal:Vector2=row.route[int(row.index)]
	if now<float(row.watch):
		var wave:=smoothstep(.75,1.30,now-float(row.watch_start))
		var onward:=at.direction_to(goal)
		var heading:Vector2=row.watch_heading
		row.look=heading.lerp(onward,wave*.86).normalized()
		if (row.look as Vector2).is_zero_approx(): row.look=heading
		row.sight=Vector2.ZERO  # Animator does a discrete head-only scan or grip.
		row.duty=row.watch_kind
		return 0.0
	if at.distance_squared_to(goal)<.23*.23:
		_next_post(row,at,now,true)
		if now<float(row.watch):
			row.duty=row.watch_kind
			row.sight=Vector2.ZERO
			return 0.0
		goal=row.route[int(row.index)]
	var waypoint:Vector2=row.curve
	if waypoint.is_finite() and at.distance_squared_to(waypoint)<.24*.24:
		row.curve=Vector2.INF
		waypoint=Vector2.INF
	var target:=waypoint if waypoint.is_finite() else goal
	var gap:=at.distance_to(goal)
	var gait:=lerpf(1.38,1.77,float(posmod(int(row.slot)*7+int(row.index)+int(row.lap),7))/6.0)
	var desired:=lerpf(.72,gait,smoothstep(.22,.96,gap))
	row.patrol_speed=move_toward(float(row.patrol_speed),desired,dt*(3.25 if desired>float(row.patrol_speed) else 5.2))
	var speed:=_move(row,target,float(row.patrol_speed),dt)
	if speed==0.0:
		row.wait+=dt
		if float(row.wait)>.47:
			if waypoint.is_finite(): row.curve=Vector2.INF
			else: _next_post(row,at,now,false)
			row.wait=0.0
	else: row.wait=0.0
	var following:Vector2=row.route[(int(row.index)+1)%row.route.size()]
	var facing:Vector2=row.look
	# The eyes find the opening first; the legs don't suddenly snap towards
	# this aim and all actual displacement still uses collision + separation.
	var destination:=goal if waypoint.is_finite() else following
	var next_dir:=at.direction_to(destination)
	var peek:=1.0-smoothstep(.30,1.34,at.distance_to(target))
	row.sight=facing.lerp(next_dir,peek*.90).normalized()
	row.duty="patrol"
	return speed

func tick(dt: float) -> void:
	var active: bool=g.siege.phase=="wave"
	var reserved: Dictionary={}
	for row in guards:
		if active and not row.swing.is_empty() and _eligible(row,row.target): reserved[row.target.id]=row.id
	for row in guards:
		var at: Vector2=row.at
		var now: float=g.now
		if row.has("march"):
			# A change of post may cross the fire, a wall or the previous leash.
			if not row.march.is_empty() and not active:
				var point: Vector2=row.march.front()
				var pace:=_move(row,point,3.8,dt)
				if point.distance_to(row.at)<.12: row.march.pop_front()
				if pace==0.0: row.wait+=dt
				if row.wait<.5:
					_pose(row,pace,dt)
					continue
			row.erase("march")
			if (row.post as Vector2).distance_squared_to(at)>LEASH*LEASH:
				at=_clear_spawn(row.post,row.post)
				row.at=at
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
			row.watch=0.0
			row.patrol_speed=0.0
			row.duty="hold"
			if now>=float(row.next):
				row.swing={"start":now,"contact":now+(.28 if heavy else .19),"end":now+(.68 if heavy else .49),"landed":false}
				row.next=now+(1.08 if row.get("sentry",false) else 2.36 if heavy else 1.95)
				row.duty="strike"
			_pose(row,0,dt)
			continue
		var goal:=Vector2.INF if target.is_empty() else _approach(row,target)
		var chasing:=goal!=Vector2.INF
		if not chasing:
			var patrol_speed:=_patrol(row,at,now,dt)
			_pose(row,patrol_speed,dt)
			continue
		# Threat reactions interrupt a patrol/dialogue without touching the
		# attack contact made by the existing windup.
		row.watch=0.0
		row.patrol_speed=0.0
		row.wait=0.0
		row.duty="intercept"
		var moved:=_move(row,goal,2.45,dt)
		_pose(row,moved,dt)

func _pose(row: Dictionary,_speed: float,dt: float) -> void:
	var model:Node3D=row.node
	var at:Vector2=row.at
	model.position=Vector3(at.x,g.ground(at),at.y)
	model.visible=at.distance_squared_to(g.position_xz)<34.0*34.0
	var rig:AllyPose=row.anim
	if not model.visible:
		rig.invalidate()
		return
	var target:Dictionary=row.target
	var sight:Vector2=at.direction_to(target.at) if not target.is_empty() else row.sight
	var facing:Vector2=row.look
	var swing:Dictionary=row.swing
	var effort:=1.0 if not swing.is_empty() else .72 if not target.is_empty() else .0
	rig.update(g,at,facing,sight,dt,effort,false,true,StringName(row.duty))
	if swing.is_empty(): return
	var length:=float(swing.end)-float(swing.start)
	var strength:=sin(PI*clampf((float(g.now)-float(swing.start))/length,0,1))
	# Existing windup and contact are unaffected by the performance layer.
	if row.parts.has("HandR"):
		var hand:Node3D=row.parts.HandR[0]
		hand.position.z+=.48*strength
		hand.rotation.x+=strength*1.13
	if row.parts.has("BodyPivot"): (row.parts.BodyPivot[0] as Node3D).rotation.y-=strength*.46
