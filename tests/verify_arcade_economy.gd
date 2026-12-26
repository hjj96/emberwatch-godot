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
	for step in posmod(page-forge.page,forge.page_count()): _mouse(MOUSE_BUTTON_WHEEL_DOWN)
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
	var count: int = mode.drops.size()
	var expiry: float = mode.drops[0].expires
	var coin_at: Vector2 = mode.drops[0].at
	# Temporarily let the engine drive physics, so only the real pause can stop it.
	g.set_physics_process(true)
	# Card input is armed by the monotonic clock, even on a long map-load frame.
	var until := Time.get_ticks_msec()+330
	while Time.get_ticks_msec()<until: await process_frame
	if g.experience.overlay.opened: await create_timer(.25).timeout
	g.set_physics_process(false)
	_check(paused and g.now==stamp and mode.drops.size()==count and mode.drops[0].expires==expiry
		and mode.drops[0].at==coin_at,
		tag+" advanced coin clock")

func _axe_and_pickup() -> void:
	g.position_xz = SITE + Vector2.DOWN*2
	var xp: Node = g.experience
	# Stage a nearly full bar so the third kill and a level coincide.
	xp._rng.seed = 7 # Third reward is the ballista used in the forge below.
	# Keep all three orcs on the ordinary skin so none becomes a Crest archer.
	var expected_gain := 0
	for i in 3:
		var foe := _victim("orc",SITE)
		_check(foe.threat==2,"ordinary orc threat")
		expected_gain += xp.reward_for(foe.threat)
	xp.xp = xp.required() - expected_gain
	raid.axe(0.0)
	if not _check(raid.kills==3 and mode.drops.size()==3 and g.progress.coins==18,"three orcs / deferred credit"): return
	for drop in mode.drops:
		_check(drop.at==SITE and drop.value==1 and is_equal_approx(drop.expires-g.now,20.0),"position, value and lifetime")
		if DisplayServer.get_name()!="headless":
			_check(is_instance_valid(drop.get("node")) and drop.node.is_visible_in_tree(),"visible coin")
	_check(xp.level==2 and xp.xp==0 and xp.pending==1 and xp.overlay._last_gain==expected_gain,"immediate XP from axe")
	g._physics_process(STEP)
	if not _check(paused and xp.overlay.opened,"level draft"): return
	await _frozen("XP")
	_key(KEY_3)
	await create_timer(.4).timeout
	_check(not paused and xp.pending==0 and g.build.selected=="","3 selected reward, not ballista: %s %d %s focus=%s"%[paused,xp.pending,g.build.selected,g.play_focused])
	_check(g.battle_forge.base_count("turret")==1,"ballista from first level reward")
	_key(KEY_F3)
	await _frozen("F3")
	_key(KEY_F3)
	_check(not paused and g.cam.projection==Camera3D.PROJECTION_ORTHOGONAL,"return from F3")
	await _show("drop")
	_key(KEY_TAB)
	if not _check(is_instance_valid(g.battle_forge.workbench),"Tab open"): return
	await _frozen("Tab")
	_key(KEY_TAB)
	_check(not paused and g.progress.coins==18,"no credit on pause")
	g.position_xz = SITE
	g.tick(STEP,Vector2.ZERO)
	mode.collect()
	_check(g.progress.coins==21 and mode.drops.is_empty(),"one coin per orc, each collected once")
	await _show("pickup")

func _repair(row: Dictionary, label: String) -> void:
	g.position_xz = Vector2(row.x,row.z)+Vector2.DOWN*1.7
	g.yaw = 0.0
	g.pitch = .68
	row.hp = int(row.max_hp/2)
	var hp: int = row.hp
	var balance: float = g.progress.coins
	g.message_until = g.now
	await _show(label+"-repair")
	var hint: String = g.crosshair.hint.get_parsed_text()
	if label=="forge":
		_check(hint.contains(g.battle_forge._rig_name(row)),"forge weapon name in repair hint")
	_check(g.crosshair.hint.visible and hint.contains("У (E)") and hint.contains("Ремонт · держать") and hint.contains(str(hp)) and hint.contains(str(row.max_hp))
		and hint.to_lower().contains("прочность") and not hint.contains("монет"),label+" HUD: "+hint)
	_key(KEY_E)
	_check(row.hp==hp and g.build.repair_id=="" and g.progress.coins==balance,label+" tap repaired or spent coins")
	_key(KEY_E,5.0)
	_check(row.hp==row.max_hp and g.progress.coins==balance,label+" free repair")
	_key(KEY_E,5.0)
	_check(row.hp==row.max_hp and g.progress.coins==balance,label+" repeat repair")
	row.hp = 0
	_key(KEY_E,5.0)
	_check(row.hp==0 and g.progress.coins==balance,label+" ruined structure")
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
	_check(g.build.selected=="wall" and g.prompt.text.contains("9 монет"),"2 selects wall priced at 9")
	g.progress.coins = 8
	_check(mode.place("wall",g.build.aim_point())=="" and g.progress.coins==8 and g.build.records.is_empty(),"unaffordable wall")
	g.progress.coins = 19
	_mouse(MOUSE_BUTTON_LEFT,3.0)
	if not _check(g.build.records.size()==1 and g.progress.coins==10,"wall bought for 9"): return
	var row: Dictionary = g.build.records.values()[0]
	_check(row.type=="wall","stone wall")
	_check(mode.place("wall",Vector2(row.x,row.z))=="" and g.progress.coins==10,"duplicate charged")
	_check(g.build.selected=="wall","wall selection lost after purchase")
	_mouse(MOUSE_BUTTON_RIGHT)
	_check(g.build.selected=="" and not g.build.ghost.visible,"cancel wall preview before repair")
	await _repair(row,"wall")
	_check(g.progress.coins==10,"wall repair changed wallet")

func _quarter_scroll(kind: String, button: MouseButton) -> void:
	for i in (1 if kind=="fence" else 6):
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
	g.progress.coins = 3*price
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
		_quarter_scroll(kind,MOUSE_BUTTON_WHEEL_DOWN)
	_check(is_equal_approx(g.distance,distance) and is_zero_approx(b.rotation_index),"rotation wraps without zoom")
	_check(_same_edge(b.shape(views[0]),b.shape(views[2])) and _same_edge(b.shape(views[1]),b.shape(views[3])) and
		not _same_edge(b.shape(views[0]),b.shape(views[1])),kind+" grid and collision edges")
	_quarter_scroll(kind,MOUSE_BUTTON_WHEEL_UP)
	_check(is_equal_approx(b.rotation_index,3.0),"reverse rotation wraps")
	_key(KEY_R)
	_check(is_zero_approx(b.rotation_index),"R and wheel share orientation")
	_quarter_scroll(kind,MOUSE_BUTTON_WHEEL_UP)
	_quarter_scroll(kind,MOUSE_BUTTON_WHEEL_UP)
	_check(is_equal_approx(b.rotation_index,2.0) and is_equal_approx(g.distance,distance),"rotation without zoom")
	g.yaw = 0.0
	g.pitch = .43
	for i in 3:
		g.position_xz = Vector2(1+2*i,9.3)
		g._update_view(STEP,true)
		b.preview()
		_mouse(MOUSE_BUTTON_LEFT,3.0 if kind=="wall" else 0.0)
		if not _check(b.records.size()==i+1 and g.progress.coins==price*(2-i),"chain cost and count %d: %s"%[i,g.message]): return
		var placed: Dictionary = b.records.values().back()
		_check(placed.type==kind and b.selected==kind and is_equal_approx(b.rotation_index,2.0) and b.ghost.visible and
			is_zero_approx(angle_difference(placed.node.rotation.y,PI)),"chain keeps facing and preview")
		if i==0:
			_mouse(MOUSE_BUTTON_LEFT)
			_check(b.records.size()==1 and g.progress.coins==2*price and b.selected==kind,"occupied edge during chain")
	b.preview()
	_mouse(MOUSE_BUTTON_LEFT)
	_check(b.last_hint.contains("Не хватает") and b.selected==kind and b.records.size()==3 and
		g.progress.coins==0 and not g.melee_held and not g.melee_queued,"unfunded click keeps build mode")
	g.engineering.lab.grant("coins",price)
	g.position_xz = Vector2(7,9.3)
	g.tick(.1,Vector2.ZERO)
	g._update_view(STEP,true)
	b.preview()
	await _show(kind+"-chain")
	_check(b.last_hint=="" and g.readout.text.contains(UI.coins(price)) and g.prompt.text.contains(UI.coins(price)),kind+" preview resumed after grant")
	_mouse(MOUSE_BUTTON_RIGHT)
	_check(b.selected=="" and not b.ghost.visible and b.records.size()==3,"right click keeps placed sections")
	_mouse(MOUSE_BUTTON_WHEEL_DOWN)
	_check(g.distance>distance,"cancel restores zoom")
	_key(key)
	_quarter_scroll(kind,MOUSE_BUTTON_WHEEL_UP)
	var aim := Vector2(6,5)
	# Aim the camera through the center of the perpendicular section.
	g.position_xz = aim + Vector2.DOWN*5.3
	g.pitch = atan2(2.35+g.ground(g.position_xz)-g.ground(aim),5.3)
	g._update_view(STEP,true)
	b.preview()
	_check(is_equal_approx(b.rotation_index,1.0) and b.cursor.distance_to(aim)<.25 and b.last_hint=="","corner preview at crosshair")
	_mouse(MOUSE_BUTTON_LEFT,3.0 if kind=="wall" else 0.0)
	var corner: Dictionary = b.records.values().back()
	_check(b.records.size()==4 and g.progress.coins==0 and b.selected==kind and
		_same_edge(b.shape(corner),[6.0,4.0,6.0,6.0]),"fourth section snapped perpendicular at corner")
	_mouse(MOUSE_BUTTON_RIGHT)
	_mouse(MOUSE_BUTTON_WHEEL_UP)
	_check(fort.session==g and not paused and b.selected=="" and is_equal_approx(g.distance,distance),"right click cancels and restores zoom")

func _forge() -> void:
	# Fuse the XP ballista with lightning for a lethal hit. Fire only marks.
	var forge: Node = g.battle_forge
	forge.grant_card(14)
	g.position_xz = SITE + Vector2.DOWN*5.3
	g.yaw = 0.0
	g.pitch = .43
	g._update_view(STEP,true)
	_use_card(1)
	if not _check(not paused and forge.pending.get("id",0)==1,"preview XP ballista"): return
	var zoom: float = g.distance
	_quarter_scroll("turret",MOUSE_BUTTON_WHEEL_UP)
	g.build.preview()
	await _show("forge-turn")
	_check(is_equal_approx(g.distance,zoom) and g.prompt.text.contains("270°") and g.build.last_hint=="","rotate forge preview")
	var facing: float = g.build.ghost.rotation.y
	_mouse(MOUSE_BUTTON_LEFT)
	if not _check(forge.pending.is_empty() and g.build.records.size()==2 and g.progress.coins==10
		and forge.base_count("turret")==0 and forge.card_count(14)==1,"placement spends only the XP card"): return
	var row: Dictionary = g.build.records.values().back()
	g.position_xz = Vector2(row.x,row.z) + Vector2.DOWN*2
	g.yaw = 0.0
	g.pitch = .68
	g._update_view(STEP,true)
	g._update_hud()
	if not _check(forge.fuse(row.id,14) and row.forge_id==6 and forge.card_count(14)==0
		and g.progress.coins==10 and row.fusion_depth==1,"fusion spends only the lightning cannon"): return
	_check(is_zero_approx(angle_difference(facing, PI*.5)) and is_zero_approx(angle_difference(row.node.rotation.y, facing)), "fusion kept preview yaw")
	# Seed funds only after testing the ordinary kill / wall / repair balance.
	g.progress.coins = 100
	g._update_hud()
	_check(g.build.focused_id==row.id and g.crosshair.hint.visible and
		not g.crosshair.hint.get_parsed_text().contains("урона"),"unexpected forge damage in focus")
	_key(KEY_Z)
	_check(row.get("branch","")=="power" and g.progress.coins==100-mode.UPGRADE[row.type],"forge branch")
	var hand: Dictionary = forge.hand.duplicate()
	var boosts: Array = g.experience.boosts.duplicate(true)
	await _repair(row,"forge")
	_check(row.forge_id==6 and row.fusion_depth==1 and row.branch=="power" and
		not row.forge_alternate and hand==forge.hand and boosts==g.experience.boosts,"forge loadout changed")
	var balance: float = g.progress.coins
	g.experience._rng.seed = 7 # Two tower upgrades followed by a tower.
	var mage := _victim("mage",SITE+Vector2.RIGHT*3)
	g.experience.xp = g.experience.required() - g.experience.reward_for(mage.threat)
	_check(AIM.face(row,mage),"aim before forged tower kill")
	forge.combat.launch(row,mage)
	for i in 12:
		raid.elapsed += STEP
		forge.combat.tick()
	if not _check(mage.hp==0 and mode.drops.size()==1 and mode.drops[0].value==3
		and mode.drops[0].at==mage.at and g.progress.coins==balance,"forge mage reward"): return
	_check(mage.threat==3 and g.experience.level==3 and g.experience.xp==0,"forge instant XP")
	await _show("forge-kill")
	g._physics_process(STEP)
	await _frozen("forge kill level")
	var reward: Dictionary = g.experience.choices[1]
	_check(g.experience.valid_boost(reward) and g.experience.valid_boost(g.experience.choices[0])
		and reward.stat!=g.experience.choices[0].stat and g.experience.choices[2].stat=="base",
		"second draft offers two distinct upgrades and a tower")
	_key(KEY_2)
	await create_timer(.4).timeout
	boosts.append(reward)
	_check(g.experience.boosts==boosts and g.progress.coins==balance and forge.hand==hand,
		"upgrade reward must only add its card to inventory")
	_check(not paused and g.build.selected=="","2 selected reward, not wall: %s %d %s focus=%s"%[paused,g.experience.pending,g.build.selected,g.play_focused])
	# Expiry wins even when the hero reaches the coin on its last tick.
	var expiry: float = mode.drops[0].expires
	g.now = expiry-.01
	mode.collect()
	_check(mode.drops.size()==1,"coin expired early")
	g.position_xz = mage.at
	g.now = expiry
	mode.collect()
	_check(mode.drops.is_empty() and g.progress.coins==balance,"expired coin paid")

func _ordinary_tower() -> void:
	var pos := Vector2(-4,4)
	g.position_xz = pos + Vector2.DOWN*5.3
	g.yaw = 0.0
	g.pitch = .43
	g._update_view(STEP,true)
	var forge: Node = g.battle_forge
	var before: float = g.progress.coins
	var count: int = g.build.records.size()
	var zoom: float = g.distance
	g.select_build_slot(2)
	_check(before>=mode.PRICES.turret and forge.pending.is_empty() and g.build.selected==""
		and g.message==forge.NO_CARD and mode.place("turret",pos)=="" and g.progress.coins==before
		and g.build.records.size()==count,"wallet cannot purchase a tower without a card")
	forge.grant_base("turret")
	_use_card(1)
	_quarter_scroll("turret",MOUSE_BUTTON_WHEEL_UP)
	g.build.preview()
	await _show("card-turn")
	_check(forge.pending.get("id")==1 and forge.base_count("turret")==1 and is_equal_approx(g.distance,zoom)
		and g.prompt.text.contains("180°") and g.prompt.text.contains("По карте") and not g.prompt.text.contains("монет"),"rotate card preview")
	_mouse(MOUSE_BUTTON_LEFT)
	if not _check(g.build.records.size()==count+1 and g.progress.coins==before and forge.base_count("turret")==0,"ordinary ballista costs one card"): return
	var row: Dictionary = g.build.records.values().back()
	_check(row.type=="turret" and row.forge_id==1 and is_zero_approx(angle_difference(row.node.rotation.y,PI)),"card placement yaw")
	_mouse(MOUSE_BUTTON_WHEEL_DOWN)
	_check(g.distance>zoom and g.build.selected=="","placement restores zoom")
	_mouse(MOUSE_BUTTON_WHEEL_UP)
	await _repair(row,"ballista")
	var balance: float = g.progress.coins
	var enemy := _victim("champion",pos+Vector2.DOWN*3)
	var expected_xp: int = g.experience.xp + g.experience.reward_for(enemy.threat)
	_check(AIM.face(row,enemy),"aim before ballista kill")
	raid._shot(row,enemy,false)
	for i in 30: raid.arcade_volley.tick(STEP)
	if not _check(enemy.hp==0,"ordinary ballista failed to land the killing blow"): return
	raid._damage(enemy,9,pos,false)
	if not _check(enemy.hp==0 and mode.drops.size()==1 and mode.drops[0].value==4 and
		mode.drops[0].at==enemy.at and g.progress.coins==balance,"champion drop"): return
	_check(enemy.threat==4 and g.experience.level==3 and g.experience.xp==expected_xp,"ordinary tower XP once")
	raid.elapsed=mode.PRESSURE.ACTIVE_SECONDS-.01
	raid.tick(STEP)
	_check(raid.phase=="wave" and raid.wave==1 and mode.last_bonus==7 and g.progress.coins==balance+7,"separate bonus on entering the break")
	g.position_xz = enemy.at
	mode.collect()
	mode.collect()
	_check(mode.drops.is_empty() and g.progress.coins==balance+11,"single pickup after wave")

func _mouse(button: MouseButton, hold:=0.0) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = button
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
	g.progress.coins = 0
	g.tick(.1,Vector2.ZERO)
	g._update_hud()
	_check(g.readout.text.contains("0 монет"),"empty wallet on HUD")
	for kind in bases:
		g.select_build_slot(g.BUILD_SLOTS.find(kind))
		_check(g.build.selected=="" and forge.pending.is_empty() and g.message==forge.NO_CARD
			and g.build_slot_price(g.BUILD_SLOTS.find(kind))=="Нет карты","no preview without "+kind)
	xp._rng.seed = 430
	var placed := 0
	for i in 200:
		if bases.is_empty(): break
		xp.xp = xp.required() - xp.XP_PER_KILL
		xp.award_kill()
		var slot: int = xp.choices.find_custom(func(card): return card.stat=="base")
		var kind: String = xp.choices[slot].kind
		if not bases.has(kind) or xp.choices[slot].tower!=forge.CHASSIS[kind]:
			xp.choose((slot+1)%3)
			continue
		var card: String = forge.BASES.find_key(kind)
		var build_slot: int = g.BUILD_SLOTS.find(kind)
		g._physics_process(STEP)
		await create_timer(.48).timeout
		if not _check(paused and xp.overlay.opened,"reward modal for "+kind): return
		if placed==0: await _show("base-card")
		_key([KEY_1,KEY_2,KEY_3][slot])
		await create_timer(.4).timeout
		if not _check(not paused and forge.hand.get(card,0)==1,"collect "+kind): return
		_check(g.build.selected=="" and forge.pending.is_empty() and g.build_slot_price(g.BUILD_SLOTS.find(kind))=="Карта ×1","card choice leaked into construction or missed HUD")
		g.position_xz = Vector2([4,-4,8][placed],9.3)
		g.yaw = 0.0
		g.pitch = .43
		g._update_view(STEP,true)
		_use_card(forge.CHASSIS[kind])
		g.build.preview()
		g._update_hud()
		if not _check(forge.pending.get("type")==kind and g.build.last_hint=="" and g.prompt.text.contains("По карте") and not g.prompt.text.contains("монет"),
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
			and g.progress.coins==0 and g.build.records.values().back().forge_id==forge.CHASSIS[kind],
			"free placement of "+kind): return
		_check(is_zero_approx(angle_difference(facing, -placed*PI*.5)) and
			is_zero_approx(angle_difference(g.build.records.values().back().node.rotation.y,facing)),kind+" card kept preview yaw")
		g.select_build_slot(build_slot)
		g.build.preview()
		_check(forge.pending.is_empty() and g.build.selected=="" and g.message==forge.NO_CARD,"spent card reused")
		# Looking at a recipe must not supply a card or change the next preview.
		_key(KEY_TAB)
		forge.workbench.select_tower(forge.CHASSIS[kind])
		_key(KEY_TAB)
		_check(forge.base_count(kind)==0,"recipe book issued "+kind)
		forge.grant_base(kind)
		g.select_build_slot(build_slot)
		_mouse(MOUSE_BUTTON_LEFT)
		_check(g.build.records.size()==placed and forge.hand[card]==1 and g.progress.coins==0
			and not forge.pending.is_empty(),"occupied space spent "+kind)
		_mouse(MOUSE_BUTTON_RIGHT)
		_check(g.build.selected=="" and forge.pending.is_empty() and forge.hand[card]==1,"cancel occupied preview of "+kind)
		bases.erase(kind)
	_check(bases.is_empty(),"missing base card types")

func _infinite_gold(map_id: String) -> void:
	_open(map_id,true)
	g.progress.coins = 0
	g.position_xz = SITE + Vector2.DOWN*2
	var toggle: CheckButton = g.engineering.gold_switch
	_check(not mode.infinite_gold and not toggle.button_pressed,"infinite gold default")
	_key(KEY_2)
	g.build.preview()
	_check(g.build.last_hint.contains("Не хватает монет"),"wall preview before F3")
	_key(KEY_F3)
	_check(paused and g.engineering.opened,"F3 gold panel")
	toggle.button_pressed = true
	_key(KEY_F3)
	g.tick(.1,Vector2.ZERO)
	g.build.preview()
	await _show("infinite-gold")
	_check(not paused and mode.infinite_gold and g.readout.text.contains("∞"),"infinite gold HUD")
	_check(g.build.selected=="wall" and not g.build.last_hint.contains("Не хватает монет"),"stale price after F3")
	var wall: String = mode.place("wall",SITE)
	if not _check(wall!="" and g.progress.coins==0,"wall with empty wallet"): return
	_check(mode.place("wall",SITE)=="" and g.build.records.size()==1,"infinite gold bypassed occupancy")
	_mouse(MOUSE_BUTTON_RIGHT)
	var pos := Vector2(-4,4)
	g.position_xz = pos + Vector2.DOWN*2
	var forge: Node = g.battle_forge
	_check(mode.place("turret",pos)=="" and forge.place_base("turret",pos)=="" and g.build.records.size()==1,"infinite gold bypassed tower cards")
	forge.grant_base("turret")
	var id: String = forge.place_base("turret",pos)
	if not _check(id!="" and g.progress.coins==0 and forge.base_count("turret")==0,"infinite gold still spends a card"): return
	var rig: Dictionary = g.build.records[id]
	g.yaw = 0.0
	g.pitch = .68
	rig.hp -= 1
	g._update_view(STEP,true)
	g._update_hud()
	_check(g.crosshair.hint.get_parsed_text().contains("Ремонт · держать"),"infinite gold repair hint")
	_key(KEY_E,5.0)
	_check(rig.hp==rig.max_hp and g.progress.coins==0,"repair with empty wallet")
	g._update_hud()
	_check(g.build.focused_id==id and g.crosshair.hint.visible and g.crosshair.hint.text.contains("Баллиста"),"upgrade target after repair")
	_key(KEY_X)
	_check(rig.get("branch","")=="control" and g.progress.coins==0,"upgrade with empty wallet")

	# Real credits must still be there after disabling the expenditure override.
	var foe := _victim("champion",SITE+Vector2.DOWN*4)
	raid._damage(foe,5,Vector2.ZERO,false)
	_check(mode.drops.size()==1 and g.progress.coins==0,"gold override credited a kill directly")
	g.position_xz = foe.at
	mode.collect()
	_check(mode.drops.is_empty() and g.progress.coins==4,"pickup under infinite gold")
	_key(KEY_F3)
	_check(toggle.button_pressed,"gold toggle lost across panel openings")
	_check(g.engineering.lab.grant("coins",2)==2 and g.progress.coins==6,"F3 credit under infinite gold")
	toggle.button_pressed = false
	_key(KEY_F3)
	g.tick(.1,Vector2.ZERO)
	g._update_hud()
	_check(not mode.infinite_gold and g.readout.text.contains("6 монет") and g.progress.coins==6,"normal wallet restored")
	_key(KEY_2)
	g.build.preview()
	_check(g.build.last_hint.contains("Не хватает монет"),"normal price check after F3")
	_mouse(MOUSE_BUTTON_RIGHT)
	g.position_xz = pos + Vector2.DOWN*2
	rig.hp -= 1
	g._update_view(STEP,true)
	g._update_hud()
	_key(KEY_E,5.0)
	_check(rig.hp==rig.max_hp and g.progress.coins==6,"free repair after F3")
	g.progress.coins = 0
	rig.hp -= 1
	g._update_hud()
	_check(not g.crosshair.hint.text.contains(UI.DANGER.to_html(false)),"empty wallet disabled repair hint")
	_key(KEY_E,5.0)
	_check(rig.hp==rig.max_hp and g.progress.coins==0,"free repair without infinite gold")

func _magnet(map_id: String) -> void:
	_open(map_id)
	var gold: float = g.progress.coins
	g.position_xz = SITE + Vector2.DOWN*5.01
	mode.award({"id":"magnet","type":"champion","family":"champion","at":SITE})
	g.tick(STEP,Vector2.ZERO)
	if not _check(mode.drops.size()==1 and mode.drops[0].at==SITE,"outside magnet range"): return
	g.position_xz = SITE + Vector2.DOWN*5.0
	var drop: Dictionary = mode.drops[0]
	g.air = 1.0
	mode.collect(STEP)
	g.air = 0.0
	_check(drop.at==SITE and g.progress.coins==gold,"coin pulled while airborne")
	var distance := 5.0
	for i in 6:
		g.tick(STEP,Vector2.ZERO)
		var gap: float = g.position_xz.distance_to(drop.at)
		_check(gap<distance and gap>mode.PICKUP_RADIUS and g.progress.coins==gold,"gradual pull before contact")
		distance = gap
	if drop.has("node"):
		var p: Vector3 = drop.node.position
		_check(Vector2(p.x,p.z).is_equal_approx(drop.at) and p.y>g.ground(drop.at)+.49,"visible coin follows pull")
	await _show("magnet")
	_key(KEY_F3)
	await _frozen("magnet")
	_key(KEY_F3)
	# Sprint across the pickup path. The original coin stays well off the route.
	var from: Vector2 = g.position_xz
	for i in 32:
		g.tick(STEP,Vector2.RIGHT,true)
		_check(g.position_xz.distance_to(SITE)>mode.PICKUP_RADIUS,"hero stepped on original drop")
		if mode.drops.is_empty(): break
		_check(g.progress.coins==gold,"premature credit")
	mode.collect()
	_check(g.position_xz.distance_to(from)>1.0 and mode.drops.is_empty() and g.progress.coins==gold+4,
		"moving hero collected exactly once")
	_check(g.position_xz.distance_to(drop.at)<=mode.PICKUP_RADIUS,"credit on contact")

	# An expiring coin must not pay even after attraction has started.
	var start: Vector2 = g.position_xz + Vector2.UP*2.5
	mode.award({"id":"expiry","type":"orc","family":"orc","at":start})
	mode.collect(STEP)
	if not _check(mode.drops.size()==1 and mode.drops[0].at!=start,"expiry during pull"): return
	g.now = mode.drops[0].expires
	mode.collect(1.0)
	_check(mode.drops.is_empty() and g.progress.coins==gold+4,"expired magnet paid")

	g.position_xz = SITE
	for fps in [30,60,120]:
		var before: float = g.progress.coins
		var at: Vector2 = g.position_xz + Vector2.RIGHT*3.0
		mode.award({"id":"three-metres","type":"orc","family":"orc","at":at})
		var elapsed := 0.0
		while not mode.drops.is_empty() and elapsed<.5:
			mode.collect(1.0/fps)
			elapsed += 1.0/fps
		_check(elapsed>=.26 and elapsed<.30 and g.progress.coins==before+1,
			"pickup time at %d Hz was %.3f" % [fps,elapsed])

func _roster_loot(map_id: String) -> void:
	_open(map_id)
	var balance: float = g.progress.coins
	var runner := _victim("runner",SITE)
	raid._damage(runner,5,Vector2.ZERO,false)
	_check(mode.drops.size()==1 and mode.drops[0].value==1,"one coin for an ordinary runner")
	var total := 1
	# Bestiary enemies reuse orc and runner bodies but have their own threat.
	var roster: Dictionary = mode.PRESSURE.THREATS.UNITS
	for skin in roster:
		var unit: Dictionary = roster[skin]
		var value := clampi(unit.threat,1,5)
		var before: int = mode.drops.size()
		mode.award({"id":skin,"type":unit.type,"family":unit.type,"bestiary":skin,"threat":unit.threat,"at":SITE})
		_check(mode.drops.size()==before+1 and mode.drops.back().value==value,"loot for "+skin)
		total += value
	_check(g.progress.coins==balance,"roster loot credited before collection")
	g.position_xz = SITE
	mode.collect()
	_check(mode.drops.is_empty() and g.progress.coins==balance+total,"roster loot collected once")

func _cleanup(map_id: String, outcome: String) -> void:
	_open(map_id)
	var enemy := _victim("champion",SITE)
	raid._damage(enemy,5,Vector2.ZERO,false)
	if not _check(mode.drops.size()==1,"missing coin before "+outcome): return
	var coin: Node = mode.drops[0].get("node")
	if outcome=="restart":
		_key(KEY_BACKSPACE)
		await process_frame
		await process_frame
		_check(fort.session!=g and fort.session.arcade_horde.drops.is_empty() and
			fort.session.progress.coins==18 and fort.session.experience.level==1,"restart")
	else:
		raid.fire = 0
		raid.tick(STEP)
		_check(raid.phase==outcome and mode.drops.is_empty() and g.progress.coins==18,outcome+" cleanup")
		await process_frame
	_check(not is_instance_valid(coin) or not coin.is_inside_tree(),"lingering coin after "+outcome)

func _run() -> void:
	fort = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	preload("res://scenes/language.gd").select("ru")
	await process_frame
	for map_id in [preload("res://scenes/main_mode.gd").MAP_ID]:
		current_map = map_id
		var before := errors
		_open(map_id,true)
		await _axe_and_pickup()
		if errors==before: await _wall()
		if errors==before: await _forge()
		if errors==before: await _ordinary_tower()
		if errors==before: await _reward_towers(map_id)
		await _barrier_chain(map_id,"wall",KEY_2,9)
		await _barrier_chain(map_id,"fence",KEY_1,5)
		await _infinite_gold(map_id)
		await _magnet(map_id)
		_roster_loot(map_id)
		for result in ["lose","restart"]: await _cleanup(map_id,result)
		fort._leave_live()
		await process_frame
		print("ARCADE ECONOMY ",map_id," errors=",errors-before)
	fort.queue_free()
	await process_frame
	quit(1 if errors else 0)
