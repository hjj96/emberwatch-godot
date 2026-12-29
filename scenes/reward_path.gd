extends RefCounted
## A single recently forged weapon can bias one BASIC slot in a later draft.
## The deck still chooses four distinct cards, and never consumes a wall,
## a stat or an advanced weapon to fill a missing ingredient.
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const START := 30
const MISSES := 2
var target := ""
var installed := 0
var component := 0
var misses := 0

func watch(rig: Dictionary) -> void:
	if rig.id==target: clear()
	var next := 0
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

func guide(forge: Node, choices: Array[Dictionary], level: int) -> void:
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

static func tower_card(id: int) -> Dictionary:
	return {"kind":RECIPES.family(id),"stat":"base","tower":id}

# The milestone grants a choice, not a free fifth item. Prefer replacing
# the least advanced tower before checking for a guided ingredient.
static func offer_final(choices: Array[Dictionary], rng: RandomNumberGenerator, component_id := 0) -> void:
	var replace := -1
	var lowest := 5
	for i in choices.size():
		if choices[i].stat!="base": continue
		var tier := RECIPES.chain(choices[i].tower).size()
		if tier==4: return
		# Preserve an ingredient that rolled naturally if another base
		# can be promoted instead.
		if tier<lowest or (tier==lowest and choices[replace].tower==component_id):
			lowest=tier
			replace=i
	if replace<0: return
	var pool := []
	for id in RECIPES.PAIRS:
		if RECIPES.chain(id).size()==4: pool.append(id)
	choices[replace]=tower_card(pool[rng.randi_range(0,pool.size()-1)])
