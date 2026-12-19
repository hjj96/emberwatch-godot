extends RefCounted
## Finite numbered campaigns, with the original authored opening kept intact.
## The source plan is read-only so the same reference may be reused by survival.
const COUNTS := [50,60,72,82,90,98,106,114,122,130,132]
const CAPS := [50,55,61,66,71,75,79,82,84]
const PALETTES := ["Moss","Crest","Slate","Ash","RedAsh","CreamCrest"]
const PATTERNS := ["crest","rush","hook","crest","column","hook"]

static func total(wave: int) -> int:
	return COUNTS[clampi(wave-1,0,COUNTS.size()-1)]

static func budget(wave: int) -> int:
	return CAPS[clampi(wave-1,0,CAPS.size()-1)]

static func plan(reference: Dictionary,wave: int) -> Dictionary:
	if wave<=1: return _intro(reference,1)
	var authored: Array=reference.queue
	var target:=total(wave)
	var routes := _routes(reference,wave)
	var source:=_roster(authored,wave,target)
	var queue: Array=[]
	var sizes := {}
	var ranks := [0,0,0,0]
	var regular_index:=0
	var special_index:=0
	var time:=.35
	var batch:=0
	while queue.size()<target:
		var route: int=routes[0] if batch==1 else routes[posmod(batch-1 if batch>1 else 0,routes.size())]
		var style: String=PATTERNS[posmod(batch+wave-2,PATTERNS.size())]
		var slot_count:=mini(target-queue.size(),5+posmod(batch*5+wave*3+route,4))
		var tiles:=4 if style=="column" else mini(5,slot_count)
		var primary:=route==int(routes[0])
		for i in range(slot_count):
			var row_idx:=floori(float(i)/tiles)
			var col:=i%tiles
			var flank: float=(-1.0 if (batch+wave)%2==0 else 1.0)
			var lane: float=(col-(tiles-1.0)*.5)*(1.08 if style=="column" else 1.54)
			lane+=row_idx*.36+sin(float(batch*13+i*5))*.14
			var phase:=float(i)*.068+float(row_idx)*.12+.043*(.5+.5*cos(batch+i*1.4))
			var use_special: bool=special_index<source.special.size() and (i==2 or i==slot_count-1 or regular_index>=source.light.size())
			var role: Dictionary
			if use_special:
				role=source.special[special_index]
				special_index+=1
			elif regular_index<source.light.size():
				role=source.light[regular_index]
				regular_index+=1
			else:
				role=source.special[special_index]
				special_index+=1
			var entry: Dictionary=role.duplicate()
			entry.merge({"portal":route,"rank":ranks[route],"startAt":snappedf(time+phase,.001),
				"march":true,"raid_pack":batch,"raid_lane":lane,"raid_style":style,"raid_slot":i,
				"raid_depth":row_idx*.89+(absf(lane)*.12 if style=="crest" else .13),
				"raid_hook":flank*(3.25 if style=="hook" else 1.17 if style=="column" else -.45),
				"raid_pace":(1.11 if style=="rush" else .91 if style=="column" else 1.0)+.025*sin(batch+i*3.17)})
			if entry.type=="runner" and not entry.get("mage",false) and not entry.get("thrower",false) and not entry.get("bone",false):
				entry.hp=28+mini(6,floori(wave/2.0))+posmod(batch*7+i*3+wave,7)-3
			if entry.type=="runner" and not entry.get("thrower",false):
				entry.palette=PALETTES[posmod(i*3+batch+floori(i*.7),PALETTES.size())]
			ranks[route]+=1
			queue.append(entry)
		sizes[batch]=slot_count
		time+=([1.13,1.42,1.82,1.22,1.57][posmod(batch+wave,5)]) if primary else ([1.04,1.32,1.75,1.18][posmod(batch+wave,4)])
		if batch%3==2: time+=.32
		batch+=1
	queue.sort_custom(func(a,b): return float(a.startAt)<float(b.startAt))
	var warning := {}
	var authored_flank: int=reference.get("flank",{}).get("index",routes.back())
	if authored_flank==queue.front().portal: authored_flank=int(routes.back())
	for i in range(1,queue.size()):
		if queue[i].portal==authored_flank:
			warning={"index":authored_flank,"warnAfter":maxi(1,i-3)}
			break
	var plan: Dictionary=reference.duplicate(true)
	plan.queue=queue
	plan.routes=routes
	plan.cap=budget(wave)
	plan.fronts=ranks
	plan.packets=sizes
	plan.maxBurst=4
	if warning.is_empty(): plan.erase("flank")
	else: plan.flank=warning
	return plan

static func _routes(reference: Dictionary,wave: int) -> Array:
	var main: int=reference.queue[0].portal
	var routes: Array=[main]
	for raw_portal in reference.routes:
		var portal := int(raw_portal)
		if not routes.has(portal): routes.append(portal)
	var wanted:=2 if wave==2 else 3 if wave<7 else 4
	for i in range(4):
		var next:=posmod(wave*3+i,4)
		if routes.size()>=wanted: break
		if not routes.has(next): routes.append(next)
	return routes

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

static func _intro(reference: Dictionary,_wave: int) -> Dictionary:
	var plan := reference.duplicate(true)
	var queue: Array = plan.queue
	var ranks := {}
	for row in queue:
		ranks[row.portal] = int(ranks.get(row.portal,0))+1
	for i in 50-queue.size():
		var group := floori(float(i)/5.0)
		var portal: int = int(reference.routes[group % reference.routes.size()])
		var rank := int(ranks.get(portal,0))
		queue.append({"type":"runner","portal":portal,"rank":rank,"march":true,
			"startAt":5.25+group*1.08+(i%5)*.14,"hp":18})
		ranks[portal]=rank+1
	queue.sort_custom(func(a,b): return float(a.startAt)<float(b.startAt))
	plan.cap=50
	return plan
