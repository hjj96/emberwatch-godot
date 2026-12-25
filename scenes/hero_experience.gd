extends Node
## One shared progression track for the current run. It survives wave changes.
const XP_PER_KILL := 169 # Base reward for an ordinary orc (threat 2).
const XP_BY_THREAT := [135, XP_PER_KILL, 220, 287, 389, 608]
const BASE_KINDS := ["turret", "catapult", "cannon"]
const RECIPES = preload("res://scenes/fusion_recipes.gd")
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
var overlay: Control
var _forge: Node
var _game: Node3D
var _rng := RandomNumberGenerator.new()

func setup(game: Node3D, ui: bool) -> void:
	_forge = game.battle_forge
	_game = game
	_rng.randomize() # Do not consume the seeded wave or combat RNG.
	if ui:
		overlay = preload("res://scenes/experience_hud.gd").new()
		game.canvas.add_child(overlay)
		overlay.setup(game, self)

func required() -> int:
	return 1800 + 10 * (level - 1)

static func reward_for(threat: int) -> int:
	return XP_BY_THREAT[clampi(threat, 1, XP_BY_THREAT.size()) - 1]

func award_kill(threat := 2) -> void:
	var gain := reward_for(threat)
	xp += gain
	var cost := required()
	while xp >= cost:
		xp -= cost
		level += 1
		# A last kill can finish the wave before the next queued draft opens.
		_earned_waves.append(_game.siege.wave if _game else 1)
		if _game: _game.events.append({"kind":"levelUp","level":level})
		if pending == 1: _deal()
		cost = required()
	if overlay: overlay.gain(gain)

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

func _deal() -> void:
	# Draw one tower and two distinct tower upgrades before rolling their values.
	var kinds := BASE_KINDS.duplicate()
	var stats := BOOST_RANGES.keys()
	var base_slot := _rng.randi_range(0, 2)
	for slot in 3:
		var kind := _take(kinds)
		if slot != base_slot:
			choices.append({"stat":_take(stats)})
			continue
		# The first draft offers one of the three ordinary weapons.
		var tower := BASE_KINDS.find(kind) + 1
		if level > 2 and _rng.randf() < .5:
			var variants := RECIPES.BASES.filter(func(id): return id > 3 and RECIPES.family(id) == kind)
			tower = variants[_rng.randi_range(0, variants.size()-1)]
		choices.append({"kind":kind, "stat":"base", "tower":tower})
	for card in choices:
		if card.stat == "base": continue
		var limits := boost_range(card.stat, _earned_waves.front())
		card.percent = _rng.randi_range(limits.x, limits.y)

func choose(index: int) -> bool:
	if pending == 0 or index < 0 or index >= choices.size(): return false
	var card := choices[index]
	if card.stat == "base":
		if not _forge: return false
		_forge.grant_card(card.tower)
	else:
		if not valid_boost(card): return false
		if _game and _game.experience == self: _forge.grant_boost(card.duplicate())
		else: boosts.append(card.duplicate())
	choices.clear()
	_earned_waves.pop_front()
	if _game: _game.events.append({"kind":"rewardChosen","stat":card.stat})
	if pending > 0: _deal()
	if overlay: overlay.after_choice(card)
	return true
