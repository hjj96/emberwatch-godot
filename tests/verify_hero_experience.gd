extends SceneTree
## godot --headless --path . --script res://tests/verify_hero_experience.gd
## Use real dispatch, fatal hits, paused scene input and fresh sessions.
const KEYS := [KEY_1, KEY_2, KEY_3]
const MAP_ID := preload("res://scenes/main_mode.gd").MAP_ID
const BASE := {"turret":"B", "catapult":"K", "cannon":"P"}
const CARDS := {1:"turret",2:"catapult",3:"cannon",4:"turret",5:"turret",
	11:"catapult",14:"cannon",51:"turret"}
var failures := PackedStringArray()
var tag := ""

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> bool:
	if not ok:
		failures.append(tag+" "+message)
		push_error(failures[-1])
	return ok

func _press(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = down
		root.push_input(event,true)

func _dispatch(s: Node3D, count: int) -> bool:
	for i in 300:
		s.tick(.05)
		if s.enemies.size() >= count: return true
	return _check(false,"missing combatants")

# Advance the real spawn queue without yielding to the reward UI. The first
# arcade wave caps live enemies at 42, below the third reward at 55 kills.
func _kill_to(s: Node3D, count: int) -> bool:
	for i in 1800:
		for foe in s.enemies:
			if s.kills >= count: break
			if foe.hp>0: s._damage(foe,foe.hp,foe.at,false)
		if s.kills >= count: return _check(s.kills==count,"skipped kill threshold")
		if s.phase!="wave": break
		s.tick(.05)
	return _check(false,"could not reach %d kills" % count)

func _pick(g: Node3D, index: int) -> void:
	var xp: Node = g.experience
	if not _check(xp.choices.size()==3,"expected three cards"): return
	var stats := {}
	var base := -1
	var hero := -1
	var boost := -1
	for i in 3:
		var card: Dictionary = xp.choices[i]
		stats[card.stat] = true
		if card.stat=="base":
			if not _check(CARDS.get(card.tower)==card.kind, "wrong family or non-placeable card"): return
			base = i
		else:
			if xp.HERO_CAPS.has(card.stat):
				hero = i
				_check(not xp.valid_boost(card) and card.stat=="hero_damage" and card.percent==10,"invalid axe card")
			else:
				if not _check(xp.valid_boost(card) and not card.has("kind"),"invalid universal boost"): return
				boost = i
			var visual: Button = xp.overlay.cards[i]
			_check(visual.reward=="+%d%%"%card.percent and visual.art==null, "card doesn't show its exact bonus")
	if not _check(base>=0 and stats.size()==3,"missing base or repeated stat"): return
	if not _check(boost>=0 and (hero>=0)==(index==1),"wrong hero offer in queue"): return
	# Cover the three different rewards regardless of their positions.
	index = [base,hero,boost][index]
	var selected: Dictionary = xp.choices[index]
	var pending: int = xp.pending
	var hand: Dictionary = g.battle_forge.hand.duplicate()
	var expected: Array = xp.boosts.duplicate(true)
	_press(KEYS[index])
	_check(xp.pending==pending-1 and paused==(pending>1),"one press must resolve exactly one level")
	if selected.stat=="base":
		var key: String = BASE[selected.kind] if selected.tower <= 3 else str(selected.tower)
		hand[key] = int(hand.get(key,0))+1
	elif selected.stat=="hero_damage":
		_check(is_equal_approx(xp.hero_multiplier("damage"),1.1) and xp.hero_multiplier("rate")==1.0,"hero card not applied")
	else:
		expected.append(selected)
		_check(not is_same(xp.boosts.back(),selected),"stored boost shares the offered dictionary")
	_check(xp.boosts==expected,"wrong upgrade inventory")
	_check(g.battle_forge.hand==hand,"wrong tower inventory")
	if pending>1:
		_press(KEYS[index])
		_check(paused and xp.pending==pending-1,"rapid second press took the next reward")

func _fresh(g: Node3D) -> void:
	var xp: Node = g.experience
	_check(xp.level==1 and xp.xp==0 and xp.pending==0 and xp.boosts.is_empty(),"progress carried across sessions")
	_check(xp.hero_multiplier("damage")==1.0 and xp.hero_multiplier("rate")==1.0,"axe bonuses leaked")
	var forge: Node = g.battle_forge
	_check(forge.starter_id in [1,2,3] and forge.hand.size()==1 and forge.card_count(forge.starter_id)==1,"invalid starting hand")

func _combat(fort: Node3D) -> void:
	var g: Node3D = fort.session
	var s: Node3D = g.siege
	var xp: Node = g.experience
	if not _check(is_instance_valid(xp),"no progression in live mode"): return
	_fresh(g)
	xp._rng.seed = 7
	if not _check(g.engineering.lab.spawn(0,0,1)==1,"lab spawn"): return
	var dummy: Dictionary = s.enemies.back()
	s._damage(dummy,dummy.hp,dummy.at,false)
	_check(dummy.hp==0 and s.kills==0 and xp.xp==0 and xp.pending==0,"lab death gave XP")
	g.engineering.spawn_switch.button_pressed = true
	if not _dispatch(s,6): return
	var first: Dictionary = s.enemies[0]
	s._damage(first,1,first.at,false)
	_check(xp.xp==0,"nonlethal hit gave XP")
	s._damage(first,first.hp,first.at,false)
	s._damage(first,100,first.at,false)
	_check(xp.xp==100 and xp.level==1 and s.kills==1 and not paused,"duplicate kill or early pause")
	var thresholds := [18,37,55]
	var spent := 0
	for i in thresholds.size():
		var count: int = thresholds[i]
		if not _kill_to(s,count-1): return
		if not _check(xp.pending==i and xp.level==i+1,"early reward before kill %d" % count): return
		var cost: int = xp.required()
		if not _kill_to(s,count): return
		spent += cost
		if not _check(xp.pending==i+1 and xp.level==i+2 and xp.xp==count*100-spent and xp.required()>cost,
			"reward queue or overflow at kill %d" % count): return
	var mouse := Input.mouse_mode
	await physics_frame
	await physics_frame
	if not _check(paused and xp.overlay.is_visible_in_tree() and not g.field_hud.visible and Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"missing pause or cursor"): return
	var clock: float = g.now
	var battle: float = s.elapsed
	for key in [KEY_F3,KEY_TAB,KEY_C,KEY_F,KEY_E,KEY_Q,KEY_4,KEY_5,KEY_ESCAPE]:
		_press(key)
		if not _check(fort.session==g and paused and xp.pending==3,"escaped reward screen"): return
		_check(not g.engineering.opened and not g.pause_menu.opened and not is_instance_valid(g.battle_forge.workbench),"another menu opened")
	_check(g.build.selected=="" and g.battle_forge.pending.is_empty() and not g.fusion.opened and not g.build_wheel.opened,
		"build input leaked through")
	for i in 3:
		var armed := Time.get_ticks_msec()+350
		while Time.get_ticks_msec()<armed: await process_frame
		_check(g.now==clock and s.elapsed==battle,"player or combat clock ran during selection")
		var dir := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
		if not dir.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var path := "level-rewards.png" if i==0 else "level-rewards-%d.png" % (i+1)
			_check(root.get_texture().get_image().save_png(dir.path_join(path)) == OK, "reward screenshot")
		_pick(g,i)
	await physics_frame
	await physics_frame
	_check(not paused and g.now>clock and s.elapsed>battle and xp.pending==0,"battle did not resume")
	_check(Input.mouse_mode==mouse and g.build.selected=="","mouse or construction state changed")

func _next_wave(g: Node3D) -> void:
	# Resolve the first roster, then keep the same session through the minute boundary.
	var s: Node3D = g.siege
	var xp: Node = g.experience
	var count: int = s.opening.queue.size()
	var earned: Array = xp.boosts.duplicate(true)
	for i in 1800:
		for foe in s.enemies:
			if foe.hp>0: s._damage(foe,foe.hp,foe.at,false)
		s.tick(.05)
		if s.wave==2 or s.phase!="wave": break
	if not _check(s.kills==0 and s.wave==2 and s.phase=="wave","second stage did not start"): return
	_check(count==58 and xp.level==4 and xp.xp==370 and xp.pending==0,"expected three rewards for 58 kills")
	_check(not earned.is_empty() and xp.boosts==earned,"boost inventory reset with wave")
	_check(is_equal_approx(xp.hero_multiplier("damage"),1.1),"axe bonus reset with wave")
	if not _kill_to(s,14): return
	_check(xp.level==4 and xp.pending==0,"fourth reward before kill 73")
	if not _kill_to(s,15): return
	_check(xp.level==5 and xp.pending==1 and xp.xp==40,"fourth reward missing at kill 73")
	await physics_frame
	await physics_frame
	_check(paused,"queued choices did not reopen")

func _curve() -> void:
	tag = "main level curve"
	var milestones := {17:1, 18:2, 36:2, 37:3, 54:3, 55:4, 58:4, 72:4, 73:5, 300:17, 500:26, 700:36, 1000:50}
	var xp := preload("res://scenes/hero_experience.gd").new()
	xp._rng.seed = 430
	var cost := xp.required()
	var spent := 0
	for kills in range(1,1001):
		xp.award_kill()
		if xp.pending:
			_check(xp.required() > cost, "next level must cost more")
			spent += cost
			cost = xp.required()
			var slot := xp.choices.find_custom(func(card): return card.stat != "base")
			_check(not xp.choose(-1) and not xp.choose(3), "invalid index accepted")
			_check(xp.choose(slot) and not xp.choose(slot), "reward duplicated or lost")
		_check(spent + xp.xp == kills*100 and xp.xp < cost, "incorrect XP carry")
		if milestones.has(kills):
			_check(xp.level == milestones[kills], "wrong level after %d kills" % kills)
			print("HERO XP ",tag," kills=",kills," level=",xp.level," xp=",xp.xp,"/",cost)
	xp.free()

func _boosts(g: Node3D) -> void:
	var xp := preload("res://scenes/hero_experience.gd").new()
	xp.setup(g,false)
	xp._rng.seed = 430
	var stats := ["damage","rate","range"]
	var intervals := {
		1:[Vector2i(10,20),Vector2i(20,40),Vector2i(50,80)],
		3:[Vector2i(18,28),Vector2i(35,55),Vector2i(75,115)],
		5:[Vector2i(25,35),Vector2i(50,70),Vector2i(100,150)],
		7:[Vector2i(33,43),Vector2i(65,85),Vector2i(130,175)],
		9:[Vector2i(40,50),Vector2i(80,100),Vector2i(160,200)],
	}
	for i in stats.size():
		var stat: String = stats[i]
		_check(xp.boost_range(stat,0)==intervals[1][i] and xp.boost_range(stat,99)==intervals[9][i],"wave clamp "+stat)
		var lo: int = intervals[1][i].x
		var hi: int = intervals[9][i].y
		for value in [lo-1,lo,hi,hi+1]:
			_check(xp.valid_boost({"stat":stat,"percent":value})==(value>=lo and value<=hi), "global limits "+stat)
	for invalid in [{},{"stat":"damage","percent":12.5},{"stat":"bogus","percent":15},{"stat":"rate","percent":"20"}]:
		_check(not xp.valid_boost(invalid), "malformed boost")
	# Queue rewards before choosing any. Later waves cannot change earned values.
	var original_wave: int = g.siege.wave
	for wave in intervals:
		g.siege.wave = wave
		for i in stats.size():
			_check(xp.boost_range(stats[i],wave)==intervals[wave][i],"wave %d limits for %s" % [wave,stats[i]])
		xp.xp = xp.required()-xp.XP_PER_KILL
		xp.award_kill()
	g.siege.wave = original_wave
	for wave in intervals:
		var slot := -1
		for i in xp.choices.size():
			var offer := xp.choices[i]
			if offer.stat=="base": continue
			if xp.HERO_CAPS.has(offer.stat):
				_check((wave==3 and offer.stat=="hero_damage" and offer.percent==14)
					or (wave==7 and offer.stat=="hero_rate" and offer.percent==11),"hero offer used wrong wave")
				continue
			var limits: Vector2i = intervals[wave][stats.find(offer.stat)]
			_check(offer.percent>=limits.x and offer.percent<=limits.y,"wrong wave for queued boost")
			slot = i
		var chosen := xp.choices[slot]
		_check(xp.choose(slot) and xp.boosts.back()==chosen,"value changed on selection")
		chosen.percent = -1
		_check(xp.boosts.back().percent>0,"stored card mutated with offer")
	_check(xp.pending==0 and xp.boosts.size()==intervals.size(),"queued boosts lost")
	xp.free()

func _hero_limits(g: Node3D) -> void:
	var xp := preload("res://scenes/hero_experience.gd").new()
	xp.setup(g,false)
	var original: int = g.siege.wave
	g.siege.wave = 9
	# Pick every axe card. Final increases must be clipped and the empty
	# slot must revert to a normal upgrade once both bonuses are capped.
	for i in range(1,35):
		xp.xp = xp.required()-xp.XP_PER_KILL
		xp.award_kill()
		var slot := xp.choices.find_custom(func(card): return xp.HERO_CAPS.has(card.stat))
		if not _check((slot>=0)==(i%2==0 and i<=32),"capped hero offer at draft %d" % i): break
		if slot<0:
			slot = xp.choices.find_custom(func(card): return xp.valid_boost(card))
		else:
			var offer := xp.choices[slot]
			var expected := "hero_damage" if i%4==2 else "hero_rate"
			var increment := 26 if expected=="hero_damage" else 13
			_check(offer.stat==expected and offer.percent==mini(increment,xp.HERO_CAPS[expected]-xp.hero_bonuses[expected]),"wrong late bonus")
		_check(xp.choose(slot) and not xp.choose(slot),"hero draft not consumed exactly once")
	_check(xp.hero_multiplier("damage")==3.0 and xp.hero_multiplier("rate")==2.0,"axe caps")
	_check(xp.boosts.size()==18,"hero bonus entered stock")
	g.siege.wave = original
	xp.free()

func _earn_every_base(g: Node3D) -> void:
	var xp: Node = g.experience
	xp._rng.seed = 430
	var missing := CARDS.duplicate()
	var earned: Dictionary = g.battle_forge.hand.duplicate()
	for i in 200:
		xp.xp = xp.required() - xp.XP_PER_KILL
		xp.award_kill()
		var slot: int = xp.choices.find_custom(func(card): return card.stat=="base")
		if not _check(slot>=0, "missing tower in draft"): return
		var reward: Dictionary = xp.choices[slot]
		if not _check(CARDS.get(reward.tower)==reward.kind, "unknown tower or wrong family"): return
		if i==0: _check(reward.tower<=3,"first reward must be a basic chassis")
		var key: String = BASE[reward.kind] if reward.tower<=3 else str(reward.tower)
		earned[key] = int(earned.get(key,0))+1
		xp.choose(slot)
		_check(g.battle_forge.hand==earned and xp.boosts.is_empty(),"tower reward mismatch")
		missing.erase(reward.tower)
		if missing.is_empty(): break
	_check(missing.is_empty(),"unobtainable tower cards %s" % str(missing.keys()))

func _run() -> void:
	_curve()
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	tag = MAP_ID
	fort._open_live(MAP_ID,"arcade_horde")
	var g: Node3D = fort.session
	g._set_play_focus(true)
	await _combat(fort)
	if failures.is_empty(): await _next_wave(g)
	fort._leave_live()
	await process_frame
	_check(not paused,"session closed with a stuck pause")
	fort._open_live(MAP_ID,"arcade_horde")
	g = fort.session
	_fresh(g)
	_boosts(g)
	_hero_limits(g)
	_earn_every_base(g)
	fort._leave_live()
	print("HERO XP ",tag," ok=",failures.is_empty())
	fort.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
