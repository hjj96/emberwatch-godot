extends RefCounted
## Snapshots for the draft and the field use the exact same levels, caps
## and clearance check as BattleForge. Only a click on the field spends stock.
const LANG = preload("res://scenes/language.gd")
const LEVELS = preload("res://scenes/tower_levels.gd")
const MAX_HINT := "Башня уже достигла V уровня"
const BALANCE = preload("res://scenes/forge_balance.gd")
const SIGNALS = preload("res://scenes/field_signals.gd")

static func support(forge: Node, id: int) -> bool:
	return id in forge.COMBAT.ICE_TOWERS or id in forge.COMBAT.FIRE_TOWERS

static func role(forge: Node, id: int) -> String:
	if id in BALANCE.FIRE: return LANG.t("Без урона · Уязвимость +%d%%")%BALANCE.FIRE[id]
	if id in BALANCE.ICE: return LANG.t("Без урона · Замедление %d%%")%BALANCE.ICE[id]
	return forge.combat.rules.catalog[id].role

# A level upgrade keeps the branch and installed stat cards.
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
	var count: int=forge.COMBAT.projectile_count(id)
	if count>1: damage="%d × %s"%[count,damage]
	return LANG.t("Урон")+" "+damage+" · "+cycle

static func _candidate(forge: Node, rig: Dictionary, card: Dictionary) -> Dictionary:
	if rig.get("hp",0)<=0 or not forge.CHASSIS.has(rig.type): return {}
	var id: int=rig.get("forge_id",forge.CHASSIS[rig.type])
	var site:=Vector2(rig.x,rig.z)
	var distance: float=site.distance_to(forge.game.position_xz)
	var out:= {"source":rig.id,"installed":id,"result":0,"gain":0,"warning":false,
		"site":site,"blocked":false,"far":distance>forge.game.build.SERVICE_RANGE,
		"score":distance if rig.id!=forge.game.build.focused_id else -1000.0}
	if card.stat=="level":
		out.result=LEVELS.next(id)
		out.blocked=out.result==0 or not forge.swing_clear(rig,out.result)
	else:
		var current:=int(rig.get("boosts",{}).get(card.stat,0))
		out.gain=forge.UPGRADES.boost_gain(rig.get("boosts",{}),card)
		out.total=current+out.gain
		out.blocked=out.gain==0
	return out

static func describe(forge: Node, card: Dictionary, locked := {}) -> Dictionary:
	if card.stat in ["walls","base"] or not forge or not forge.game: return {}
	var best: Dictionary={}
	var chosen: Dictionary={}
	var available:=0
	var rows: Array=forge.game.build.records.values() if locked.is_empty() else [locked]
	for rig: Dictionary in rows:
		var option:=_candidate(forge,rig,card)
		if option.is_empty(): continue
		if locked.is_empty() and card.stat=="level" and not option.result: continue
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
	if card.stat=="level":
		if not best.result:
			best.usage=source
			best.effect=LANG.t(MAX_HINT)
			best.warning=true
			best.note=site
			best.more=0
			return best
		var next: Dictionary=names[best.result]
		best.usage="%s → %s"%[source,next.name]
		var tier:=LANG.t("УР. %d")%LEVELS.level(best.result)
		var detail: String=next.role if next.effect.length()>56 else next.effect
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
			# The draft splits attack and status between card and footer.
			# On the field, keep both visible above the numbers.
			if best.result in BALANCE.METEOR_FIRE:
				detail=LANG.t("Уязвимость")+" +%d%%"%BALANCE.METEOR_FIRE[best.result]
				best.field_effect+=" · "+detail
			elif best.result in BALANCE.MIXED_ICE:
				detail=LANG.t("Замедление")+" %d%%"%BALANCE.MIXED_ICE[best.result]
				best.field_effect+=" · "+detail
			elif support(forge,best.result):
				best.field_effect=next.role+" · "+best.field_effect
		notes.append(detail)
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
