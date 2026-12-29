extends SceneTree
## The actual hotkeys, HUD, modal, break ledger, boss and endless continuation.
## Run with a graphics driver to include the separate 3D preview viewport.
const LANG = preload("res://scenes/language.gd")
const KIT = preload("res://scenes/hero/arsenal.gd")
const T = preload("res://scenes/hero/techniques.gd")
const P = preload("res://scenes/arcade_pressure.gd")
const VIDEO = preload("res://scenes/video_options.gd")
var fort:Node3D
var g:Node3D
var kit:RefCounted
var menu:Control
var preferences:="user://verify-hero-settings-%s.cfg"%OS.get_process_id()
var errors:=0
var checks:=0
var graphical:=DisplayServer.get_name()!="headless"

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool,what:String) -> bool:
	checks+=1
	if not ok:
		errors+=1
		push_error(what)
	return ok

func press(code:Key,down:bool) -> void:
	var event:=InputEventKey.new()
	event.physical_keycode=code
	event.keycode=code
	event.pressed=down
	root.push_input(event,true)

func key(code:Key) -> void:
	press(code,true)
	press(code,false)

func mouse(id:MouseButton,p:Vector2,down:bool) -> void:
	var e:=InputEventMouseButton.new()
	e.position=p
	e.button_index=id
	e.pressed=down
	root.push_input(e,true)

func click(b:Control) -> void:
	var m:=InputEventMouseMotion.new()
	m.position=b.get_global_transform_with_canvas()*(b.size*.5)
	root.push_input(m,true)
	mouse(MOUSE_BUTTON_LEFT,m.position,true)
	mouse(MOUSE_BUTTON_LEFT,m.position,false)

func load_run() -> void:
	fort._open_live()
	g=fort.session
	g.pause_menu.settings.graphics_path=preferences
	g.set_physics_process(false)
	g._set_play_focus(true)
	kit=g.hero_kit
	menu=g.armory
	g.siege.begin()
	g._update_hud()

func capture(label:String) -> void:
	var folder:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if not graphical or folder.is_empty(): return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(folder.path_join(label+".png"))==OK,"save "+label)

func exercise(locale:String) -> void:
	LANG.select(locale)
	load_run()
	var bag:Array=g.battle_forge.cards.duplicate(true)
	var start:Vector2=g.position_xz
	check(not kit.spend(0) and kit.points==0 and kit.weapon==T.AXE and kit.awarded==0,"fresh run")
	check(not menu.opened and not menu.stage and g.hero_hud.is_visible_in_tree(),"field only on first load")
	key(KEY_F1)
	check(not g.hero_hud.visible and g.preview.visible and g.preview.text.contains("H"),"in-game controls sheet")
	key(KEY_F1)
	key(KEY_2)
	mouse(MOUSE_BUTTON_RIGHT,g.aim_pixel(),true)
	mouse(MOUSE_BUTTON_RIGHT,g.aim_pixel(),false)
	check(g.build.selected=="" and not kit.dashing(),"RMB still cancels placement")
	key(KEY_F)
	check(kit.weapon==T.SWORD and not paused,"fast weapon hotkey")
	press(KEY_ALT,true)
	click(g.hero_hud)
	press(KEY_ALT,false)
	if not check(menu.opened and paused and not g.field_hud.visible,"field button opens armory"): return
	check(not graphical or Input.mouse_mode==Input.MOUSE_MODE_VISIBLE,"armory cursor")
	check(menu.skills[0].disabled and not g.melee_held and not g.melee_queued,"no phantom strike or free skill")
	var stamp:float=g.now
	var clock:float=g.siege.elapsed
	g.set_physics_process(true)
	await physics_frame
	await physics_frame
	g.set_physics_process(false)
	check(g.now==stamp and g.siege.elapsed==clock,"armory owns pause")
	for code in [KEY_5,KEY_F3,KEY_TAB,KEY_BACKSPACE,KEY_G,KEY_F1]:
		key(code)
		check(fort.session==g and not g.engineering.opened and not g.battle_forge.workbench and paused and menu.opened and not g.shortcuts_open,"no modal key leak "+str(code))
	key(KEY_3)
	check(kit.weapon==T.SPEAR and g.battle_forge.cards==bag,"number selects a weapon only inside armory")
	click(menu.weapons[3])
	check(kit.weapon==T.MAUL,"real weapon button")
	key(KEY_SPACE)
	if graphical:
		if not check(menu.stage!=null and menu.stage.own_world_3d and menu.stage.actor!=g.actor,"independent preview rig"): return
		var stage:SubViewport=menu.stage
		var before:Vector3=g.motion_keys.HandR[0].position
		for i in 12: menu._process(1./30.)
		check(stage.m.chain_step==0 and stage.gear.equipped==T.MAUL and stage.joints.HandR[0].position.distance_to(before)>.15,"live strike in preview")
		check(before==g.motion_keys.HandR[0].position and g.contact_at<0.,"preview isolated from combat")
		await capture("hero-"+locale+"-demo")
	check(not g.hero_kit.dashing() and g.jump_buffer<=g.now,"preview space does not jump")
	key(KEY_C)
	check(not kit.dynamic_camera,"steady camera on demand")
	var config:=ConfigFile.new()
	check(config.load(preferences)==OK and config.get_value("input","dynamic_camera",true)==false,"steady camera saved")
	check(not KIT.new().dynamic_camera,"steady camera survives a new run")
	key(KEY_ESCAPE)
	check(not paused and not menu.opened and not g.pause_menu.opened and g.field_hud.visible,"return to battle")
	if graphical:
		check(menu.stage.render_target_update_mode==SubViewport.UPDATE_DISABLED and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED,"suspended preview and restored cursor")
	check(g.position_xz==start and g.battle_forge.cards==bag and not g.melee_held,"no cursor or inventory leak")
	g.siege.elapsed=P.ACTIVE_SECONDS-.01
	g.arcade_horde.refresh_pressure()
	check(kit.points==0,"no point before break")
	g.siege.elapsed=P.ACTIVE_SECONDS
	for i in 4: g.arcade_horde.refresh_pressure()
	g._update_hud()
	check(kit.points==1 and not paused and g.experience.pending==0,"live break earns one, without a draft")
	check(g.arcade_horde.start_early() and kit.points==1 and g.siege.wave==2,"no duplicate on early start")
	check(not g.arcade_horde.start_early() and kit.points==1,"cannot farm skipped break")
	for wave in range(2,7):
		g.siege.elapsed+=P.STAGE_SECONDS
		g.arcade_horde.refresh_pressure()
	check(kit.points==6 and kit.awarded==6,"bank points across dispatches")
	key(KEY_H)
	key(KEY_DOWN)
	check(menu._selected==KIT.Skill.POWER and menu._comparison(0,0).ends_with("+0%  →  +8%") and kit.points==6,"keyboard preview costs nothing")
	key(KEY_ENTER)
	check(kit.ranks[0]==1 and kit.points==5,"arrow navigation and spend")
	var vitality:Button=menu.skills[KIT.Skill.VITALITY]
	for i in 2: click(vitality)
	var motion:=InputEventMouseMotion.new()
	motion.position=vitality.get_global_transform_with_canvas()*(vitality.size*.5)
	motion.relative=Vector2.RIGHT
	root.push_input(motion,true)
	check(menu._selected==KIT.Skill.VITALITY and menu._comparison(KIT.Skill.VITALITY,2).ends_with("124  →  136")
		and vitality.accessibility_name.contains(LANG.t(KIT.RUNES[KIT.Skill.VITALITY])),"next rank and rune on hover")
	check(kit.points==3 and g.hp==124 and not kit.rune(KIT.Skill.VITALITY),"preview cannot heal or unlock a rune")
	await capture("hero-"+locale+"-preview")
	click(vitality)
	check(kit.ranks[KIT.Skill.VITALITY]==3 and g.hp==136 and kit.points==2,"three mouse purchases")
	key(KEY_C)
	check(kit.dynamic_camera,"restore motion")
	check(config.load(preferences)==OK and config.get_value("input","dynamic_camera",false)==true,"restore saved movement")
	menu._process(.27)
	check(menu.get_global_rect().encloses(menu.panel.get_global_rect()),"responsive panel bounds")
	if locale=="en":
		var ru:=RegEx.create_from_string("[А-Яа-яЁё]")
		for list:Array in [KIT.NAMES,KIT.NOTES,KIT.RUNES,KIT.DETAILS,T.TITLES,T.NOTES,T.NAMES]:
			for label:String in list:
				check(ru.search(LANG.t(label))==null,"English "+label)
	await process_frame
	await capture("hero-"+locale+"-skills")
	click(menu._back)
	g.hp=94
	g.siege.elapsed+=P.ACTIVE_SECONDS
	for i in 4: g.arcade_horde.refresh_pressure()
	check(g.hp==106 and kit.points==3 and kit.awarded==7,"one respite heal only")
	check(not paused and g.battle_forge.cards==bag,"resume by mouse")
	key(KEY_ESCAPE)
	key(KEY_H)
	check(not menu.opened and g.pause_menu.opened and paused,"pause menu blocks armory")
	key(KEY_ESCAPE)
	g.experience.pending=1
	key(KEY_H)
	check(not menu.opened,"tower choice pending takes priority")
	g.experience.pending=0
	g.arcade_horde.auto_spawn=false
	g.build.hide_selection()
	g._update_view(.016,true)
	if check(g.attack(""),"attack before armory"):
		var due:float=g.contact_at
		g.tick(due-g.now-.09,Vector2.ZERO)
		mouse(MOUSE_BUTTON_RIGHT,g.aim_pixel(),true)
		mouse(MOUSE_BUTTON_RIGHT,g.aim_pixel(),false)
		check(kit._dash_after>g.now,"RMB buffers through contact")
		key(KEY_H)
		check(kit._dash_after<0.,"armory cancels pending movement")
		key(KEY_2)
		key(KEY_H)
		check(kit.pending==T.SWORD and kit.weapon==T.MAUL and g.contact_at==due and not paused,"deferred equip preserves active swing")
		g.tick(g.attack_at-g.now+.001,Vector2.ZERO)
		check(kit.pending<0 and kit.weapon==T.SWORD and g.contact_at<0.,"queued weapon on live tick")
	fort._leave_live()
	await process_frame

func ledger() -> void:
	load_run()
	var raid:Node3D=g.siege
	var mode:Node=g.arcade_horde
	raid.elapsed=P.BOSS_AT
	mode.refresh_pressure()
	check(kit.awarded==23 and not mode.warlord.boss.is_empty(),"enter boss with 23 points")
	raid.elapsed+=P.ACTIVE_SECONDS
	mode.refresh_pressure()
	check(kit.points==23 and mode.break_left==0.,"no mid-boss respite")
	raid.elapsed=P.ROUND_SECONDS
	mode.refresh_pressure()
	check(kit.points==24 and raid.phase=="victory" and not kit.spend(1),"last award on victory")
	mode.continue_endless()
	check(raid.wave==25 and kit.points==24,"endless keeps unspent points")
	raid.elapsed+=P.ACTIVE_SECONDS
	mode.refresh_pressure()
	check(kit.points==25 and mode.break_left>0.,"endless breaks grant points")
	raid.elapsed+=P.STAGE_SECONDS*7.
	mode.refresh_pressure()
	check(kit.points==KIT.MAX_RANK*kit.ranks.size(),"no unspendable surplus")
	for i in kit.ranks.size():
		for rank in KIT.MAX_RANK: check(kit.spend(i),"allocate last batch")
		check(not kit.spend(i),"no over-rank")
	check(kit.points==0 and kit.awarded==30 and kit.max_health()==172 and kit.dash_period()==1.5,"maxed progression")
	g.hp=120
	raid.elapsed+=P.STAGE_SECONDS
	for i in 3: mode.refresh_pressure()
	check(g.hp==132 and kit.points==0,"respite still heals once when the ledger is full")
	key(KEY_H)
	check(menu.opened and menu.skills.all(func(b):return b.disabled),"all skills capped")
	check(not menu._comparison(KIT.Skill.DASH,KIT.MAX_RANK).contains("→"),"no preview past maximum")
	fort._leave_live()
	await process_frame
	check(not paused,"shutdown releases modal pause")

func run() -> void:
	fort=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	var camera_before:=VIDEO.dynamic_camera
	VIDEO.dynamic_camera=true
	for locale in ["ru","en"]: await exercise(locale)
	await ledger()
	VIDEO.dynamic_camera=camera_before
	if FileAccess.file_exists(preferences): DirAccess.remove_absolute(ProjectSettings.globalize_path(preferences))
	await fort.menu.stop_music_for_exit()
	fort.queue_free()
	await process_frame
	print("HERO PANEL ",DisplayServer.get_name()," RU / EN breaks, modal, boss, endless checks=",checks," errors=",errors)
	quit(1 if errors else 0)
