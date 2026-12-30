extends "res://tests/measure_frontier.gd"
## Counterfactual runs with the same roads, starter, combat, cadence, sites,
## and branch at placement. Only the draft and investment priorities differ.
## godot --headless --path . --script res://tests/measure_fusions.gd -- 27 balanced
## EMBERWATCH_BRANCH=control or none changes the branch for every placement.
## EMBERWATCH_WALLS=1 enables the same perimeter plan for any profile.
## mass: build only I. ready: also build II/III from cards. Neither fuses.
## flood: always take two basics when possible, even over a strong boost.
## focus: follow a recipe immediately and concentrate boosts on the best rig.
## balanced: cover the first ring, upgrade, then alternate infill and upgrades.
## core: like focus, but keep the four central positions only, one per road.
## pivot: as balanced until level 30, then rely on ready-made towers and boosts.
const COMBAT = preload("res://scenes/forge_combat.gd")
var placed := [0,0,0,0]
var merged := [0,0,0,0]
var next_steps := {}
var branch := "power"
var target := ""
var pursue_until := 0.0
var retry := {}

func _valid_profile() -> bool:
	branch=OS.get_environment("EMBERWATCH_BRANCH")
	if branch.is_empty(): branch="power"
	if branch not in ["power","control","none"]: return false
	for id in RECIPES.PAIRS:
		next_steps[RECIPES.PAIRS[id][0]]=true
	return mode in ["mass","flood","ready","focus","balanced","core","pivot"]

func _wall_slots() -> Array:
	return WALL_SLOTS.fortified if OS.get_environment("EMBERWATCH_WALLS")=="1" else []

func _uses_recipes() -> bool:
	if mode=="pivot": return g.experience.level<30
	return mode in ["focus","balanced","core"]

func _rigs() -> Array:
	return g.build.records.values().filter(func(row): return row.hp>0 and row.has("forge_id"))

func _support(id: int) -> bool:
	return id in COMBAT.FIRE_TOWERS or id in COMBAT.ICE_TOWERS

func _tower_score(id: int) -> float:
	if mode in ["mass","flood"] and id not in RECIPES.BASES: return -100.0
	var value := 10.0*RECIPES.chain(id).size()
	if _support(id): value*=.5
	if id in [1,3,5,14,66,67]: value+=1.0
	if _uses_recipes() and next_steps.has(id): value+=2.0
	return value

func _pick() -> bool:
	var track: Node=g.experience
	if track.picked.is_empty():
		if first_draft<0: first_draft=g.siege.assault_time()
		if track.level-track.pending+1==80: final_draft=g.siege.assault_time()
	var rigs:=_rigs()
	var best: float=-INF
	var choice:=-1
	for i in track.choices.size():
		if i in track.picked: continue
		var card: Dictionary=track.choices[i]
		var score:=-50.0
		if card.stat=="base":
			score=_tower_score(card.tower)
			if mode=="flood" and score>0: score+=40
			if _uses_recipes():
				for rig in rigs:
					var id:=RECIPES.result(rig.forge_id,card.tower)
					if id and g.battle_forge.compatible(rig,card.tower):
						score=maxf(score,40+_tower_score(id))
		elif card.stat=="walls":
			if not wall_sites.is_empty() and g.arcade_horde.sections<5: score=60
		else:
			score=card.percent*.18
			if card.stat in ["damage","rate"]: score+=3
			if mode in ["focus","core"] and rigs.size()>=2: score+=22
			elif rigs.size()>=8: score+=9
		if score>best:
			choice=i
			best=score
	return track.choose(choice)

func _build() -> bool:
	var forge: Node=g.battle_forge
	var rigs:=_rigs()
	var at: Vector2=g.position_xz
	var expand:=mode in ["balanced","pivot"] and _uses_recipes() and rigs.size()<mini(20,4+fusions*2/3)
	var best:=-INF
	var action: Dictionary={}
	var base:=0
	var rank:=-INF
	for card in forge.cards:
		if card is int:
			var score:=_tower_score(card)
			if score<0: continue
			if score>rank:
				rank=score
				base=card
			if not _uses_recipes() or expand: continue
		for row in rigs:
			var to:=Vector2(row.x,row.z)
			var distance:=at.distance_to(to)
			if distance>g.build.SERVICE_RANGE and g.now<retry.get(row.id,0.0): continue
			if not forge.compatible(row,card): continue
			var priority: float=row.fusion_depth*8-to.length()*.5-distance*.25
			if distance<=g.build.SERVICE_RANGE: priority+=6
			if card is int:
				var result:=RECIPES.result(row.forge_id,card)
				priority+=50+_tower_score(result)
			elif _support(row.forge_id):
				priority-=25
			if priority>best:
				best=priority
				action={"at":to,"row":row,"card":card}
	if not action.is_empty() and not (expand and base):
		next_site=action.at
		# Give a real approach time to succeed. A wall of our own towers
		# must not stall all further investment for the rest of the match.
		if target!=action.row.id:
			target=action.row.id
			pursue_until=g.now+4.0
		if at.distance_to(next_site)<=g.build.SERVICE_RANGE:
			target=""
			if action.card is int:
				if forge.fuse(action.row.id,action.card):
					fusions+=1
					merged[action.row.fusion_depth]+=1
					return true
			elif forge.apply_boost(action.row.id,action.card):
				spent+=1
				return true
		elif g.now>=pursue_until:
			retry[target]=g.now+6.0
			target=""
			return false
		if g.siege.enemies.is_empty() or at.distance_to(next_site)<6.0: return false
		if action.card is int and action.card==base and forge.card_count(base)==1: return false
	if base:
		for site in sites:
			if mode=="core" and site.length_squared()>16.0:
				if action.is_empty(): next_site=at
				break
			if at.distance_to(site)>11.9 or _occupied(site): continue
			var key: String=forge.place_card(base,site)
			if key.is_empty(): continue
			if branch!="none": g.arcade_horde.apply_branch(g.build.records[key],branch)
			opened+=1
			placed[RECIPES.chain(base).size()-1]+=1
			return true
	elif action.is_empty():
		# A forced high-tier choice is unusable in the base-only profile.
		# Do not march out of the fort to place a card we will never spend.
		next_site=at
	return false

func _report(opening: Dictionary, cursor_index: int) -> void:
	super._report(opening,cursor_index)
	var alive:=[0,0,0,0]
	for rig in _rigs(): alive[rig.fusion_depth]+=1
	print("TIERS ",previous_wave," placed=",placed," merged=",merged," standing=",alive," boosts=",spent," branch=",branch)
