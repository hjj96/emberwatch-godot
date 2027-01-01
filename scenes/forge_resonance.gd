extends RefCounted
## Disc and bell families. Each cast keeps its own limited set of victims.
## Repeated hits and reactions never start a fresh area search.
const MOTION = preload("res://scenes/forge_motion.gd")
const LOBBED := [69,70,73,81,83,85,87,89,94,95]
const AIMED := [66,68,70,71,72,74,75,76,82,88,90]
const LIMIT := {
	66:2,67:2,68:3,69:4,70:3,71:3,72:4,73:4,74:3,75:3,76:3,77:4,
	78:3,79:4,80:4,81:4,82:3,83:4,84:3,85:4,86:4,87:7,88:6,89:7,
	90:6,91:7,92:7,93:6,94:12,95:10,
}
const COLORS := [
	"baeaff","ffb349","5dffeb","ffac51","ff6648","a4ee39","cc79ff","ff721c",
	"64e5ff","97fcff","ffe887","ffaa33","fff197","ff7048","ffb352","a8ed42",
	"b483ff","ff731c","5edfff","96feff","ffce61","55efff","c5fc52","f49aff",
	"53cdff","ff7235","8feeef","ffed99","37ffeb","ff9646"
]
# Fraction of the primary hit that reaches each secondary victim.
const SPLASH := {
	66:1.,67:1.,68:.45,69:.51,70:.5,71:.27,72:.36,73:.46,74:.44,75:.54,
	76:.42,77:.47,78:.49,79:.47,80:.53,81:.4,82:.35,83:.42,84:.39,85:.38,
	86:.47,87:.39,88:.45,89:.44,90:.40,91:.44,92:.39,93:.30,94:.40,95:.60,
}
var c: Node3D
var structure_hits := 0
var excess := 0
var links := {}
var rebirths: Array[Dictionary] = []
var watching: Array[Dictionary] = []

static func tone(id:int) -> Color:
	return Color(COLORS[id-66])

func clear() -> void:
	excess = 0
	structure_hits = 0
	links.clear()
	rebirths.clear()
	watching.clear()

func launch(s:Dictionary,row:Dictionary) -> void:
	var id:int = s.id
	var to:Vector3 = c.battle.arcade_volley.aim_point(s.target,.78)
	var time := MOTION.MYTHIC_FLIGHT if id>=94 else .47 if id>=87 else .31
	var arc := 2.0 if id in LOBBED else .0
	var strike:Dictionary = c._queue(s,c.ATTACKS[id][0],time,s.aim)
	strike.air_contact = to
	strike.step = 0
	if id==82:
		strike.damage += mini(int(s.damage),excess-int(row.get("soul_start",excess)))
		row.soul_start = excess
	if id==83:
		strike.coals = mini(4,structure_hits-int(row.get("siege_start",structure_hits)))
		row.siege_start = structure_hits
	if id==91:
		strike.enraged = c.g.hit_at > row.get("hero_start",c.g.hit_at)
		row.hero_start = c.g.now
	if id in AIMED: c.battle.arcade_volley.claim(strike)
	c.projectile(strike,s.muzzle,to,time,0.0,.22,arc)

func prime(row:Dictionary) -> void:
	match row.forge_id:
		82: row.soul_start = excess
		83: row.siege_start = structure_hits
		91: row.hero_start = c.g.hit_at

# Only the first subsequent wound crosses a tether. Retire both ends before
# dispatch, so two harps cannot reflect damage back and forth indefinitely.
func received(foe:Dictionary,before:int,amount:int) -> void:
	if foe.hp==0:
		excess += maxi(0,amount-before)
		# Save the position at death, before a corpse is moved or removed.
		for fire in rebirths:
			if not fire.has("death") and fire.victims.has(foe.id):
				fire.death = foe.at
	if links.is_empty() or not links.has(foe.id): return
	var pair:Dictionary = links[foe.id]
	_unlink(pair)
	var other:Dictionary = pair.b if pair.a.id==foe.id else pair.a
	if other.hp<=0 or c.battle.elapsed>=pair.until: return
	var echo:Dictionary = c._queue(pair.shot,"chord",.08,other.at)
	echo.target = other
	echo.echo_damage = mini(amount,int(pair.shot.damage*pair.shot.damage_scale))
	c.fx.beam(c.battle.arcade_volley.aim_point(foe),c.battle.arcade_volley.aim_point(other),pair.shot.tone,.06,.24)

func _unlink(pair:Dictionary) -> void:
	links.erase(pair.a.id)
	links.erase(pair.b.id)

func _link(s:Dictionary) -> void:
	for i in range(1,s.pack.size(),2):
		link_pair(s,s.pack[i-1],s.pack[i])

func link_pair(s: Dictionary, a: Dictionary, b: Dictionary) -> void:
	if a.hp<=0 or b.hp<=0: return
	for foe:Dictionary in [a,b]:
		if links.has(foe.id): _unlink(links[foe.id])
	var pair := {"a":a,"b":b,"shot":s,"until":c.battle.elapsed+1.6}
	links[a.id] = pair
	links[b.id] = pair

func _select(s:Dictionary) -> Array[Dictionary]:
	var selected:Array[Dictionary] = []
	var id:int = s.id
	var at:Vector2 = s.aim
	var origin:Vector2 = s.origin
	var dir:Vector2 = origin.direction_to(at)
	var r:float = s.radius
	var candidates:Array[Dictionary]
	if id in [66,68,90]:
		var lane := s.duplicate()
		lane.aim = origin + dir*minf(s.range,origin.distance_to(at)+4.8)
		if id==90: lane.radius = 1.05*s.get("area_scale",1.0)
		candidates = c._strip(lane)
	else:
		candidates = c._circle(s,at,r)
	var focal:Dictionary = s.target
	if focal.hp>0: selected.append(focal)
	if id==90: return _comet(s,candidates,selected)
	candidates.sort_custom(func(a,b): return at.distance_squared_to(a.at)<at.distance_squared_to(b.at))
	for enemy in candidates:
		if selected.size()>=LIMIT[id]: break
		if enemy.id==focal.id: continue
		var delta:Vector2 = enemy.at-at
		if id==67 and absf(origin.distance_to(enemy.at)-origin.distance_to(at))>1.42: continue
		if id==71 and delta.dot(dir)<-.15: continue
		if id==73 and delta.dot(dir)<-1.0: continue
		if id==78 and absf(delta.dot(dir))>1.5: continue
		if id==89 and not Geometry2D.is_point_in_polygon(enemy.at,triangle(s)): continue
		if id in [66,68,71,74,75,76,80,90] and not c.aim_rules.clear_shot(s,s.muzzle,enemy): continue
		selected.append(enemy)
	return selected

# Find a victim on either side of each pierced enemy. A spike cannot
# pierce the same enemy again or spawn another pair of spikes.
func _comet(s:Dictionary,column:Array[Dictionary],hits:Array[Dictionary]) -> Array[Dictionary]:
	var flank:Vector2 = s.direction.orthogonal()
	var origin:Vector2 = s.origin
	# The core follows the actual flight, without jumping a second wall
	# after a low shot. Side spikes still need a clear path from the core.
	var flight:Dictionary = s.flight[0]
	column.sort_custom(func(a,b): return origin.distance_squared_to(a.at)<origin.distance_squared_to(b.at))
	for core in column:
		if hits.size()>=LIMIT[90]: break
		var end:Vector3 = c.battle.arcade_volley.aim_point(core,.78)
		if not c.battle.tower_clear(s.muzzle,end,s.source,flight.mount,flight.arc): continue
		if not hits.has(core): hits.append(core)
		if hits.size()>=LIMIT[90]: break
		var spikes := [{},{}]
		var gaps := [INF,INF]
		for foe:Dictionary in c._circle(s,core.at,s.radius):
			if hits.has(foe) or column.has(foe): continue
			var offset:Vector2 = foe.at-core.at
			if absf(offset.dot(s.direction))>1.16: continue
			var side := 0 if offset.dot(flank)<0 else 1
			if offset.length_squared()>=gaps[side]: continue
			if not c.aim_rules.clear_shot(s,c.battle.arcade_volley.aim_point(core),foe): continue
			spikes[side] = foe
			gaps[side] = offset.length_squared()
		for spike:Dictionary in spikes:
			if not spike.is_empty() and hits.size()<LIMIT[90]: hits.append(spike)
	return hits

# Pipes fire cyclically. Empty lanes pass powder to the next occupied
# lane, split among its victims if more than one enemy is in that lane.
func _organ(s:Dictionary) -> void:
	var lanes := [[],[],[],[],[],[]]
	var side:Vector2 = s.direction.orthogonal()
	for i in s.pack.size():
		var lateral := side.dot(s.pack[i].at-s.aim)
		var lane := clampi(floori(3.+3.*lateral/s.radius),0,5)
		lanes[lane].append(i)
	for lane in 6:
		if lanes[lane].is_empty(): continue
		var charge := 0
		while charge<5 and lanes[lane-1-charge].is_empty(): charge+=1
		for i:int in lanes[lane]: _hit(s,i,1.+charge*.06/lanes[lane].size())

static func triangle(s:Dictionary) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 3: pts.append(s.aim+s.direction.rotated(i*TAU/3.)*s.radius)
	return pts

func _again(s:Dictionary,delay:float) -> void:
	var next:Dictionary = c._queue(s,s.mode,delay,s.aim)
	next.step = int(s.step)+1

func _watch(s:Dictionary,life:float) -> void:
	s.until = c.battle.elapsed+life
	s.pulse = c.battle.elapsed+.09
	s.points = []
	s.steps = 0
	s.crossed = {}
	for foe:Dictionary in s.pack: s.points.append(foe.at)
	watching.append(s)

func tick(now:float) -> void:
	if not links.is_empty():
		for pair:Dictionary in links.values():
			if now>=pair.until: _unlink(pair)
	for i in range(watching.size()-1,-1,-1):
		var s := watching[i]
		if now<s.pulse and now<s.until: continue
		s.pulse = now+.09
		if _react(s,now): watching.remove_at(i)

# Travel is sampled in metres, independent of display FPS. A slow or a stun
# can keep the molten crust intact or prevent an extra drumbeat.
func _react(s:Dictionary,now:float) -> bool:
	var expired:bool = now>=s.until
	var swings := 0
	var active := 0
	var contact := Vector2.INF
	for i in s.pack.size():
		var foe:Dictionary = s.pack[i]
		if foe.hp<=0 or s.crossed.has(i): continue
		active+=1
		var delta:Vector2 = foe.at-s.points[i]
		var moving := delta.length_squared()>=.36
		if moving:
			s.points[i] = foe.at
			s.steps+=1
		if foe.has("hero_swing") or foe.has("wall_order") or foe.has("throw_order") or foe.get("actor_attack",{}).get("contact",-1.0)>now:
			swings+=1
		match s.id:
			73:
				if moving or expired:
					_hit(s,i,.75 if moving else .47)
					s.crossed[i] = true
					contact = foe.at
			86:
				if expired or Vector2(s.aim).distance_to(foe.at)>s.radius:
					_hit(s,i,.25+.5*clampf(1.0-(s.until-now)/3.,0.,1.))
					s.crossed[i] = true
					contact = foe.at
			87:
				var p:Vector2 = foe.at-s.aim
				for j in 3:
					var d:Vector2 = s.direction.rotated(TAU*j/3)
					if p.dot(d)>0 and p.dot(d)<=s.radius and p.cross(d)*(p-delta).cross(d)<0:
						s.crossed[i] = true
						_all(s,.18)
						contact = s.aim
						break
	# One crack, bell or discharge per simultaneous group. Silent polling.
	if contact.is_finite(): _sound(s,"repeat",contact)
	if not active: return true
	match s.id:
		79:
			if s.steps>=4:
				s.steps-=4
				_all(s,.25)
				_sound(s,"repeat")
		81:
			if swings>0:
				_all(s,.22,"Y")
				_sound(s,"repeat")
				return true
		84:
			if swings>1:
				_all(s,.48)
				_sound(s,"repeat")
				return true
		85:
			if s.steps>0 or now>=s.next_drop:
				s.steps=0
				s.next_drop=now+.26
				_hail(s)
				if s.step>=4: return true
	return expired

func _sound(s:Dictionary,phase:="",contact:=Vector2.INF) -> void:
	c.g.events.append({"kind":"forgeImpact","tower":s.id,"mode":s.mode,"hits":s.pack.size(),
		"at":s.aim,"origin":s.origin,"phase":phase,"branch":s.branch,"contact":contact if contact.is_finite() else s.aim})

func _hit(s:Dictionary,i:int,weight:float,rune:="") -> void:
	var foe:Dictionary = s.pack[i]
	if foe.hp<=0: return
	var amount := maxi(1,roundi(s.damage*weight*(1.0 if i==0 else SPLASH[s.id])))
	if c.fx.visible_fx: c.fx.resonance_contact(s,foe)
	c._hurt(s,foe,amount,rune,i==0)

func _all(s:Dictionary,weight:float,rune:="") -> void:
	for i in s.pack.size(): _hit(s,i,weight,rune)

func _hail(s:Dictionary) -> void:
	var i:int = s.step % s.pack.size()
	var foe:Dictionary = s.pack[i]
	if foe.hp>0:
		_hit(s,i,1.0/ceili(float(4-i)/s.pack.size()))
		c.chill(s,foe)
		if s.step>0: _sound(s,"repeat",foe.at)
	s.step+=1

func _wall(s:Dictionary) -> Vector2:
	var best := Vector2.INF
	var gap := 5.*5.
	for row:Dictionary in c.g.build.records.values():
		if row.type!="wall" or row.hp<=0: continue
		var pos:Vector2 = c._point(row)
		var d := pos.distance_squared_to(s.aim)
		if d<gap:
			best = pos
			gap = d
	return best

func impact(s:Dictionary) -> void:
	if s.mode=="chord":
		if s.target.hp>0:
			var dealt: int=c.battle.tower_hit(s.target,s.echo_damage,s.origin,false)
			if dealt>0 and s.get("revision",0)>0: c.g.arcade_horde.record.hit(c.g,s,s.target.at,"hit",1,s.target.id)
			c.fx.burst(s.target.at,.6,s.tone,false,s)
		return
	var step:int = s.step
	if step==0:
		s.pack = _select(s)
		if s.pack.is_empty(): return
		if s.id in [75,85]:
			# Keep the frost footprint even when the blades or hailstones
			# are all assigned. A blade must not prime its own extra hit.
			c.chill_splash(s,s.pack,s.radius)
		if s.id==77: s.wall = _wall(s)
		if s.id==91:
			# Lock one sector per enemy. Moving across the centre between
			# beats must neither dodge all three nor score repeated hits.
			s.sectors = []
			for foe: Dictionary in s.pack:
				var side: float = Vector2(foe.at-s.aim).dot(s.direction.orthogonal())
				s.sectors.append(0 if side<-.42 else 1 if side>.42 else 2)
		if s.id==95:
			s.fire = {"source":s.source,"victims":{}}
			for foe:Dictionary in s.pack: s.fire.victims[foe.id] = true
			rebirths.append(s.fire)
	elif s.id==95:
		rebirths.erase(s.fire)
		s.aim = s.fire.get("death",s.aim)
		# This cast's own rebirth closes the tethers before applying area
		# damage. A friendly hit during flight can still trigger each pair.
		for foe:Dictionary in s.pack:
			var pair:Dictionary = links.get(foe.id,{})
			if not pair.is_empty() and is_same(pair.shot.get("fire"),s.fire): _unlink(pair)
	if s.id==70: s.aim = s.pack[0].at
	if c.fx.visible_fx: c.fx.resonance_area(s)
	var n:int = s.pack.size()
	var first:Dictionary = s.pack[0]
	var phase := ""
	match s.id:
		66,68,74:
			if step==0:
				_again(s,.34)
				if s.id==68: _hit(s,0,.61)
				else: _all(s,.51)
			else:
				phase = "return"
				_all(s,.49 if s.id!=68 else .39)
				if s.id==68:
					for j in range(1,n): _hit(s,j,.61)
					for foe:Dictionary in s.pack: c._move(foe,-s.direction*.65,.2)
		67:
			for i in n:
				var gap:float = s.origin.distance_to(s.pack[i].at)
				_hit(s,i,2.0 if gap>=s.range*.85 else 1.0)
		69:
			for i in n:
				if Vector2(s.aim).distance_to(s.pack[i].at)<=s.radius: _hit(s,i,.20+step*.135)
			if step<2: _again(s,.29)
		70:
			if step<3:
				_all(s,.16)
				_again(s,.19)
			else:
				phase = "burst"
				_all(s,.52)
		71:
			_hit(s,0,1.0)
			for i in range(1,n): _hit(s,i,1.5 if first.hp<=0 else 1.0,"Y")
		72,75:
			_hit(s,step,1.0)
			if s.id==75:
				if s.pack[step].get("forge_ice",0.0)>c.battle.elapsed: _hit(s,step,.5)
				c.chill(s,s.pack[step])
			if step+1<n: _again(s,.105)
			elif s.id==72 and step>0: _hit(s,step,.24*step)
		73:
			_all(s,.53)
			_watch(s,.89)
		76:
			_all(s,.5)
			if step==0: _again(s,.17)
			else: _hit(s,0,.17)
		77:
			_all(s,.7 if step==0 or s.wall.is_finite() else .30)
			if step==0: _again(s,.42)
			else: phase = "echo"
		78:
			_all(s,.86 if n>1 else 1.0)
			if n>1:
				for i in n: _hit(s,(i+1)%n,.14)
		79,81,84,86:
			if s.id==86: phase = "mark"
			_all(s,.25 if s.id==86 else 1.)
			_watch(s,3.0 if s.id==86 else 1.6)
		80: _organ(s)
		82: _all(s,1.)
		83: _all(s,1.+s.coals*.16)
		85:
			s.next_drop=c.battle.elapsed+.26
			_hail(s)
			_watch(s,1.7)
		87:
			_all(s,.6 if step==0 else .4)
			if step==0:
				_watch(s,1.4)
				_again(s,.24)
		88:
			if step==0:
				_hit(s,0,.44)
				_again(s,.42)
			else:
				for i in n:
					_hit(s,i,.56 if i==0 else 1.)
					c._move(s.pack[i],Vector2(s.pack[i].at).direction_to(s.aim)*.9,.25)
		89:
			if n==1: _hit(s,0,1./3.)
			else: _all(s,.3 if step==0 else .35)
			if step<2: _again(s,.17)
		90:
			_hit(s,0,1.)
			for i in range(1,n): _hit(s,i,1.0+.06*i)
		91:
			for i in n:
				if s.sectors[i]==step or step==3: _hit(s,i,.66 if step==3 else 1.,"F")
			if step<2 or (step==2 and s.enraged): _again(s,.17)
			if step==3: phase="repeat"
		92:
			_all(s,.55 if step==0 else .45+.1*s.fallen)
			if step==0:
				s.fallen = s.pack.filter(func(foe): return foe.hp<=0).size()
				_again(s,.35)
		93:
			if n==1:
				_hit(s,0,.5)
				_hit(s,0,.5)
			else:
				_all(s,1.)
				_link(s)
		94:
			_all(s,.32 if step==0 else .68)
			if step==0:
				var rows:Array = s.pack.duplicate()
				var axis:Vector2 = s.direction
				rows.sort_custom(func(a,b): return axis.dot(a.at)<axis.dot(b.at))
				var front := maxi(1,floori(n*.5))
				for i in front:
					var foe:Dictionary=rows[i]
					if foe.hp>0:
						c._lift(s,foe)
						if foe.get("gust",{}).get("source")==s.source:
							var behind:Dictionary=rows[n-front+i]
							var travel:Vector2=behind.at-foe.at
							if travel.length_squared()<.04: travel=s.direction*2.35
							foe.gust.end = Vector2(foe.at)+travel.limit_length(3.)
							foe.gust.height = 3.2
				_again(s,MOTION.WHALE_DIVE)
			else: phase="burst"
		95:
			if step==0:
				_all(s,.48)
				_link(s)
				_again(s,MOTION.PHOENIX_BURST)
			else:
				phase="burst"
				for i in n:
					if Vector2(s.aim).distance_to(s.pack[i].at)<=s.radius: _hit(s,i,.52)
	_sound(s,phase)
