extends RefCounted
## Reactions use the siege clock and the placed rig's identity. A rig keeps its
## identity across levels, so it cannot consume its own marks after an upgrade.
const BALANCE = preload("res://scenes/forge_balance.gd")
const FROST_SECONDS := 1.85
const WET_SECONDS := 4.0
const RECOVERY := 1.5
const CONDUCT_RANGE := 3.5
const MAX_ARCS := 2

static func _react(c: Node3D, foe: Dictionary, source: String, kind: StringName, hits := 1) -> void:
	foe.combo_ready = c.battle.elapsed+RECOVERY
	if c.fx.visible_fx: c.fx.reaction(c.battle.arcade_volley.aim_point(foe,.94),kind)
	c.g.events.append({"kind":"forgeCombo","mode":kind,"source":source,"target":foe.id,
		"at":foe.at,"hits":hits})

static func _frozen(foe: Dictionary, source: String, now: float) -> bool:
	return now < float(foe.get("forge_ice",0)) and now < float(foe.get("combo_frost_until",0)) \
		and source != foe.combo_frost_source and now >= float(foe.get("combo_ready",0))

static func _consume(c: Node3D, foe: Dictionary, source: String, kind: StringName) -> void:
	if kind==&"shatter" and c.g.arcade_horde: c.g.arcade_horde.record.shatter(c.g,foe)
	foe.erase("frost_revision")
	foe.erase("combo_frost_until")
	foe.erase("combo_frost_source")
	foe.erase("combo_shatter")
	foe.erase("shatter_minimum")
	_react(c,foe,source,kind)

static func shatter(c: Node3D, foe: Dictionary, source: String, damage: int) -> int:
	if damage<=0 or not _frozen(foe,source,c.battle.elapsed): return damage
	var bonus:=int(foe.get("combo_shatter",50))
	var minimum: int=foe.get("shatter_minimum",0)
	_consume(c,foe,source,&"shatter")
	# Resolve with the original hit. The shield, XP and kill path run only once.
	return damage+maxi(roundi(damage*bonus*.01),minimum)

static func _soak(foe: Dictionary, source: String, now: float, ice_source := "") -> void:
	foe.combo_wet_until = now+WET_SECONDS
	foe.combo_wet_source = source
	foe.combo_wet_ice_source = ice_source

static func impact(c: Node3D, s: Dictionary, foe: Dictionary, rune: String, damage: int) -> int:
	var now: float = c.battle.elapsed
	var source: String = s.get("source","")
	if source.is_empty() or s.mode == "echo_minor": return damage
	# Only actual cannon rounds benefit, never a blast's poison, echo or arc.
	if s.id in [12,13,14,26,30,39,40] and s.mode != "venom_splash":
		damage = shatter(c,foe,source,damage)
	elif rune == "F" and s.mode != "field" and _frozen(foe,source,now):
		_soak(foe,source,now,foe.combo_frost_source)
		_consume(c,foe,source,&"steam")
	# A stronger pending shatter cannot prevent a wave from soaking a foe.
	if s.mode == "line" and s.id in [24,62,64]:
		_soak(foe,source,now)
	if rune == "I" or s.id == 54:
		# A weaker mark may not steal another tower’s pending shatter.
		var bonus: int=BALANCE.SHATTER.get(s.id,BALANCE.MIXED_SHATTER.get(s.id,50))
		var minimum: int=s.get("support_minimum",BALANCE.SHATTER_MIN.get(bonus,0)) if s.id in BALANCE.ICE else 0
		if now<foe.get("combo_frost_until",0.0):
			var previous: int=foe.get("combo_shatter",0)
			if previous>bonus or (previous==bonus and foe.get("shatter_minimum",0)>minimum):
				return damage
		foe.combo_shatter=bonus
		foe.shatter_minimum=minimum
		foe.combo_frost_until = now+FROST_SECONDS
		foe.combo_frost_source = source
		foe.frost_revision=s.get("revision",0)
	return damage

static func _conducts(c: Node3D, foe: Dictionary, source: String) -> bool:
	var now: float = c.battle.elapsed
	if now < float(foe.get("combo_ready",0)): return false
	if now < float(foe.get("combo_wet_until",0)):
		return source != foe.combo_wet_source and source != foe.combo_wet_ice_source
	# Dry bridges and airborne actors do not touch the stream.
	return foe.family != "flyer" and not foe.has("gust") and float(foe.get("lift",0)) <= .15 \
		and c.g._surface(foe.at,c.g.data.wet) > .25 and not c.g.build.boardwalk.has(Vector2i(foe.at.round()))

static func discharge(c: Node3D, s: Dictionary, struck: Array[Dictionary], originals: int) -> void:
	if s.mode not in ["arc","tesla","hammer","ignite_poison"] and s.get("rune","") != "L" \
			and not s.get("chain",false) and not (s.id == 31 and s.mode == "line"): return
	# At most one branching point per strike, including the built-in chain.
	# A lethal hit can conduct too. Its victim is never damaged a second time.
	var wet := {}
	for i in struck.size():
		if s.id == 31 and i < originals and i%3 != 2: continue
		if _conducts(c,struck[i],s.source):
			wet = struck[i]
			break
	if wet.is_empty(): return
	var start: Vector3 = c.battle.arcade_volley.aim_point(wet,.9)
	var at: Vector2 = wet.at
	# A storm can already have hit dozens of enemies in the same patch.
	var seen := {}
	for target in struck: seen[target.id] = true
	var nearby: Array[Dictionary] = []
	for other in c._circle(s,at,CONDUCT_RANGE):
		if not seen.has(other.id): nearby.append(other)
	nearby.sort_custom(func(a,b): return at.distance_squared_to(a.at) < at.distance_squared_to(b.at))
	var hits := 0
	var amount := maxi(1,roundi(float(s.damage)*float(s.get("damage_scale",1.0))*.35))
	for other in nearby:
		var end: Vector3 = c.battle.arcade_volley.aim_point(other,.9)
		if not c.battle.tower_clear(start,end,s.source): continue
		c.fx.beam(start,end,Color("65efff"),.115,.32)
		# Secondary damage bypasses forge hit resolution. It neither consumes
		# an ice shell nor primes further reactions, even in a fully soaked mob.
		var dealt: int=c.battle.tower_hit(other,amount,at,false,&"",0,&"support",false)
		if dealt>0 and s.get("revision",0)>0: c.g.arcade_horde.record.hit(c.g,s,other.at,"chain",1,other.id)
		if other.hp > 0 and c.g.arcade_horde: c.g.arcade_horde.targets.fired(other,s.source)
		hits += 1
		if hits == MAX_ARCS: break
	if hits > 0: _react(c,wet,s.source,&"conduction",hits)
