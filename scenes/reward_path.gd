extends RefCounted
## The journal pins one route for this play session. Per-run progress comes
## from the actual towers and inventory, including repeated ingredients.
## The deck still chooses four distinct cards, and never consumes a wall,
## a stat or an advanced weapon to fill a missing ingredient.
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const START := 30
const MISSES := 2
const LANG = preload("res://scenes/language.gd")
static var pinned: Array = []
var _last_need := 0
var _misses := 0
var target := ""
var installed := 0
var component := 0
var misses := 0

func goal() -> int:
	return 0 if pinned.is_empty() else pinned.back()

func on_route(tower: int) -> bool:
	return tower in pinned

static func progress(forge: Node, route: Array) -> Dictionary:
	var state := {"step":0, "need":0}
	if not forge or route.is_empty(): return state
	var source: Dictionary = {}
	for rig: Dictionary in forge.game.build.records.values():
		if rig.get("hp",0)<=0: continue
		var tier := route.find(rig.get("forge_id",0)) + 1
		if tier > state.step:
			state.step = tier
			source = rig
	# A ready-made II or III can skip the early fusions entirely.
	var start: int = state.step
	var spent := {}
	for i in range(route.size()-1,start-1,-1):
		if forge.card_count(route[i])>0:
			start = i+1
			spent[route[i]] = 1
			break
	for i in range(start,route.size()):
		var card: int = route[0] if i==0 else RECIPES.ingredient(route[i-1],route[i])
		if i==state.step and i>0 and _has_donor(forge,source,card): continue
		spent[card] = spent.get(card,0)+1
		if spent[card] > forge.card_count(card):
			state.need = card
			break
	return state

static func _has_donor(forge: Node, source: Dictionary, card: int) -> bool:
	for donor: Dictionary in forge.game.build.records.values():
		if donor.get("forge_id",0)==card and forge.can_merge_rigs(source,donor):
			return true
	return false

func needed(forge: Node) -> int:
	return progress(forge,pinned).need

func summary(forge: Node) -> String:
	if pinned.is_empty(): return ""
	var state := progress(forge,pinned)
	var catalog: Dictionary = forge.combat.rules.catalog
	var title := LANG.t("Цель · %s · %d/4") % [catalog[goal()].name,state.step]
	if state.step==4: return title+" · "+LANG.t("Собрано")
	if state.need==0: return title+" · "+LANG.t("Все компоненты есть")
	return title+" · "+LANG.t("Нужна карта · %s") % catalog[state.need].name

func watch(rig: Dictionary) -> void:
	if rig.id==target: clear()
	var next: int = RECIPES.EXTRA[rig.forge_id][0] if RECIPES.EXTRA.has(rig.forge_id) else 0
	for pair: Array in RECIPES.PAIRS.values():
		if pair[0]!=rig.forge_id: continue
		if next: return # Preserve the player's choice at a fork.
		next=pair[1]
	if next:
		target=rig.id
		installed=rig.forge_id
		component=next
		misses=0

func clear() -> void:
	target=""
	installed=0
	component=0
	misses=0

func guide(forge: Node, choices: Array[Dictionary], level: int, rng: RandomNumberGenerator = null) -> void:
	if not pinned.is_empty():
		var card := needed(forge)
		if card!=_last_need:
			_last_need=card
			_misses=0
		if card:
			_guide_pin(choices,card,rng)
			return
	if target.is_empty() or level<START: return
	var rig: Dictionary=forge.game.build.records.get(target,{})
	if rig.get("hp",0)<=0 or rig.get("forge_id",0)!=installed or forge.card_count(component)>0:
		clear()
		return
	var slot := -1
	for i in choices.size():
		var id: int=choices[i].get("tower",0)
		if id==component:
			clear()
			return
		if slot<0 and id in RECIPES.BASES: slot=i
	if misses<MISSES or slot<0:
		misses+=1
		return
	choices[slot]=tower_card(component)
	clear()

# First draft is natural. After misses, the extra chance is 1/3, 2/3,
# then guaranteed on the next draft with a basic tower slot.
func _guide_pin(choices: Array[Dictionary], card: int, rng: RandomNumberGenerator) -> void:
	var slot := -1
	for i in choices.size():
		var id: int=choices[i].get("tower",0)
		if id==card:
			_misses=0
			return
		if slot<0 and id in RECIPES.BASES: slot=i
	if slot>=0 and (_misses>=3 or (_misses>0 and rng and rng.randi_range(1,3)<=_misses)):
		choices[slot]=tower_card(card)
		_misses=0
	else:
		_misses+=1

static func tower_card(id: int) -> Dictionary:
	return {"kind":RECIPES.family(id),"stat":"base","tower":id}
