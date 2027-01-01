extends RefCounted
## State of a single throw belongs to its source, never to the enemy actor.
## This keeps two overlapping traps, poison pools or rinks independent.
var c: Node3D
var plague := {}
var blades := {}
const TESLA_HALF_WIDTH := 1.1
const FLANK := 1.62
const SPLIT_RADIUS := 1.12

func clear() -> void:
	plague.clear()
	blades.clear()

func tick(now:float) -> void:
	for i in range(c.time_fields.size()-1,-1,-1):
		if c.time_fields[i].expires <= now: c.time_fields.remove_at(i)
	for key in plague.keys():
		if plague[key].expires <= now: plague.erase(key)
	for key in c.stones.keys():
		var rock: Dictionary = c.stones[key]
		if rock.hp <= 0 or rock.expires <= now: _fall(rock)

func foe_down(foe:Dictionary) -> void:
	for field in plague.values():
		if field.expires <= c.battle.elapsed or field.steps >= 3: continue
		if field.aim.distance_squared_to(foe.at) <= float(field.radius)*field.radius:
			field.steps += 1
			field.radius += .4
			c.fx.circle(field.aim,field.radius,field.tone,field.expires-c.battle.elapsed,field)

func _fall(rock:Dictionary) -> void:
	c.stones.erase(rock.source)
	rock.hp = 0
	var fall: Dictionary = c._queue(rock.strike,"area",0.0,rock.at)
	fall.damage = roundi(float(fall.damage)*2.4)

func monolith(s:Dictionary,victims:Array[Dictionary]) -> void:
	if c.stones.has(s.source): _fall(c.stones[s.source])
	for foe in victims:
		var outward: Vector2 = s.aim.direction_to(foe.at)
		if outward.is_zero_approx(): outward = s.direction
		c._move(foe,outward*1.36,.42)
	var rock := {"at":s.aim,"radius":.74,"hp":70,"expires":c.battle.elapsed+3.0,"source":s.source,"strike":s.duplicate()}
	c.stones[s.source] = rock
	s.stone = rock
	c.fx.stone(s.aim,s.tone,s)

func split(s:Dictionary,muzzle:Vector3) -> void:
	var side: Vector2 = s.direction.orthogonal()*FLANK
	var flight: float = s.get("knife_flight",.55)
	if s.id == 18: blades[s.source] = s.cycle
	if s.id == 22: s.radius = SPLIT_RADIUS*s.get("area_scale",1.0)
	var wire := {}
	if s.id == 28:
		wire = c._queue(s,"plant",.55,s.aim+side)
		wire.origin = s.aim-side
		wire.radius = .48*s.get("area_scale",1.0)
	for offset in [-1,1]:
		var aim: Vector2 = s.aim+side*offset
		var point: Vector3 = c._world(aim,.18)
		var start: Vector3 = c._world(aim,9.0) if s.id == 22 else muzzle
		var strike := wire
		if s.id == 22:
			# A gap of 1 m remains between the two simultaneous impacts.
			strike = c._queue(s,"area",.55,aim)
			strike.rune = "F"
		elif s.id == 18:
			strike = c._queue(s,"plant",flight,aim)
			strike.radius = .78*s.get("area_scale",1.0)
		c.projectile(strike,start,point,flight,0.0,.22,0.0 if s.id == 22 else 1.65)

func plant(s:Dictionary) -> void:
	var trap: Dictionary = c._queue(s,"trap",0.0,s.aim)
	if s.id == 28:
		trap.expires = float(c.battle.elapsed)+3.4
		c.fx.beam(c._world(s.origin,.28),c._world(s.aim,.28),s.tone,.08,3.4,trap)
	else:
		# The next volley supersedes any missed blades, even when a long
		# wait for ammunition separates the shots.
		trap.expires = INF
		c.fx.circle(s.aim,s.radius,s.tone,trap.expires,trap)

func trap(s:Dictionary) -> Array[Dictionary]:
	var victims: Array[Dictionary] = []
	if s.id == 18:
		var owner: Dictionary = c.g.build.records.get(s.source,{})
		if owner.get("hp",0) <= 0 or int(owner.get("forge_id",0)) != 18 or blades.get(s.source,-1) != s.cycle:
			return victims
		victims = c._victims(s,s.aim)
		if victims.size() > 1: victims.resize(1)
	else:
		victims = c._strip(s)
		if not victims.is_empty():
			s.aim = s.origin.lerp(s.aim,.5)
			s.radius = 2.25*s.get("area_scale",1.0)
			victims = c._circle(s,s.aim,s.radius)
	if victims.is_empty() and c.battle.elapsed < s.expires:
		c._queue(s,"trap",.10,s.aim)
	s.rune = "Y"
	return victims

func ground(s:Dictionary) -> Array[Dictionary]:
	if s.mode != "field":
		s.rune = {22:"F",27:"F",35:"F",36:"Y",52:"I"}.get(s.id,"")
		s.expires = float(c.battle.elapsed)+2.4
		s.steps = 0
		s.seen = {}
		s.next_pulse = float(c.battle.elapsed)
		if s.id == 36: plague[s.source] = s
		if s.id == 60: c.time_fields.append(s)
		if s.id != 27: c.fx.circle(s.aim,s.radius,s.tone,2.4,s)
	if s.id == 36 and plague.has(s.source):
		s.radius = plague[s.source].radius
	var victims: Array[Dictionary] = c._strip(s) if s.id == 27 else c._circle(s,s.aim,s.radius)
	var pulse: bool = c.battle.elapsed >= s.next_pulse
	if pulse: s.next_pulse += .6
	for i in range(victims.size()-1,-1,-1):
		var foe: Dictionary = victims[i]
		var first: bool = not s.seen.has(foe.id)
		s.seen[foe.id] = true
		if s.id == 60 and foe.get("tide_until",0.0) <= c.battle.elapsed:
			foe.forge_time = float(c.battle.elapsed)+.17
			if first or pulse: c.chill(s,foe)
		# Champions keep their footing but still slow on the ice.
		if s.id == 52 and first and foe.family != "champion":
			foe.forge_skip = float(c.battle.elapsed)+3.0
			c._move(foe,Vector2(foe.at).direction_to(foe.goal)*.75,0.0)
		if not first and (not pulse or s.id == 35): victims.remove_at(i)
	if c.battle.elapsed+.10 < s.expires:
		var next: Dictionary = c._queue(s,"field",.12,s.aim)
		if s.mode != "field" and s.id != 52: next.damage = maxi(4,roundi(float(s.damage)*.24))
	return victims

func gravity(s:Dictionary) -> void:
	if not s.has("turns"):
		c.tower_phase(s,"pull",s.aim)
		c.fx.gravity(s.aim,s.radius,s.tone,s)
		s.turns = 0
	var ticks := 8 if s.id == 45 else 6
	for foe in c._circle(s,s.aim,s.radius):
		if foe.family == "champion":
			if s.id == 59: c._slow(foe,1.5)
			continue
		var radial: Vector2 = foe.at-s.aim
		var next := radial.rotated(.34 if s.id == 59 else 0.0)*.81
		c._move(foe,next-radial,.18)
	s.turns += 1
	if s.turns < ticks:
		c._queue(s,s.mode,.125,s.aim)
	else:
		c._queue(s,"collapse",.125,s.aim)

func tesla(s:Dictionary) -> Array[Dictionary]:
	var targets: Array[Dictionary] = c._circle(s,s.origin,s.range)
	var empty: Array[Dictionary] = []
	var charged := {}
	var best := 0
	for i in range(targets.size()-1,-1,-1):
		var foe := targets[i]
		var hp: int = c.battle.arcade_volley.remaining(foe)
		if hp<=0:
			targets.remove_at(i)
			continue
		if hp>best:
			charged = foe
			best = hp
	# Keep a lost charge alive until its original deadline. A replacement
	# must be in the actual field, and inherits the remaining wind-up.
	if targets.size()<2 and c.battle.elapsed < s.expires:
		if c.battle.elapsed>=s.get("next_hum",0.0):
			c.tower_phase(s,"hold",s.origin)
			s.next_hum = c.battle.elapsed+.24
		var next: Dictionary = c._queue(s,"tesla",.09,s.aim)
		if not charged.is_empty():
			next.target = charged
			next.aim = charged.at
			c.battle.arcade_volley.claim(next)
		return empty
	if targets.is_empty(): return empty
	if targets.has(s.target): charged = s.target
	targets.sort_custom(func(a,b): return charged.at.distance_squared_to(a.at) < charged.at.distance_squared_to(b.at))
	var segment := s.duplicate()
	segment.origin = charged.at
	segment.aim = targets[1].at if targets.size()>1 else charged.at
	segment.radius = TESLA_HALF_WIDTH*s.get("area_scale",1.0)
	var start: Vector3 = c.battle.arcade_volley.aim_point(charged,1.0) if targets.size()>1 else s.muzzle
	var end: Vector3 = c.battle.arcade_volley.aim_point(targets[1] if targets.size()>1 else charged,1.0)
	c.fx.beam(start,end,s.tone,.12,.36,s)
	return c._strip(segment) if targets.size()>1 else targets

func link(s:Dictionary) -> Array[Dictionary]:
	var pair: Array[Dictionary] = []
	if not s.has("partner"):
		var group: Array[Dictionary] = c._victims(s,s.aim)
		if group.size() < 2: return pair
		s.target = group[0]
		s.partner = group[1]
		# The coil deals direct damage, even if the pair walks in lockstep.
		# Stretching it triggers a second hit with venom.
		for foe in [s.target,s.partner]: c._hurt(s,foe,s.damage,"",false)
		s.length = s.target.at.distance_to(s.partner.at)
		s.expires = float(c.battle.elapsed)+3.4
	if s.target.hp <= 0 or s.partner.hp <= 0: return pair
	var a: Vector2 = s.target.at
	var b: Vector2 = s.partner.at
	var taut: bool = a.distance_to(b) >= s.length+1.15
	c.fx.beam(c.battle.arcade_volley.aim_point(s.target,.84),c.battle.arcade_volley.aim_point(s.partner,.84),s.tone,.13 if taut else .08,.18,s)
	if taut:
		c.tower_phase(s,"bite",a.lerp(b,.5))
		s.rune = "Y"
		pair.assign([s.target,s.partner])
	elif c.battle.elapsed < s.expires:
		c._queue(s,"snake_link",.12,b)
	return pair

func banish(victims:Array[Dictionary]) -> void:
	var alive := 0
	for foe in c.battle.enemies:
		if foe.hp > 0: alive += 1
		if alive > 1: break
	var sent := 0
	for foe in victims:
		if foe.get("forge_banished",false): continue
		if foe.family == "champion" or alive <= 1:
			c._slow(foe,1.75)
			continue
		var back: Vector2 = -foe.get("march_axis",Vector2(foe.at).direction_to(foe.goal))
		if foe.point > 0 and foe.point <= foe.route.size():
			var previous: Vector2 = foe.route[foe.point-1]
			if previous.distance_to(foe.at) > .3: back = Vector2(foe.at).direction_to(previous)
		var before: Vector2 = foe.at
		c._move(foe,back*5.5,.48)
		if before != foe.at:
			foe.forge_banished = true
			sent += 1
			if sent == 3: break
