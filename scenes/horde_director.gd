extends RefCounted
## Normal campaign only. The four compass fronts are still used by the crew
## and sound. Each front now has five separate mouths, each with its own packs.
const ROSTER = preload("res://scenes/enemy_roster.gd")
const BASE_COUNTS := [18,28,40,52,66,79,94,106,118,128,132]
const SIDES := [Vector2.UP,Vector2.LEFT,Vector2.RIGHT,Vector2.DOWN]
const OFFSETS := [0.0,-.8,.4,-.4,.8]
const GATES := 20
const PER_GATE := 20
const PACK := 5
const TOTAL := GATES * PER_GATE
const PALETTES := ["Moss","Crest","Slate","Ash","RedAsh","CreamCrest"]
const PATTERNS := ["crest","rush","hook","crest","column","hook"]

static func baseline(wave: int) -> int:
	return BASE_COUNTS[clampi(wave-1,0,BASE_COUNTS.size()-1)]

static func plan(reference: Dictionary,wave: int) -> Dictionary:
	var source:=_roster(reference.queue,wave,TOTAL)
	var queue: Array=[]
	var sizes := {}
	var ranks := [0,0,0,0]
	var regular_index:=0
	var special_index:=0
	var specialist_slots:={}
	# Evenly space the roles in time without mapping every Nth actor to
	# the same gate when the number of specialists divides 400.
	for i in source.special.size():
		var rank:=floori((i+.5)*PER_GATE/source.special.size())
		specialist_slots[rank*GATES+posmod(wave+i*7,GATES)]=true
	# All gates send one enemy per round. Interleave sides, then pause
	# between squads. The dispatcher still limits catch-up after a stall.
	for round_index in PER_GATE:
		var slot:=round_index%PACK
		var group:=floori(float(round_index)/PACK)
		for gate in GATES:
			var route:=gate%SIDES.size()
			var batch:=group*GATES+gate
			var style: String=PATTERNS[posmod(batch+wave-1,PATTERNS.size())]
			var flank:= -1.0 if (batch+wave)%2==0 else 1.0
			var lane:float=(slot-2)*(1.08 if style=="column" else 1.54)+sin(float(batch*13+slot*5))*.14
			var time:=.35+round_index*.67+group*1.35+gate*.030
			# Spread specialists through the wave instead of exhausting them
			# on one side. Keep the authored roster and its deterministic order.
			var use_special:=specialist_slots.has(queue.size())
			var role: Dictionary
			if use_special:
				role=source.special[special_index]
				special_index+=1
			else:
				role=source.light[regular_index]
				regular_index+=1
			var entry: Dictionary=role.duplicate()
			entry.merge({"portal":route,"gate":gate,"rank":ranks[route],"startAt":snappedf(time,.001),
				"march":true,"raid_pack":batch,"raid_lane":lane,"raid_style":style,"raid_slot":slot,
				"raid_depth":absf(lane)*.12,"raid_hook":flank*(3.25 if style=="hook" else 1.17 if style=="column" else -.45),
				"raid_pace":(1.11 if style=="rush" else .91 if style=="column" else 1.0)+.025*sin(batch+slot*3.17)})
			if entry.type=="runner" and not entry.get("mage",false) and not entry.get("thrower",false) and not entry.get("bone",false):
				entry.hp=(30 if group==0 else 24+posmod(slot+batch,3)) if wave==1 else 28+mini(6,floori(wave/2.0))+posmod(batch*7+slot*3+wave,7)-3
			if entry.type=="runner" and not entry.get("thrower",false):
				entry.palette=PALETTES[posmod(slot*3+batch+floori(slot*.7),PALETTES.size())]
			ranks[route]+=1
			queue.append(entry)
			sizes[batch]=PACK
	var result: Dictionary=reference.duplicate(true)
	result.queue=queue
	result.routes=[0,1,2,3]
	result.cap=TOTAL
	result.fronts=ranks
	result.packets=sizes
	result.maxBurst=4
	result.erase("flank")
	if wave>1: result.flank={"index":1,"warnAfter":1}
	return result

static func _role(row: Dictionary) -> String:
	for role in ["mage","thrower","bone"]:
		if row.get(role,false): return role
	return String(row.type)

static func _roster(authored: Array,wave: int,target: int) -> Dictionary:
	var groups := {}
	var shard: Array=[]
	for raw in authored:
		# Do not retain coordinates or unrelated damage overrides from a recording.
		var row: Dictionary={"type":String(raw.type)}
		for field in ["bone","mage","thrower","shard","palette"]:
			if raw.has(field): row[field]=raw[field]
		var role:=_role(row)
		if row.get("shard",false):
			shard.append(row)
		else:
			if not groups.has(role): groups[role]=[]
			groups[role].append(row)
	var special: Array=shard.duplicate()
	for role in ["flyer","brute","bone","champion","mage","thrower"]:
		var originals: Array=groups.get(role,[])
		var limits: int={"flyer":8,"brute":7,"bone":16,"champion":2,"mage":2,"thrower":3}[role]
		for index in mini(originals.size(),limits): special.append(originals[index])
	# Concrete contrasts on late rounds, even when a historic row had no caster.
	if wave>=4 and not special.any(func(row): return _role(row)=="thrower"):
		for i in mini(3,1+floori(wave/5.0)):
			special.append({"type":"runner","thrower":true,"palette":"Ash" if i%2==0 else "CreamCrest"})
	if wave>=6 and not special.any(func(row): return _role(row)=="mage"):
		for i in mini(2,floori(wave/6.0)):
			special.append({"type":"runner","mage":true,"palette":"CreamCrest"})
	if wave>=5 and not special.any(func(row): return _role(row)=="champion") and wave%2==1:
		special.append({"type":"champion"})
	if wave>=2:
		special.append(ROSTER.ARCHER)
		special.append(ROSTER.ARCHER)
	if wave>=5: special.append(ROSTER.GUARDIAN)
	if wave>=8 and wave%2==0: special.append(ROSTER.WARLORD)
	var light: Array=[]
	var ground: Array=groups.get("runner",[])
	for i in target-special.size():
		light.append(ground[i%ground.size()] if not ground.is_empty() else {"type":"runner"})
	# Deterministic shuffle to avoid a whole packet of identical specialists.
	var rng:=RandomNumberGenerator.new()
	rng.seed=1841+wave*187+authored.size()*13
	for i in range(special.size()-1,0,-1):
		var j:=rng.randi_range(0,i)
		var tmp: Dictionary=special[i]
		special[i]=special[j]
		special[j]=tmp
	if wave==2:
		# Early bat dives remain observable before the closing ground reinforcements.
		special.sort_custom(func(a,b): return (_role(a)=="flyer" and _role(b)!="flyer"))
	return {"light":light,"special":special}
