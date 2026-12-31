extends Node3D
## The workbench's recipes fire at the live siege actors. Delayed strikes keep
## their world coordinates so enemies can leave the impact area.
const RULES = preload("res://scenes/tower_recipes.gd")
const BALANCE = preload("res://scenes/forge_balance.gd")
const FX = preload("res://scenes/forge_combat_fx.gd")
const FUSION_BURST = preload("res://scenes/fusion_burst.gd")
const MOTION = preload("res://scenes/forge_motion.gd")
const AIM = preload("res://scenes/forge_targeting.gd")
const LANES = preload("res://scenes/forge_lanes.gd")
const FIELDS = preload("res://scenes/forge_fields.gd")
const COMBOS = preload("res://scenes/forge_combos.gd")
const RESONANCE = preload("res://scenes/forge_resonance.gd")
const MODEL := "res://assets/forge/preview/%d.glb"
const TONES := {"Y":"a4e84c", "M":"d493ff", "L":"77daff", "F":"ff9a32", "I":"b9f4ff"}
# Numbered in recipe-book order. Each row gives action, damage, seconds,
# range, and radius (half-width for attacks in a line).
const ATTACKS := {
	4:["venom",10,1.12,15.0,0.0], 5:["echo",11,1.10,15.0,0.0],
	6:["arc",34,1.07,18.0,3.8], 7:["fire",0,1.15,18.0,2.25],
	8:["venom",35,3.3,17.0,2.35], 9:["echo",43,3.0,17.0,2.6],
	10:["arc",43,2.8,17.0,2.55], 11:["fire",0,3.65,14.0,2.15],
	12:["venom",44,2.9,16.0,2.65], 13:["echo",46,2.85,16.0,2.65],
	14:["arc",14,3.25,14.0,2.15], 15:["fire",0,2.85,16.0,2.65],
	16:["burst",24,1.9,18.0,2.8], 17:["mill",0,1.75,15.0,1.55],
	18:["knives",32,1.18,16.0,3.5], 19:["tesla",66,1.25,12.0,4.0],
	20:["ravens",39,0.92,18.0,0.0], 21:["boulder",48,3.1,17.5,3.0],
	22:["meteor",35,3.6,18.0,2.65], 23:["beetles",58,1.95,18.0,3.0],
	24:["cyclone",90,2.65,18.0,1.5], 25:["bomb",53,3.0,19.5,2.65],
	26:["burst",34,5.0,18.0,3.1], 27:["jet",0,3.2,14.0,1.6],
	28:["mortar",72,3.0,19.0,3.5], 29:["signal",33,3.6,18.0,2.55],
	30:["rift",107,2.6,18.0,1.55], 31:["pierce",104,1.75,19.5,1.15],
	32:["wheel",88,1.85,17.0,1.6], 33:["snakes",66,1.9,17.0,2.4],
	34:["sheep",47,1.32,16.0,2.2], 35:["meteors",36,4.9,20.0,2.55],
	36:["plague",54,3.5,18.0,2.5], 37:["shatter",70,3.75,17.0,3.0],
	38:["stone",56,5.15,17.0,2.7], 39:["storm_burst",34,4.65,18.0,3.4],
	40:["venom_burst",57,3.45,18.0,2.15], 41:["dragon",0,3.35,14.4,1.75],
	42:["toxic_wave",82,2.8,17.0,2.4], 43:["snake_link",128,1.18,18.0,5.0],
	44:["bridge",92,1.68,18.0,4.0], 45:["boom",210,3.15,19.0,4.1],
	46:["storm_eye",98,4.0,18.0,2.85], 47:["hydra",0,3.2,16.0,1.65],
	48:["ignite_poison",164,1.4,18.0,3.65], 49:["spruce",205,1.45,17.0,2.75],
	50:["fireworks",62,4.2,21.0,2.25], 51:["frost",0,1.05,15.0,0.0],
	52:["rink",0,3.4,17.0,2.8], 53:["ice_shell",0,2.65,16.0,2.75],
	54:["ice_shards",0,1.32,18.0,1.8], 55:["ridge",0,2.65,17.0,1.6],
	56:["snowball",0,2.3,17.0,1.7], 57:["volcano",0,3.5,13.0,3.3],
	58:["odin",90,2.45,20.0,0.0], 59:["black_hole",120,3.35,18.0,4.2],
	60:["time",73,2.95,18.0,4.1], 61:["hammer",162,3.8,19.0,3.7],
	62:["ship",130,2.45,19.0,1.9], 63:["horn",186,3.1,20.0,2.15],
	64:["kraken",99,3.75,19.0,2.4], 65:["eclipse",240,3.2,21.0,1.65],
	66:["saw",13,1.5,14.0,1.2], 67:["bell",12,1.5,12.0,1.5],
	68:["harpoon",64,1.95,19.0,1.42], 69:["grind",65,2.55,16.0,2.85],
	70:["limpet",69,2.4,16.0,2.65], 71:["snap",69,2.1,13.5,3.10],
	72:["crescent",65,2.1,18.0,3.80], 73:["crucible",84,2.4,15.0,3.20],
	74:["magnet",71,2.1,17.0,3.30], 75:["ice_star",64,2.1,18.0,3.10],
	76:["twins",65,2.1,16.0,3.00], 77:["gong",62,2.4,15.0,3.40],
	78:["lyre",66,2.25,17.0,3.50], 79:["drum",61,2.4,15.0,3.40],
	80:["organ",59,2.1,18.0,3.10], 81:["spores",67,2.4,16.0,2.90],
	82:["souls",73,2.25,18.0,3.50], 83:["brazier",84,2.55,17.0,3.10],
	84:["fork",67,2.1,16.0,3.00], 85:["chimes",66,2.4,18.0,3.50],
	86:["belfry",85,3.45,16.0,3.70], 87:["anchor",171,2.95,19.0,4.90],
	88:["thorns",175,2.8,18.0,4.60], 89:["stars",190,2.85,20.0,5.40],
	90:["comet",176,2.65,20.0,4.10], 91:["mask",139,3.3,17.0,5.20],
	92:["king",181,3.0,18.0,4.80], 93:["swan",160,3.0,19.0,5.20],
	94:["whale",427,3.9,21.0,7.60], 95:["phoenix",455,3.9,21.0,7.20],
}
const FIRE_TOWERS := BALANCE.FIRE
const BURN_SECONDS := 2.18
const POISON_SECONDS := 2.18
const POISON_TICKS := 12
const ICE_TOWERS := BALANCE.ICE
const ICE_SECONDS := COMBOS.FROST_SECONDS
const SHELL_SECONDS := 2.6
const STATUS_POWER_SECONDS := .35
const INDIRECT := [19,22,28,30,33,35,44,55,57,58,59,61,63,64,65]
const SHOVE := [21,32,42,46,55,61,62,63,64]
var aim_rules := AIM.new()
var lanes := LANES.new()
var fields := FIELDS.new()
var resonance := RESONANCE.new()
var stones := {}
var time_fields: Array[Dictionary] = []
var last_tick := 0.0
var rules := RULES.new()
var battle: Node3D
var g: Node3D
var fx: Node3D
var pending: Array[Dictionary] = []
var dots := {}

func setup(siege: Node3D, live: Node3D) -> void:
	battle = siege
	g = live
	fx = FX.new()
	add_child(fx)
	fx.setup(self)
	aim_rules.c = self
	lanes.c = self
	fields.c = self
	resonance.c = self

func fit_model(row: Dictionary) -> void:
	var id := int(row.forge_id)
	# A charge belongs to the fused weapon, not to its site or the wave.
	row.erase("fusion_volley")
	row.erase("fusion_burst")
	if row.has("id"): fields.blades.erase(row.id)
	row.forge_spares = "" if row.has("fusion_depth") else _spares(row)
	_clear_cycle(row)
	if id <= 3 and not row.node.has_meta("forge_mesh"):
		var template: Node3D = g.build.template_for(row)
		# Godot may rename a duplicate when adding another rig of the same kind.
		if row.node.name == template.name or row.node.get_meta("forge_base","") == row.type:
			row.node.set_meta("forge_base",row.type)
			MOTION.fit(row)
			return
	var before: Node3D = row.node
	var previous: Dictionary = before.get_meta(MOTION.KEY,{})
	var model: Node3D
	if id <= 3:
		model = g.build._create_model(row)
		model.set_meta("forge_base",row.type)
	else:
		model = load(MODEL % id).instantiate()
		g.build.add_child(model)
		model.position = before.position
		model.rotation.y = before.rotation.y
		model.set_meta("forge_mesh", true)
		# The catalogue models share one ground datum with the live kits.
		model.scale = Vector3.ONE * 0.88
		g.build.PLATFORM.attach(model)
		g.build.MASONRY.install(model,row)
	before.hide()
	before.queue_free()
	row.node = model
	var next := MOTION.fit(row)
	if not previous.is_empty() and not next.is_empty():
		# A fusion may change the barrel's local axis, not its world bearing.
		next.head.rotation.y = previous.head.rotation.y - previous.bias + next.bias

func _clear_cycle(row: Dictionary) -> void:
	for key in ["forge_tracking","forge_cycle","forge_heat","forge_axis","forge_crows","forge_probe","forge_ready","soul_start","siege_start","hero_start"]:
		row.erase(key)
	if row.has("forge_id"): resonance.prime(row)

func reset() -> void:
	if battle.arcade_volley: battle.arcade_volley.assigned.clear()
	pending.clear()
	dots.clear()
	stones.clear()
	time_fields.clear()
	resonance.clear()
	fields.clear()
	aim_rules.marks.clear()
	last_tick = 0.0
	for row in g.build.records.values():
		if row.has("forge_id"): _clear_cycle(row)
	fx.clear()

func marked_target(row: Dictionary, distance: float) -> Dictionary:
	return aim_rules.marked_target(row,distance)

func consume_mark(row: Dictionary, target: Dictionary) -> void:
	aim_rules.consume_mark(row,target)

func blocking_stone(at: Vector2, radius: float) -> Dictionary:
	for rock in stones.values():
		if rock.hp > 0 and rock.at.distance_squared_to(at) < pow(float(rock.radius)+radius,2):
			return rock
	return {}

func time_frozen(at: Vector2) -> bool:
	for field in time_fields:
		if field.expires > battle.elapsed and at.distance_squared_to(field.aim) <= field.radius*field.radius:
			return true
	return false

func foe_down(foe: Dictionary) -> void:
	battle.arcade_volley.assigned.erase(foe.node.get_instance_id())
	fields.foe_down(foe)

func tick() -> void:
	var now: float = battle.elapsed
	var dt := clampf(now-last_tick,0.0,.1)
	last_tick = now
	# Process a stable batch. An impact can schedule another strike or
	# retire sibling traps, never changing the indices in the current pass.
	var due: Array[Dictionary] = []
	for i in range(pending.size()-1,-1,-1):
		if pending[i].has("flight") and _intercepted(pending[i],now):
			battle.arcade_volley.unclaim(pending[i])
			pending.remove_at(i)
		elif pending[i].at <= now:
			due.append(pending.pop_at(i))
	if due.size() > 1:
		due.reverse()
		due.sort_custom(func(a,b): return a.at < b.at)
	for strike in due:
		battle.arcade_volley.unclaim(strike)
		_impact(strike)
	_tick_dots(now)
	fields.tick(now)
	aim_rules.tick(now)
	resonance.tick(now)
	for row in g.build.records.values():
		var id := int(row.get("forge_id",0))
		if not ATTACKS.has(id) or row.hp <= 0:
			continue
		MOTION.tick(row, now)
		if id == 20 and now >= row.get("forge_crows",0.0) and not battle.throwers.shots.is_empty() and battle.boss_combat.rate(row) > 0.0:
			_intercept_stone(row)
		if row.ammo <= 0 and not g.arcade_horde: continue
		var ready: bool=battle.boss_combat.ready(row,now,_cooldown(row,id))
		var lock: Dictionary=row.get("forge_tracking",{})
		var scan: bool=now>=float(row.get("forge_probe",0.0))
		if not lock.is_empty():
			# Do not follow a corpse or fire at the last known point. A
			# closing turn must pass the full targeting checks this step.
			if not aim_rules.in_range(row,lock,id):
				lock={}
				scan=true
			elif ready and MOTION.near_heading(row,lock.at-_point(row),dt): scan=true
		if scan:
			row.forge_probe=now+.15
			lock=aim_rules.choose(row,id,lock)
			row.forge_tracking=lock
		if lock.is_empty():
			MOTION.idle(row)
			continue
		if ready and scan and row.erase("fusion_burst"):
			FUSION_BURST.release(self,row,lock)
			# The free cast can kill the target or move it out of range.
			row.erase("forge_tracking")
			row.erase("forge_probe")
			continue
		if MOTION.track(row,lock.at-_point(row),dt) and ready and scan: launch(row,lock)

func _cooldown(row: Dictionary,id: int) -> float:
	var backup := 1.0 if row.get("branch","") != "control" else 0.89
	var rhythm := 1.0 - String(row.get("forge_spares","")).count("B") * .09
	var interval := float(ATTACKS[id][2])*rhythm*backup*(1.0-.12*int(row.get("forge_heat",0)))
	return g.build.upgrades.firing_interval(row,interval)

func reach(row: Dictionary,id: int) -> float:
	return g.build.upgrades.firing_range(row,ATTACKS[id][3])

static func shot_power(id: int, branch: String) -> int:
	var raw:=int(ATTACKS[id][1])
	return raw+BALANCE.power_bonus(raw) if branch=="power" else raw

func _point(row: Dictionary) -> Vector2:
	return Vector2(row.x,row.z)

func _spares(row: Dictionary) -> String:
	for hit in rules.resolve(row.forge_board):
		if int(hit.row.id) != int(row.forge_id) or hit.alternate != row.forge_alternate:
			continue
		var extra := ""
		for i in 9:
			if hit.mask[i] == "." and row.forge_board[i] != ".":
				extra += row.forge_board[i]
		return extra
	return ""

func _world(at: Vector2, height: float) -> Vector3:
	return battle._world(at,height)

func _target(row: Dictionary,id: int) -> Dictionary:
	return aim_rules.choose(row,id)

# Only travelling rounds carry a flight. Beams, delayed fields, dots and aim
# checks never chip nearby props. Both simulation and FX use siege time.
func projectile(strike: Dictionary,a: Vector3,b: Vector3,age: float,delay: float,width: float,arc: float,release := "") -> void:
	var row: Dictionary = g.build.records.get(strike.source,{})
	var start := a
	if strike.id == 16:
		start += a.direction_to(b).cross(Vector3.UP).normalized()*(int(strike.round)-1)*.194
	var leg := {"a":start,"last":start,"b":b,"arc":arc,"age":age,"start":battle.elapsed+delay,
		"mount":row.get("mount",""),"phase":delay*15.0}
	if not release.is_empty(): leg.release = release
	if strike.has("flight"): strike.flight.append(leg)
	else: strike.flight = [leg]
	if strike.id == 61 or (strike.id == 62 and strike.mode=="line"):
		fx.payload(row,a,b,age,delay,arc,strike)
	else:
		fx.projectile(a,b,age,delay,strike.tone,width,arc,strike)

# Only direct shots follow a moving enemy. Shared by simulation and FX.
func destination(leg: Dictionary,s: Dictionary) -> Vector3:
	if s.has("air_contact"):
		return battle.arcade_volley.aim_point(s.target) if s.target.hp>0 else s.air_contact
	var id := int(s.get("id",0))
	if not s.has("target") or id not in [4,5,6,7,16,20,23,26,29,33,39,40,51,54]: return leg.b
	if id == 29 and (leg.get("axis",Vector3.ZERO).x < 0 or leg.get("phase",0.0) > 0.0): return leg.b
	if id == 54 and s.get("shard",false): return leg.b
	if id in [4,5,7,20,51] and s.get("radius",0.0) > 0.0: return leg.b
	var foe: Dictionary = leg.get("follow",s.target)
	if foe.get("hp",0) <= 0:
		if id in [23,33]:
			foe = aim_rules.strongest(s.origin,s.range)
		elif s.has("redirect_goal"):
			return s.redirect_goal
		if foe.is_empty() or foe.hp <= 0: return leg.b
		leg.follow = foe
	return battle.arcade_volley.aim_point(foe,.78)

# A burst round can turn once. Keep the travelled segment for its tracer
# and use only the remaining time to reach the new target.
func redirected_point(s: Dictionary, start: Vector3, goal: Vector3, t: float) -> Vector3:
	var split: float = s.turn_at
	if t < split: return start.lerp(s.turn_point,t/split)
	var point: Vector3 = s.turn_point
	return point.lerp(goal,(t-split)/(1.0-split))

func tower_phase(s: Dictionary,phase: String,at: Vector2) -> void:
	g.events.append({"kind":"towerPhase","tower":s.id,"phase":phase,"at":at,
		"source":s.source,"branch":s.get("branch","")})

func _intercepted(s: Dictionary,now: float) -> bool:
	for leg: Dictionary in s.flight:
		# Delayed rounds leave on the flight clock, even if they hit cover.
		# Resetting pending flights also cancels all unplayed releases.
		if leg.has("release") and now+.000001>=leg.start:
			tower_phase(s,leg.release,Vector2(leg.a.x,leg.a.z))
			leg.erase("release")
		if now <= leg.start or leg.get("done",false): continue
		# Change the actual simulated flight. Rendering reads the same target
		# and the new segment still undergoes the ordinary collision test.
		if s.get("round",-1)>=0 and s.target.hp<=0 and not leg.get("redirected",false):
			leg.redirected = true
			battle.arcade_volley.unclaim(s)
			var other := aim_rules.redirect(s,leg)
			if not other.is_empty():
				s.target = other
				s.aim = other.at
				s.redirect_goal = battle.arcade_volley.aim_point(other,.78)
				if leg.has("progress"):
					s.turn_at = leg.progress
					s.turn_point = leg.last
				battle.arcade_volley.claim(s)
		var t := minf(1.0,(now-leg.start)/leg.age)
		var goal := destination(leg,s)
		var next: Vector3 = leg.a.lerp(goal,t)+Vector3.UP*(float(leg.arc)*4.0*t*(1.0-t))
		if s.has("turn_at"): next = redirected_point(s,leg.a,goal,t)
		if s.has("round"): leg.progress = t
		if battle.tower_blocked(leg.last,next,s.source,leg.mount,s): return true
		if s.has("air_contact"):
			s.air_contact = goal
			s.aim = Vector2(goal.x,goal.z)
		leg.last = next
		leg.done = t >= 1.0
	return false

func launch(row: Dictionary, target: Dictionary) -> void:
	var id := int(row.forge_id)
	var profile: Array = ATTACKS[id]
	var origin := _point(row)
	var aim: Vector2 = target.at
	var heading := origin.direction_to(aim)
	if not MOTION.aligned(row,heading): return
	var extra: String = row.forge_spares
	var s := {"id":id,"source":row.id,"origin":origin,"aim":aim,"direction":heading,
		"branch":row.get("branch",""),
		"target":target,"range":reach(row,id),"radius":float(profile[4]) + extra.count("K")*.32,
		"damage_scale":g.build.upgrades.damage_multiplier(row),
		"revision":row.get("revision",0),"combined":row.get("combined",false),
		"projectile_scale":g.build.upgrades.projectile_scale(row),"area_scale":g.build.upgrades.run_multiplier(row,"size"),
		"damage":shot_power(id,row.get("branch",""))+extra.count("P")*7,
		"extra":extra,"alternate":row.forge_alternate}
	# Snapshot at launch. Support can empower a later hit, never deal its own.
	if id in ICE_TOWERS or id in FIRE_TOWERS:
		s.damage = 0
		s.support_minimum = BALANCE.support_minimum(id,row.get("boosts",{}))
		s.duration_bonus = STATUS_POWER_SECONDS if row.get("branch","") == "power" else 0.0
	# Every round or delayed hit inherits this snapshot, exactly once.
	if row.erase("fusion_volley"):
		s.damage_scale *= FUSION_BURST.VOLLEY_MULTIPLIER
		if s.has("duration_bonus"): s.duration_bonus *= FUSION_BURST.VOLLEY_MULTIPLIER
	row.forge_cycle = int(row.get("forge_cycle",0))+1
	if id in [26,39]:
		var aligned := heading.dot(row.get("forge_axis",Vector2.ZERO)) > .84
		# A continuous burst retains heat even when the base reload exceeds 3 s.
		var warm: bool = aligned and battle.elapsed - float(row.get("last_shot",-100.0)) < _cooldown(row,id)+.65
		row.forge_heat = mini(int(row.get("forge_heat",0))+1,3) if warm else 0
		row.forge_axis = heading
		s.heat = row.forge_heat
	s.cycle = row.forge_cycle
	if float(profile[4]) == 0.0 and extra.contains("K"): s.radius += .88
	s.radius *= s.area_scale
	s.echo = int(row.forge_cycle)%2 == 0
	var interval := _cooldown(row,id)
	if id == 65: s.eclipse_scale = MOTION.eclipse_scale(interval)
	# The next knife volley retires the previous traps. Leave time to land
	# and test contact even when rate cards shorten the reload.
	if id == 18:
		# The split shot needs a second simulation step to arm its traps.
		s.knife_flight = minf(.55,interval*.5) if s.alternate else minf(.21,interval*.70)
	var muzzle: Vector3 = MOTION.fire(row,heading,battle.elapsed,interval)
	row.erase("forge_tracking")
	row.last_shot = battle.elapsed
	if row.type == "turret": consume_mark(row,target)
	if not g.arcade_horde:
		row.ammo -= 1
	var rune := str(rules.catalog[id].grid).replace(".", "").replace("B","").replace("K","").replace("P","").replace("*","")
	var tone := Color(TONES.get(rune.left(1),"ffc272"))
	s.tone = RESONANCE.tone(id) if id >= 66 else tone
	s.muzzle = muzzle
	g.events.append({"kind":"forgeLaunch","type":row.type,"source":row.id,"tower":id,"target":target.id,
		"at":origin,"branch":s.branch})
	if g.arcade_horde: g.arcade_horde.targets.fired(target,row.id)
	fx.cast(s,muzzle)
	if id >= 66:
		resonance.launch(s,row)
		return
	match id:
		16,26,39,40:
			_burst(s,muzzle)
		17,24,27,30,31,32,41,42,47,55,56,62,63,64,65:
			lanes.launch(s, String(profile[0]), muzzle)
		18,22,28:
			if s.alternate:
				fields.split(s,muzzle)
			elif id == 18:
				lanes.fan(s,muzzle)
			else:
				_ballistic(s,muzzle,row.type)
		19:
			var charge := _queue(s,"tesla",.18,aim)
			charge.expires = float(battle.elapsed)+1.15
			battle.arcade_volley.claim(charge)
		23,33:
			var pack := _circle(s,aim,4.2)
			for i in 3:
				var prey: Dictionary = pack[i%pack.size()] if id == 33 and not pack.is_empty() else target
				var bite := _queue(s,"swarm",.38+i*.23,prey.at)
				bite.target = prey
				bite.rune = "Y"
				projectile(bite,muzzle,battle.arcade_volley.aim_point(prey,.75),.38,i*.23,.16,.68)
		35,37,46,50,57:
			lanes.barrage(s,muzzle)
		43:
			_queue(s,"snake_link",.2,aim)
		49:
			_queue(s,"roots",.1,origin).radius = 3.1*s.area_scale
			_ballistic(s,muzzle,"catapult")
		58:
			s.beam_step = 0
			_queue(s,"odin",.32,aim)
		_:
			_ballistic(s,muzzle,row.type)
	if extra.contains("M"):
		var echo := _queue(s,"echo_minor",.95,aim)
		echo.damage = maxi(4,int(s.damage)/3)

func _burst(s: Dictionary,muzzle: Vector3) -> void:
	var id: int = s.id
	var count := 3 if id in [16,40] else 5
	var options: Array[Dictionary] = []
	for foe in _circle(s,s.aim,4.2):
		if foe.at.distance_squared_to(s.origin)>s.range*s.range: continue
		if battle.arcade_volley.covered(foe): continue
		if not is_same(foe,s.target) and not aim_rules.clear_shot(s,muzzle,foe): continue
		options.append(foe)
	options.sort_custom(func(a,b): return s.aim.distance_squared_to(a.at) < s.aim.distance_squared_to(b.at))
	var interval := .16 if id == 40 else .12 - .02*int(s.get("heat",0))
	for i in count:
		var victim: Dictionary = s.target if id == 40 or options.is_empty() else options[i % options.size()]
		if battle.arcade_volley.covered(victim):
			for other in options:
				if not battle.arcade_volley.covered(other):
					victim = other
					break
		var hit := _queue(s,"direct", .13 + i*interval, victim.at)
		hit.target = victim
		battle.arcade_volley.claim(hit)
		hit.rune = "Y" if id == 40 and i < 2 else ""
		hit.chain = id == 39 and i == count - 1
		hit.round = i
		projectile(hit,muzzle,battle.arcade_volley.aim_point(victim,.8),.13,i*interval,.1,0.0,"round" if i>0 else "")

func _ballistic(s:Dictionary,muzzle:Vector3,weapon:String) -> void:
	var id: int = s.id
	var aim: Vector2 = s.aim
	var arc := 3.0 if weapon == "catapult" or id in [25,28,61] else 0.0
	var delay := .58 if arc > 0 else .2
	var strike := _queue(s,ATTACKS[id][0],delay,aim)
	if id == 6 or (id in [4,5,20] and strike.radius==0.0):
		battle.arcade_volley.claim(strike)
	if id == 25:
		strike.aim = aim+s.direction*1.35
		strike.at += .25
		projectile(strike,muzzle,_world(aim,.18),delay,0.0,.33,arc)
		projectile(strike,_world(aim,.18),_world(strike.aim,.18),.25,delay,.33,.52)
	elif id == 61:
		projectile(strike,muzzle,battle.arcade_volley.aim_point(s.target,.85),delay,0.0,.56,arc)
	else:
		var contact: Vector3 = battle.arcade_volley.aim_point(s.target,.7)
		# Direct airborne hits detonate at the body, even during a dive.
		# Ground fields, traps and warned meteor zones stay where cast.
		if s.target.family == "flyer" and id != 22: strike.air_contact = contact
		projectile(strike,_world(aim,9.0) if id == 22 else muzzle,contact,delay,0.0,.33 if arc > 0 else .18,0.0 if id == 22 else arc)
	if id == 29:
		var sparks := _queue(s,"sparks",delay+.4,aim)
		sparks.rune = "F"
		projectile(sparks,muzzle,_world(aim,1.4),delay,.4,.17,1.8,"rocket")
	if id == 54: strike.radius = 0.0

func _queue(s: Dictionary, mode: String, delay: float, aim: Vector2) -> Dictionary:
	var copy := s.duplicate()
	copy.erase("flight")
	copy.erase("air_contact")
	copy.merge({"mode":mode,"at":float(battle.elapsed)+delay},true)
	copy.aim = aim
	pending.append(copy)
	return copy

func _circle(_s: Dictionary, at: Vector2, radius: float) -> Array[Dictionary]:
	var selected: Array[Dictionary] = []
	for foe in battle.enemies:
		if foe.hp > 0 and at.distance_squared_to(foe.at) <= radius*radius:
			selected.append(foe)
	return selected

func _strip(s: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var a: Vector2 = s.origin
	var b: Vector2 = s.aim
	for foe in battle.enemies:
		if foe.hp <= 0:
			continue
		var p: Vector2 = foe.at
		var near := Geometry2D.get_closest_point_to_segment(p,a,b)
		if near.distance_squared_to(p) <= float(s.radius)*float(s.radius):
			result.append(foe)
	return result

func _impact(s: Dictionary) -> void:
	if s.id >= 66:
		resonance.impact(s)
		return
	var mode: String = s.mode
	var phase := ""
	var id: int = s.id
	var aim: Vector2 = s.aim
	var victims: Array[Dictionary] = []
	var radius: float = s.radius
	var focus: Dictionary = s.target
	match mode:
		"direct","swarm","odin":
			if focus.hp <= 0 and mode in ["swarm","odin"]:
				focus = aim_rules.strongest(s.origin,s.range)
				if focus.is_empty(): return
				s.target = focus
				s.beam_step = 0
			if focus.hp > 0:
				victims.append(focus)
				aim = focus.at
				if id == 23: aim_rules.mark(s,focus)
				if mode == "odin":
					if s.get("pulses",0) < 2:
						var next := _queue(s,"odin",.41,aim)
						next.pulses = int(s.get("pulses",0))+1
						next.beam_step += 1
					s.damage += int(s.beam_step)*12
				if id == 40 and s.round == 2:
					var blast := _queue(s,"venom_splash",.025,aim)
					blast.damage = roundi(s.damage*.72)
		"line":
			if id == 41 and s.head_index == 0: tower_phase(s,"breath",s.origin)
			if id == 61: phase = "return"
			if id in [63,64,65]: phase = "aftershock" if s.draw == "aftershock" else "primary"
			victims = lanes.targets(s)
		"ride":
			lanes.ride(s)
			return
		"plant":
			fields.plant(s)
			return
		"trap":
			victims = fields.trap(s)
			if victims.is_empty(): return
			aim = s.aim
		"black_hole","boom":
			fields.gravity(s)
			return
		"bridge":
			victims = _victims(s,aim)
			fields.banish(victims)
		"stone":
			victims = _circle(s,aim,radius)
			fields.monolith(s,victims)
		"time","rink","plague","meteor","field":
			victims = fields.ground(s)
			if mode == "field" and victims.is_empty(): return
		"echo","echo_minor":
			victims = _victims(s,aim)
			if mode == "echo" and s.echo:
				var next := _queue(s,"echo_minor",.48,aim+s.direction*(1.55 if id == 9 else 0.0))
				next.damage = roundi(float(s.damage)*.64)
				projectile(next,s.muzzle,_world(next.aim,.8),.23,.25,.18,.45)
		"tesla":
			victims = fields.tesla(s)
			if victims.is_empty(): return
		"signal":
			if focus.hp > 0:
				victims.append(focus)
				if focus.thrower: aim_rules.mark(s,focus)
		"snake_link":
			var casting := not s.has("partner")
			victims = fields.link(s)
			# link() deals the first hit itself, before the venom can trigger.
			if casting and s.has("partner"):
				var coil: Array[Dictionary]=[s.target,s.partner]
				_graze_unhit(s,coil,2)
				g.events.append({"kind":"forgeImpact","tower":id,"mode":"coil","hits":coil.size(),"at":s.target.at,
					"branch":s.get("branch","")})
			if victims.is_empty(): return
		"hammer":
			var outward := s.duplicate()
			outward.radius = 1.75*s.get("area_scale",1.0)
			victims = _strip(outward)
			var back := _queue(s,"line",.48,s.origin)
			back.origin = aim
			back.muzzle = _world(aim,.8)
			back.direction = -s.direction
			back.draw = "arc"
			back.radius = 1.75*s.get("area_scale",1.0)
			back.damage = roundi(float(s.damage)*.6)
			for foe in _circle(s,aim,radius):
				if not victims.has(foe): victims.append(foe)
				fx.beam(_world(foe.at,6.0),battle.arcade_volley.aim_point(foe,.8),Color("#8ce5ff"),.17,.23,s)
		"ice_shards":
			if focus.hp > 0:
				aim = focus.at
				s.aim = aim
				s.direction = s.origin.direction_to(aim)
				victims.append(focus)
		_:
			if id == 6 and mode == "arc":
				if focus.hp > 0: victims.append(focus)
			else:
				victims = _victims(s,aim)
	if id in [7,8,9,10,11,12,13,14,15,21,25,29] and radius > 0.0:
		var start: Vector3 = s.get("air_contact",_world(aim,.70))
		for i in range(victims.size()-1,-1,-1):
			var other := victims[i]
			if aim.distance_squared_to(other.at) < .1: continue
			if not battle.tower_clear(start,battle.arcade_volley.aim_point(other,.7),s.source):
				victims.remove_at(i)
	var direct_hits := victims.size()
	if direct_hits==1 and (mode in ["direct","swarm","odin"] or radius<=0.0) and s.has("projectile_scale"):
		victims.append_array(battle.arcade_volley.graze(victims[0],s.projectile_scale,id))
	if mode=="ice_shards":
		lanes.fan(s,battle.arcade_volley.aim_point(focus,.95),victims)
	for n in victims.size():
		var foe: Dictionary = victims[n]
		var rune: String = s.get("rune","")
		if rune == "":
			if mode in ["venom","venom_splash","mortar"]: rune = "Y"
			if mode == "fire" or mode == "ship_volley": rune = "F"
			if mode in ["frost","ice_shell","ice_shards"]: rune = "I"
		if id == 12 and n > 0: rune = ""
		var stored_poison := 0
		if mode == "ignite_poison":
			var key := str(foe.id)+"Y"
			if dots.has(key):
				stored_poison = int(dots[key].remaining)
				dots.erase(key)
				foe.forge_poison = 0.0
		# Keep the focus hit strong when upgrading a single-target rig to
		# crowd control. Secondary targets still receive the full status.
		var amount: int = s.damage if n<direct_hits else roundi(s.damage*.5)
		# Keep the primary strike strong without multiplying it across every
		# overlapping rocket or both passes of a long solar beam.
		if id in [50,65] and n>0: amount=roundi(amount*.55)
		if mode == "ship_volley":
			# A repeat also benefits from the previous shell's burn. Keep the
			# first impact at full power for every target and every broadside.
			if s.broadside_hits.has(foe.id): amount = roundi(amount*.5)
			s.broadside_hits[foe.id] = true
		if mode in ["sheep","ignite_poison","spruce"] and foe != focus:
			amount = roundi(amount*(.5 if mode=="ignite_poison" else .35))
		_hurt(s,foe,amount,rune,n == 0 and mode != "field",stored_poison)
		if foe.hp <= 0: continue
		match mode:
			"sheep":
				if foe.family == "champion":
					_slow(foe,2.4)
					foe.forge_horns = battle.elapsed+2.4
				else:
					if foe.get("forge_sheep",0.) <= battle.elapsed: phase = "sheep"
					foe.forge_sheep = battle.elapsed+1.6
			"roots":
				_stun(foe,1.3)
			"spruce":
				_slow(foe,2.1)
			"boulder":
				if n == 0: _stun(foe,.7)
				else: _move(foe,aim.direction_to(foe.at)*.85,.25)
			"line":
				if id == 61: foe.forge_skip = battle.elapsed+3.0
		var lift: bool = id in [55,61,64] or (id == 63 and s.get("draw","") == "aftershock")
		if (lift and n < 4) or (s.get("lift_first",false) and n == 0): _lift(s,foe)
	if not victims.is_empty():
		var originals := victims.size()
		var struck := victims
		if mode == "arc":
			if id == 14:
				# This cannon's native arc can strike inside its own blast.
				var arc: Array[Dictionary] = []
				_chain(s,arc,1,aim)
				struck = victims + arc
			else:
				_chain(s,victims,1,victims[0].at if id == 6 else aim)
				if id==6: _graze_unhit(s,victims,1)
		elif id == 31 and mode == "line":
			struck = victims.duplicate()
			for i in range(2,victims.size(),3):
				_chain(s,struck,1,victims[i].at)
		elif s.get("chain",false): _chain(s,victims,2,victims[0].at)
		if String(s.extra).contains("L") and mode != "field" and id != 6:
			_chain(s,struck,1,victims[0].at)
		COMBOS.discharge(self,s,struck,originals)
	if mode == "odin" and not victims.is_empty():
		fx.beam(_world(aim,9.0),battle.arcade_volley.aim_point(focus,1.0),s.tone,.35,.32,s)
	elif id == 45 and mode == "collapse":
		fx.mushroom(aim,radius,s.tone,s)
	elif mode not in ["direct","line","field"]:
		fx.burst(aim,radius,s.tone,id in [22,35,45,50,57,59,61],s)
	fx.hit(s,aim,victims)
	# A beam can terminate far beyond the enemy actually struck.
	g.events.append({"kind":"forgeImpact","tower":id,"mode":mode,"hits":victims.size(),"at":aim,
		"phase":phase,"branch":s.get("branch",""),"origin":s.origin,"beam_step":s.get("beam_step",0),
		"contact":aim if victims.is_empty() else victims[0].at})

# Resolve the native arc or coil first. Enlarged contacts can graze
# bystanders once, never re-hit either endpoint or propagate a new link.
func _graze_unhit(s: Dictionary, struck: Array[Dictionary], centers: int) -> void:
	var scale_factor: float=s.get("projectile_scale",0.0)
	if scale_factor<=g.build.upgrades.PROJECTILE_SCALE: return
	for i in centers:
		for foe in battle.arcade_volley.graze(struck[i],scale_factor):
			if struck.has(foe): continue
			struck.append(foe)
			_hurt(s,foe,roundi(s.damage*.5),"",false)

func _victims(s: Dictionary, aim: Vector2) -> Array[Dictionary]:
	var focus: Dictionary = s.target
	if float(s.radius) <= 0.0:
		var single: Array[Dictionary] = []
		if focus.hp > 0: single.append(focus)
		return single
	var result := _circle(s,aim,s.radius)
	result.sort_custom(func(a,b): return aim.distance_squared_to(a.at) < aim.distance_squared_to(b.at))
	return result

func _intercept_stone(row: Dictionary) -> void:
	var s := {"id":20,"origin":_point(row),"range":reach(row,20),"tone":Color("#d493ff"),
		"branch":row.get("branch",""),
		"damage_scale":g.build.upgrades.damage_multiplier(row),
		"revision":row.get("revision",0),"combined":row.get("combined",false),
		"projectile_scale":g.build.upgrades.projectile_scale(row),"area_scale":g.build.upgrades.run_multiplier(row,"size"),
		"source":row.id,"extra":"","mode":"intercept","radius":0.0}
	var shots: Array = battle.throwers.shots
	for i in range(shots.size()-1,-1,-1):
		var shot: Dictionary = shots[i]
		if not is_instance_valid(shot.model):
			continue
		var spot: Vector3 = shot.model.position
		if s.origin.distance_to(Vector2(spot.x,spot.z)) > s.range:
			continue
		row.forge_crows = battle.elapsed+g.build.upgrades.firing_interval(row,2.35)
		battle.throwers.discard(i)
		tower_phase(s,"intercept",Vector2(spot.x,spot.z))
		for foe in battle.enemies:
			if foe.id == shot.source:
				s.target = foe
				s.aim = foe.at
				s.damage = 25
				var counter := _queue(s,"direct",.35,foe.at)
				projectile(counter,spot,_world(foe.at,.8),.35,0.0,.2,.7)
				break
		break

func _chain(s: Dictionary, used: Array, count: int, origin: Vector2) -> void:
	for i in count:
		var nearest := {}
		var gap := INF
		for foe in _circle(s,origin,3.8 if s.id == 6 else 4.2):
			if used.has(foe): continue
			var distance := origin.distance_squared_to(foe.at)
			if distance < gap:
				gap = distance
				nearest = foe
		if nearest.is_empty(): break
		used.append(nearest)
		var end: Vector3 = battle.arcade_volley.aim_point(nearest,.9)
		var source := _world(origin,.9)
		if source.distance_squared_to(end) < .02: source += Vector3.UP*1.1
		fx.beam(source,end,Color("#a1eeff"),.1,.29,s)
		_hurt(s,nearest,roundi(float(s.damage)*.55),"L",false,0,true)
		origin = nearest.at

func _slow(foe:Dictionary, duration:float) -> void:
	foe.slow_until = maxf(float(foe.get("slow_until",0)),float(battle.elapsed)+duration)

func _ice(foe: Dictionary, seconds: float, percent := 50) -> void:
	if foe.get("tide_until",0.0) > battle.elapsed: return
	BALANCE.mark(foe,&"forge_ice",&"chills",percent,battle.elapsed,seconds)

func _move(foe: Dictionary, shift: Vector2, stun: float) -> void:
	if foe.hp <= 0 or foe.family in ["flyer","champion"] or foe.has("gust"):
		return
	var at: Vector2 = foe.at
	var move := shift.limit_length(5.5)
	for i in range(1,ceili(move.length()/.3)+1):
		if not battle._move(foe,at+move.limit_length(i*.3)): break
	if foe.at != at:
		foe.route = PackedVector2Array()
		foe.point = 0
	_stun(foe,stun)

func _stun(foe: Dictionary, time: float) -> void:
	if foe.family != "flyer":
		foe.stun = maxf(float(foe.stun),time)
		foe.next = maxf(float(foe.next),float(battle.elapsed)+time)

func _lift(s: Dictionary, foe: Dictionary) -> void:
	if foe.family in ["champion","flyer"] or foe.has("gust"): return
	var launch_point := foe.at as Vector2
	var drift: Vector2 = s.direction*.85
	var order := {"center":launch_point,"angle":0.0,"radius":0.0,"turn":0.0,"apex":0.0,
		"end":launch_point+drift,"at":battle.elapsed,"seconds":.57,"height":1.55,"source":s.source}
	foe.gust = order
	foe.erase("axe_recoil")
	foe.stun = 0.0
	foe.push = Vector2.ZERO

func spare_hit(extra:String,foe:Dictionary,source:Vector2,damage:int) -> void:
	if extra.is_empty() or foe.hp <= 0: return
	var s := {"id":1,"origin":source,"aim":foe.at,"damage":damage,"extra":"",
		"tone":Color("#d493ff"),"mode":"direct","target":foe,"radius":0.0}
	for rune in ["Y","F","I"]:
		if extra.contains(rune): _element(foe,rune,maxi(8,damage/2),source)
	if extra.contains("L"): _chain(s,[foe],1,foe.at)
	if extra.contains("M"):
		_queue(s,"echo_minor",.45,foe.at).damage = maxi(4,damage/3)
		fx.projectile(_world(source,1.5),_world(foe.at,.75),.36,.09,s.tone,.14,.4,s)

func _hurt(s: Dictionary, foe: Dictionary, damage: int, rune: String, primary: bool, stored_poison := 0, arc := false) -> void:
	var id: int = s.id
	if foe.hp <= 0: return
	var dealt:=0
	var ice_before:=float(foe.get("forge_ice",0.0))
	var burn_before:=float(foe.get("forge_burn",0.0))
	# Snapshot once per launch, scale once per hit. Poison already includes the
	# original tower's bonus, as do spare effects on ordinary artillery.
	# Pure fire and lingering fire patches apply vulnerability only.
	# Mixed recipes can still land a physical hit (e.g. a meteor or rolling wheel).
	if rune == "F" and (id in FIRE_TOWERS or s.mode == "field"):
		COMBOS.impact(self,s,foe,rune,0)
		var duration := BURN_SECONDS
		if id in FIRE_TOWERS:
			duration = duration*float(s.get("damage_scale",1.0)) + float(s.get("duration_bonus",0.0))
		var percent: int=FIRE_TOWERS.get(id,50)
		_burn(foe,duration,percent)
		# Two marks can have equal vulnerability but different card bonuses.
		# Refreshing the weaker one must not extend the stronger guarantee.
		var minimum: int=s.get("support_minimum",0)
		if minimum>BALANCE.FIRE_MIN.get(percent,0):
			BALANCE.mark(foe,&"burn_floor_until",&"burn_floors",minimum,battle.elapsed,duration)
		damage = 0
	elif rune == "I":
		# The drakkar's ice path only slows. Its later fire volley is independent.
		var shell := id == 53 and primary
		var duration := SHELL_SECONDS if shell else ICE_SECONDS
		if id in ICE_TOWERS:
			duration = duration*float(s.get("damage_scale",1.0)) + float(s.get("duration_bonus",0.0))
		_ice(foe,duration,ICE_TOWERS.get(id,50))
		COMBOS.impact(self,s,foe,rune,0)
		if shell and foe.get("forge_ice",0.0) > battle.elapsed:
			foe.forge_shell = maxf(float(foe.get("forge_shell",0)),battle.elapsed+duration)
		damage = 0
	else:
		damage = roundi(damage*float(s.get("damage_scale",1.0))) + stored_poison
		# Shatter only boosts this hit. Natural arcs resolve before conduction.
		var impact := damage if rune=="L" else COMBOS.impact(self,s,foe,rune,damage)
		var direct: bool = s.mode != "field"
		dealt=battle.tower_hit(foe,impact,s.origin,id in SHOVE and foe.family != "champion",&"",0,&"support",direct)
		if rune == "F" and foe.hp>0: _burn(foe,BURN_SECONDS)
	if s.get("revision",0)>0:
		var effect: String=""
		if dealt>0:
			effect="chain" if arc else "hit"
		elif float(foe.get("forge_ice",0.0))>ice_before: effect="ice"
		elif float(foe.get("forge_burn",0.0))>burn_before: effect="fire"
		if effect!="": g.arcade_horde.record.hit(g,s,foe.at,effect,1,foe.id)
	if foe.hp <= 0: return
	# Secondary targets of chains, fields and area attacks did not see the launch.
	if g.arcade_horde: g.arcade_horde.targets.fired(foe,s.get("source",""))
	if s.has("stun"): _stun(foe,float(s.stun))
	if rune == "Y": _element(foe,rune,damage,s.origin,id == 40 and s.mode == "direct")
	if primary:
		for card in ["Y","F","I"]:
			if String(s.extra).contains(card) and rune != card:
				_element(foe,card,maxi(8,damage/2),s.origin)

func _burn(foe: Dictionary, seconds: float, percent := 50) -> void:
	BALANCE.mark(foe,&"forge_burn",&"burns",percent,battle.elapsed,seconds)

func _element(foe: Dictionary, rune: String, damage: int, origin: Vector2, stack:=false) -> void:
	if rune == "I":
		_ice(foe,ICE_SECONDS)
		return
	if rune == "F":
		_burn(foe,BURN_SECONDS)
		return
	if rune != "Y": return
	# Keep the original poison budget but divide it among smaller hits.
	# Refreshing a dose never postpones its next tick or weakens a stronger dose.
	var key := str(foe.id)+"Y"
	var total := 4*maxi(2,roundi(damage*.19))
	var old: Dictionary = dots.get(key,{})
	if stack and not old.is_empty(): total = mini(total*2,total+int(old.total))
	total = maxi(total,int(old.get("total",0)))
	var count := mini(POISON_TICKS,total)
	var interval := POISON_SECONDS / count
	var next := minf(battle.elapsed+interval,float(old.get("at",INF)))
	dots[key] = {"foe":foe,"total":total,"remaining":total,"left":count,"from":origin,
		"at":next,"interval":interval}
	foe.forge_poison = next+interval*(count-1)

func _tick_dots(now: float) -> void:
	for key in dots.keys():
		var spot: Dictionary = dots[key]
		while spot.foe.hp > 0 and spot.left > 0 and now+0.000001 >= spot.at:
			var amount := roundi(float(spot.remaining)/spot.left)
			spot.at += spot.interval
			spot.left -= 1
			spot.remaining -= amount
			battle.tower_hit(spot.foe,amount,spot.from,false,&"",0,&"support",false,true)
		if spot.left <= 0 or spot.foe.hp <= 0: dots.erase(key)
