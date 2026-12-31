extends Node
## One shared progression track for the current run. It survives wave changes.
const XP_PER_KILL := 220 # Base reward for an ordinary orc (threat 2).
const XP_BY_THREAT := [176, XP_PER_KILL, 286, 373, 506, 790]
const LEVELS = preload("res://scenes/tower_levels.gd")
const CARD_COUNT := 4
const MIN_TOWERS := 1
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
var opening_kills := 0
var choices: Array[Dictionary] = []
var picked: Array[int] = []
var boosts: Array[Dictionary] = []
var overlay: Control
var orbs := preload("res://scenes/experience_orbs.gd").new()
var _level_offer := 0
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

# Two cleared groups unlock the first choice. Repay the 1,448 XP advance
# over eight levels. The original total and slope resume at level 10.
static func level_cost(current: int) -> int:
	if current==1: return 352
	if current<=9: return 1800 + 235*(current-1) + 181
	# After level 50 the slope eases to 165. Level 80 costs 835,785 total,
	# unlocking the last boost band. 81+ belongs to endless play.
	if current>=80: return 42000 + 235*(current-80)
	return 1800 + 235*(current-1) - 70*maxi(0,current-50)

func required() -> int:
	return level_cost(level)

static func reward_for(threat: int) -> int:
	return XP_BY_THREAT[clampi(threat, 1, XP_BY_THREAT.size()) - 1]

# Keep the original full-clear XP of each wave as its population changes.
# Reserve one level for the first two cleared groups. Which road the player
# defends must not delay the first draft. Named bosses keep full value.
const WAVE_XP := [
	6864, 9921, 13547, 16448, 19442, 21947, 24715, 26232,
	29571, 32364, 34648, 36893, 39551, 42082, 43839, 45818,
	47994, 49468, 52215, 54042, 56414, 58396, 57536, 56966,
]

static func budget_wave(queue: Array, wave: int) -> void:
	var remaining: int=WAVE_XP[mini(wave,WAVE_XP.size())-1]
	if wave==1: remaining-=level_cost(1)
	var weight:=0
	for row: Dictionary in queue:
		var value:=reward_for(row.threat)
		if row.threat==6:
			row.reward=value
			remaining-=value
		else:
			weight+=value
	var carry:=0
	for row: Dictionary in queue:
		if row.has("reward"): continue
		carry+=reward_for(row.threat)*remaining
		row.reward=carry/weight
		carry%=weight

func launch(origin: Vector3, threat: int, reward := 0) -> void:
	if reward<=0:
		reward=reward_for(threat)
	elif opening_kills<2:
		reward+=level_cost(1)/2
		opening_kills+=1
	orbs.launch(origin,reward)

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

static func tower_card(id: int) -> Dictionary:
	return {"kind":LEVELS.family(id),"stat":"base","tower":id}

static func boost_range(stat: String, earned_level: int) -> Vector2i:
	return BOOST_RANGES[stat][MILESTONES.bsearch(earned_level,false)]

static func pack_size(earned_level: int) -> int:
	return PACK_SIZES[mini(MILESTONES.bsearch(earned_level,false), PACK_SIZES.size()-1)]

static func valid_boost(card: Dictionary) -> bool:
	if not card.get("stat") is String: return false
	if card.stat == "level": return card.size()==1
	if card.size()!=2 or not card.get("percent") is int: return false
	if card.stat == "size": return card.percent in SHOT_SIZES
	if not BOOST_RANGES.has(card.stat) or card.percent % 5 != 0: return false
	var limits: Array = BOOST_RANGES[card.stat]
	return card.percent >= limits.front().x and card.percent <= limits.back().y

func _deal() -> void:
	# Use the earned level even when several drafts are queued. Each pair
	# (2–3, 4–5, ...) offers exactly one upgrade, in a random half of the pair.
	var earned_level := level - pending + 1
	if earned_level % 2 == 0:
		_level_offer = earned_level + _rng.randi_range(0,1)
	if earned_level == _level_offer:
		choices.append({"stat":"level"})
	if (earned_level-2)%5 == 0 or _rng.randf() < .12:
		choices.append({"stat":"walls","count":pack_size(earned_level)})
	var stats := BOOST_RANGES.keys()
	stats.append("size")
	var optional := _rng.randi_range(choices.size(), CARD_COUNT-MIN_TOWERS)
	while choices.size() < optional:
		var stat: String = stats.pop_at(_rng.randi_range(0, stats.size()-1))
		if stat == "size":
			var tier := mini(MILESTONES.bsearch(earned_level,false), SHOT_SIZES.size()-1)
			choices.append({"stat":stat,"percent":SHOT_SIZES[tier]})
		else:
			var bounds := boost_range(stat, earned_level)
			var percent := 5 * _rng.randi_range(bounds.x / 5, bounds.y / 5)
			choices.append({"stat":stat, "percent":percent})
	var towers := LEVELS.BASES.duplicate()
	while choices.size() < CARD_COUNT:
		choices.append(tower_card(towers.pop_at(_rng.randi_range(0,towers.size()-1))))
	# Keep the combat RNG untouched and every hotkey equally likely.
	for i in range(choices.size()-1,0,-1):
		var j := _rng.randi_range(0,i)
		var card := choices[i]
		choices[i] = choices[j]
		choices[j] = card

func choose(index: int) -> bool:
	if pending == 0 or index < 0 or index >= choices.size() or index in picked: return false
	var card := choices[index]
	if card.stat == "base":
		if not _forge or card.get("tower",0) not in LEVELS.BASES: return false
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
		choices.clear()
		picked.clear()
		pending -= 1
		if pending > 0: _deal()
	if overlay: overlay.after_choice(card)
	return true
