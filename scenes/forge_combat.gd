extends Node3D
## The workbench's recipes fire at the live siege actors. Delayed strikes keep
## their world coordinates so enemies can leave the impact area.
const RULES = preload("res://scenes/tower_recipes.gd")
const FX = preload("res://scenes/forge_combat_fx.gd")
const MODEL := "res://assets/forge/preview/%d.glb"
const TONES := {"Y":"a4e84c", "M":"d493ff", "L":"77daff", "F":"ff9a32", "I":"b9f4ff"}
# Numbered in recipe-book order. Each row gives action, damage, seconds,
# range, and radius (half-width for attacks in a line).
const ATTACKS := {
	4:["venom",27,1.10,18.0,0.0], 5:["echo",24,1.30,18.0,0.0],
	6:["arc",29,1.25,18.0,3.8], 7:["fire",27,1.15,18.0,0.0],
	8:["venom",23,3.55,17.0,2.7], 9:["echo",27,3.55,17.0,2.6],
	10:["arc",28,3.5,17.0,2.55], 11:["fire",24,3.45,17.0,2.55],
	12:["venom",34,3.1,16.0,2.65], 13:["echo",30,3.20,16.0,2.65],
	14:["arc",34,3.25,16.0,2.65], 15:["fire",35,3.25,16.0,2.65],
	16:["burst",19,1.45,18.0,2.8], 17:["mill",23,2.0,14.0,1.3],
	18:["knives",24,1.95,15.0,3.5], 19:["tesla",27,1.6,10.0,4.0],
	20:["ravens",34,1.20,18.0,0.0], 21:["boulder",49,3.55,17.5,3.0],
	22:["meteor",35,3.8,18.0,2.65], 23:["beetles",17,3.1,17.0,3.0],
	24:["cyclone",25,3.4,16.0,1.5], 25:["bomb",50,3.8,19.5,2.65],
	26:["burst",18,2.55,18.0,3.1], 27:["jet",16,2.60,12.0,1.4],
	28:["mortar",22,3.45,19.0,3.35], 29:["signal",28,3.3,18.0,2.55],
	30:["rift",36,3.25,18.0,1.4], 31:["pierce",36,2.1,19.0,1.15],
	32:["wheel",46,2.75,16.0,1.2], 33:["snakes",21,2.30,17.0,2.4],
	34:["sheep",16,2.55,15.0,2.2], 35:["meteors",42,4.45,20.0,2.55],
	36:["plague",20,3.9,17.0,2.3], 37:["shatter",42,4.1,17.0,3.0],
	38:["stone",19,4.2,17.0,2.7], 39:["storm_burst",16,2.6,18.0,3.4],
	40:["venom_burst",19,2.6,18.0,2.15], 41:["dragon",16,3.0,13.2,1.55],
	42:["toxic_wave",46,3.9,16.0,2.1], 43:["snake_link",34,2.75,18.0,5.0],
	44:["bridge",19,3.45,17.0,4.0], 45:["boom",88,5.7,19.0,4.1],
	46:["storm_eye",34,4.6,18.0,2.6], 47:["hydra",28,3.5,13.0,1.3],
	48:["ignite_poison",28,3.0,17.0,3.65], 49:["spruce",28,3.3,15.0,2.75],
	50:["fireworks",28,4.8,21.0,2.25], 51:["frost",26,1.20,18.0,0.0],
	52:["rink",25,3.3,17.0,2.65], 53:["ice_shell",35,3.0,16.0,2.65],
	54:["ice_shards",32,2.1,18.0,1.8], 55:["ridge",32,3.7,15.0,1.45],
	56:["snowball",39,3.1,16.0,1.55], 57:["volcano",35,5.25,8.5,3.3],
	58:["odin",31,4.05,19.5,0.0], 59:["black_hole",63,5.1,17.0,4.2],
	60:["time",39,4.4,17.0,4.1], 61:["hammer",75,5.1,18.0,3.7],
	62:["ship",55,5.2,18.0,1.7], 63:["horn",74,5.1,20.0,1.85],
	64:["kraken",73,5.3,19.0,2.2], 65:["eclipse",80,5.4,21.0,1.65],
}
const CLOSEST_HEAVY := [23,34,41,43,47,58]
const AIR_TARGETS := [4,5,6,7,16,19,20,29,31,33,39,50,51,54,58,61,65]
const INDIRECT := [19,22,28,30,35,44,55,57,58,59,61,63,64,65]
const SHOVE := [21,24,32,42,46,55,56,61,62,63,64]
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

func fit_model(row: Dictionary) -> void:
	var id := int(row.forge_id)
	row.forge_spares = _spares(row)
	if id <= 3 and not row.node.has_meta("forge_mesh"):
		return
	var before: Node3D = row.node
	var model: Node3D
	if id <= 3:
		model = g.build._create_model(row)
	else:
		model = load(MODEL % id).instantiate()
		g.build.add_child(model)
		model.position = before.position
		model.rotation.y = before.rotation.y
		model.set_meta("forge_mesh", true)
		# The catalogue models share one ground datum with the live kits.
		model.scale = Vector3.ONE * 0.88
	before.hide()
	before.queue_free()
	row.node = model

func reset() -> void:
	pending.clear()
	dots.clear()
	fx.clear()

func tick() -> void:
	var now: float = battle.elapsed
	for i in range(pending.size()-1,-1,-1):
		if pending[i].at > now:
			continue
		var strike: Dictionary = pending.pop_at(i)
		_impact(strike)
	_tick_dots(now)
	for row in g.build.records.values():
		var id := int(row.get("forge_id",0))
		if not ATTACKS.has(id) or row.hp <= 0 or (row.ammo <= 0 and not g.arcade_horde):
			continue
		var backup := 1.0 if row.get("branch","") != "control" else 0.89
		var rhythm := 1.0 - String(row.get("forge_spares","")).count("B") * .09
		if now - float(row.get("last_shot",-100.0)) < float(ATTACKS[id][2])*rhythm*backup:
			continue
		if now < float(row.get("forge_probe",0.0)):
			continue
		row.forge_probe = now + .15
		var target := _target(row, id)
		if not target.is_empty():
			launch(row, target)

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
	var origin := _point(row)
	var distance := float(ATTACKS[id][3])
	var best := {}
	var best_score := -INF
	var source: Vector3 = battle._muzzle(row, 1.5)
	var air := id in AIR_TARGETS
	for foe in battle.enemies:
		if foe.hp <= 0 or (not air and foe.family == "flyer"):
			continue
		var gap := origin.distance_to(foe.at)
		if gap > distance or gap < .35:
			continue
		var score := -gap
		if id in CLOSEST_HEAVY:
			score += float(foe.hp)*.08
		if id == 4 and dots.has(str(foe.id)+"Y"):
			score -= 30
		if score <= best_score:
			continue
		var arc := 2.8 if row.type == "catapult" or id in [25,28,50] else 0.0
		if id not in INDIRECT and not battle.projectile_clear(source,_world(foe.at,.8+float(foe.lift)),row.id,row.get("mount",""),arc):
			continue
		best_score = score
		best = foe
	return best

func launch(row: Dictionary, target: Dictionary) -> void:
	var id := int(row.forge_id)
	var profile: Array = ATTACKS[id]
	var origin := _point(row)
	var aim: Vector2 = target.at
	var heading := origin.direction_to(aim)
	var extra: String = row.forge_spares
	var s := {"id":id,"source":row.id,"origin":origin,"aim":aim,"direction":heading,
		"target":target,"range":float(profile[3]),"radius":float(profile[4]) + extra.count("K")*.32,
		"damage":int(profile[1])+extra.count("P")*7+(7 if row.get("branch","") == "power" else 0),
		"extra":extra,"alternate":row.forge_alternate,"air":id in AIR_TARGETS}
	row.node.rotation.y = atan2(-heading.y, heading.x)
	row.last_shot = battle.elapsed
	if not g.arcade_horde:
		row.ammo -= 1
	var muzzle: Vector3 = battle._muzzle(row, 1.5)
	var rune := str(rules.catalog[id].grid).replace(".", "").replace("B","").replace("K","").replace("P","").replace("*","")
	var tone := Color(TONES.get(rune.left(1),"ffc272"))
	s.tone = tone
	g.events.append({"kind":"forgeLaunch","source":row.id,"tower":id,"target":target.id})
	match profile[0]:
		"burst", "storm_burst", "venom_burst":
			var count := 3 if id in [16,40] else 5
			var options := _circle(s,aim,4.2)
			for i in count:
				var victim: Dictionary = target if id == 40 or options.is_empty() else options[i % options.size()]
				var hit := _queue(s,"direct", .09 + i*.12, victim.at)
				hit.target = victim
				hit.rune = "Y" if id == 40 else ""
				hit.chain = id == 39 and i == count - 1
				fx.projectile(muzzle,_world(victim.at,.8),.13,i*.12,tone,.1,0.0)
			if id == 40: _queue(s,"venom_splash",.48,aim)
		"mill","jet","dragon","hydra","horn","kraken","eclipse","toxic_wave","pierce","snowball","cyclone","wheel","rift","ship","ridge":
			_line_attack(s, String(profile[0]), muzzle)
		"meteors","fireworks","volcano","storm_eye","shatter":
			_barrage(s,String(profile[0]),muzzle)
		"beetles","snakes","snake_link","ice_shards":
			var victims := _circle(s,aim,4.2)
			var count := mini(victims.size(), 2 if id == 43 else 3)
			for i in count:
				var hit := _queue(s,"direct",.22+i*.13,victims[i].at)
				hit.target = victims[i]
				hit.rune = "I" if id == 54 else "Y"
				fx.projectile(muzzle,_world(hit.aim,.7),.22,i*.13,tone,.16,.28)
		"odin":
			for i in 3:
				_queue(s,"odin",.32+i*.41,aim)
		"tesla":
			_queue(s,"tesla",.18,aim)
		_:
			var falling := id == 22
			var arc := 3.0 if row.type == "catapult" or id in [25,28,61] else 0.0
			var delay := .58 if arc > 0 else .2
			var burst := _queue(s,String(profile[0]),delay,aim)
			if id == 25:
				burst.aim = aim+heading*1.35
				burst.at += .25
			if id == 61:
				fx.payload(row,muzzle,_world(aim,.85),delay,0.0,arc)
			else:
				fx.projectile(_world(burst.aim,9.0) if falling else muzzle,_world(burst.aim,.7),delay,0.0,tone,.33 if arc > 0 else .18,0.0 if falling else arc)
	if extra.contains("M"):
		var echo := _queue(s,"echo_minor",.95,aim)
		echo.damage = maxi(4,int(s.damage)/3)

func _queue(s: Dictionary, mode: String, delay: float, aim: Vector2) -> Dictionary:
	var copy := s.duplicate()
	copy.merge({"mode":mode,"at":float(battle.elapsed)+delay},true)
	copy.aim = aim
	pending.append(copy)
	return copy

func _line_attack(s: Dictionary, mode: String, muzzle: Vector3) -> void:
	var id: int = s.id
	var run: Vector2 = s.direction
	var start: Vector2 = s.origin
	var finish: Vector2 = start + run*s.range
	var at: Vector2 = s.aim
	var tone: Color = s.tone
	var count := 1
	var delay := .24
	match id:
		17,27,41: count=3
		47: count=3
		55: count=3
		63,64,65: delay=.58
	var lateral := Vector2(-run.y,run.x)
	for i in count:
		var step := delay + i*.23
		var ray := _queue(s,"line",step,finish)
		ray.rune = ""
		ray.draw = mode
		if id in [17,47]:
			ray.aim = start + run.rotated((i-1)*.23)*s.range
		if id in [17,27,41,47,65]: ray.rune = "F"
		if id in [42,64]: ray.rune = "Y"
		if id in [55,56,62]: ray.rune = "I"
		if id == 55:
			ray.aim = start.lerp(finish,(i+1)/3.0)
			ray.origin = start.lerp(finish,i/3.0)
		if id == 30:
			ray.origin = at+run*4.0
			ray.aim = at-run*6.0
		if id == 62:
			fx.payload(g.build.records[s.source],muzzle,_world(at,.26),delay,0.0,.38)
			for n in [-1,0,1]:
				var aim := at + run*3.0 + lateral*float(n)*2.1
				_queue(s,"ship_volley",delay+.35+absf(n)*.12,aim)
				fx.projectile(_world(at,1.1),_world(aim,.7),.24,delay+.1+absf(n)*.12,tone,.23,0.0)
		if id == 65:
			var model: Node3D = g.build.records[s.source].node
			ray.muzzle = model.to_global(Vector3(.65,1.81,-.515))
		if id in [63,64,65]:
			fx.warning(start,ray.aim,tone,delay,id)
			var after := _queue(ray,"line",step+.48,ray.aim)
			after.damage = roundi(float(s.damage)*.42)
			after.draw = "aftershock"
			if id == 64: after.radius *= 1.7
		if id == 31: ray.chain = true

func _barrage(s: Dictionary,mode: String,muzzle: Vector3) -> void:
	var id: int = s.id
	var direction: Vector2 = s.direction
	var aim: Vector2 = s.aim
	var count := 5 if id == 50 else 2 if id in [37,46] else 3
	var lateral := Vector2(-direction.y,direction.x)
	for i in count:
		var at := aim + direction*(i-1)*2.45
		if id == 50: at = aim+lateral*(i-2)*1.7+direction*(i%2)*2.2
		if id == 46: at = aim+lateral*(i*2-1)*2.25
		if id == 57: at = s.origin
		var delay := .45+i*.36
		var hit := _queue(s,"area",delay,at)
		hit.rune = "L" if id == 46 else "F"
		if id == 57: hit.radius = 3.3+i*1.95
		if id == 50: hit.tone = Color.from_hsv(.03+i*.16,.63,1.0)
		if id == 37 and i == 0: hit.stun = .65
		if id != 57: fx.projectile(_world(at,8.5) if id == 35 else muzzle,_world(at,.5),.44,delay-.44,hit.tone,.28,2.2 if id == 50 else 0.0)
	if mode == "storm_eye":
		var join := _queue(s,"line",1.24,aim+lateral*3.0)
		join.origin = aim-lateral*3.0
		join.draw = "arc"
		join.rune = "L"

func _circle(s: Dictionary, at: Vector2, radius: float) -> Array[Dictionary]:
	var selected: Array[Dictionary] = []
	for foe in battle.enemies:
		if foe.hp > 0 and (s.air or foe.family != "flyer") and at.distance_squared_to(foe.at) <= radius*radius:
			selected.append(foe)
	return selected

func _strip(s: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var a: Vector2 = s.origin
	var b: Vector2 = s.aim
	for foe in battle.enemies:
		if foe.hp <= 0 or (not s.air and foe.family == "flyer"):
			continue
		var p: Vector2 = foe.at
		var near := Geometry2D.get_closest_point_to_segment(p,a,b)
		if near.distance_squared_to(p) <= float(s.radius)*float(s.radius):
			result.append(foe)
	return result

func _impact(s: Dictionary) -> void:
	var mode: String = s.mode
	var id: int = s.id
	var aim: Vector2 = s.aim
	var victims: Array[Dictionary] = []
	var radius: float = s.radius
	var focus: Dictionary = s.target
	match mode:
		"direct","odin":
			if focus.hp > 0:
				victims.append(focus)
				aim = focus.at
		"line":
			fx.line_attack(s)
			victims = _strip(s)
		"knives","meteor","mortar" when s.alternate:
			var run: Vector2 = s.direction
			var side := Vector2(-run.y,run.x)*1.62
			for i in [-1,1]:
				var trap := _queue(s,"trap",.22,aim+side*float(i))
				trap.expires = battle.elapsed + 3.4
				trap.radius = 1.30 if id == 18 else 1.72
				fx.circle(trap.aim,trap.radius,s.tone,.38)
			return
		"trap":
			victims = _circle(s,aim,radius)
			if victims.is_empty():
				if battle.elapsed < s.expires: _queue(s,"trap",.16,aim)
				return
			s.rune = "F" if id == 22 else "Y"
		"black_hole","boom":
			var pool := _circle(s,aim,radius)
			for foe in pool:
				_move(foe, (aim-Vector2(foe.at))*.66, .55)
			fx.gravity(aim,radius,s.tone)
			var collapse := _queue(s,"collapse",.65,aim)
			collapse.radius *= .85
			return
		"bridge":
			victims = _circle(s,aim,radius)
			var sent := 0
			for foe in victims:
				if foe.get("forge_banished",false): continue
				_move(foe,Vector2(foe.at).normalized()*5.6,.48)
				foe.forge_banished = true
				sent += 1
				if sent == 3: break
		"stone":
			victims = _circle(s,aim,radius)
			for foe in victims: _move(foe,aim.direction_to(foe.at)*.85,.64)
			var fall := _queue(s,"area",1.18,aim)
			fall.damage = roundi(float(s.damage)*2.4)
			fx.stone(aim,s.tone)
		"time","rink","plague","meteor","jet_pool":
			victims = _circle(s,aim,radius)
			s.rune = "Y" if mode == "plague" else "F" if mode in ["meteor","jet_pool"] else "I"
			if not s.has("pulses"):
				var field := _queue(s,"field",.65,aim)
				field.pulses = 4
				field.damage = maxi(4,roundi(float(s.damage)*.24))
				field.rune = s.rune
				fx.circle(aim,radius,s.tone,3.1)
		"field":
			victims = _circle(s,aim,radius)
			if int(s.pulses) > 1:
				var next := _queue(s,"field",.65,aim)
				next.pulses -= 1
				if id == 36 and victims.any(func(foe): return int(foe.hp)<=int(s.damage)):
					next.radius += .4
		"echo","echo_minor":
			victims = _victims(s,aim)
			if mode == "echo":
				var next := _queue(s,"echo_minor",.48,aim+s.direction*(1.55 if id != 5 else 0.0))
				next.damage = roundi(float(s.damage)*.64)
				fx.projectile(_world(s.origin,1.5),_world(next.aim,.8),.23,.25,s.tone,.18,.45)
		_:
			victims = _victims(s,aim)
	if mode == "tesla":
		if victims.size() < 2:
			return
		var segment := s.duplicate()
		segment.origin = victims[0].at
		segment.aim = victims[1].at
		segment.radius = 1.2
		victims = _strip(segment)
		fx.beam(_world(segment.origin,1),_world(segment.aim,1),s.tone,.12,.36)
	if mode == "hammer":
		var back := _queue(s,"line",.48,s.origin)
		back.origin = aim
		back.draw = "arc"
		back.radius = 1.75
		back.damage = roundi(float(s.damage)*.6)
		for foe in victims: fx.beam(_world(foe.at,6.0),_world(foe.at,.8),Color("#8ce5ff"),.17,.23)
	if id == 23 and not victims.is_empty(): victims[0].forge_mark = battle.elapsed + 3.5
	if mode == "signal" and not victims.is_empty(): victims[0].forge_mark = battle.elapsed + 2.5
	if id in [8,9,10,11,12,13,14,15,21,25,29] and float(s.radius)>0.0:
		for i in range(victims.size()-1,-1,-1):
			var at: Vector2 = victims[i].at
			if aim.distance_squared_to(at) >= .1 and not battle.projectile_clear(_world(aim,.70),_world(at,.7),s.source):
				victims.remove_at(i)
	var n := 0
	for foe in victims:
		var rune: String = s.get("rune","")
		if rune == "":
			if mode in ["venom","venom_splash","mortar"]: rune = "Y"
			if mode == "fire" or mode == "ship_volley": rune = "F"
			if mode in ["frost","ice_shell"]: rune = "I"
		if (id in [12,15,53] and n > 0) or (id == 40 and n == 0 and mode == "venom_splash"):
			rune = ""
		var damage: int = s.damage
		if mode == "ignite_poison":
			var key := str(foe.id)+"Y"
			if dots.has(key):
				damage += int(dots[key].power)*int(dots[key].left)
				dots.erase(key)
		var primary := n == 0 and mode != "field"
		_hurt(s, foe,damage,rune,primary)
		if mode == "sheep" and foe.hp > 0: _move(foe,Vector2(foe.at).normalized()*2.9,1.0)
		if id in [55,61,63,64] and foe.hp > 0 and foe.family != "flyer" and not foe.has("gust") and n < 4:
			_lift(s,foe)
		n += 1
	if (mode == "arc" or s.get("chain",false) or String(s.extra).contains("L")) and not victims.is_empty():
		_chain(s,victims,2 if id in [31,39] else 1)
	if id == 20:
		_intercept_stone(s)
	if mode == "odin" and not victims.is_empty():
		fx.beam(_world(aim,9.0),_world(aim,1.0),s.tone,.35,.32)
	elif id == 45 and mode == "collapse":
		fx.mushroom(aim,radius,s.tone)
	elif mode not in ["direct","line","field"]:
		fx.burst(aim,radius,s.tone,id in [22,35,45,50,57,59,61])
	g.events.append({"kind":"forgeImpact","tower":id,"mode":mode,"hits":n})

func _victims(s: Dictionary, aim: Vector2) -> Array[Dictionary]:
	var focus: Dictionary = s.target
	if float(s.radius) <= 0.0:
		var single: Array[Dictionary] = []
		if focus.hp > 0: single.append(focus)
		return single
	var result := _circle(s,aim,s.radius)
	result.sort_custom(func(a,b): return aim.distance_squared_to(a.at) < aim.distance_squared_to(b.at))
	return result

func _intercept_stone(s: Dictionary) -> void:
	var shots: Array = battle.throwers.shots
	for i in range(shots.size()-1,-1,-1):
		var shot: Dictionary = shots[i]
		if not is_instance_valid(shot.model):
			continue
		var spot: Vector3 = shot.model.position
		if s.origin.distance_to(Vector2(spot.x,spot.z)) > s.range:
			continue
		if is_instance_valid(shot.mark): shot.mark.queue_free()
		shot.model.queue_free()
		battle.throwers.reservations.erase(shot.slot)
		shots.remove_at(i)
		for foe in battle.enemies:
			if foe.id == shot.source:
				_hurt(s,foe,25,"",true)
				fx.projectile(spot,_world(foe.at,.8),.35,0.0,s.tone,.2,.7)
				break
		break

func _chain(s: Dictionary, from: Array[Dictionary], count: int) -> void:
	var origin: Vector2 = from[0].at
	for foe in _circle(s,origin,4.2):
		if from.has(foe):
			continue
		fx.beam(_world(origin,.9),_world(foe.at,.9),Color("#a1eeff"),.1,.29)
		_hurt(s,foe,roundi(float(s.damage)*.55),"",false)
		origin = foe.at
		count -= 1
		if count == 0: break

func _move(foe: Dictionary, shift: Vector2, stun: float) -> void:
	if foe.hp <= 0 or foe.family == "flyer" or foe.has("gust"):
		return
	var at: Vector2 = foe.at
	var move := shift.limit_length(5.5)
	for i in ceili(move.length()/.3):
		if not battle._move(foe,Vector2(foe.at)+move.normalized()*.3): break
	if foe.at != at:
		foe.route = PackedVector2Array()
		foe.point = 0
	_stun(foe,stun)

func _stun(foe: Dictionary, time: float) -> void:
	if foe.family != "flyer":
		foe.stun = maxf(float(foe.stun),time)
		foe.next = maxf(float(foe.next),float(battle.elapsed)+time)

func _lift(s: Dictionary, foe: Dictionary) -> void:
	var launch_point := foe.at as Vector2
	var drift: Vector2 = s.direction*.85
	var order := {"center":launch_point,"angle":0.0,"radius":0.0,"turn":0.0,"apex":0.0,
		"end":launch_point+drift,"at":battle.elapsed,"seconds":.57,"height":1.55,"source":s.source}
	foe.gust = order
	foe.erase("axe_recoil")
	foe.stun = 0.0
	foe.push = Vector2.ZERO

func _hurt(s: Dictionary, foe: Dictionary, damage: int, rune: String, primary: bool) -> void:
	var id: int = s.id
	if foe.hp <= 0:
		return
	if float(foe.get("forge_mark",0)) > battle.elapsed and id in [5,6,16,31,51,54]:
		damage += 8
	if float(foe.get("forge_shell",0)) > battle.elapsed:
		damage += 19
		foe.erase("forge_shell")
	battle._damage(foe, damage,s.origin,id in SHOVE)
	if foe.hp <= 0:
		return
	if id == 53 and rune == "I": foe.forge_shell = battle.elapsed + 2.6
	if id == 51 or s.has("stun"): _stun(foe,float(s.get("stun",.50)))
	if rune != "": _element(foe,rune,damage,s.origin)
	if primary:
		for card in ["Y","F","I"]:
			if String(s.extra).contains(card) and rune != card:
				_element(foe,card,maxi(8,damage/2),s.origin)

func _element(foe: Dictionary, rune: String, damage: int, origin: Vector2) -> void:
	if rune == "I":
		foe.slow_until = maxf(float(foe.get("slow_until",0)),float(battle.elapsed)+1.85)
		return
	if rune not in ["Y","F"]:
		return
	var key := str(foe.id)+rune
	var power := maxi(2,roundi(damage*(.19 if rune == "Y" else .23)))
	var old: Dictionary = dots.get(key,{})
	dots[key] = {"foe":foe,"power":maxi(power,int(old.get("power",0))),"left":4,"from":origin,
		"at":float(old.get("at",float(battle.elapsed)+.53))}

func _tick_dots(now: float) -> void:
	for key in dots.keys():
		var spot: Dictionary = dots[key]
		if spot.foe.hp <= 0 or spot.left <= 0:
			dots.erase(key)
		elif now >= spot.at:
			spot.at += .55
			spot.left -= 1
			battle._damage(spot.foe,spot.power,spot.from,false)
