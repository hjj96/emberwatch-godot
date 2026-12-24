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
func run()->void:
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate();root.add_child(fort);await process_frame
	var id:=preload("res://scenes/main_mode.gd").MAP_ID
	fort.menu.mode_buttons.arcade_horde.pressed.emit()
	var g:Node3D=fort.session
	g._set_play_focus(true)
	ok(g.map_id==id and g.tactical_siege(),id+" entry")
	var p:Control=g.engineering;var lab=p.lab
	ok(not p.opened and not paused and not lab.edited,id+" pristine")
	var t:float=g.now;press(KEY_F3);ok(p.opened and paused,id+" F3")
	await physics_frame;await physics_frame
	ok(g.now==t,id+" actor clock paused")
	press(KEY_ESCAPE);ok(not p.opened and not paused and fort.session==g,id+" Esc returns to same match")
	p.launcher.pressed.emit();ok(p.opened and paused,id+" click")
	var starting_coins:int=g.progress.coins
	p.tabs[1].pressed.emit();p.amount.value=55;p.supply();ok(g.progress.coins==starting_coins+55,id+" real wallet")
	for test in [["stock:wood",g.stock,"wood"],["bag:shard",g.bag,"shard"],["item:bolts",g.build.items,"bolts"]]:
		var previous:=int(test[1][test[2]])
		ok(lab.grant(test[0],13)==13 and int(test[1][test[2]])==previous+13,id+" "+test[0])
	ok(lab.grant("stock:unknown",20)==0 and lab.grant("coins",-2)==0,id+" reject invalid resource/count")
	var normal_speed:float=g.siege.db.stats.runner.speed
	p.sliders.hero_speed[0].value=2.;p.sliders.orc_speed[0].value=1.5
	ok(not p.sliders.has("ally_speed"),id+" obsolete ally control")
	p.sliders.monster_speed[0].value=2.0
	ok(g.siege.db.stats.bone.speed==lab.base_speeds.bone*2.0,id+" monster tuning")
	p.sliders.orc_mass[0].value=2.;p.sliders.hero_mass[0].value=3.;p.sliders.knockback[0].value=3.
	ok(lab.hero_speed==2. and lab.mass(1,{})==3.,id+" hero speed/mass")
	var queue_cursor:int=g.siege.spawn_index
	var old_coins:int=g.progress.coins;var kinds:=0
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
	ok(g.siege.kills==0 and g.experience.xp==0 and g.arcade_horde.drops.is_empty() and g.progress.coins==old_coins,id+" test kills produce no progress")
	for step in 120:
		g.siege.tick(.025)
		if g.siege.spawn_index>queue_cursor: break
	var authored:=0
	for f in g.siege.enemies:
		if not f.get("lab",false): authored+=1
	ok(authored>0,id+" authored wave running")
	var huge:int=lab.spawn(0,0,1000);ok(huge>0 and huge<=100,id+" bounded batch")
	lab.spawn(0,1,1000)
	ok(g.siege.enemies.size()<=150 and g.siege.enemies.size()>=100,id+" concurrent cap")
	lab.clear_spawns();ok(g.siege.enemies.size()==authored,id+" clear preserves wave")
	g.hp=0;g.siege.fire=1;p.heal();ok(g.hp==g.HERO_MAX_HP and g.siege.fire==g.arcade_horde.CAMP_MAX,id+" healing")
	p.reset();ok(lab.hero_speed==1. and g.siege.db.stats.runner.speed==normal_speed and not lab.weighted and lab.knockback==1.,id+" reset")
	fort._leave_live();await process_frame
	ok(not paused,id+" exit releases pause")
	print("engineering map=%s ok=%s checks=%d"%[id,errors==0,checks])
	fort.queue_free();await process_frame;await process_frame;quit(1 if errors else 0)
