extends RefCounted
## Geometry is shared by attack selection, visible paths and damage queries.
const FAN_HALF_WIDTH:={18:.52,54:.64}
var c: Node3D

static func volcano_radius(reach: float, wave: int) -> float:
	return reach*(3.3+wave*1.95)/7.2

func _ray(s:Dictionary,start:Vector2,end:Vector2,delay:float,draw:String,rune:="") -> Dictionary:
	var ray:Dictionary = c._queue(s,"line",delay,end)
	ray.origin = start
	ray.direction = start.direction_to(end)
	ray.rune = rune
	ray.draw = draw
	if start != s.origin: ray.muzzle = c._world(start,.64)
	return ray

func _edge(start:Vector2,axis:Vector2) -> Vector2:
	var limit := float(c.g.data.meta.limit)
	var reach := INF
	for i in 2:
		if absf(axis[i]) > .0001:
			reach = minf(reach,(signf(axis[i])*limit-start[i])/axis[i])
	return start+axis*reach

func launch(s:Dictionary,mode:String,muzzle:Vector3) -> void:
	var axis:Vector2 = s.direction
	var start:Vector2 = s.origin
	var finish:Vector2 = start+axis*s.range
	var at:Vector2 = s.aim
	var side := axis.orthogonal()
	match int(s.id):
		17:
			for i in 8:
				_ray(s,start,start+axis.rotated(i*TAU/8.0)*s.range,.12+i*.16,mode,"F")
		24,42:
			if not at.is_zero_approx():
				start = Vector2.ZERO
				axis = at.normalized()
				finish = at+axis*6.0
			var wave := _ray(s,start,finish,.48,mode,"Y" if s.id == 42 else "")
			c.fx.projectile(c._world(start,.55),c._world(finish,.55),.48,0.0,s.tone,.54,0.0,wave)
		27:
			_ray(s,start,finish,.24,mode,"F")
		30:
			_ray(s,at+axis*4.0,at-axis*6.0,.24,mode)
		32,56:
			_roll(s,start,finish,mode)
		41,47:
			var count := 7 if s.id == 41 else 3
			# Seven overlapping samples describe one sweep. Cap contact per
			# enemy, while each of the upgraded hydra's heads strikes separately.
			var contacts := {}
			for i in count:
				var spread := .52*(float(i)/(count-1)-.5)
				if s.id == 47 and s.target.family == "champion": spread = 0.0
				var ray := _ray(s,start,start+axis.rotated(spread)*s.range,.18+.18*i,mode,"F")
				ray.head_index = i
				if s.id == 41: ray.contacts = contacts
		55:
			var seen := {}
			for i in 3:
				var ray := _ray(s,at+axis*(i*2.35-.8),at+axis*(i*2.35+1.55),.42+i*.23,mode,"I")
				ray.seen = seen
				if i == 0: c.projectile(ray,muzzle,c._world(at,.22),.42,0.0,.38,1.9)
		62:
			var hull := _ray(s,start,at,.54,mode,"I")
			c.projectile(hull,muzzle,c._world(at,.26),.54,0.0,.38,.38)
			# A larger blast may cover the same enemy with all three shells.
			var broadside_hits := {}
			for n in [-1,0,1]:
				var aim := at+axis*3.0+side*float(n)*2.1
				# The central gun covers a denser front rank or a lone target.
				if n == 0 and c._circle(s,at,s.radius).size() > c._circle(s,aim,s.radius).size():
					aim = at
				var volley: Dictionary = c._queue(s,"ship_volley",.89+absf(n)*.12,aim)
				volley.broadside_hits = broadside_hits
				c.projectile(volley,c._world(at,1.1),c._world(aim,.7),.24,.65+absf(n)*.12,.23,0.0,
					"broadside" if n == 0 else "")
		63,64,65:
			if s.id == 63: finish = _edge(start,axis)
			var rune := "F" if s.id == 65 else "Y" if s.id == 64 else ""
			var wave_end := start.move_toward(finish,s.range*.52) if s.id == 63 else finish
			var scale: float = s.salvo_scale
			var primary := _ray(s,start,wave_end,.58*scale,mode,rune)
			c.fx.warning(start,finish,s.tone,.58*scale,s.id,primary)
			var after := _ray(s,start,finish,1.06*scale,"aftershock",rune)
			after.damage = roundi(float(s.damage)*.42)
			if s.id == 64: after.radius *= 1.7
		_:
			_ray(s,start,finish,.24,mode)

func _roll(s:Dictionary,start:Vector2,finish:Vector2,mode:String) -> void:
	var axis:Vector2 = s.direction
	var stop := finish
	var probe := s.duplicate()
	probe.aim = finish
	var rebound := false
	var heavy := false
	for foe in c._strip(probe):
		if foe.family not in ["brute","champion"]: continue
		var distance := (Vector2(foe.at)-start).dot(axis)
		if distance > .1 and distance < start.distance_to(stop):
			stop = start+axis*distance
			rebound = true
			heavy = true
	var contact := {}
	for step in range(1,ceili(start.distance_to(stop)/.55)+1):
		var p := start.move_toward(stop,step*.55)
		var before := start+axis*((step-1)*.55)
		if not c.battle.tower_clear(c._world(before,.6),c._world(p,.6),s.source,"",0.0,false,contact):
			stop = p-axis*.35 if contact.is_empty() else Vector2(contact.point.x,contact.point.z)
			rebound = true
			heavy = false
			break
	var ray := _ray(s,start,stop,.48,mode,"F" if s.id == 32 else "I")
	ray.heavy = heavy
	if not contact.is_empty(): ray.contact = contact.row
	if s.id == 56:
		# The rolling model reaches its first passenger before the end of
		# the animation. Move the rider along that path in collision-tested
		# steps, never teleport an orc from the impact to the back row.
		var nearest := INF
		var rider := {}
		for foe in c._strip(ray):
			var along := (Vector2(foe.at)-start).dot(axis)
			if along < nearest:
				nearest = along
				rider = foe
		if not rider.is_empty() and rider.family not in ["champion","brute"]:
			var flight := maxf(.01,start.distance_to(stop))
			var first := clampf(nearest/flight,0.0,1.0)*.48
			ray.rider = rider
			var lift: Dictionary = c._queue(ray,"ride",first,stop)
			lift.started = c.battle.elapsed
	c.fx.projectile(s.muzzle,c._world(stop,.54),.48,0.0,s.tone,.54,0.0,ray)
	if s.id == 32 and rebound:
		var back := stop-axis*minf(6.0,stop.distance_to(start))
		var bounce := _ray(s,stop,back,.8,mode,"F")
		bounce.damage = roundi(s.damage*.58)
		c.fx.projectile(c._world(stop,.54),c._world(back,.54),.32,.48,s.tone,.52,.45,bounce)

func ride(s:Dictionary) -> void:
	var rider:Dictionary = s.rider
	if rider.hp <= 0 or rider.has("gust"): return
	var t := clampf((c.battle.elapsed-s.started+.028)/.48,0.0,1.0)
	var pos:Vector2 = s.origin.lerp(s.aim,t)
	if rider.at.distance_squared_to(pos) > 5.76: return
	var step := maxf(0,(pos-Vector2(rider.at)).dot(s.direction))
	c._move(rider,s.direction*step,.19)
	if t < 1.0: c._queue(s,"ride",.024,s.aim)

func fan(s:Dictionary,muzzle:Vector3,contacts: Array[Dictionary]=[]) -> void:
	var shatter:bool = s.id == 54
	var flight: float = s.get("knife_flight",.21)
	var start:Vector2 = s.aim if shatter else s.origin
	var reach := 6.5 if shatter else minf(s.range,start.distance_to(s.aim)+1.4)
	if not shatter: c.fields.blades[s.source] = s.cycle
	var seen := {}
	if shatter:
		# A large first impact can already cover several bodies. Let shards
		# reach the next rank instead of hitting those same bodies again.
		seen[s.target.id] = true
		for foe in contacts: seen[foe.id] = true
	for i in [0,-1,1]:
		var aim:Vector2 = start+s.direction.rotated(i*(.41 if shatter else .25))*reach
		var ray := _ray(s,start,aim,flight,"shard" if shatter else "knife")
		ray.shard = shatter
		ray.radius = FAN_HALF_WIDTH[s.id]*s.get("area_scale",1.0)
		ray.seen = seen
		ray.damage = roundi(s.damage*.62) if shatter else s.damage
		ray.rune = "I" if shatter else "Y"
		var hits: Array[Dictionary] = c._strip(ray)
		hits.sort_custom(func(a,b): return start.distance_squared_to(a.at) < start.distance_squared_to(b.at))
		var contact: Vector3 = c._world(aim,.58)
		for foe in hits:
			if not seen.has(foe.id):
				contact = c.battle.arcade_volley.aim_point(foe,.58)
				if foe.family == "flyer":
					ray.target = foe
					ray.air_contact = contact
				break
		c.projectile(ray,muzzle,contact,flight,0.0,.14,0.0)

func targets(s:Dictionary) -> Array[Dictionary]:
	if s.has("contact"): c.g.scenery.hit(s.contact,s.source)
	var selected:Array[Dictionary] = c.fields.ground(s) if s.id == 27 else c._strip(s)
	if s.has("contacts"):
		for i in range(selected.size()-1,-1,-1):
			var key: String = selected[i].id
			var hits: int = s.contacts.get(key,0)
			if hits >= 2: selected.remove_at(i)
			else: s.contacts[key] = hits+1
	selected.sort_custom(func(a,b): return s.origin.distance_squared_to(a.at) < s.origin.distance_squared_to(b.at))
	if s.has("seen") and s.id in [18,54,55]:
		for i in range(selected.size()-1,-1,-1):
			if s.seen.has(selected[i].id): selected.remove_at(i)
		if s.id != 55 and selected.size() > 1: selected.resize(1)
		for foe in selected: s.seen[foe.id] = true
		if s.id == 18 and selected.is_empty():
			s.radius = .55*s.get("area_scale",1.0)
			c.fields.plant(s)
	if s.id == 65:
		# Reward long lanes, without scaling the bonus again on the aftershock.
		if s.draw == "eclipse": s.damage += mini(8,maxi(0,selected.size()-1))*3
	if s.id in [24,62]:
		for i in selected.size():
			var foe:Dictionary = selected[i]
			if foe.family == "champion":
				if s.id == 24: c._slow(foe,1.5)
			else:
				var side:Vector2 = s.direction.orthogonal()
				var signed_gap := side.dot(Vector2(foe.at)-s.origin)
				c._move(foe,side*(1.2 if signed_gap > 0 else -1.2),.22)
	if s.id == 56:
		if s.heavy and s.has("rider") and s.rider.hp > 0 and s.rider.at.distance_squared_to(s.aim) < 3.24:
			c._lift(s,s.rider)
	if s.id not in [18,54]: c.fx.line_attack(s)
	return selected

func barrage(s:Dictionary,muzzle:Vector3) -> void:
	var id:int = s.id
	var axis:Vector2 = s.direction
	var aim:Vector2 = s.aim
	var count: int = 2 if id in [37,46] else 3 if id == 57 else c.projectile_count(id)
	var side := axis.orthogonal()
	var width := 1.6
	var paths: Array[Dictionary] = []
	if id == 50: s.centres = {}
	if id in [35,46,50]:
		paths = c._circle(s,aim,6.0 if id != 50 else 13.0)
		if id == 35:
			axis = Vector2(s.target.goal).direction_to(aim)
			paths.sort_custom(func(a,b): return axis.dot(a.at) < axis.dot(b.at))
		if id == 46:
			for foe in paths: width = maxf(width,absf(side.dot(foe.at-aim))+.4)
	for i in count:
		var at := aim
		if id == 35 and not paths.is_empty():
			at = paths[roundi((paths.size()-1)*i*.5)].at
		if id == 50 and i > 0:
			at = paths[i].at if i < paths.size() else aim+side*(i-2)*1.7+axis*(i%2)*2.2
		if id == 46: at = aim+side*(i*2-1)*width
		if id == 57: at = s.origin
		var delay := .45+i*.36
		if id == 50: delay = .44+(c.MOTION.FIREWORK_LEAD+i*c.MOTION.FIREWORK_STEP)*s.salvo_scale
		var hit: Dictionary = c._queue(s,"meteor" if id == 35 else "area",delay,at)
		hit.rune = "L" if id == 46 else "" if id == 37 else "F"
		if id == 57: hit.radius = volcano_radius(s.range,i)*s.get("area_scale",1.0)
		if id == 50:
			hit.rail = i
			hit.tone = Color.from_hsv(.03+i*.16,.63,1.0)
			hit.lift_first = i == 0
		if id == 37 and i == 0: hit.stun = .65
		if id != 57 and not (id == 37 and i > 0):
			c.projectile(hit,c._world(at,8.5) if id == 35 else muzzle,c._world(at,.5),.44,delay-.44,.28,2.2 if id == 50 else 0.0,
				"rocket" if id == 50 and i > 0 else "")
	if id == 46:
		_ray(s,aim-side*width,aim+side*width,1.24,"arc","L")
