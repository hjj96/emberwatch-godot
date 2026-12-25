extends Node
## One shared progression track for the current run. It survives wave changes.
const XP_PER_KILL := 100
const BASE_KINDS := ["turret", "catapult", "cannon"]
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const BONUS_PERCENT := {"damage":12, "rate":8, "range":5}

var level := 1
var xp := 0
var pending := 0
var choices: Array[Dictionary] = []
var bonuses := {}
var overlay: Control
var _forge: Node
var _rng := RandomNumberGenerator.new()

func setup(game: Node3D, ui: bool) -> void:
	_forge = game.battle_forge
	_rng.randomize() # Do not consume the seeded wave or combat RNG.
	if ui:
		overlay = preload("res://scenes/experience_hud.gd").new()
		game.canvas.add_child(overlay)
		overlay.setup(game, self)

func required() -> int:
	# Three drafts in the 58-enemy opening, on kills 18, 37 and 55.
	return 1800 + 10 * (level - 1)

func award_kill() -> void:
	xp += XP_PER_KILL
	var cost := required()
	if xp >= cost: # One kill is always worth less than the cheapest level.
		xp -= cost
		level += 1
		pending += 1
		if pending == 1: _deal()
	if overlay: overlay.gain()

func multiplier(kind: String, stat: String) -> float:
	return float(bonuses.get(kind, {}).get(stat, 1.0))

func _take(pool: Array) -> String:
	return pool.pop_at(_rng.randi_range(0, pool.size() - 1))

func _deal() -> void:
	# One usable base, two distinct stats and a different family on every card.
	var kinds := BASE_KINDS.duplicate()
	var stats := BONUS_PERCENT.keys()
	var base_slot := _rng.randi_range(0, 2)
	for slot in 3:
		var kind := _take(kinds)
		var stat := "base" if slot == base_slot else _take(stats)
		var card := {"kind":kind, "stat":stat}
		if stat == "base":
			# The first draft teaches the 3–5 shortcuts. Later drafts offer
			# elemental towers in the same family as the drawn base.
			card.tower = BASE_KINDS.find(kind) + 1
			if level > 2 and _rng.randf() < .5:
				var variants := RECIPES.BASES.filter(func(id): return id > 3 and RECIPES.family(id) == kind)
				card.tower = variants[_rng.randi_range(0, variants.size()-1)]
		choices.append(card)

func choose(index: int) -> bool:
	if pending == 0 or index < 0 or index >= choices.size(): return false
	var card := choices[index]
	var kind: String = card.kind
	var stat: String = card.stat
	if stat == "base":
		_forge.grant_card(card.get("tower", _forge.CHASSIS[kind]))
	else:
		if not bonuses.has(kind): bonuses[kind] = {}
		# Add percentage points to the original stat, never compound a bonus.
		var percent := roundi(multiplier(kind, stat) * 100.0)
		bonuses[kind][stat] = (percent + int(BONUS_PERCENT[stat])) / 100.0
	choices.clear()
	pending -= 1
	if pending > 0: _deal()
	if overlay: overlay.after_choice(card)
	return true
