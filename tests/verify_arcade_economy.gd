extends SceneTree
## --script res://tests/verify_arcade_economy.gd
## In a graphical run set EMBERWATCH_CAPTURE_DIR to an existing folder for screenshots.
const AIM = preload("res://tests/aim_fixture.gd")
const UI = preload("res://scenes/ember_ui.gd")
const SITE := Vector2(4,4)
const STEP := .025
var fort: Node3D
var g: Node3D
var raid: Node3D
var mode: Node
var errors := 0
var current_map := ""

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> bool:
	if not ok:
		errors += 1
		push_error("%s / economy / %s" % [current_map,what])
	return ok

func _open(map_id: String, empty_hand := false) -> void:
	fort._open_live(map_id,"arcade_horde")
	g = fort.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	raid = g.siege
	mode = g.arcade_horde
	var forge: Node = g.battle_forge
	if _check(forge.starter_id in [1,2,3] and forge.hand.size()==1 and
		forge.card_count(forge.starter_id)==1,"one basic starter card") and empty_hand:
		forge.clear_hand()
	g.engineering.spawn_switch.button_pressed = true
	_check(raid.begin(),"start assault")

func _key(code: Key, repair_seconds := 0.0) -> void:
	for down in [true,false]:
		var key := InputEventKey.new()
		if code==KEY_TAB: key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		root.push_input(key,true)
		if down and code==KEY_E and repair_seconds>0: g.build.tick_repair(repair_seconds)

func _use_card(id: int) -> void:
	var forge: Node = g.battle_forge
	var index: int = forge.cards.find(id)
	if not _check(index>=0,"missing card %d"%id): return
	g._update_hud()
	var page := floori(float(index)/8)
	for step in posmod(page-forge.page,forge.page_count()): _mouse(MOUSE_BUTTON_WHEEL_DOWN,0.0,true)
	_key(forge.HOTKEYS[index%8])

func _show(tag: String) -> void:
	g._update_view(STEP,true)
	g._update_hud()
	await process_frame
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	var dir := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if not dir.is_empty():
		var file := dir.path_join("economy-%s-%s.png" % [g.map_id,tag])
		_check(root.get_texture().get_image().save_png(file)==OK,"save "+tag)

func _victim(kind: String, at: Vector2) -> Dictionary:
	raid._spawn({"type":"runner" if kind=="mage" else kind,"mage":kind=="mage",
		"portal":0,"hp":1,"x":at.x,"z":at.y,"palette":"Moss"})
	raid.spawn_index += 1
	return raid.enemies.back()

func _frozen(tag: String) -> void:
	var stamp: float = g.now
	var reserve: float = g.arcade_horde.sections
	var level: int = g.experience.level
	# Temporarily let the engine drive physics, so only the real pause can stop it.
	g.set_physics_process(true)
	# Card input is armed by the monotonic clock, even on a long map-load frame.
	var until := Time.get_ticks_msec()+330
	while Time.get_ticks_msec()<until: await process_frame
	if g.experience.overlay.opened: await create_timer(.25).timeout
	g.set_physics_process(false)
	_check(paused and g.now==stamp and g.arcade_horde.sections==reserve and g.experience.level==level,
		tag+" advanced simulation or changed rewards")

func _take_pair(first: int, second: int) -> void:
	var xp: Node = g.experience
	var count: int = g.battle_forge.cards.size()
	var keys := [KEY_1,KEY_2,KEY_3,KEY_4]
	_key(keys[first])
	await create_timer(.65).timeout
	_check(paused and xp.overlay.opened and xp.picked==[first] and g.battle_forge.cards.size()==count+1,
		"first reward leaves draft open")
	_key(keys[second])
	await create_timer(.45).timeout
	_check(not paused and xp.pending==0 and g.battle_forge.cards.size()==count+2 and g.build.selected=="",
		"second reward closes draft without selecting a building")

func _axe_rewards() -> void:
	g.position_xz = SITE + Vector2.DOWN*2
	var xp: Node = g.experience
	# Three orbs cross level 2 with a remainder from the opening group.
	xp._rng.seed = 2
	# Keep all three orcs on the ordinary skin so none becomes a Crest archer.
	var expected_gain := 0
	for i in 3:
		var foe := _victim("orc",SITE+Vector2((i-1)*.65,.56))
		_check(foe.threat==2,"ordinary orc threat")
		expected_gain += xp.reward_for(foe.threat)
	var carry: int=expected_gain-xp.required()
	_check(raid.axe(0.0,&"side")==2 and raid.kills==2,"first cut stops at two bodies")
	raid.axe(0.0,&"rising")
	if not _check(raid.kills==3 and g.arcade_horde.sections==0,"three orcs / no wall payout"): return
	_check(xp.level==1 and xp.pending==0 and xp.xp==0,"no XP before arrival")
	xp.tick(2.0)
	_check(xp.level==2 and xp.xp==carry and xp.pending==1 and xp.overlay._last_gain==expected_gain,"XP after arrival")
	g._physics_process(STEP)
	if not _check(paused and xp.overlay.opened,"level draft"): return
	await _frozen("XP")
	# Seed 2 exercises a hand with the single guaranteed tower and a wall pack.
	var towers: Array[int] = []
	var boosts: Array[int] = []
	for i in xp.choices.size():
		if xp.choices[i].stat=="base": towers.append(i)
		elif xp.choices[i].stat!="walls": boosts.append(i)
	if not _check(towers.size()==1 and boosts.size()==2,"one tower, two boosts and walls"): return
	await _show("single-tower")
	# The guarantee only constrains the offer. The player can decline it.
	var first: Dictionary = xp.choices[boosts[1]].duplicate()
	var second: Dictionary = xp.choices[boosts[0]].duplicate()
	await _take_pair(boosts[1],boosts[0])
	_check(g.battle_forge.cards==[first,second] and xp.boosts==[first,second] and g.battle_forge.hand.is_empty(),
		"both boosts without the guaranteed tower")
	_key(KEY_F3)
	await _frozen("F3")
	_key(KEY_F3)
	_check(not paused and g.cam.projection==Camera3D.PROJECTION_ORTHOGONAL,"return from F3")
	_key(KEY_TAB)
	if not _check(is_instance_valid(g.battle_forge.workbench),"Tab open"): return
	await _frozen("Tab")
	_key(KEY_TAB)
	_check(not paused and g.arcade_horde.sections==0,"rewards survive pause")
	g.position_xz = SITE
	g.tick(STEP,Vector2.ZERO)
	_check(g.arcade_horde.sections==0,"walking over the corpses pays nothing extra")
	await _show("reserve")

func _repair(row: Dictionary, label: String) -> void:
	g.position_xz = Vector2(row.x,row.z)+Vector2.DOWN*1.7
	g.yaw = 0.0
	g.pitch = .68
	row.hp = int(row.max_hp/2)
	var hp: int = row.hp
	var balance: float = g.arcade_horde.sections
	g.message_until = g.now
	await _show(label+"-repair")
	var hint: String = g.crosshair.hint.get_parsed_text()
	if label=="forge":
		_check(hint.contains(g.battle_forge._rig_name(row)),"forge weapon name in repair hint")
	_check(g.crosshair.hint.visible and hint.contains("У (E)") and hint.contains("Ремонт · держать") and hint.contains(str(hp)) and hint.contains(str(row.max_hp))
		and hint.to_lower().contains("прочность") and not hint.contains("монет"),label+" HUD: "+hint)
	_key(KEY_E)
	_check(row.hp==hp and g.build.repair_id=="" and g.arcade_horde.sections==balance,label+" tap repaired or spent sections")
	_key(KEY_E,5.0)
	_check(row.hp==row.max_hp and g.arcade_horde.sections==balance,label+" free repair")
	_key(KEY_E,5.0)
	_check(row.hp==row.max_hp and g.arcade_horde.sections==balance,label+" repeat repair")
	row.hp = 0
	_key(KEY_E,5.0)
	_check(row.hp==0 and g.arcade_horde.sections==balance,label+" ruined structure")
	row.hp = row.max_hp

func _wall() -> void:
	g.position_xz = Vector2(1,9.3)
	g.yaw = 0.0
	g.pitch = .43
	g.message_until = g.now
	_key(KEY_2)
	g._update_view(STEP,true)
	g.build.preview()
	await _show("wall")
	_check(g.build.selected=="wall" and g.prompt.text.contains(mode.section_label()),"2 selects stone wall")
	g.arcade_horde.sections = 0
	_check(mode.place("wall",g.build.aim_point())=="" and g.arcade_horde.sections==0 and g.build.records.is_empty(),"empty stock blocks placement")
	mode.grant_sections(5)
	_mouse(MOUSE_BUTTON_LEFT,3.0)
	if not _check(g.build.records.size()==1 and g.arcade_horde.sections==4,"wall spent one of five sections"): return
	var row: Dictionary = g.build.records.values()[0]
	_check(row.type=="wall","stone wall")
	_check(mode.place("wall",Vector2(row.x,row.z))=="" and g.arcade_horde.sections==4,"duplicate charged")
	_check(g.build.selected=="wall","wall selection lost after placement")
	_mouse(MOUSE_BUTTON_RIGHT)
	_check(g.build.selected=="" and not g.build.ghost.visible,"cancel wall preview before repair")
	await _repair(row,"wall")
	_check(g.arcade_horde.sections==4,"wall repair changed reserve")

func _quarter_scroll(button: MouseButton) -> void:
	for i in 6:
		_mouse(button)

func _same_edge(a: Array, b: Array) -> bool:
	var start := Vector2(a[0],a[1])
	var end := Vector2(a[2],a[3])
	var other_start := Vector2(b[0],b[1])
	var other_end := Vector2(b[2],b[3])
	return (start.is_equal_approx(other_start) and end.is_equal_approx(other_end)) or (
		start.is_equal_approx(other_end) and end.is_equal_approx(other_start))

func _barrier_chain(map_id: String, kind: String, key: Key, price: int) -> void:
	_open(map_id)
	var b: Node3D = g.build
	g.arcade_horde.sections = 3*price
	var distance: float = g.distance
	_key(key)
	var views: Array = []
	for quarter in 4:
		var row: Dictionary = b.snap(kind,SITE,b.rotation_index)
		views.append(row)
		b.preview()
		g._update_hud()
		_check(is_equal_approx(b.rotation_index,quarter) and is_zero_approx(angle_difference(row.yaw,quarter*PI*.5)),
			kind+" orientation "+str(quarter))
		_check(is_zero_approx(angle_difference(b.ghost.rotation.y,-row.yaw)) and
			g.prompt.text.get_slice("·",0).strip_edges().ends_with(" %d°"%(90*quarter)),
			kind+" preview "+str(quarter))
		_quarter_scroll(MOUSE_BUTTON_WHEEL_DOWN)
	_check(is_equal_approx(g.distance,distance) and is_zero_approx(b.rotation_index),"rotation wraps without zoom")
	_check(_same_edge(b.shape(views[0]),b.shape(views[2])) and _same_edge(b.shape(views[1]),b.shape(views[3])) and
		not _same_edge(b.shape(views[0]),b.shape(views[1])),kind+" grid and collision edges")
	_quarter_scroll(MOUSE_BUTTON_WHEEL_UP)
	_check(is_equal_approx(b.rotation_index,3.0),"reverse rotation wraps")
	_key(KEY_R)
	_check(is_zero_approx(b.rotation_index),"R and wheel share orientation")
	_quarter_scroll(MOUSE_BUTTON_WHEEL_UP)
	_quarter_scroll(MOUSE_BUTTON_WHEEL_UP)
	_check(is_equal_approx(b.rotation_index,2.0) and is_equal_approx(g.distance,distance),"rotation without zoom")
	g.yaw = 0.0
	g.pitch = .43
	for i in 3:
		g.position_xz = Vector2(1+2*i,9.3)
		g._update_view(STEP,true)
		b.preview()
		_mouse(MOUSE_BUTTON_LEFT,3.0)
		if not _check(b.records.size()==i+1 and g.arcade_horde.sections==price*(2-i),"chain cost and count %d: %s"%[i,g.message]): return
		var placed: Dictionary = b.records.values().back()
		_check(placed.type==kind and b.selected==kind and is_equal_approx(b.rotation_index,2.0) and b.ghost.visible and
			is_zero_approx(angle_difference(placed.node.rotation.y,PI)),"chain keeps facing and preview")
		if i==0:
			_mouse(MOUSE_BUTTON_LEFT)
			_check(b.records.size()==1 and g.arcade_horde.sections==2*price and b.selected==kind,"occupied edge during chain")
	b.preview()
	_mouse(MOUSE_BUTTON_LEFT)
	_check(b.last_hint.contains("Нет секций") and b.selected==kind and b.records.size()==3 and
		g.arcade_horde.sections==0 and not g.melee_held and not g.melee_queued,"unfunded click keeps build mode")
	g.engineering.lab.grant("sections",price)
	g.position_xz = Vector2(7,9.3)
	g.tick(.1,Vector2.ZERO)
	g._update_view(STEP,true)
	b.preview()
	await _show(kind+"-chain")
	_check(b.last_hint=="" and g.readout.text.contains(mode.section_label()) and g.prompt.text.contains(mode.section_label()),kind+" preview resumed after grant")
	_mouse(MOUSE_BUTTON_RIGHT)
	_check(b.selected=="" and not b.ghost.visible and b.records.size()==3,"right click keeps placed sections")
	_mouse(MOUSE_BUTTON_WHEEL_DOWN)
	_check(g.distance>distance,"cancel restores zoom")
	_key(key)
	_quarter_scroll(MOUSE_BUTTON_WHEEL_UP)
	var aim := Vector2(6,5)
	# Aim the camera through the center of the perpendicular section.
	g.position_xz = aim + Vector2.DOWN*5.3
	g.pitch = atan2(2.35+g.ground(g.position_xz)-g.ground(aim),5.3)
	g._update_view(STEP,true)
	b.preview()
	_check(is_equal_approx(b.rotation_index,1.0) and b.cursor.distance_to(aim)<.25 and b.last_hint=="","corner preview at crosshair")
	_mouse(MOUSE_BUTTON_LEFT,3.0)
	var corner: Dictionary = b.records.values().back()
	_check(b.records.size()==4 and g.arcade_horde.sections==0 and b.selected==kind and
		_same_edge(b.shape(corner),[6.0,4.0,6.0,6.0]),"fourth section snapped perpendicular at corner")
	_mouse(MOUSE_BUTTON_RIGHT)
	_mouse(MOUSE_BUTTON_WHEEL_UP)
	_check(fort.session==g and not paused and b.selected=="" and is_equal_approx(g.distance,distance),"right click cancels and restores zoom")

func _forge() -> void:
	# Develop a ballista into its lightning form for a lethal hit.
	var forge: Node = g.battle_forge
	forge.clear_hand()
	forge.grant_card(1)
	forge.grant_card(14)
	g.position_xz = SITE + Vector2.DOWN*5.3
	g.yaw = 0.0
	g.pitch = .43
	g._update_view(STEP,true)
	_use_card(1)
	if not _check(not paused and forge.pending.get("id",0)==1,"preview ballista"): return
	var zoom: float = g.distance
	_quarter_scroll(MOUSE_BUTTON_WHEEL_UP)
	g.build.preview()
	await _show("forge-turn")
	_check(is_equal_approx(g.distance,zoom) and g.prompt.text.contains("270°") and g.build.last_hint=="","rotate forge preview")
	var facing: float = g.build.ghost.rotation.y
	_mouse(MOUSE_BUTTON_LEFT)
	if not _check(forge.pending.is_empty() and g.build.records.size()==2 and g.arcade_horde.sections==4
		and forge.base_count("turret")==0 and forge.card_count(14)==1,"placement spends only the tower card"): return
	var row: Dictionary = g.build.records.values().back()
	g.position_xz = Vector2(row.x,row.z) + Vector2.DOWN*2
	g.yaw = 0.0
	g.pitch = .68
	g._update_view(STEP,true)
	g._update_hud()
	for level in [2,3]:
		if not _check(preload("res://tests/tower_fixture.gd").upgrade(forge,row.id) and forge.LEVELS.level(row.forge_id)==level
			and g.arcade_horde.sections==4 and forge.card_count(14)==1,"only spend a level card"): return
	_check(is_zero_approx(angle_difference(facing, PI*.5)) and is_zero_approx(angle_difference(row.node.rotation.y, facing)), "upgrade kept preview yaw")
	# Seed funds only after testing the ordinary kill / wall / repair balance.
	g.arcade_horde.sections = 100
	g._update_hud()
	_check(g.build.focused_id==row.id and g.crosshair.hint.visible and
		not g.crosshair.hint.get_parsed_text().contains("урона"),"unexpected forge damage in focus")
	_key(KEY_Z)
	_check(row.get("branch","")=="power" and g.arcade_horde.sections==100,"forge branch")
	var hand: Dictionary = forge.hand.duplicate()
	var boosts: Array = g.experience.boosts.duplicate(true)
	await _repair(row,"forge")
	_check(row.forge_id==6 and forge.LEVELS.level(row.forge_id)==3 and row.branch=="power" and
		not row.forge_alternate and hand==forge.hand and boosts==g.experience.boosts,"forge loadout changed")
	var balance: float = g.arcade_horde.sections
	g.experience._rng.seed = 7
	var mage := _victim("mage",SITE+Vector2.RIGHT*3)
	g.experience.xp = g.experience.required() - g.experience.reward_for(mage.threat)
	_check(AIM.face(row,mage),"aim before forged tower kill")
	forge.combat.launch(row,mage)
	for i in 12:
		raid.elapsed += STEP
		forge.combat.tick()
	if not _check(mage.hp==0 and g.arcade_horde.sections==balance,"mage did not award wall sections"): return
	_check(mage.threat==3 and g.experience.level==2,"forge XP in flight")
	await _show("forge-kill")
	g.experience.tick(2.0)
	_check(g.experience.level==3 and g.experience.xp==0,"forge XP absorbed")
	g._physics_process(STEP)
	await _frozen("forge kill level")
	var rewards: Array = g.experience.choices
	for i in [1,3]:
		var reward: Dictionary = rewards[i]
		if reward.stat=="base":
			var key: String = forge.card_key(reward.tower)
			hand[key] = hand.get(key,0)+1
		elif reward.stat=="walls":
			balance+=reward.count
		else:
			_check(g.experience.valid_boost(reward),"valid upgrade")
			boosts.append(reward)
	await _take_pair(1,3)
	_check(g.experience.boosts==boosts and g.arcade_horde.sections==balance and forge.hand==hand,
		"both rewards applied once")
	forge.clear_hand()

func _ordinary_tower() -> void:
	var pos := Vector2(-4,4)
	g.position_xz = pos + Vector2.DOWN*5.3
	g.yaw = 0.0
	g.pitch = .43
	g._update_view(STEP,true)
	var forge: Node = g.battle_forge
	var before: float = g.arcade_horde.sections
	var count: int = g.build.records.size()
	var zoom: float = g.distance
	g.select_build_slot(2)
	_check(before>0 and forge.pending.is_empty() and g.build.selected==""
		and g.message==forge.NO_CARD and mode.place("turret",pos)=="" and g.arcade_horde.sections==before
		and g.build.records.size()==count,"reserve cannot purchase a tower without a card")
	forge.grant_base("turret")
	_use_card(1)
	_quarter_scroll(MOUSE_BUTTON_WHEEL_UP)
	g.build.preview()
	await _show("card-turn")
	_check(forge.pending.get("id")==1 and forge.base_count("turret")==1 and is_equal_approx(g.distance,zoom)
		and g.prompt.text.contains("180°") and g.prompt.text.contains("Z Мощь") and not g.prompt.text.contains("монет"),"rotate card preview")
	_mouse(MOUSE_BUTTON_LEFT)
	if not _check(g.build.records.size()==count+1 and g.arcade_horde.sections==before and forge.base_count("turret")==0,"ordinary ballista costs one card"): return
	var row: Dictionary = g.build.records.values().back()
	_check(row.type=="turret" and row.forge_id==1 and is_zero_approx(angle_difference(row.node.rotation.y,PI)),"card placement yaw")
	_mouse(MOUSE_BUTTON_WHEEL_DOWN)
	_check(g.distance>zoom and g.build.selected=="","placement restores zoom")
	_mouse(MOUSE_BUTTON_WHEEL_UP)
	await _repair(row,"ballista")
	var balance: float = g.arcade_horde.sections
	var enemy := _victim("champion",pos+Vector2.DOWN*3)
	var expected_xp: int = g.experience.xp + g.experience.reward_for(enemy.threat)
	_check(AIM.face(row,enemy),"aim before ballista kill")
	raid._shot(row,enemy,false)
	for i in 30: raid.arcade_volley.tick(STEP)
	if not _check(enemy.hp==0,"ordinary ballista failed to land the killing blow"): return
	raid._damage(enemy,9,pos,false)
	if not _check(g.arcade_horde.sections==balance,"late hit changed section count"): return
	g.experience.tick(2.0)
	_check(enemy.threat==4 and g.experience.level==3 and g.experience.xp==expected_xp,"ordinary tower XP once")
	raid.elapsed=mode.PRESSURE.ACTIVE_SECONDS-.01
	raid.tick(STEP)
	_check(raid.phase=="wave" and raid.wave==1 and mode.break_left>0 and g.arcade_horde.sections==balance,
		"break preserves stock")

func _mouse(button: MouseButton, hold:=0.0, shift:=false) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = button
	click.shift_pressed=shift
	click.pressed = true
	g._unhandled_input(click)
	if hold>0: g.build.tick_wall(hold)
	click.pressed = false
	g._input(click)

func _reward_towers(map_id: String) -> void:
	_open(map_id,true)
	var forge: Node = g.battle_forge
	var xp: Node = g.experience
	var bases := ["turret","catapult","cannon"]
	g.arcade_horde.sections = 0
	g.tick(.1,Vector2.ZERO)
	g._update_hud()
	_check(g.readout.text.contains("×0"),"empty reserve on HUD")
	for kind in bases:
		g.select_build_slot(g.BUILD_SLOTS.find(kind))
		_check(g.build.selected=="" and forge.pending.is_empty() and g.message==forge.NO_CARD
			and g.build_slot_price(g.BUILD_SLOTS.find(kind))=="Нет карты","no preview without "+kind)
	xp._rng.seed = 430
	var placed := 0
	for i in 200:
		if bases.is_empty(): break
		forge.clear_hand()
		xp.xp = xp.required() - xp.XP_PER_KILL
		xp.award_kill()
		var slot: int = xp.choices.find_custom(func(card): return card.stat=="base" and card.tower<=3 and bases.has(card.kind))
		if slot<0:
			for j in xp.choices.size():
				if xp.choices[j].stat != "walls": xp.choose(j)
				if not xp.pending: break
			continue
		var kind: String = xp.choices[slot].kind
		var card: String = forge.BASES.find_key(kind)
		var build_slot: int = g.BUILD_SLOTS.find(kind)
		g._physics_process(STEP)
		await create_timer(.48).timeout
		if not _check(paused and xp.overlay.opened,"reward modal for "+kind): return
		if placed==0: await _show("base-card")
		var second: int = xp.choices.find_custom(func(c): return c.stat!="walls" and c!=xp.choices[slot])
		await _take_pair(slot,second)
		if not _check(not paused and forge.hand.get(card,0)==1,"collect "+kind): return
		_check(g.build.selected=="" and forge.pending.is_empty() and g.build_slot_price(g.BUILD_SLOTS.find(kind))=="Карта ×1","card choice leaked into construction or missed HUD")
		g.position_xz = Vector2([4,-4,8][placed],9.3)
		g.yaw = 0.0
		g.pitch = .43
		g._update_view(STEP,true)
		_use_card(forge.CHASSIS[kind])
		g.build.preview()
		g._update_hud()
		if not _check(forge.pending.get("type")==kind and g.build.last_hint=="" and g.prompt.text.contains("Z Мощь") and not g.prompt.text.contains("монет"),
			kind+" card preview at zero balance: "+g.prompt.text): return
		if placed==0: await _show("free-preview")
		_mouse(MOUSE_BUTTON_RIGHT)
		_check(forge.pending.is_empty() and forge.hand[card]==1,"cancel used reward")
		_use_card(forge.CHASSIS[kind])
		_key(KEY_R)
		g.build.preview()
		var facing: float = g.build.ghost.rotation.y
		_mouse(MOUSE_BUTTON_LEFT)
		placed += 1
		if not _check(g.build.records.size()==placed and forge.hand[card]==0 and forge.pending.is_empty()
			and g.arcade_horde.sections==0 and g.build.records.values().back().forge_id==forge.CHASSIS[kind],
			"free placement of "+kind): return
		_check(is_zero_approx(angle_difference(facing, -placed*PI*.5)) and
			is_zero_approx(angle_difference(g.build.records.values().back().node.rotation.y,facing)),kind+" card kept preview yaw")
		g.select_build_slot(build_slot)
		g.build.preview()
		_check(forge.pending.is_empty() and g.build.selected=="" and g.message==forge.NO_CARD,"spent card reused")
		# Looking at a tower must not supply a card or change the next preview.
		_key(KEY_TAB)
		forge.workbench.select_tower(forge.CHASSIS[kind])
		_key(KEY_TAB)
		_check(forge.base_count(kind)==0,"tower book issued "+kind)
		forge.grant_base(kind)
		g.select_build_slot(build_slot)
		_mouse(MOUSE_BUTTON_LEFT)
		_check(g.build.records.size()==placed and forge.hand[card]==1 and g.arcade_horde.sections==0
			and not forge.pending.is_empty(),"occupied space spent "+kind)
		_mouse(MOUSE_BUTTON_RIGHT)
		_check(g.build.selected=="" and forge.pending.is_empty() and forge.hand[card]==1,"cancel occupied preview of "+kind)
		bases.erase(kind)
	_check(bases.is_empty(),"missing base card types")

func _infinite_sections(map_id: String) -> void:
	_open(map_id,true)
	g.arcade_horde.sections = 0
	g.position_xz = SITE + Vector2.DOWN*2
	var toggle: CheckButton = g.engineering.sections_switch
	_check(not mode.infinite_sections and not toggle.button_pressed,"infinite sections default")
	_key(KEY_2)
	g.build.preview()
	_check(g.build.last_hint.contains("Нет секций"),"wall preview before F3")
	_key(KEY_F3)
	_check(paused and g.engineering.opened,"F3 sections panel")
	toggle.button_pressed = true
	_key(KEY_F3)
	g.tick(.1,Vector2.ZERO)
	g.build.preview()
	await _show("infinite-sections")
	_check(not paused and mode.infinite_sections and g.readout.text.contains("∞"),"infinite sections HUD")
	_check(g.build.selected=="wall" and not g.build.last_hint.contains("Нет секций"),"stale price after F3")
	var wall: String = mode.place("wall",SITE)
	if not _check(wall!="" and g.arcade_horde.sections==0,"wall with empty reserve"): return
	_check(mode.place("wall",SITE)=="" and g.build.records.size()==1,"infinite sections bypassed occupancy")
	_mouse(MOUSE_BUTTON_RIGHT)
	var pos := Vector2(-4,4)
	g.position_xz = pos + Vector2.DOWN*2
	var forge: Node = g.battle_forge
	_check(mode.place("turret",pos)=="" and forge.place_base("turret",pos)=="" and g.build.records.size()==1,"infinite sections bypassed tower cards")
	forge.grant_base("turret")
	var id: String = forge.place_base("turret",pos)
	if not _check(id!="" and g.arcade_horde.sections==0 and forge.base_count("turret")==0,"infinite sections still spends a card"): return
	var rig: Dictionary = g.build.records[id]
	g.yaw = 0.0
	g.pitch = .68
	rig.hp -= 1
	g._update_view(STEP,true)
	g._update_hud()
	_check(g.crosshair.hint.get_parsed_text().contains("Ремонт · держать"),"infinite sections repair hint")
	_key(KEY_E,5.0)
	_check(rig.hp==rig.max_hp and g.arcade_horde.sections==0,"repair with empty reserve")
	g._update_hud()
	_check(g.build.focused_id==id and g.crosshair.hint.visible and g.crosshair.hint.text.contains("Баллиста"),"upgrade target after repair")
	_key(KEY_X)
	_check(rig.get("branch","")=="control" and g.arcade_horde.sections==0,"upgrade with empty reserve")

	# Real credits must still be there after disabling the expenditure override.
	var foe := _victim("champion",SITE+Vector2.DOWN*4)
	raid._damage(foe,5,Vector2.ZERO,false)
	_check(g.arcade_horde.sections==0,"kills do not grant free sections")
	_key(KEY_F3)
	_check(toggle.button_pressed,"sections toggle lost across panel openings")
	_check(g.engineering.lab.grant("sections",2)==2 and g.arcade_horde.sections==2,"F3 credit under infinite sections")
	toggle.button_pressed = false
	_key(KEY_F3)
	g.tick(.1,Vector2.ZERO)
	g._update_hud()
	_check(not mode.infinite_sections and g.readout.text.contains("×2") and g.arcade_horde.sections==2,"normal reserve restored")
	g.arcade_horde.sections = 0
	_key(KEY_2)
	g.build.preview()
	_check(g.build.last_hint.contains("Нет секций"),"empty stock check after F3")
	_mouse(MOUSE_BUTTON_RIGHT)
	g.position_xz = pos + Vector2.DOWN*2
	rig.hp -= 1
	g._update_view(STEP,true)
	g._update_hud()
	_key(KEY_E,5.0)
	_check(rig.hp==rig.max_hp and g.arcade_horde.sections==0,"free repair after F3")
	g.arcade_horde.sections = 0
	rig.hp -= 1
	g._update_hud()
	_check(not g.crosshair.hint.text.contains(UI.DANGER.to_html(false)),"empty reserve disabled repair hint")
	_key(KEY_E,5.0)
	_check(rig.hp==rig.max_hp and g.arcade_horde.sections==0,"free repair without infinite sections")

func _distant_kills(map_id: String) -> void:
	_open(map_id)
	var reserve: float = g.arcade_horde.sections
	g.position_xz = SITE + Vector2.DOWN*25
	g.air = 1.0
	var enemy := _victim("champion",SITE)
	raid._damage(enemy,5,Vector2.ZERO,false)
	_check(g.arcade_horde.sections==reserve,"distant kill cannot grant a section")
	g._update_hud()
	_check(g.readout.text==mode.section_label(),"immediate reserve feedback")
	g.now += 30.0
	g.air = 0.0
	g.position_xz = SITE
	g.tick(STEP,Vector2.ZERO)
	_check(g.arcade_horde.sections==reserve,"no pickup or expiry after waiting")
	_check(not g.events.any(func(e): return e.kind=="arcadeCoin"),"retired currency event")

func _roster_loot(map_id: String) -> void:
	_open(map_id)
	var balance: float = g.arcade_horde.sections
	var runner := _victim("runner",SITE)
	raid._damage(runner,5,Vector2.ZERO,false)
	_check(g.arcade_horde.sections==balance,"runner grants XP only")
	var total: int = mode.total_kills
	# Bestiary enemies reuse orc and runner bodies but have their own threat.
	var roster: Dictionary = mode.PRESSURE.THREATS.UNITS
	for skin in roster:
		var unit: Dictionary = roster[skin]
		mode.award({"id":skin,"type":unit.type,"family":unit.type,"bestiary":skin,"threat":unit.threat,"at":SITE})
		total += 1
		_check(g.arcade_horde.sections==balance and mode.total_kills==total,"record kill only for "+skin)

func _cleanup(map_id: String, outcome: String) -> void:
	_open(map_id)
	var enemy := _victim("champion",SITE)
	raid._damage(enemy,5,Vector2.ZERO,false)
	if not _check(g.arcade_horde.sections==0 and g.experience.orbs.flights.size()==1,"unexpected section or missing orb before "+outcome): return
	if outcome=="restart":
		_key(KEY_BACKSPACE)
		await process_frame
		await process_frame
		_check(fort.session!=g and fort.session.arcade_horde.total_kills==0 and
			fort.session.arcade_horde.sections==0 and fort.session.experience.level==1 and
			fort.session.experience.orbs.flights.is_empty(),"restart")
	else:
		raid.fire = 0
		raid.tick(STEP)
		_check(raid.phase==outcome and g.arcade_horde.sections==0,outcome+" preserves stock")
		_check(g.experience.xp==0 and g.experience.orbs.flights.is_empty(),"orbs after defeat")
		await process_frame

func _run() -> void:
	fort = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	preload("res://scenes/language.gd").select("ru")
	await process_frame
	for map_id in [preload("res://scenes/main_mode.gd").MAP_ID]:
		current_map = map_id
		var before := errors
		_open(map_id,true)
		await _axe_rewards()
		if errors==before: await _wall()
		if errors==before: await _forge()
		if errors==before: await _ordinary_tower()
		if errors==before: await _reward_towers(map_id)
		await _barrier_chain(map_id,"wall",KEY_2,1)
		await _infinite_sections(map_id)
		_distant_kills(map_id)
		_roster_loot(map_id)
		for result in ["lose","restart"]: await _cleanup(map_id,result)
		fort._leave_live()
		await process_frame
		print("ARCADE ECONOMY ",map_id," errors=",errors-before)
	fort.queue_free()
	await process_frame
	quit(1 if errors else 0)
