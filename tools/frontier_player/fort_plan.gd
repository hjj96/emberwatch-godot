extends RefCounted
## The first two fronts on Frontier are west and north. Close the northern
## curtain first. Leave a two-metre opening on the east and west roads.
const CORNERS := [Vector2(-4,-4), Vector2(4,-4), Vector2(-4,4), Vector2(4,4)]
const OUTPOSTS := [Vector2(-8,-4), Vector2(8,-4), Vector2(-8,4), Vector2(8,4)]
const NORTH := [Vector2(-2,-4), Vector2(2,-4), Vector2(0,-4)]
const SOUTH := [Vector2(-2,4), Vector2(2,4), Vector2(0,4)]
const GATES := [Vector2(-4,-2), Vector2(4,-2), Vector2(-4,2), Vector2(4,2)]
const LINKS := [Vector2(-6,-4), Vector2(6,-4), Vector2(-6,4), Vector2(6,4)]
const WINGS := [Vector2(-8,-2), Vector2(8,-2), Vector2(-8,2), Vector2(8,2)]
const CORE := NORTH + SOUTH + GATES
const WALLS := CORE + LINKS + WINGS
const TOWERS := CORNERS + OUTPOSTS
const RESERVE := 2
const OPENING := [66,67,14,3,1,5,11,4,51,2]

var occupied := {}
var tower_count := 0
var wall_count := 0
var core_count := 0

func survey(g: Node3D) -> void:
	occupied.clear()
	tower_count = 0
	wall_count = 0
	core_count = 0
	for row: Dictionary in g.build.records.values():
		if row.hp <= 0: continue
		# A 180-degree socket rotation can leave a sub-millimetre offset.
		var at := Vector2(row.x,row.z).round()
		occupied[at] = row
		if row.has("forge_id"):
			tower_count += 1
		elif row.type == "wall" and at in WALLS:
			wall_count += 1
			if at in CORE: core_count += 1

func reward(g: Node3D) -> int:
	survey(g)
	var xp: Node = g.experience
	var best := -INF
	var slot := -1
	for i in xp.choices.size():
		if i in xp.picked: continue
		var card: Dictionary = xp.choices[i]
		var score := 0.0
		if card.stat == "walls":
			var missing: int = WALLS.size() + RESERVE - wall_count - g.arcade_horde.sections
			if missing > 0 and g.arcade_horde.sections < 8:
				score = 200.0
		elif card.stat == "base":
			var rank := OPENING.find(card.tower)
			score = 96.0-rank*3.5 if rank >= 0 else 93.0+xp.RECIPES.chain(card.tower).size()*5
			if tower_count >= CORNERS.size():
				for row: Dictionary in occupied.values():
					if row.has("forge_id") and xp.RECIPES.result(row.forge_id,card.tower) and g.battle_forge.compatible(row,card.tower):
						score = maxf(score,110.0 + row.fusion_depth*12)
				if tower_count >= TOWERS.size() and score < 110: score = 5.0
		elif tower_count >= CORNERS.size():
			score = 76.0 + card.percent*.1 + (6.0 if card.stat in ["rate","damage"] else 0.0)
			if tower_count >= TOWERS.size() and not xp.picked.is_empty(): score += 60
		if score > best:
			slot = i
			best = score
	return slot

static func turns(at: Vector2) -> int:
	return 1 if at in GATES or at in WINGS else 0

# Aim from the inside, including when replacing a breach. The two side
# courts can be reached through the gates even after all corners are built.
static func station(site: Vector2, service: bool, hero: Vector2) -> Vector2:
	var side := signf(site.x) if site.x else (1.0 if hero.x > 0 else -1.0)
	var offset := 2.60 if service else 1.85
	var x := 6.0 if absf(site.x) > 4 else offset
	if service and absf(site.x) > 4: x = 6.6
	return Vector2(side*x,signf(site.y)*offset)

func wall_ready(site: Vector2) -> bool:
	if site in WINGS or site in LINKS:
		var anchor := Vector2(signf(site.x)*8,signf(site.y)*4)
		return occupied.has(anchor)
	if site.x == 0:
		return occupied.has(site+Vector2.LEFT*2) or occupied.has(site+Vector2.RIGHT*2)
	return occupied.has(site.sign()*4)

func tower_job(g: Node3D, failed: Dictionary, sites: Array) -> Dictionary:
	var f: Node = g.battle_forge
	for site: Vector2 in sites:
		if occupied.has(site) or failed.get(site,0.0) > g.now: continue
		for i in f.cards.size():
			if f.cards[i] is not int: continue
			var kit: Dictionary = f._kit(f.cards[i])
			var row: Dictionary = g.build.snap(kit.type,site,0)
			if not site.is_equal_approx(Vector2(row.x,row.z)): continue
			if site.distance_to(g.position_xz) > 12 or f.deployment_reason(row,kit) == "":
				return {"kind":"build","site":site,"slot":i}
	return {}

func wall_job(g: Node3D, failed: Dictionary, sites: Array) -> Dictionary:
	if g.arcade_horde.sections <= 0: return {}
	var best := INF
	var chosen := {}
	for site: Vector2 in sites:
		if occupied.has(site) or failed.get(site,0.0)>g.now or not wall_ready(site): continue
		var row: Dictionary = g.build.snap("wall",site,turns(site))
		if not site.is_equal_approx(Vector2(row.x,row.z)): continue
		if site.distance_to(g.position_xz) <= 12 and g.arcade_horde.reason(row) != "": continue
		var cost := station(site,false,g.position_xz).distance_to(g.position_xz)
		if site in NORTH: cost -= 9.0
		if site in GATES and site.y < 0: cost -= 4.0
		if site in LINKS: cost -= 3.0
		if cost < best:
			best = cost
			chosen = {"kind":"wall","site":site}
	return chosen

func service_job(g: Node3D, failed: Dictionary) -> Dictionary:
	var f: Node = g.battle_forge
	var best := INF
	var chosen := {}
	for site: Vector2 in TOWERS:
		var row: Dictionary = occupied.get(site,{})
		if not row.has("forge_id") or failed.get(site,0.0)>g.now: continue
		var distance: float = site.distance_to(g.position_xz)
		if row.get("branch","")=="" and distance + 15 < best:
			chosen = {"kind":"upgrade","site":site,"id":row.id}
			best = distance + 15
		for i in f.cards.size():
			var card = f.cards[i]
			if not f.compatible(row,card): continue
			if card is int and tower_count<CORNERS.size(): continue
			var score: float = distance - row.fusion_depth*2.0
			if score < best:
				chosen = {"kind":"fuse" if card is int else "boost","site":site,"id":row.id,"slot":i}
				best = score
	return chosen

func next(g: Node3D, failed: Dictionary) -> Dictionary:
	survey(g)
	var job := tower_job(g,failed,CORNERS)
	if job.is_empty(): job = wall_job(g,failed,CORE)
	if job.is_empty(): job = tower_job(g,failed,OUTPOSTS)
	if job.is_empty(): job = wall_job(g,failed,LINKS+WINGS)
	if job.is_empty(): job = service_job(g,failed)
	return job
