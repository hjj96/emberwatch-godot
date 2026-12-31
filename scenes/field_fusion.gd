extends RefCounted
## Either built weapon may supply the basic ingredient. The emplacement
## under the reticle keeps its position and its specialization.
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const UPGRADES = preload("res://scenes/rig_upgrades.gd")

static func live_rig(forge: Node, row: Dictionary) -> bool:
	return row.get("hp",0)>0 and row.has("forge_id") and row.type in forge.CHASSIS \
		and is_same(forge.game.build.records.get(row.id),row) and is_instance_valid(row.get("node")) \
		and not row.node.is_queued_for_deletion()

static func pair(forge: Node, keep: Dictionary, consume: Dictionary) -> int:
	if not live_rig(forge,keep) or not live_rig(forge,consume) or keep.id==consume.id:
		return 0
	var result: int = forge._fusion_result(keep,consume.forge_id)
	return result if result else forge._fusion_result(consume,keep.forge_id)

static func combined_boosts(keep: Dictionary, consume: Dictionary) -> Dictionary:
	# Keep the selected tower's investment first. Transfer earned percentage
	# points once, respecting the shared damage and rate budget.
	var total: Dictionary = keep.get("boosts",{}).duplicate()
	var extra: Dictionary = consume.get("boosts",{})
	for stat in UPGRADES.BOOST_CAP:
		if extra.get(stat,0)>0:
			total[stat] = mini(UPGRADES.boost_limit(total,stat),total.get(stat,0)+extra[stat])
	return total

static func condition(keep: Dictionary, consume: Dictionary, maximum: int) -> int:
	var fraction := minf(float(keep.hp)/keep.max_hp,float(consume.hp)/consume.max_hp)
	return maxi(1,floori(fraction*maximum+.00001))

static func option(forge: Node, keep: Dictionary, result: int, card: int, donor: Dictionary) -> Dictionary:
	var from_field := not donor.is_empty()
	var source: String = donor.id if from_field else ""
	var maximum: int = forge.game.build.SPECS[RECIPES.family(result)][0] if from_field else keep.max_hp
	return {
		"target":keep.id, "revision":keep.revision, "installed":keep.forge_id,
		"donor":source, "other_revision":donor.get("revision",0), "component":card,
		"slot":-1 if from_field else forge.cards.find(card), "result":result,
		"hp":condition(keep,donor,maximum) if from_field else keep.hp, "max_hp":maximum,
		"boosts":combined_boosts(keep,donor), "blocked":not forge.swing_clear(keep,result,source),
	}

static func options(forge: Node, keep: Dictionary) -> Array[Dictionary]:
	var choices: Array[Dictionary] = []
	for card in RECIPES.BASES:
		if forge.card_count(card)<=0: continue
		var result: int = forge._fusion_result(keep,card)
		if result: choices.append(option(forge,keep,result,card,{}))
	for donor: Dictionary in forge.game.build.records.values():
		var result := pair(forge,keep,donor)
		if result: choices.append(option(forge,keep,result,donor.forge_id,donor))
	return choices
