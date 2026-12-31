extends SceneTree
## Check real Frontier events before the voice limit or cooldown can mask duplicates.
const WORLD = preload("res://scenes/world_audio.gd")
var g: Node3D
var cursor := 0
var errors := 0
var heard := {}

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> bool:
	if not ok:
		errors += 1
		push_error("World audio / "+label)
	return ok

func _expect(sample := "", at: Variant = null) -> void:
	var routed: Array = []
	for i in range(cursor,g.events.size()):
		var cue := WORLD.cue(g.events[i],g)
		if cue.is_empty(): continue
		_check(g.siege_audio._cue(g.events[i],false)==cue,"mixer routing for "+g.events[i].kind)
		routed.append(cue)
	cursor = g.events.size()
	if sample.is_empty():
		_check(routed.is_empty(),"expected silence, heard "+str(routed))
		return
	if not _check(routed.size()==1,"expected one "+sample+", heard "+str(routed)): return
	var cue: Array = routed.front()
	if not _check(cue.size()==5 and cue[0]==sample and cue[1]==at,
			"expected %s at %s, heard %s" % [sample,at,cue]): return
	_check(cue[2] is int and cue[2] in [2,3,4,5] and cue[3] is float and cue[3]>0.0 and
			cue[4] is float and is_finite(cue[4]),"invalid mixer parameters for "+sample)
	heard[sample] = true

func _look(at: Vector2) -> void:
	g.position_xz = at + Vector2.DOWN*2
	g.yaw = 0.0
	g.pitch = .68
	g._update_view(.025,true)
	g._update_hud()

func _barrier(kind: String, aim: Vector2, material: String) -> void:
	_look(aim)
	var id: String = g.arcade_horde.place(kind,aim)
	if not _check(not id.is_empty(),"place "+kind): return
	var row: Dictionary = g.build.records[id]
	var at := Vector2(row.x,row.z)
	_expect("build_"+material,at)
	_check(g.arcade_horde.place(kind,aim)=="","duplicate placement")
	_expect()
	g.siege._structure_hit(row,{"id":"orc","stats":{"damage":12}})
	_expect(material+"_hit",at)
	_look(at)
	_check(g.build.repair_action(),"minor repair "+kind)
	g.build.tick_repair(5.0)
	_expect("repair",at)
	_check(row.hp==row.max_hp,"minor repair incomplete")
	row.hp = row.max_hp/2
	_check(g.build.repair_action(),"repair "+kind)
	var start := cursor
	for i in 5:
		g.build.tick_repair(.5)
		_expect("repair",at)
	var events: Array = g.events.slice(start)
	_check(events.filter(func(e): return e.kind=="repairHit").size()==5 and
		events.filter(func(e): return e.kind=="repaired").size()==1,"repair hits and completion "+kind)
	_check(not g.build.repair_action(),"repair at full HP")
	_expect()
	g.siege._structure_hit(row,{"id":"mage"},row.max_hp)
	_expect("collapse_"+material,at)

func _tower() -> void:
	var forge: Node = g.battle_forge
	var at := Vector2(4,4)
	_look(at)
	forge.grant_card(1,2)
	var id: String = forge.place_card(1,at)
	if not _check(not id.is_empty(),"place ballista"): return
	_expect("build_rig",at)
	_look(at)
	_check(preload("res://tests/tower_fixture.gd").upgrade(forge,id),"level")
	_expect("tower_level",at)
	_check(not forge.apply_boost(id,{"stat":"level"}),"invalid level")
	_expect()
	for stat: String in ["damage","rate","range","size"]:
		var card := {"stat":stat,"percent":30 if stat=="size" else 50}
		g.battle_forge.grant_boost(card)
		_check(forge.apply_boost(id,card),"apply "+stat)
		_expect("boost_range" if stat=="size" else "boost_"+stat,at)
		_check(not forge.apply_boost(id,card),"reuse "+stat)
		_expect()
	_check(g.arcade_horde.upgrade("control"),"control")
	_expect("boost_rate",at)
	_check(g.siege.dismantle(g.build.records[id]),"dismantle")
	_expect("dismantle",at)
	# Each base has one build cue.
	for base: int in forge.LEVELS.BASES:
		if base==1: continue
		forge.grant_card(base)
		id = forge.place_card(base,at)
		if not _check(not id.is_empty(),"place card %d"%base): continue
		_expect("build_rig",at)
		var row: Dictionary = g.build.records[id]
		if base==2:
			_look(at)
			_check(g.arcade_horde.upgrade("power"),"power")
			_expect("boost_damage",at)
		g.siege._structure_hit(row,{"id":"orc","stats":{"damage":12}})
		_expect("stone_hit" if row.type=="cannon" else "wood_hit",at)
		g.siege._structure_hit(row,{"id":"mage"},row.max_hp)
		_expect("collapse_stone" if row.type=="cannon" else "collapse_wood",at)

func _cover(id: String, hit: String, final: String) -> void:
	var row: Dictionary = g.resources[id]
	var at := Vector2(row.x,row.z)
	for i in int(row.hp):
		g.scenery.hit(row,"hero" if i==0 else "tower")
		_expect(final if row.hp==0 else hit,at)
	g.scenery.hit(row,"hero")
	_expect()

func _orc_contact(foe: Dictionary, sample: String, at: Vector2) -> void:
	const STEP := .025
	var raid: Node3D = g.siege
	raid._enemy(foe,STEP)
	_expect()
	if not _check(foe.has("wall_order"),"missing wind-up for "+sample): return
	var contact: float = foe.wall_order.contact
	if not _check(is_finite(contact) and contact>raid.elapsed,"invalid contact for "+sample): return
	_check(foe.wall_order.point.is_equal_approx(at),"wrong target for "+sample)
	# Neither choosing the target nor raising the weapon makes a hit sound.
	while raid.elapsed+.000001<contact:
		raid.elapsed += STEP
		g.now += STEP
		raid._enemy(foe,STEP)
		if raid.elapsed+.000001<contact: _expect()
	_check(foe.strike==raid.elapsed and not foe.has("wall_order"),"late impact for "+sample)
	_expect(sample,at)
	raid.elapsed += STEP
	g.now += STEP
	raid._enemy(foe,STEP)
	_expect()

func _orc() -> void:
	var raid: Node3D = g.siege
	raid._spawn({"type":"orc","x":0.0,"z":1.8,"portal":0,"palette":"Moss"})
	var foe: Dictionary = raid.enemies.back()
	foe.goal = Vector2.ZERO
	_orc_contact(foe,"wood_hit",Vector2.ZERO)
	# A summoned monolith has its own collision and hit event.
	var stone := Vector2(0,1.05)
	var rocks: Dictionary = g.battle_forge.combat.stones
	rocks["test"] = {"at":stone,"radius":.74,"hp":2*foe.stats.damage}
	for sound in ["stone_hit","rock_break"]:
		g.now += foe.next+.1-raid.elapsed
		raid.elapsed = foe.next+.1
		_orc_contact(foe,sound,stone)
	rocks.clear()

func _rewards() -> void:
	var at: Vector2 = g.position_xz + Vector2.RIGHT*45
	g.arcade_horde.award({"id":"orc","type":"orc","family":"orc","at":at})
	_expect()
	g.arcade_horde.award({"id":"mage","type":"mage","family":"mage","at":at})
	_expect()
	var xp: Node = g.experience
	xp.xp = xp.required()-xp.XP_PER_KILL
	xp.award_kill()
	_expect("level")
	_check(not xp.choose(-1),"invalid slot")
	_expect()
	_check(xp.choose(1),"choose card")
	_expect("card")
	_check(not xp.choose(1),"repeated choice")
	_expect()
	_check(xp.choose(3),"choose second card")
	_expect("card")

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	g = fort.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	g.arcade_horde.sections = 100
	_check(g.siege.begin(),"start wave")
	cursor = g.events.size()
	_barrier("wall",Vector2(-3,4),"stone")
	_tower()
	_cover("tree-0","wood_hit","tree_fall")
	# Stone cues now come from the summoned monolith in _orc().
	_check(not g.resources.has("rock-0"),"removed boulder is still live")
	_orc()
	_rewards()
	_check(heard.size()==16 and not heard.has("coin"),"missing cues "+str(heard.keys()))
	print("WORLD AUDIO Frontier cues=",heard.size()," errors=",errors)
	fort.queue_free()
	await process_frame
	quit(1 if errors else 0)
