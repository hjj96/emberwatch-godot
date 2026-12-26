extends SceneTree
## godot --headless --path . --script res://tests/verify_hero_experience.gd
## Use real dispatch, fatal hits, paused scene input and fresh sessions.
const KEYS := [KEY_1, KEY_2, KEY_3]
const PREVIOUS_XP := [135, 169, 220, 287, 389, 608]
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

func _capture(path: String) -> void:
	var dir := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(dir.path_join(path)) == OK, "reward screenshot")

func _dispatch(s: Node3D) -> bool:
	var group := mini(6, mini(s.opening.queue.size(), s.opening.cap))
	for i in 1200:
		s.tick(.05)
		if group > 0 and s.enemies.size() >= group: return true
	return _check(false,"missing combatants")

# Track the actual dispatched threats, since consecutive kills need not have equal value.
func _fatal(s: Node3D, foe: Dictionary) -> bool:
	var xp: Node = s.g.experience
	if not _check(foe.has("threat") and foe.threat in range(1,7), "missing threat tier"): return false
	var gain := roundi(PREVIOUS_XP[foe.threat-1] * 1.30)
	var before: int = xp.level
	var pending: int = xp.pending
	var cost: int = xp.required()
	var sum: int = xp.xp + gain
	var previous: int = xp.overlay._last_gain if xp.overlay._flash > .65 else 0
	s._damage(foe, foe.hp, foe.at, false)
	if not _check(xp.overlay._last_gain == previous + gain, "wrong XP feedback on multi-kill"): return false
	if not _check(xp.level == before + int(sum >= cost), "wrong level for threat %d" % foe.threat): return false
	if not _check(xp.pending == pending + int(sum >= cost), "wrong number of queued rewards"): return false
	return _check(xp.xp == sum % cost, "incorrect XP carry for threat %d" % foe.threat)

# The third draft may fall in the next wave. Keep the queue closed until
# the input test, while checking the actual transition for each roster.
func _advance(s: Node3D) -> bool:
	var xp: Node = s.g.experience
	var wave: int = s.wave
	var count: int = s.opening.queue.size()
	var kills: int = s.kills
	var progress := Vector3i(xp.level, xp.xp, xp.pending)
	s.tick(.05)
	if s.wave == wave: return true
	print("HERO XP wave=",wave," kills=",kills," level=",xp.level," xp=",xp.xp," pending=",xp.pending)
	return _check(kills == count and s.wave == wave+1 and s.kills == 0 and s.phase == "wave"
		and progress == Vector3i(xp.level, xp.xp, xp.pending), "incomplete roster or XP lost at wave boundary")

func _kill_to_level(s: Node3D, goal: int) -> bool:
	var xp: Node = s.g.experience
	for i in 6000:
		for foe in s.enemies:
			if foe.hp <= 0: continue
			if not _fatal(s, foe): return false
			if xp.level >= goal: return _check(xp.level == goal, "skipped reward threshold")
		if s.phase != "wave" or not _advance(s): break
	return _check(false, "could not reach level %d" % goal)

func _pick(g: Node3D, index: int) -> void:
	var xp: Node = g.experience
	if not _check(xp.choices.size()==3,"expected three cards"): return
	var stats := {}
	var base := -1
	var boosts: Array[int] = []
	for i in 3:
		var card: Dictionary = xp.choices[i]
		stats[card.stat] = true
		if card.stat=="base":
			if not _check(CARDS.get(card.tower)==card.kind, "wrong family or non-placeable card"): return
			base = i
		else:
			if not _check(xp.valid_boost(card) and not card.has("kind"),"invalid universal boost"): return
			boosts.append(i)
			var visual: Button = xp.overlay.cards[i]
			_check(visual.reward=="+%d%%"%card.percent and visual.art==null, "card doesn't show its exact bonus")
			_check(visual.accessibility_name.contains(visual.reward),"missing accessible bonus")
	if not _check(base>=0 and boosts.size()==2 and stats.size()==3,"expected a tower and two distinct upgrades"): return
	# Choose the tower once and each of the two upgrade slots in the next drafts.
	var click_art := index==1
	index = base if index==0 else boosts[index-1]
	var selected: Dictionary = xp.choices[index]
	var pending: int = xp.pending
	var hand: Dictionary = g.battle_forge.hand.duplicate()
	var expected: Array = xp.boosts.duplicate(true)
	if click_art:
		# The illustration itself is a target, without a separate button.
		var pos: Vector2 = xp.overlay.cards[index].get_global_rect().get_center()
		for down in [true,false]:
			var mouse := InputEventMouseButton.new()
			mouse.button_index = MOUSE_BUTTON_LEFT
			mouse.position = pos
			mouse.pressed = down
			root.push_input(mouse,true)
	else:
		_press(KEYS[index])
	var until := Time.get_ticks_msec()+3000
	while xp.overlay._animating_pick and Time.get_ticks_msec()<until: await process_frame
	_check(xp.pending==pending-1 and paused==(pending>1),"one press must resolve exactly one level")
	if selected.stat=="base":
		var key: String = BASE[selected.kind] if selected.tower <= 3 else str(selected.tower)
		hand[key] = int(hand.get(key,0))+1
	else:
		expected.append(selected)
		_check(not is_same(xp.boosts.back(),selected),"stored boost shares the offered dictionary")
	_check(xp.boosts==expected,"wrong upgrade inventory")
	_check(g.battle_forge.hand==hand,"wrong tower inventory")
	if pending>1:
		_press(KEYS[index])
		_check(paused and xp.pending==pending-1 and not xp.overlay._animating_pick,"rapid second press took the next reward")

func _fresh(g: Node3D) -> void:
	var xp: Node = g.experience
	_check(xp.level==1 and xp.xp==0 and xp.pending==0 and xp.boosts.is_empty(),"progress carried across sessions")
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
	if not _dispatch(s): return
	# Let the lab actor's death animation finish before capturing the live HUD.
	if not OS.get_environment("EMBERWATCH_CAPTURE_DIR").is_empty() and DisplayServer.get_name()!="headless":
		# Ignore live construction hotkeys while the capture waits for the death animation.
		g.set_process_unhandled_input(false)
		await create_timer(.8).timeout
		g.set_process_unhandled_input(true)
		g._set_play_focus(true)
	var first: Dictionary = s.enemies[0]
	s._damage(first,1,first.at,false)
	_check(xp.xp==0,"nonlethal hit gave XP")
	if not _fatal(s, first): return
	s._damage(first,100,first.at,false)
	_check(xp.xp==xp.reward_for(first.threat) and xp.level==1 and s.kills==1 and not paused,"duplicate kill or early pause")
	await _capture("experience-gain.png")
	g._set_play_focus(true)
	for i in 3:
		var cost: int = xp.required()
		if not _kill_to_level(s, i+2): return
		if not _check(xp.pending==i+1 and xp.level==i+2 and xp.required()>cost,
			"reward queue at level %d" % (i+2)): return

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
	_check(g.build.selected=="" and g.battle_forge.pending.is_empty() and not g.field_hud.journal.is_visible_in_tree(),
		"build input leaked through")
	for i in 3:
		await create_timer(.66).timeout
		_check(g.now==clock and s.elapsed==battle,"player or combat clock ran during selection")
		await _capture("level-rewards.png" if i==0 else "level-rewards-%d.png" % (i+1))
		await _pick(g,i)
	await physics_frame
	await physics_frame
	_check(not paused and g.now>clock and s.elapsed>battle and xp.pending==0,"battle did not resume")
	_check(Input.mouse_mode==mouse and g.build.selected=="","mouse or construction state changed")

func _next_wave(g: Node3D) -> void:
	# Finish the current roster after the first three choices, keeping any new drafts.
	var s: Node3D = g.siege
	var xp: Node = g.experience
	var wave: int = s.wave
	var level: int = xp.level
	var earned: Array = xp.boosts.duplicate(true)
	var hand: Dictionary = g.battle_forge.hand.duplicate()
	for i in 1800:
		for foe in s.enemies:
			if foe.hp>0 and not _fatal(s, foe): return
		if not _advance(s): return
		if s.wave!=wave or s.phase!="wave": break
	if not _check(s.wave==wave+1 and s.phase=="wave","next stage did not start"): return
	_check(earned.size()==2 and xp.boosts==earned and g.battle_forge.hand==hand,"inventory reset with wave")
	var next_level: int = xp.level + 1
	if not _kill_to_level(s, next_level): return
	_check(xp.level==next_level and xp.pending==next_level-level,"rewards lost across waves")

	await physics_frame
	await physics_frame
	_check(paused,"queued choices did not reopen")

func _curve() -> void:
	tag = "main level curve"
	var milestones := {8:1, 9:2, 16:2, 17:3, 24:3, 25:4, 32:4, 33:5, 41:5, 42:6, 300:34, 500:54, 700:72, 1000:97}
	var xp := preload("res://scenes/hero_experience.gd").new()
	xp._rng.seed = 430
	_check(xp.XP_BY_THREAT.size()==PREVIOUS_XP.size(),"unexpected threat count")
	for threat in range(1, 7):
		var reward := xp.reward_for(threat)
		xp.award_kill(threat)
		_check(reward == roundi(PREVIOUS_XP[threat-1]*1.3) and xp.xp == reward, "expected +30%% at threat %d" % threat)
		xp.xp = 0
	_check(xp.reward_for(2) == 220 and xp.XP_PER_KILL == 220, "ordinary enemy reward")
	# Check thresholds and carry independently of the mix of enemies in a wave.
	var cost := xp.required()
	_check(cost==1800,"initial level threshold")
	var spent := 0
	for kills in range(1,1001):
		xp.award_kill()
		if xp.pending:
			_check(xp.required()==cost+10, "level threshold increment")
			spent += cost
			cost = xp.required()
			var upgrades := xp.choices.filter(func(card): return xp.valid_boost(card))
			_check(xp.choices.size()==3 and xp.choices.any(func(card): return card.stat=="base")
				and upgrades.size()==2 and upgrades[0].stat!=upgrades[1].stat,"invalid draft at level %d" % xp.level)
			var slot := xp.choices.find_custom(func(card): return card.stat != "base")
			_check(not xp.choose(-1) and not xp.choose(3), "invalid index accepted")
			_check(xp.choose(slot) and not xp.choose(slot), "reward duplicated or lost")
		_check(spent + xp.xp == kills*220 and xp.xp < cost, "incorrect XP carry")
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
			if not _check(xp.valid_boost(offer),"unexpected non-tower reward in queue"): continue
			var limits: Vector2i = intervals[wave][stats.find(offer.stat)]
			_check(offer.percent>=limits.x and offer.percent<=limits.y,"wrong wave for queued boost")
			slot = i
		var chosen := xp.choices[slot]
		_check(xp.choose(slot) and xp.boosts.back()==chosen,"value changed on selection")
		chosen.percent = -1
		_check(xp.boosts.back().percent>0,"stored card mutated with offer")
	_check(xp.pending==0 and xp.boosts.size()==intervals.size(),"queued boosts lost")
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
	_earn_every_base(g)
	fort._leave_live()
	print("HERO XP ",tag," ok=",failures.is_empty())
	await process_frame
	await fort.menu.stop_music_for_exit()
	fort.queue_free()
	await process_frame
	if DisplayServer.get_name() != "headless": await create_timer(.25,true,false,true).timeout
	quit(0 if failures.is_empty() else 1)
