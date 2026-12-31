extends RefCounted
## Snapshots for the draft and the field use the exact same recipes, caps
## and clearance check as BattleForge. Only a click on the field spends stock.
const LANG = preload("res://scenes/language.gd")
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const BALANCE = preload("res://scenes/forge_balance.gd")
const SIGNALS = preload("res://scenes/field_signals.gd")

static func support(forge: Node, id: int) -> bool:
	return id in forge.COMBAT.ICE_TOWERS or id in forge.COMBAT.FIRE_TOWERS

static func role(forge: Node, id: int) -> String:
	if id in BALANCE.FIRE: return LANG.t("Без урона · Уязвимость +%d%%")%BALANCE.FIRE[id]
	if id in BALANCE.ICE: return LANG.t("Без урона · Замедление %d%%")%BALANCE.ICE[id]
	return forge.combat.rules.catalog[id].role

# A fusion keeps the branch and cards, but starts a fresh attack cycle.
# Show a hit or burst, not a guessed DPS for chains, traps or shockwaves.
static func stats(forge: Node, rig: Dictionary, id: int) -> String:
	var combat: Node=forge.combat
	var profile:={"forge_id":id,"branch":rig.get("branch",""),"boosts":rig.get("boosts",{})}
	var interval:=LANG.decimal(str(snappedf(combat._cooldown(profile,id),.01)))
	var reach:=LANG.decimal(str(snappedf(combat.reach(profile,id),.01)))
	var cycle:=interval+LANG.t(" с")+" · "+reach+LANG.t(" м")
	if support(forge,id): return cycle
	var raw: int=forge.COMBAT.shot_power(id,profile.branch)
	var damage:=str(roundi(raw*forge.game.build.upgrades.damage_multiplier(profile)))
	if id in combat.MOTION.BURSTS: damage="%d × %s"%[combat.MOTION.BURSTS[id],damage]
	return LANG.t("Урон")+" "+damage+" · "+cycle

static func _candidate(forge: Node, rig: Dictionary, card: Dictionary) -> Dictionary:
	if rig.get("hp",0)<=0 or not forge.CHASSIS.has(rig.type): return {}
	var id: int=rig.get("forge_id",forge.CHASSIS[rig.type])
	var site:=Vector2(rig.x,rig.z)
	var distance: float=site.distance_to(forge.game.position_xz)
	var out:= {"source":rig.id,"installed":id,"result":0,"gain":0,"warning":false,
		"site":site,"blocked":false,"far":distance>forge.game.build.SERVICE_RANGE,
		"score":distance if rig.id!=forge.game.build.focused_id else -1000.0}
	if card.stat=="base":
		var result: int=forge._fusion_result(rig,card.tower)
		if not result: return {}
		out.result=result
		out.blocked=not forge.swing_clear(rig,result)
	else:
		var current:=int(rig.get("boosts",{}).get(card.stat,0))
		out.gain=forge.UPGRADES.boost_gain(rig.get("boosts",{}),card)
		out.total=current+out.gain
		out.blocked=out.gain==0
	return out

static func describe(forge: Node, card: Dictionary, locked := {}) -> Dictionary:
	if card.stat=="walls" or not forge or not forge.game: return {}
	var best: Dictionary={}
	var chosen: Dictionary={}
	var available:=0
	var rows: Array=forge.game.build.records.values() if locked.is_empty() else [locked]
	for rig: Dictionary in rows:
		var option:=_candidate(forge,rig,card)
		if option.is_empty(): continue
		if not option.blocked: available+=1
		if not best.is_empty():
			if best.blocked!=option.blocked:
				if option.blocked: continue
			elif best.score<=option.score: continue
		best=option
		chosen=rig
	if best.is_empty(): return {}
	var names: Dictionary=forge.combat.rules.catalog
	var source: String=names[best.installed].name
	var site:=SIGNALS.road(SIGNALS.side(best.site))
	var more: String=LANG.t("Ещё целей · %d")%(available-1) if available>1 else ""
	var notes: Array[String]=[site]
	if best.far: notes.append(LANG.t("Нужно подойти"))
	if more!="": notes.append(more)
	if card.stat=="base":
		var next: Dictionary=names[best.result]
		best.usage="%s → %s"%[source,next.name]
		var tier:=LANG.t("УР. %d")%RECIPES.chain(best.result).size()
		# The journal thumbnail on the field has its own tier badge.
		# The draft still needs the *result* tier below the ingredient.
		best.field_effect=role(forge,best.result)
		if support(forge,best.result):
			best.warning=not support(forge,best.installed)
			var minimum:=BALANCE.support_minimum(best.result,chosen.get("boosts",{}))
			if best.result in BALANCE.FIRE:
				notes.append(LANG.t("Раз в секунду от +%d к прямому удару")%minimum)
			else:
				var bonus: int=BALANCE.SHATTER[best.result]
				notes.append(LANG.t("Раскол +%d%%, минимум +%d")%[bonus,minimum])
		if best.blocked:
			best.effect=LANG.t("Нет места для поворота")
			best.field_effect=best.effect
			best.warning=true
		else:
			best.effect=tier+" · "+best.field_effect
			best.stats=stats(forge,chosen,best.result)
			notes.append(best.stats)
		notes.append(next.role if next.effect.length()>56 else next.effect)
	else:
		best.usage=source
		best.effect=LANG.t("Прирост +%d%% · Итог +%d%%")%[best.gain,best.total]
		if support(forge,best.installed) and card.stat=="damage":
			best.usage+=" · "+LANG.t("Длительность")
		if support(forge,best.installed) and card.stat in ["damage","rate"] and best.gain>0:
			var bonuses: Dictionary=chosen.get("boosts",{}).duplicate()
			var old:=BALANCE.support_minimum(best.installed,bonuses)
			bonuses[card.stat]=best.total
			var new_floor:=BALANCE.support_minimum(best.installed,bonuses)
			if new_floor>old:
				notes.append(LANG.t("Минимум к удару союзника +%d → +%d")%[old,new_floor])
		if card.stat=="size" and best.installed==6:
			best.usage+=" · "+LANG.t("Дальность цепи не меняется")
			best.warning=true
		if best.blocked:
			best.effect=LANG.t(forge.UPGRADES.LIMIT_HINT)
			best.warning=true
	best.note="  ·  ".join(notes)
	best.more=maxi(0,available-1)
	return best

# Recommend one attainable IV path, favouring the fewest missing steps and
# then a component already in the hand. Do not count ready-made cards as fusions.
static func closest_iv(forge: Node, offers: Array = []) -> String:
	if not forge or not forge.game: return ""
	var available: Dictionary={}
	for card: Dictionary in offers:
		if card.stat=="base": available[card.tower]=true
	var built: Dictionary={}
	for row: Dictionary in forge.game.build.records.values():
		if row.get("hp",0)<=0 or not row.has("forge_id"): continue
		if not built.has(row.forge_id): built[row.forge_id]=[]
		built[row.forge_id].append(row)
	var catalog: Dictionary=forge.combat.rules.catalog
	var best:=INF
	var route:=""
	for result: int in RECIPES.PAIRS:
		if built.has(result) or RECIPES.chain(result).size()!=4: continue
		for chain: Array in RECIPES.routes(result):
			for i in range(2,-1,-1):
				if not built.has(chain[i]): continue
				var next: int=chain[i+1]
				var need: int=RECIPES.ingredient(chain[i],next)
				var score:=float(3-i)
				if forge.card_count(need)==0: score+=.25 if available.has(need) else .5
				if score>=best: continue
				var viable:=false
				for row: Dictionary in built[chain[i]]:
					if forge._fusion_result(row,need)==next and forge.swing_clear(row,next):
						viable=true
						break
				if not viable: continue
				best=score
				var parts: Array[String]=[catalog[chain[i]].name]
				for step in range(i+1,4): parts.append(catalog[RECIPES.ingredient(chain[step-1],chain[step])].name)
				route=" + ".join(parts)+" → "+catalog[result].name+" IV"
	return route
