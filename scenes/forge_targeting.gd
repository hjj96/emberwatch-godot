extends RefCounted
## Book-specific priorities, including a one-volley order (#29) and a
## persistent, transferable hive focus (#23). Marks never add raw damage.
const MOTION = preload("res://scenes/forge_motion.gd")
const FIELDS = preload("res://scenes/forge_fields.gd")
var c: Node3D
var marks := {}
const RESONANCE = preload("res://scenes/forge_resonance.gd")
const FOCUSED := [4,5,6,7,16,19,20,23,26,33,39,40,51,54,58] + RESONANCE.AIMED

func clear_shot(s: Dictionary,from: Vector3,foe: Dictionary) -> bool:
	var mount: String = c.g.build.records.get(s.source,{}).get("mount","")
	return c.battle.tower_clear(from,c.battle.arcade_volley.aim_point(foe,.78),s.source,mount)

func redirect(s: Dictionary,leg: Dictionary) -> Dictionary:
	var next := {}
	var best := INF
	for foe in c._circle(s,s.aim,4.2):
		var gap: float = s.aim.distance_squared_to(foe.at)
		if gap>=best or foe.at.distance_squared_to(s.origin)>s.range*s.range: continue
		if c.battle.arcade_volley.covered(foe) or not clear_shot(s,leg.last,foe): continue
		next = foe
		best = gap
	return next

func _visible(row: Dictionary, foe: Dictionary, id: int) -> bool:
	if id in c.INDIRECT: return true
	var heading: Vector2 = c._point(row).direction_to(foe.at)
	var source := MOTION.muzzle(row,heading) if id > 3 else c.battle._muzzle(row,c.battle.BOLT_LIFT) as Vector3
	var arc := 2.8 if row.type == "catapult" or id in [25,28,50] else 0.0
	if id in RESONANCE.LOBBED: arc = 2.0
	# Non-projectile effects still require their original line of sight.
	var round_in_flight := id not in [17,24,27,31,41,42,43,47]
	return c.battle.tower_clear(source,c.battle.arcade_volley.aim_point(foe,.8),row.id,row.get("mount",""),arc,round_in_flight)

func in_range(row: Dictionary, foe: Dictionary, id: int) -> bool:
	if foe.hp<=0 or not is_instance_valid(foe.node): return false
	var gap: float=c._point(row).distance_to(foe.at)
	return gap>=.35 and gap<=c.reach(row,id) and (id not in FOCUSED or not c.battle.arcade_volley.covered(foe))

func choose(row: Dictionary,id: int, lock: Dictionary={}) -> Dictionary:
	var origin: Vector2 = c._point(row)
	var distance: float = c.reach(row,id)
	if row.type == "turret" and not marks.is_empty():
		var order := marked_target(row,distance)
		if not order.is_empty():
			if id == 18 and row.forge_alternate and _already_armed(row,order.at): return {}
			return order
	# A split meteor intentionally leaves an open centre. Check each flank
	# against a small spatial index before spending the round, even in crowds.
	var split: bool = id == 22 and row.forge_alternate
	var cells := {}
	if split:
		for enemy in c.battle.enemies:
			if enemy.hp <= 0: continue
			var p: Vector2 = enemy.at
			var cell := Vector2i((p / FIELDS.SPLIT_RADIUS).floor())
			if not cells.has(cell): cells[cell] = []
			cells[cell].append(p)
	# Honour an existing order through the traverse, unless a higher
	# priority mark supersedes it or the shot has become invalid.
	if not lock.is_empty() and in_range(row,lock,id) and _visible(row,lock,id):
		var valid: bool=not split or _covers_flank(origin,lock.at,cells)
		if id==43: valid=_partner(lock,float(c.ATTACKS[id][4]))
		if id==18 and row.forge_alternate: valid=not _already_armed(row,lock.at)
		if valid: return lock
	var best := {}
	var best_score := -INF
	var focused := id in FOCUSED
	for foe in c.battle.enemies:
		if foe.hp <= 0: continue
		var gap := origin.distance_to(foe.at)
		if gap > distance or gap < .35: continue
		if focused and c.battle.arcade_volley.covered(foe): continue
		var score := -gap
		match id:
			4:
				if c.dots.has(str(foe.id)+"Y"): score -= 30
			19:
				# Prefer a healthy conductor over wasting a charge on a straggler.
				score += minf(c.battle.arcade_volley.remaining(foe),c.ATTACKS[id][1]*c.g.build.upgrades.damage_multiplier(row))
			23,58:
				score += float(foe.hp)*32.0
			28,29,30:
				if foe.get("thrower",false) and not row.forge_alternate: score += 30
			34,44,50:
				score = -Vector2(foe.at).distance_to(foe.goal)
				if id == 44 and foe.get("forge_banished",false): score -= 100
			45,47:
				if foe.family == "champion": score += 30
			48:
				if c.dots.has(str(foe.id)+"Y"): score += 30
			49:
				score = gap
			51:
				if foe.get("forge_ice",0.0) > c.battle.elapsed: score -= 30
		if score <= best_score or not _visible(row,foe,id): continue
		if split and not _covers_flank(origin,foe.at,cells): continue
		# A lone orc cannot stretch the snake's loop. Reserve the charge
		# until there is an actual pair within the lasso's reach.
		if id == 43 and not _partner(foe,float(c.ATTACKS[id][4])): continue
		best_score = score
		best = foe
	if id == 18 and row.forge_alternate and not best.is_empty() and _already_armed(row,best.at): return {}
	return best

func _covers_flank(origin: Vector2,center: Vector2,cells: Dictionary) -> bool:
	var side := origin.direction_to(center).orthogonal()*FIELDS.FLANK
	for at: Vector2 in [center+side,center-side]:
		var cell := Vector2i((at / FIELDS.SPLIT_RADIUS).floor())
		for x in range(-1,2):
			for y in range(-1,2):
				var key := cell + Vector2i(x,y)
				if not cells.has(key): continue
				for p: Vector2 in cells[key]:
					if at.distance_squared_to(p) <= FIELDS.SPLIT_RADIUS*FIELDS.SPLIT_RADIUS: return true
	return false

func _already_armed(row: Dictionary,center: Vector2) -> bool:
	# Do not replace both live blades at the same spot every cooldown.
	var planted := 0
	var midpoint := Vector2.ZERO
	for strike in c.pending:
		if strike.id != 18 or strike.mode != "trap" or strike.source != row.id: continue
		if strike.cycle != c.fields.blades.get(row.id,-1): continue
		planted += 1
		midpoint += strike.aim
	return planted == 2 and center.distance_squared_to(midpoint*.5) <= .78*.78

func _partner(target:Dictionary,radius:float) -> bool:
	for other in c.battle.enemies:
		if other.hp <= 0 or other.id == target.id: continue
		if target.at.distance_squared_to(other.at) <= radius*radius: return true
	return false

func marked_target(row: Dictionary,distance: float) -> Dictionary:
	var best := {}
	var gap := INF
	var at: Vector2 = c._point(row)
	for order in marks.values():
		var foe: Dictionary = order.foe
		if order.expires <= c.battle.elapsed or foe.hp <= 0: continue
		if c.battle.arcade_volley.covered(foe): continue
		if order.single and order.recipient != row.id: continue
		if row.get("forge_id",0)==43 and not _partner(foe,float(c.ATTACKS[43][4])): continue
		var span := at.distance_to(foe.at)
		if span > distance or span < .35 or not _visible(row,foe,int(row.get("forge_id",1))): continue
		if order.single: return foe
		if span < gap:
			best = foe
			gap = span
	return best

func consume_mark(row: Dictionary,target: Dictionary) -> void:
	if marks.is_empty(): return
	for key in marks.keys():
		var order: Dictionary = marks[key]
		if order.single and order.recipient == row.id and order.foe.id == target.id:
			marks.erase(key)
			_refresh(target)

func _refresh(foe: Dictionary) -> void:
	foe.forge_mark = 0.0
	for order in marks.values():
		if order.foe.id == foe.id:
			foe.forge_mark = maxf(foe.forge_mark,order.expires)

func mark(s: Dictionary, foe: Dictionary) -> void:
	var single: bool = s.id == 29
	var recipient := ""
	if single:
		var gap := INF
		for row in c.g.build.records.values():
			if row.type != "turret" or row.hp <= 0: continue
			if row.ammo <= 0 and not c.g.arcade_horde: continue
			var id := int(row.get("forge_id",1))
			var span: float = c._point(row).distance_to(foe.at)
			if id <= 3:
				var profile: Dictionary = c.g.build.upgrades.profile("turret",row.get("branch",""))
				if span > c.g.build.upgrades.bolt_range(row,profile): continue
			elif span > c.reach(row,id):
				continue
			if span < gap and _visible(row,foe,id):
				recipient = row.id
				gap = span
		if recipient.is_empty(): return
	var old: Dictionary = marks.get(s.source,{})
	marks[s.source] = {"single":single,"recipient":recipient,"foe":foe,"origin":s.origin,
		"range":s.range,"expires":float(c.battle.elapsed)+(2.5 if single else 3.5)}
	if not old.is_empty(): _refresh(old.foe)
	_refresh(foe)

func tick(now: float) -> void:
	if marks.is_empty(): return
	for key in marks.keys():
		var order: Dictionary = marks[key]
		if order.expires <= now:
			marks.erase(key)
			_refresh(order.foe)
		elif order.foe.hp <= 0:
			var next := {} if order.single else strongest(order.origin,order.range)
			if next.is_empty():
				marks.erase(key)
			else:
				order.foe = next
				_refresh(next)

func strongest(origin: Vector2, distance: float) -> Dictionary:
	var target := {}
	for foe in c.battle.enemies:
		if foe.hp <= 0: continue
		if origin.distance_squared_to(foe.at) > distance*distance: continue
		if target.is_empty() or foe.hp > target.hp: target = foe
	return target
