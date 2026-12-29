extends Node
## One shared progression track for the current run. It survives wave changes.
const XP_PER_KILL := 220 # Base reward for an ordinary orc (threat 2).
const XP_BY_THREAT := [176, XP_PER_KILL, 286, 373, 506, 790]
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const PATH = preload("res://scenes/reward_path.gd")
const CARD_COUNT := 4
const PICK_COUNT := 2
const MILESTONES := [30, 50, 80]
const PACK_SIZES := [5, 10, 20]
const SHOT_SIZES := [30, 60, 100]
# Inclusive steps at the level milestones, independent of the wave clock.
const BOOST_RANGES := {
	"damage":[Vector2i(10,20), Vector2i(20,30), Vector2i(30,40), Vector2i(40,50)],
	"rate":[Vector2i(20,40), Vector2i(40,60), Vector2i(60,80), Vector2i(80,100)],
	"range":[Vector2i(10,25), Vector2i(30,45), Vector2i(50,70), Vector2i(75,100)],
}

var level := 1
var xp := 0
var pending := 0
var choices: Array[Dictionary] = []
var picked: Array[int] = []
var boosts: Array[Dictionary] = []
var overlay: Control
var orbs := preload("res://scenes/experience_orbs.gd").new()
var path := PATH.new()
var _forge: Node
var _game: Node3D
var _rng := RandomNumberGenerator.new()

func _init() -> void:
	add_child(orbs)

func setup(game: Node3D, ui: bool) -> void:
	_forge = game.battle_forge
	_game = game
	_rng.randomize() # Do not consume the seeded wave or combat RNG.
	orbs.setup(game)
	if ui:
		overlay = preload("res://scenes/experience_hud.gd").new()
		game.canvas.add_child(overlay)
		overlay.setup(game, self)

# Two small kills unlock the first choice. Repay the 1,448 XP advance
# over eight levels. The original total and slope resume at level 10.
static func level_cost(current: int) -> int:
	if current==1: return 352
	if current<=9: return 1800 + 235*(current-1) + 181
	# After III the slope eases to 165. Level 80 costs 835,785 total,
	# leaving time for the final card. 81+ belongs to endless play.
	if current>=80: return 42000 + 235*(current-80)
	return 1800 + 235*(current-1) - 70*maxi(0,current-50)

func required() -> int:
	return level_cost(level)

static func reward_for(threat: int) -> int:
	return XP_BY_THREAT[clampi(threat, 1, XP_BY_THREAT.size()) - 1]

func launch(origin: Vector3, threat: int) -> void:
	orbs.launch(origin, reward_for(threat))

func tick(dt: float) -> void:
	var gain := orbs.advance(dt)
	if gain > 0:
		_game.camp_life.absorb()
		_credit(gain)

func award_kill(threat := 2) -> void:
	_credit(reward_for(threat))

func _credit(gain: int) -> void:
	xp += gain
	while xp >= required():
		xp -= required()
		level += 1
		pending += 1
		if _game: _game.events.append({"kind":"levelUp","level":level})
		if pending == 1: _deal()
	if overlay: overlay.gain(gain)

static func tower_tier(earned_level: int) -> int:
	# Both towers and boosts unlock on the milestone level itself.
	return 1 + MILESTONES.bsearch(earned_level, false)

static func boost_range(stat: String, earned_level: int) -> Vector2i:
	return BOOST_RANGES[stat][tower_tier(earned_level)-1]

static func pack_size(earned_level: int) -> int:
	return PACK_SIZES[mini(tower_tier(earned_level), PACK_SIZES.size())-1]

static func valid_boost(card: Dictionary) -> bool:
	if card.size()!=2 or not card.get("stat") is String or not card.get("percent") is int: return false
	if card.stat == "size": return card.percent in SHOT_SIZES
	if not BOOST_RANGES.has(card.stat) or card.percent % 5 != 0: return false
	var limits: Array = BOOST_RANGES[card.stat]
	return card.percent >= limits.front().x and card.percent <= limits.back().y

static func tower_pool(earned_level: int) -> Array:
	var tier := tower_tier(earned_level)
	var pool := RECIPES.BASES.duplicate()
	if tier > 1:
		for id in RECIPES.PAIRS:
			if RECIPES.chain(id).size() <= tier: pool.append(id)
	return pool

func _deal() -> void:
	# Consecutive level rewards retain the level at which each one was earned.
	var earned_level := level - pending + 1
	var towers := tower_pool(earned_level)
	var stats := BOOST_RANGES.keys()
	stats.append("size")
	# At least one chance to build every five levels, starting at level 2.
	# Both kinds of non-tower card share the two optional slots.
	var pack := (earned_level-2)%5 == 0 or _rng.randf() < .12
	var optional := _rng.randi_range(int(pack), 2)
	for slot in CARD_COUNT:
		if _rng.randi_range(0, CARD_COUNT-slot-1) < optional:
			optional -= 1
			if pack and _rng.randi_range(0,optional) == 0:
				choices.append({"stat":"walls","count":pack_size(earned_level)})
				pack = false
				continue
			var stat: String = stats.pop_at(_rng.randi_range(0, stats.size()-1))
			if stat == "size":
				var tier := mini(tower_tier(earned_level),SHOT_SIZES.size())
				choices.append({"stat":stat,"percent":SHOT_SIZES[tier-1]})
			else:
				var bounds := boost_range(stat, earned_level)
				var percent := 5 * _rng.randi_range(bounds.x / 5, bounds.y / 5)
				choices.append({"stat":stat, "percent":percent})
		else:
			var id: int = towers.pop_at(_rng.randi_range(0, towers.size()-1))
			choices.append(PATH.tower_card(id))
	if earned_level==80: PATH.offer_final(choices,_rng,path.component)
	if _forge: path.guide(_forge,choices,earned_level)

func choose(index: int) -> bool:
	if pending == 0 or index < 0 or index >= choices.size() or index in picked: return false
	var card := choices[index]
	if card.stat == "base":
		if not _forge or not RECIPES.is_tower(card.tower): return false
		_forge.grant_card(card.tower)
	elif card.stat == "walls":
		if not _game or card.get("count",0) != pack_size(level-pending+1): return false
		_game.arcade_horde.grant_sections(card.count)
	else:
		if not valid_boost(card): return false
		if _game and _game.experience == self: _forge.grant_boost(card.duplicate())
		else: boosts.append(card.duplicate())
	picked.append(index)
	if _game: _game.events.append({"kind":"rewardChosen","stat":card.stat})
	if picked.size() == PICK_COUNT:
		if _game and _forge and _game.experience==self: _game.arcade_horde.record.declined(_forge,choices,picked)
		choices.clear()
		picked.clear()
		pending -= 1
		if pending > 0: _deal()
	if overlay: overlay.after_choice(card)
	return true
