extends Node
## One shared progression track for the current run. It survives wave changes.
const XP_PER_KILL := 100
const BASE_KINDS := ["turret", "catapult", "cannon"]
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const HERO_CAPS := {"hero_damage":200, "hero_rate":100}
# Inclusive percentage intervals on waves 1, 5 and 9.
const BOOST_RANGES := {
	"damage":[Vector2(10,20), Vector2(25,35), Vector2(40,50)],
	"rate":[Vector2(20,40), Vector2(50,70), Vector2(80,100)],
	"range":[Vector2(50,80), Vector2(100,150), Vector2(160,200)],
}

var level := 1
var xp := 0
var _earned_waves: Array[int] = []
var pending: int:
	get: return _earned_waves.size()
var choices: Array[Dictionary] = []
var boosts: Array[Dictionary] = []
var hero_bonuses := {"hero_damage":0, "hero_rate":0}
var overlay: Control
var _forge: Node
var _siege: Node
var _rng := RandomNumberGenerator.new()

func setup(game: Node3D, ui: bool) -> void:
	_forge = game.battle_forge
	_siege = game.siege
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
		# A last kill can finish the wave before the next queued draft opens.
		_earned_waves.append(_siege.wave if _siege else 1)
		if pending == 1: _deal()
	if overlay: overlay.gain()

static func boost_range(stat: String, wave: int) -> Vector2i:
	var limits: Array = BOOST_RANGES[stat]
	var step := 0 if wave < 5 else 1
	var weight := clampf((wave - 1 - step*4) / 4.0, 0.0, 1.0)
	var low: Vector2 = limits[step]
	return Vector2i(low.lerp(limits[step+1], weight).round())

static func valid_boost(card: Dictionary) -> bool:
	if card.size()!=2 or not card.get("stat") is String or not card.get("percent") is int: return false
	if not BOOST_RANGES.has(card.stat): return false
	var limits: Array = BOOST_RANGES[card.stat]
	return card.percent >= limits[0].x and card.percent <= limits[2].y

func _take(pool: Array) -> String:
	return pool.pop_at(_rng.randi_range(0, pool.size() - 1))

func hero_multiplier(stat: String) -> float:
	return 1.0 + int(hero_bonuses.get("hero_"+stat,0))*.01

func _offer_hero(slot: int) -> void:
	# Count already resolved choices, including when several levels are queued.
	var draft := level - pending
	if draft % 2 != 0: return
	var stat := "hero_damage" if draft % 4 == 2 else "hero_rate"
	if hero_bonuses[stat] == HERO_CAPS[stat]:
		stat = "hero_rate" if stat == "hero_damage" else "hero_damage"
	var remaining: int = HERO_CAPS[stat] - hero_bonuses[stat]
	if remaining <= 0: return
	var power := 4 + clampi(_earned_waves.front(),1,9)
	var percent := power * (2 if stat == "hero_damage" else 1)
	choices[slot] = {"stat":stat, "percent":mini(percent,remaining)}

func _deal() -> void:
	# Roll the normal three cards first so hero offers don't shift the seeded tower draw.
	var kinds := BASE_KINDS.duplicate()
	var stats := BOOST_RANGES.keys()
	var base_slot := _rng.randi_range(0, 2)
	for slot in 3:
		var kind := _take(kinds)
		if slot != base_slot:
			choices.append({"stat":_take(stats)})
			continue
		# The first draft teaches the 3–5 shortcuts.
		var tower := BASE_KINDS.find(kind) + 1
		if level > 2 and _rng.randf() < .5:
			var variants := RECIPES.BASES.filter(func(id): return id > 3 and RECIPES.family(id) == kind)
			tower = variants[_rng.randi_range(0, variants.size()-1)]
		choices.append({"kind":kind, "stat":"base", "tower":tower})
	var boost_slot := -1
	for slot in choices.size():
		var card := choices[slot]
		if card.stat == "base": continue
		var limits := boost_range(card.stat, _earned_waves.front())
		card.percent = _rng.randi_range(limits.x, limits.y)
		boost_slot = slot
	_offer_hero(boost_slot)

func choose(index: int) -> bool:
	if pending == 0 or index < 0 or index >= choices.size(): return false
	var card := choices[index]
	if card.stat == "base":
		if not _forge: return false
		_forge.grant_card(card.tower)
	elif HERO_CAPS.has(card.stat):
		var remaining: int = HERO_CAPS[card.stat] - hero_bonuses[card.stat]
		if not card.get("percent") is int or card.percent <= 0 or card.percent > remaining: return false
		hero_bonuses[card.stat] += card.percent
	else:
		if not valid_boost(card): return false
		boosts.append(card.duplicate())
	choices.clear()
	_earned_waves.pop_front()
	if pending > 0: _deal()
	if overlay: overlay.after_choice(card)
	return true
