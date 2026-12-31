extends SceneTree
var errors:=0
var checks:=0
func ok(condition:bool,note:String)->void:
	checks+=1
	if not condition: errors+=1;push_error(note)
func _initialize()->void: call_deferred("run")
func press(key:Key)->void:
	var e:=InputEventKey.new();e.physical_keycode=key;e.pressed=true
	root.push_input(e,true)
	e=InputEventKey.new();e.physical_keycode=key;e.pressed=false;root.push_input(e,true)

func click(control:Control)->void:
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT
		event.position=control.get_global_rect().get_center()
		event.pressed=down
		root.push_input(event,true)

func capture(tag:String)->void:
	var dir:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	ok(root.get_texture().get_image().save_png(dir.path_join(tag+".png"))==OK,"save "+tag)

func starter(forge:Node)->bool:
	return forge.starter_id in [1,2,3] and forge.hand.size()==1 and forge.card_count(forge.starter_id)==1

func tower_cards(fort:Node3D)->void:
	fort._open_live()
	var g:Node3D=fort.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	g.arcade_horde.sections=0
	var forge:Node=g.battle_forge
	var p:Control=g.engineering
	ok(starter(forge),"one basic starter card")
	forge.clear_hand() # Isolate F3 grants and missing-card checks from the random draw.
	forge.grant_card(11,2)
	press(KEY_F3)
	await process_frame
	await process_frame
	click(p.sections_switch)
	press(KEY_F3)
	g.select_build_slot(3)
	ok(g.arcade_horde.infinite_sections and g.build.selected=="" and forge.pending.is_empty() and g.build_slot_price(3)=="Нет карты","infinite sections cannot replace a tower card")
	press(KEY_F3)
	await process_frame
	await process_frame
	click(p.sections_switch)
	click(p.tabs[1])
	await process_frame
	await process_frame
	click(p.tower_cards)
	ok(paused and p.opened and p.lab.edited and not g.arcade_horde.infinite_sections,"grant preserves pause and reserve mode")
	ok(forge.hand.size()==19,"all 19 deployable towers")
	ok(forge.cards.size()==192 and forge.cards.slice(2,21)==forge.LEVELS.BASES,"F3 delivers complete sets in order")
	for id in forge.LEVELS.BASES:
		ok(forge.card_count(id)==(12 if id==11 else 10),"all bases +10, preserve prior cards")
	ok(g.build_slot_price(3)=="Карта ×10","tower grant updates HUD")
	await capture("engineering-cards")
	click(p.tower_cards)
	for id in forge.LEVELS.BASES:
		ok(forge.card_count(id)==(22 if id==11 else 20),"repeat grant is additive")
	press(KEY_F3)
	for slot in [3,2,1]:
		g.select_build_slot(slot)
		var kind:String=g.BUILD_SLOTS[slot]
		var before:int=forge.base_count(kind)
		for at in [Vector2(4,4),Vector2(-4,4),Vector2(4,-4),Vector2(-4,-4)]:
			forge.place(at,0)
			if forge.pending.is_empty(): break
		ok(forge.base_count(kind)==before-1 and g.arcade_horde.sections==0,"one card per placement "+kind)
	ok(g.build.records.size()==3 and forge.card_count(11)==22,"all three bases deploy without consuming elemental cards")
	# Deploy one full test pack across the clearing, including the 13th rig.
	for z in range(-14,15,4):
		for x in range(-14,15,4):
			var count: int=g.build.records.size()
			if count>=30: break
			var at:=Vector2(x,z)
			g.position_xz=at+Vector2.DOWN*2.7
			g.select_build_slot(1+count%3)
			forge.place(at,0)
	ok(g.build.records.size()==30 and g.arcade_horde.sections==0,"30 rigs without a quantity cap or extra payment")
	for id in forge.LEVELS.BASES:
		ok(forge.card_count(id)==(10 if id<=3 else 22 if id==11 else 20),"spent only the 30 selected cards")
	fort._leave_live()
	await process_frame

func switches(fort:Node3D)->void:
	fort._open_live()
	var g:Node3D=fort.session
	ok(starter(g.battle_forge),"fresh starter only, test cards stay in their own run")
	g.set_physics_process(false)
	g._set_play_focus(true)
	var mode:Node=g.arcade_horde
	var raid:Node3D=g.siege
	var p:Control=g.engineering
	g.tick(.5,Vector2.ZERO)
	g._update_view(.025,true)
	press(KEY_F3)
	await process_frame
	await process_frame
	ok(p.spawn_switch.button_pressed and not p.sections_switch.button_pressed,"switch defaults")
	ok(p.spawn_switch.text=="Автоматические волны","automatic wave toggle title")
	click(p.spawn_switch)
	click(p.sections_switch)
	ok(paused and not mode.auto_spawn and mode.infinite_sections and p.lab.edited,"F3 switch clicks")
	await capture("engineering")
	press(KEY_F3)
	var prep:float=mode.due-g.now
	var assault:float=raid.assault_time()
	for i in 80: g.tick(.1,Vector2.ZERO)
	g._update_hud()
	ok(not paused and raid.phase=="prep" and raid.enemies.is_empty() and raid.spawn_index==0,"no automatic wave")
	ok(is_equal_approx(mode.due-g.now,prep) and is_equal_approx(raid.assault_time(),assault),"prep and assault clocks held")
	ok(mode.approaches.cues.is_empty() and not mode.scout.visible and g.readout.text.contains("∞"),"quiet HUD")
	await capture("quiet-frontier")
	press(KEY_F3)
	ok(not p.spawn_switch.button_pressed and p.sections_switch.button_pressed,"F3 state survives reopening")
	click(p.spawn_switch)
	press(KEY_F3)
	g.tick(prep-.1,Vector2.ZERO)
	ok(raid.phase=="prep" and mode.infinite_sections,"no missed wave or coupled switches")
	g.tick(.15,Vector2.ZERO)
	ok(raid.phase=="wave","resume prep")
	for i in 70:
		g.tick(.025,Vector2.ZERO)
		if raid.spawn_index>0: break
	if raid.enemies.is_empty():
		ok(false,"missing initial enemy")
		return
	var first:Dictionary=raid.enemies.front()
	var at:Vector2=first.at
	var index:int=raid.spawn_index
	var clock:float=raid.elapsed-raid.departure_delay
	var assault_time:float=raid.assault_time()
	press(KEY_F3)
	p.spawn_switch.button_pressed=false
	ok(p.lab.spawn(0,0,1)==1 and raid.spawn_index==index,"manual test unit allowed")
	ok(p.lab.clear_spawns()==1 and raid.enemies.has(first),"manual clear preserves wave")
	press(KEY_F3)
	for i in 60: g.tick(.025,Vector2.ZERO)
	g._update_hud()
	ok(raid.spawn_index==index and is_equal_approx(raid.elapsed-raid.departure_delay,clock),"dispatch frozen")
	ok(first.at!=at and mode.warlord.boss.is_empty() and is_equal_approx(raid.assault_time(),assault_time),"live actors, delayed boss")
	ok(mode.approaches.cues.is_empty() and raid.rifts.charge_index==-1,"no false arrival cues")
	press(KEY_F3)
	p.spawn_switch.button_pressed=true
	press(KEY_F3)
	g.tick(.025,Vector2.ZERO)
	ok(raid.spawn_index==index and mode.warlord.boss.is_empty(),"no catch-up burst")
	for i in 80: g.tick(.025,Vector2.ZERO)
	ok(raid.spawn_index>index and raid.assault_time()>assault_time,"waves resume")
	press(KEY_F3)
	press(KEY_F3)
	press(KEY_BACKSPACE)
	await process_frame
	await process_frame
	var fresh:Node3D=fort.session
	ok(fresh!=g and fresh.arcade_horde.auto_spawn and not fresh.arcade_horde.infinite_sections and fresh.arcade_horde.sections==0,"restart clears overrides")
	fresh.set_physics_process(false)
	fresh._set_play_focus(true)
	press(KEY_F3)
	await process_frame
	await process_frame
	ok(fresh.engineering.spawn_switch.button_pressed,"automatic waves on after restart")
	click(fresh.engineering.spawn_switch)
	ok(fresh.engineering.lab.spawn(0,1,2)==2,"manual squad during quiet prep")
	press(KEY_F3)
	for i in 80: fresh.tick(.025,Vector2.ZERO)
	ok(fresh.siege.spawn_index==0 and fresh.engineering.lab.clear_spawns()==2 and fresh.siege.enemies.is_empty(),"no automatic escorts")
	fort._leave_live()
	await process_frame

func run()->void:
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate();root.add_child(fort)
	preload("res://scenes/language.gd").select("ru")
	await process_frame
	var id:=preload("res://scenes/main_mode.gd").MAP_ID
	fort.menu.mode_buttons.arcade_horde.pressed.emit()
	var g:Node3D=fort.session
	g._set_play_focus(true)
	ok(g.map_id==id and g.cam.projection==Camera3D.PROJECTION_ORTHOGONAL and not g.engineering.picks.has("camera"),id+" entry")
	var p:Control=g.engineering;var lab=p.lab
	ok(not p.opened and not paused and not lab.edited,id+" pristine")
	var t:float=g.now;press(KEY_F3);ok(p.opened and paused,id+" F3")
	await physics_frame;await physics_frame
	ok(g.now==t,id+" actor clock paused")
	press(KEY_ESCAPE);ok(not p.opened and not paused and fort.session==g,id+" Esc returns to same match")
	g._set_play_focus(true)
	press(KEY_F3);ok(p.opened and paused,id+" F3 reopens after Escape")
	var starting_sections:int=g.arcade_horde.sections
	p.tabs[1].pressed.emit();p.amount.value=55;p.supply();ok(g.arcade_horde.sections==starting_sections+55,id+" real stock")
	for test in [["stock:wood",g.stock,"wood"],["bag:shard",g.bag,"shard"],["item:bolts",g.build.items,"bolts"]]:
		var previous:=int(test[1][test[2]])
		ok(lab.grant(test[0],13)==13 and int(test[1][test[2]])==previous+13,id+" "+test[0])
	ok(lab.grant("stock:unknown",20)==0 and lab.grant("sections",-2)==0,id+" reject invalid resource/count")
	var normal_speed:float=g.siege.db.stats.runner.speed
	p.sliders.hero_speed[0].value=2.;p.sliders.orc_speed[0].value=1.5
	ok(not p.sliders.has("ally_speed"),id+" obsolete ally control")
	p.sliders.monster_speed[0].value=2.0
	ok(g.siege.db.stats.bone.speed==lab.base_speeds.bone*2.0,id+" monster tuning")
	p.sliders.orc_mass[0].value=2.;p.sliders.hero_mass[0].value=3.;p.sliders.knockback[0].value=3.
	ok(lab.hero_speed==2. and lab.mass(1,{})==3.,id+" hero speed/mass")
	var queue_cursor:int=g.siege.spawn_index
	var first_level_card: int=g.battle_forge.cards.size()
	p.picks.supply.select(lab.supply_keys().find("tower_level"))
	p.amount.value=4
	p.supply()
	var cards: Array=g.battle_forge.cards.slice(first_level_card)
	ok(cards.size()==4 and cards.all(func(card): return card=={"stat":"level"})
		and not is_same(cards[0],cards[1]),id+" four independent level cards")
	var old_sections:int=g.arcade_horde.sections;var kinds:=0
	for i in lab.FOES.size(): kinds+=lab.spawn(i,i%6,1)
	ok(kinds==7 and g.siege.phase=="wave" and g.siege.spawn_index==queue_cursor,id+" all seven real types; no queue consumed")
	var foe:Dictionary=g.siege.enemies[0]
	ok(is_instance_valid(foe.node) and foe.stats.speed==normal_speed*1.5 and lab.mass(0,foe)==2.,id+" live real actor")
	var ids:={}
	for f in g.siege.enemies: ids[f.id]=true
	ok(ids.size()==7,id+" unique IDs")
	var hp:int=foe.hp;g.siege._damage(foe,1,foe.at-Vector2.RIGHT)
	ok(foe.hp==hp-1 and is_equal_approx(foe.push.length(),3.9*1.5),id+" actual shove obeys scale/mass")
	g.siege._damage(foe,foe.hp,foe.at)
	ok(g.siege.kills==0 and g.experience.xp==0 and g.experience.orbs.flights.is_empty() and
		g.arcade_horde.total_kills==0 and g.arcade_horde.sections==old_sections,id+" test kills produce no progress")
	p.spawn_switch.button_pressed=true
	for step in 120:
		g.siege.tick(.025)
		if g.siege.spawn_index>queue_cursor: break
	var authored:=0
	for f in g.siege.enemies:
		if not f.get("lab",false): authored+=1
	ok(authored>0,id+" authored wave running")
	var huge:int=lab.spawn(0,0,1000);ok(huge>0 and huge<=100,id+" bounded batch")
	lab.spawn(0,1,1000)
	ok(g.siege.enemies.size()==lab.LIMIT,id+" concurrent cap")
	lab.clear_spawns();ok(g.siege.enemies.size()==authored,id+" clear preserves wave")
	g.hp=0;g.siege.fire=1;p.heal();ok(g.hp==g.HERO_MAX_HP and g.siege.fire==g.arcade_horde.CAMP_MAX,id+" healing")
	p.reset();ok(lab.hero_speed==1. and g.siege.db.stats.runner.speed==normal_speed and not lab.weighted and lab.knockback==1.,id+" reset")
	fort._leave_live();await process_frame
	ok(not paused,id+" exit releases pause")
	await tower_cards(fort)
	await switches(fort)
	print("engineering map=%s ok=%s checks=%d"%[id,errors==0,checks])
	await process_frame
	await fort.menu.stop_music_for_exit()
	fort.queue_free();await process_frame;await process_frame;quit(1 if errors else 0)
