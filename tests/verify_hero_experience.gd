extends SceneTree
## godot --headless --path . --script res://tests/verify_hero_experience.gd
## Use real dispatch, fatal hits, paused scene input and fresh sessions.
const KEYS := [KEY_1, KEY_2, KEY_3, KEY_4]
const PREVIOUS_XP := [135, 169, 220, 287, 389, 608]
const MAP_ID := preload("res://scenes/main_mode.gd").MAP_ID
const BASE := {"turret":"B", "catapult":"K", "cannon":"P"}
const LEVELS := preload("res://scenes/tower_levels.gd")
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
	var row: Dictionary=s.opening.queue[foe.march_id]
	var gain: int=row.reward
	if not _check(foe.reward==gain and gain>=row.units,"scheduled orb reward"): return false
	if s.g.arcade_horde.cleared_groups<2: gain+=176
	var before: int = xp.level
	var pending: int = xp.pending
	var cost: int = xp.required()
	var sum: int = xp.xp + gain
	var previous: int = xp.overlay._last_gain if xp.overlay._flash > .65 else 0
	s._damage(foe, foe.hp, foe.at, false)
	if not _check(xp.orbs.flights.size()==row.units and xp.xp==sum-gain and xp.level==before,"early XP or missing fighters"): return false
	var first_arrival:=INF
	var total:=0
	for flight in xp.orbs.flights:
		if not _check(flight.amount>0,"empty orb"): return false
		total+=flight.amount
		first_arrival=minf(first_arrival,flight.life)
	if not _check(xp.orbs.flights.back().origin.is_equal_approx(s.arcade_volley.aim_point(foe)) and total==gain, "orb origin or value"): return false
	xp.tick(first_arrival-.001)
	if not _check(xp.xp==sum-gain and xp.level==before and xp.pending==pending, "awarded in flight"): return false
	xp.tick(.002)
	if not _check(xp.xp!=sum-gain or xp.level!=before,"first absorption gave no XP"): return false
	xp.tick(1.0)
	if not _check(xp.orbs.flights.is_empty() and s.g.camp_life._absorption>0, "missing absorption"): return false
	if not _check(xp.overlay._last_gain == previous + gain, "wrong XP feedback on multi-kill"): return false
	if not _check(xp.level == before + int(sum >= cost), "wrong level for threat %d" % foe.threat): return false
	if not _check(xp.pending == pending + int(sum >= cost), "wrong number of queued rewards"): return false
	return _check(xp.xp == sum - (cost if sum>=cost else 0), "incorrect XP carry for threat %d" % foe.threat)

# The third draft may fall in the next wave. Keep the queue closed until
# the input test, while checking the actual transition for each roster.
func _advance(s: Node3D) -> bool:
	var xp: Node = s.g.experience
	var wave: int = s.wave
	var count: int = s.opening.population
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

func _pick(g: Node3D, round_index: int) -> void:
	var xp: Node = g.experience
	if not _check(xp.choices.size()==4, "expected four cards"): return
	var draft: Array = xp.choices.duplicate(true)
	for i in 4:
		var card: Dictionary = xp.choices[i]
		if card.stat=="base":
			_check(card.tower in LEVELS.BASES and LEVELS.family(card.tower)==card.kind, "wrong family or non-placeable card")
		else:
			var visual: Button = xp.overlay.cards[i]
			var value: String = "+1"
			if card.stat=="walls": value="×%d"%card.count
			elif card.stat!="level": value="+%d%%"%card.percent
			_check(visual.reward==value and visual.art==null, "card doesn't show its exact bonus")
			_check(visual.accessibility_name.contains(visual.reward),"missing accessible bonus")
	var pending: int = xp.pending
	var hand: Dictionary = g.battle_forge.hand.duplicate()
	var expected: Array = xp.boosts.duplicate(true)
	var sections: int = g.arcade_horde.sections
	for step in 2:
		var index := (round_index+step)%4
		var selected: Dictionary = xp.choices[index]
		if round_index==1:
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
		if not _check(xp.pending==pending-step and paused==(pending>step),"pause or queue changed at the wrong pick"): return
		if selected.stat=="base":
			var key: String = BASE[selected.kind] if selected.tower <= 3 else str(selected.tower)
			hand[key] = int(hand.get(key,0))+1
		elif selected.stat=="walls":
			sections += selected.count
		else:
			expected.append(selected)
			_check(not is_same(xp.boosts.back(),selected),"stored boost shares the offered dictionary")
		_check(xp.boosts==expected and g.battle_forge.hand==hand and g.arcade_horde.sections==sections,"wrong inventory")
		if step==0:
			_check(xp.choices==draft and xp.picked==[index] and not xp.choose(index),"first reward lost or duplicated")
		if paused:
			_press(KEYS[index])
			_check(xp.pending==pending-step and not xp.overlay._animating_pick,"repeat press took another reward")

func _fresh(g: Node3D) -> void:
	var xp: Node = g.experience
	_check(xp.level==1 and xp.xp==0 and xp.pending==0 and xp.boosts.is_empty() and xp.orbs.flights.is_empty(),"progress carried across sessions")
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
	_check(dummy.hp==0 and s.kills==0 and xp.xp==0 and xp.pending==0 and xp.orbs.flights.is_empty(),"lab death gave XP")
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
	_check(s.opening.population==200 and first.units==5 and first.max_hp==5*s.opening.queue[0].hp,"first wave and squad count")
	s._damage(first,1,first.at,false)
	_check(xp.xp==0 and xp.orbs.flights.is_empty(),"nonlethal hit gave XP")
	s._damage(first,s.opening.queue[0].hp-1,first.at,false)
	_check(first.units==4 and s.kills==1 and g.arcade_horde.total_kills==1 and xp.opening_kills==0 and
		xp.orbs.flights.size()==1 and xp.orbs.flights[0].amount==first.reward/5,"first casualty or premature squad bonus")
	if not _fatal(s, first): return
	s._damage(first,100,first.at,false)
	_check(xp.xp==first.reward+176 and xp.level==1 and s.kills==5 and xp.opening_kills==1 and not paused and xp.orbs.flights.is_empty(),"duplicate kill or early pause")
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
	for key in [KEY_F3,KEY_TAB,KEY_C,KEY_F,KEY_E,KEY_Q,KEY_5,KEY_ESCAPE]:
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
	# Finish the current roster after the first three drafts, keeping any new drafts.
	var s: Node3D = g.siege
	var xp: Node = g.experience
	var wave: int = s.wave
	var level: int = xp.level
	var earned: Array = xp.boosts.duplicate(true)
	var inventory: Array = g.battle_forge.cards.duplicate(true)
	var hand: Dictionary = g.battle_forge.hand.duplicate()
	for i in 1800:
		for foe in s.enemies:
			if foe.hp>0 and not _fatal(s, foe): return
		if not _advance(s): return
		if s.wave!=wave or s.phase!="wave": break
	if not _check(s.wave==wave+1 and s.phase=="wave","next stage did not start"): return
	_check(g.battle_forge.cards==inventory and xp.boosts==earned and g.battle_forge.hand==hand,"inventory reset with wave")
	var next_level: int = xp.level + 1
	if not _kill_to_level(s, next_level): return
	_check(xp.level==next_level and xp.pending==next_level-level,"rewards lost across waves")

	await physics_frame
	await physics_frame
	_check(paused,"queued choices did not reopen")

func _curve() -> void:
	tag = "main level curve"
	var milestones := {1:1, 2:2, 11:2, 12:3, 22:3, 23:4, 35:4, 36:5, 300:18, 500:25, 700:30, 1000:37, 3100:71, 3799:79, 3800:80, 3989:80, 3990:81}
	var xp := preload("res://scenes/hero_experience.gd").new()
	xp._rng.seed = 430
	_check(xp.XP_BY_THREAT.size()==PREVIOUS_XP.size(),"unexpected threat count")
	xp.level=2 # Isolate award values from the new two-kill threshold.
	for threat in range(1, 7):
		var reward := xp.reward_for(threat)
		xp.award_kill(threat)
		_check(reward == roundi(PREVIOUS_XP[threat-1]*1.3) and xp.xp == reward, "expected +30%% at threat %d" % threat)
		xp.xp = 0
	_check(xp.reward_for(2) == 220 and xp.XP_PER_KILL == 220, "ordinary enemy reward")
	# Check thresholds and carry independently of the mix of enemies in a wave.
	xp.level=1
	var cost := xp.required()
	_check(cost==352,"initial level threshold")
	var spent := 0
	for kills in range(1,4001):
		xp.award_kill()
		if xp.required()!=cost:
			var delta:=235 if xp.level<=50 or xp.level>80 else 165
			if xp.level==2: delta=1864
			if xp.level==10: delta=54
			if xp.level==80: delta=42000-cost
			_check(xp.required()==cost+delta, "level threshold increment %d"%xp.level)
			spent += cost
			if xp.level==10: _check(spent==24660,"original level 10 budget")
			if xp.level==80: _check(spent==835785,"final timing")
			cost = xp.required()
			_check(xp.pending==xp.level-1,"lost a queued level")
		_check(spent + xp.xp == kills*220 and xp.xp < cost, "incorrect XP carry")
		if milestones.has(kills):
			_check(xp.level == milestones[kills], "wrong level after %d kills" % kills)
			print("HERO XP ",tag," kills=",kills," level=",xp.level," xp=",xp.xp,"/",cost)
	xp.free()

func _drafts(g: Node3D) -> void:
	var xp: Node = g.experience
	var stats := ["damage","rate","range"]
	var intervals := [
		[Vector2i(10,20),Vector2i(20,40),Vector2i(10,25)],
		[Vector2i(20,30),Vector2i(40,60),Vector2i(30,45)],
		[Vector2i(30,40),Vector2i(60,80),Vector2i(50,70)],
		[Vector2i(40,50),Vector2i(80,100),Vector2i(75,100)],
	]
	for i in stats.size():
		var stat: String = stats[i]
		for value in range(0,106):
			var valid: bool = value%5==0 and value>=intervals[0][i].x and value<=intervals[3][i].y
			_check(xp.valid_boost({"stat":stat,"percent":value})==valid,"invalid step or limit "+stat)
	for invalid in [{},{"stat":"level","percent":1},{"stat":"level","tower":1},{"stat":"damage","percent":12.5},{"stat":"bogus","percent":15},{"stat":"rate","percent":"20"}]:
		_check(not xp.valid_boost(invalid), "malformed boost")
	# Resolve a long queue with the raid clock held on a single late wave.
	var original_wave: int = g.siege.wave
	g.siege.wave = 99
	xp._rng.seed = 430
	var total := 1200
	for i in total:
		xp.xp = xp.required()-xp.XP_PER_KILL
		xp.award_kill()
	var offered := {}
	var upgrades := 0
	var first_half := false
	var upgrade_positions := {}
	var patterns := {}
	var chosen := {}
	var packs := 0
	var sections := 0
	var sizes := {}
	var quantities := {}
	for earned in range(2,total+2):
		var tier := 1 if earned<30 else 2 if earned<50 else 3 if earned<80 else 4
		if earned in [2,29,30,31,49,50,51,79,80,81]:
			for i in stats.size():
				_check(xp.boost_range(stats[i],earned)==intervals[tier-1][i],"boost tier at "+str(earned))
		if not _check(xp.choices.size()==4 and xp.picked.is_empty(),"incomplete hand"): return
		var towers := {}
		var boosts := {}
		for card in xp.choices:
			if card.stat=="base":
				var id: int = card.tower
				_check(not towers.has(id) and LEVELS.level(id)==1 and card.kind==LEVELS.family(id), "duplicate or locked tower")
				offered[id]=true
				towers[id]=true
			elif card.stat=="level":
				_check(not boosts.has(card.stat) and xp.valid_boost(card) and card.size()==1,"invalid level card")
				boosts[card.stat]=true
				upgrades+=1
				upgrade_positions[xp.choices.find(card)]=true
			elif card.stat=="walls":
				_check(not boosts.has(card.stat) and card.count==[5,10,20,20][tier-1],"pack at wrong level")
				quantities[card.count]=true
				boosts[card.stat]=true
			elif card.stat=="size":
				_check(not boosts.has(card.stat) and xp.valid_boost(card) and card.percent==[30,60,100,100][tier-1],"projectile at wrong level")
				sizes[card.percent]=true
				boosts[card.stat]=true
			else:
				var bounds: Vector2i = intervals[tier-1][stats.find(card.stat)]
				_check(not boosts.has(card.stat) and xp.valid_boost(card) and card.percent>=bounds.x and card.percent<=bounds.y, "boost at wrong level")
				boosts[card.stat]=true
		if earned%2==0: first_half=boosts.has("level")
		else: _check(first_half!=boosts.has("level"),"expected exactly one upgrade per pair")
		if (earned-2)%5==0: _check(boosts.has("walls"),"no wall opportunity for five levels")
		patterns[boosts.size()]=true
		_check(towers.size()>=1 and boosts.size()<=3 and towers.size()+boosts.size()==4,"wrong composition")
		_check(not xp.choose(-1) and not xp.choose(4), "invalid index accepted")
		var types := 0
		for slot in [0,3]:
			var card: Dictionary = xp.choices[slot]
			if card.stat!="base": types+=1
			if not _check(xp.choose(slot), "cannot pick slot"): return
			if slot==0: _check(not xp.choose(slot),"repeat pick accepted")
			if card.stat=="base":
				_check(g.battle_forge.cards.back()==card.tower,"wrong tower")
			elif card.stat=="walls":
				packs+=1
				sections+=card.count
				_check(g.arcade_horde.sections==sections,"missing section pack")
			else:
				_check(xp.boosts.back()==card and not is_same(xp.boosts.back(),card),"lost or shared bonus")
		chosen[types]=true
	g.siege.wave = original_wave
	_check(patterns.has_all([0,1,2,3]) and chosen.has_all([0,1,2]) and offered.size()==19 and offered.has_all(LEVELS.BASES), "unreachable rewards")
	_check(xp.pending==0 and xp.choices.is_empty() and g.battle_forge.cards.size()+packs==1+2*total, "lost rewards in queue")
	_check(quantities.has_all([5,10,20]) and sizes.has_all([30,60,100]), "unreachable pack or shot tier")
	_check(upgrades==total/2 and upgrade_positions.size()==4,"unreachable or missing upgrades")
	print("DRAFTS levels=",total," towers=",offered.size()," boosts=",patterns.keys()," upgrades=",upgrades)

func _simultaneous(g: Node3D) -> void:
	var xp: Node = g.experience
	var total := 0
	for i in 300:
		var threat := 1+i%6
		xp.launch(Vector3(2+i%40,1.3,3),threat)
		total += xp.reward_for(threat)
	g.tick(.1,Vector2.ZERO)
	_check(xp.xp==0 and xp.orbs.flights.size()==300,"lost or rushed orb")
	var age: float = xp.orbs.flights.front().age
	paused = true
	await physics_frame
	await physics_frame
	_check(xp.orbs.flights.front().age==age and xp.xp==0,"orbs moved while paused")
	paused = false
	g.siege.wave += 1
	xp.tick(1.0)
	var remaining := total
	for i in range(1,xp.level): remaining-=xp.level_cost(i)
	_check(xp.pending==xp.level-1 and xp.xp==remaining and xp.orbs.flights.is_empty(),"simultaneous arrival")
	xp.tick(1.0)
	_check(xp.xp==remaining, "duplicate absorption")

# Optional audit of all offers from the second through the 80th level.
func _distribution() -> void:
	var track:=preload("res://scenes/hero_experience.gd").new()
	track.pending=1
	var counts:=[0,0,0,0,0]
	var positions:=[0,0,0,0]
	for run_seed in 1000:
		track._rng.seed=run_seed
		for earned in range(2,81):
			track.level=earned
			track.choices.clear()
			track._deal()
			var slot:=-1
			var count:=0
			var distinct:={}
			for i in track.choices.size():
				var card: Dictionary=track.choices[i]
				if card.stat=="base":
					slot=i
					count+=1
					if LEVELS.level(card.tower)!=1: _check(false,"advanced tower in offer")
					distinct[card.tower]=true
				else: distinct[card.stat]=true
			if not _check(count>=1 and distinct.size()==4,"invalid offer %d / %d"%[run_seed,earned]):
				track.free()
				return
			counts[count]+=1
			if count==1: positions[slot]+=1
	track.free()
	_check(counts[0]==0 and not counts.slice(1).has(0) and not positions.has(0),"unreachable hand")
	print("HANDS 79000 towers=",counts," single_positions=",positions)

func _run() -> void:
	if "--distribution" in OS.get_cmdline_user_args(): _distribution()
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
	_drafts(g)
	fort._leave_live()
	await process_frame
	fort._open_live(MAP_ID,"arcade_horde")
	await _simultaneous(fort.session)
	fort._leave_live()
	print("HERO XP ",tag," ok=",failures.is_empty())
	await process_frame
	await fort.menu.stop_music_for_exit()
	fort.queue_free()
	await process_frame
	if DisplayServer.get_name() != "headless": await create_timer(.25,true,false,true).timeout
	quit(0 if failures.is_empty() else 1)
