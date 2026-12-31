extends SceneTree
## Exercise starter ownership, diminishing returns, and the real axe contact frame.
const SITE := Vector2(-4,4)
const SECOND := Vector2(0,6)
const VALUES := {"damage":50,"rate":100,"range":50}
const LIMITS := {"damage":200,"rate":200,"range":200}
var errors := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, why: String) -> bool:
	checks += 1
	if not ok:
		errors += 1
		push_error("Progression / " + why)
	return ok

func _boosts(g: Node3D) -> void:
	var forge: Node = g.battle_forge
	var stock: Array = g.experience.boosts
	forge.grant_card(1,3)
	var key: String = forge.place_card(1,SITE)
	var other: String = forge.place_card(1,SECOND)
	if not _check(key!="" and other!="","two sites"): return
	var rig: Dictionary = g.build.records[key]
	var neighbor: Dictionary = g.build.records[other]
	g.position_xz = SITE.lerp(SECOND,.5) # Both within service range.
	var upgrades: Node = g.build.upgrades
	# Fill each axis independently, then prove the mixed cap in both orders.
	for stat in VALUES:
		rig.erase("boosts")
		neighbor.erase("boosts")
		var limit: int = LIMITS[stat]
		var total := 0
		var previous: int = VALUES[stat]
		for index in 40:
			if total == limit: break
			var card := {"stat":stat,"percent":VALUES[stat]}
			forge.grant_boost(card)
			if not _check(forge.apply_boost(key,card) and stock.is_empty(),"apply "+stat): return
			var gain: int = rig.boosts[stat]-total
			_check(gain > 0 and gain%5==0 and gain <= previous and rig.boosts[stat] <= limit,"monotone "+stat)
			if index == 0: _check(gain==VALUES[stat],"full first "+stat)
			if index == 1: _check(gain<previous,"diminishing "+stat)
			previous = gain
			total = rig.boosts[stat]
		_check(total==limit and is_equal_approx(upgrades.run_multiplier(rig,stat),1.0+limit*.01),"reach cap "+stat)
		var extra := {"stat":stat,"percent":VALUES[stat]}
		forge.grant_boost(extra)
		_check(not forge.apply_boost(key,extra) and stock.size()==1 and is_same(extra,stock.front()) and
			rig.boosts[stat]==limit,"keep card at cap "+stat)
		_check(forge.apply_boost(other,extra) and stock.is_empty() and neighbor.boosts[stat]==VALUES[stat],"redirect "+stat)
	for first in ["damage","rate"]:
		rig.boosts={"range":200}
		var second: String="rate" if first=="damage" else "damage"
		for stat in [first,second]:
			var card:={"stat":stat,"percent":VALUES[stat]}
			forge.grant_boost(card)
			_check(forge.apply_boost(key,card),"mixed card "+stat)
		_check(rig.boosts=={"damage":50,"rate":100,"range":200},"x3 in either order")
		_check(is_equal_approx(upgrades.run_multiplier(rig,"damage")*upgrades.run_multiplier(rig,"rate"),3.0),"combined cap")
		for stat in ["damage","rate","range"]:
			var spare:={"stat":stat,"percent":VALUES[stat]}
			forge.grant_boost(spare)
			_check(not forge.compatible(rig,spare) and not forge.apply_boost(key,spare) and
				g.message==forge.LANG.t("Достигнут лимит улучшений") and is_same(stock.back(),spare),"cap hint and preserved card "+stat)
	var size_card:={"stat":"size","percent":100}
	forge.grant_boost(size_card)
	_check(forge.apply_boost(key,size_card),"size independent of range and DPS")
	var before: Dictionary=rig.boosts.duplicate()
	_check(preload("res://tests/tower_fixture.gd").upgrade(forge,key) and rig.forge_id==16 and rig.boosts==before,"keep capped boosts through level")
	# A +5 step must never overshoot even for asymmetric pairs.
	for damage in range(0,201,5):
		for rate in range(0,201,5):
			var pair:={"damage":damage,"rate":rate}
			if (100+damage)*(100+rate)>30000: continue
			for stat in ["damage","rate"]:
				var paired_bonus: int=rate if stat=="damage" else damage
				var gain: int=upgrades.boost_gain(pair,{"stat":stat,"percent":VALUES[stat]})
				var result: int=(100+pair[stat]+gain)*(100+paired_bonus)
				_check(gain%5==0 and gain<=VALUES[stat] and result<=30000 and
					(gain>0 or result+5*(100+paired_bonus)>30000),"legal step "+stat+str(pair))

func _axe(fort: Node3D, g: Node3D) -> void:
	g.siege.phase = "wave"
	g.siege.spawn_index = g.siege.opening.queue.size()
	g.position_xz = Vector2(0,8)
	g.yaw = 0.0
	# Unused tower cards never affect the hero's attack.
	g.battle_forge.grant_boost({"stat":"damage","percent":50})
	g.battle_forge.grant_boost({"stat":"rate","percent":100})
	var foe: Dictionary = fort._rune_fixture(g,g.position_xz+Vector2.UP*1.72,"runner")
	foe.hp = 470
	var start: float = g.now
	if not _check(g.attack(""),"accept swing"): return
	_check(absf(g.contact_at-start-.085/.70)<.0001 and absf(g.attack_at-start-.38/.70)<.0001 and
		absf(g.hero_motion.strike_end-g.attack_at)<.0001,"base axe timing and animation")
	for tick in 66:
		g.tick(1.0/120.0,Vector2.ZERO)
		_check(foe.hp==(470 if tick<14 else 426),"single 44-damage axe hit on frame fifteen")

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for i in 3:
		fort._open_live()
		var g: Node3D = fort.session
		g.set_physics_process(false)
		g._set_play_focus(true)
		var f: Node = g.battle_forge
		var id: int = f.starter_id
		g.position_xz = SITE + Vector2.DOWN*2
		_check(f.hand.size()==1 and id in [1,2,3] and f.card_count(id)==1,"one starting card per run")
		_check(g.experience.boosts.is_empty(),"clean restart")
		g.arcade_horde.sections = 0
		if i==0:
			_boosts(g)
		elif i==1:
			_axe(fort,g)
		else:
			_check(f.place_card(id,SITE)!="" and f.card_count(id)==0 and g.arcade_horde.sections==0,"free deployment")
		fort._leave_live()
		await process_frame
	print("PROGRESSION checks=",checks," errors=",errors)
	quit(1 if errors else 0)
