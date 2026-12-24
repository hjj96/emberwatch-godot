extends SceneTree
## godot --headless --path . --script res://tests/verify_hero_experience.gd
## Use real dispatch, fatal hits, paused scene input and fresh sessions.
const KEYS := [KEY_1, KEY_2, KEY_3]
const BASE := {"turret":"B", "catapult":"K", "cannon":"P"}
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
	var families := {}
	var stats := {}
	var base := -1
	for i in 3:
		var card: Dictionary = xp.choices[i]
		if not _check(BASE.has(card.kind) and card.stat in ["base","damage","rate","range"],"unknown reward"): return
		families[card.kind] = true
		stats[card.stat] = true
		if card.stat=="base":
			base = i
	if not _check(base>=0 and families.size()==3 and stats.size()==3,"missing base or repeated family/stat"): return
	# Compact covers each hotkey. Frontier guarantees both types of reward
	# get picked without requiring a deterministic sequence of rolls.
	if g.map_id=="frontier" and index<2: index = (base+index)%3
	var selected: Dictionary = xp.choices[index]
	var pending: int = xp.pending
	var hand: Dictionary = g.battle_forge.hand.duplicate()
	var before: Dictionary = xp.bonuses.duplicate(true)
	var multiplier := 1.0
	if selected.stat!="base": multiplier = xp.multiplier(selected.kind,selected.stat)
	_press(KEYS[index])
	_check(xp.pending==pending-1 and paused==(pending>1),"one press must resolve exactly one level")
	if selected.stat=="base":
		var key: String = BASE[selected.kind]
		hand[key] = int(hand.get(key,0))+1
		_check(xp.bonuses==before,"base modified stats")
	else:
		var delta := float(xp.BONUS_PERCENT[selected.stat])*.01
		_check(is_equal_approx(xp.multiplier(selected.kind,selected.stat),multiplier+delta),"wrong bonus amount")
	_check(g.battle_forge.hand==hand,"wrong workbench inventory")
	if pending>1:
		_press(KEYS[index])
		_check(paused and xp.pending==pending-1,"rapid second press took the next reward")

func _combat(fort: Node3D) -> void:
	var g: Node3D = fort.session
	var s: Node3D = g.siege
	var xp: Node = g.experience
	if not _check(is_instance_valid(xp),"no progression in live mode"): return
	_check(xp.level==1 and xp.xp==0 and xp.pending==0 and xp.bonuses.is_empty(),"progress carried across sessions")
	_check(g.battle_forge.hand==g.battle_forge.START_HAND,"cards carried across sessions")
	if not _check(g.engineering.lab.spawn(0,0,1)==1,"lab spawn"): return
	var dummy: Dictionary = s.enemies.back()
	s._damage(dummy,dummy.hp,dummy.at,false)
	_check(dummy.hp==0 and s.kills==0 and xp.xp==0 and xp.pending==0,"lab death gave XP")
	if not _dispatch(s,6): return
	var first: Dictionary = s.enemies[0]
	s._damage(first,1,first.at,false)
	_check(xp.xp==0,"nonlethal hit gave XP")
	s._damage(first,first.hp,first.at,false)
	s._damage(first,100,first.at,false)
	_check(xp.xp==100 and xp.level==1 and s.kills==1 and not paused,"duplicate kill or early pause")
	var thresholds := [18,37,55] if g.arcade_horde else [2,4,6]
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
	if not _check(paused and Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"missing pause or cursor"): return
	var clock: float = g.now
	var battle: float = s.elapsed
	for key in [KEY_F3,KEY_F4,KEY_E,KEY_4,KEY_ESCAPE]:
		_press(key)
		if not _check(fort.session==g and paused and xp.pending==3,"escaped reward screen"): return
		_check(not g.engineering.opened and not is_instance_valid(g.battle_forge.workbench),"another menu opened")
	_check(g.build.selected=="" and (not g.build_wheel or not g.build_wheel.opened),"build input leaked through")
	for i in 3:
		await create_timer(.35,true).timeout
		_check(g.now==clock and s.elapsed==battle,"player or combat clock ran during selection")
		_pick(g,i)
	await physics_frame
	await physics_frame
	_check(not paused and g.now>clock and s.elapsed>battle and xp.pending==0,"battle did not resume")
	_check(Input.mouse_mode==mouse and g.build.selected=="","mouse or construction state changed")

func _next_wave(g: Node3D) -> void:
	# Resolve the rest of the first roster and check that progression carries over.
	var s: Node3D = g.siege
	var xp: Node = g.experience
	var count: int = s.opening.queue.size()
	var endless: bool=is_instance_valid(g.arcade_horde)
	for i in 1800:
		for foe in s.enemies:
			if foe.hp>0: s._damage(foe,foe.hp,foe.at,false)
		s.tick(.05)
		if s.phase!="wave" or s.wave>1: break
	if endless:
		if not _check(s.wave==2 and s.phase=="wave" and s.elapsed>=60.0,"continuous stage did not arrive"): return
	else:
		if not _check(s.kills==count and s.wave==2 and s.phase=="prep","first combat did not clear"): return
	var earned := [xp.level,xp.xp,xp.pending,xp.bonuses.duplicate(true)]
	if endless:
		_check(count==58 and xp.level==4 and xp.xp==370 and xp.pending==0,"expected three rewards for 58 kills")
	else:
		_check(xp.level>4 and xp.pending==xp.level-4,"discarded rewards on wave clear")
		_check(s.begin() and s.kills==0,"second wave did not start")
	_check(earned==[xp.level,xp.xp,xp.pending,xp.bonuses],"progress reset with stage")
	if endless:
		if not _kill_to(s,14): return
		_check(xp.level==4 and xp.pending==0,"fourth reward before kill 73")
		if not _kill_to(s,15): return
		_check(xp.level==5 and xp.pending==1 and xp.xp==40,"fourth reward missing at kill 73")
	await physics_frame
	await physics_frame
	_check(paused,"queued choices did not reopen")

func _curve(arcade: bool) -> void:
	tag = "arcade curve" if arcade else "normal curve"
	var milestones := {300:70, 400:77, 500:83, 700:91, 1000:100}
	if arcade:
		milestones = {17:1, 18:2, 36:2, 37:3, 54:3, 55:4, 58:4, 72:4, 73:5, 300:17, 500:26, 700:36, 1000:50}
	var xp := preload("res://scenes/hero_experience.gd").new()
	xp.arcade = arcade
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

func _run() -> void:
	_curve(false)
	_curve(true)
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for map in ["compact","frontier"]:
		for mode in ["normal","arcade_horde","creator"]:
			tag = map+"/"+mode
			var before := failures.size()
			fort._open_live(map,mode)
			var g: Node3D = fort.session
			g._set_play_focus(true)
			if mode=="creator":
				_check(g.experience==null,"creator has live XP")
				if _check(g.siege.begin(),"start creator wave") and _dispatch(g.siege,2):
					for foe in g.siege.enemies: g.siege._damage(foe,foe.hp,foe.at,false)
					await physics_frame
					await physics_frame
					_check(g.siege.kills>=2 and not paused,"creator XP interruption")
			else:
				await _combat(fort)
				if failures.size()==before: await _next_wave(g)
			fort._leave_live()
			await process_frame
			_check(not paused,"session closed with a stuck pause")
			print("HERO XP ",tag," ok=",before==failures.size())
	fort.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)
