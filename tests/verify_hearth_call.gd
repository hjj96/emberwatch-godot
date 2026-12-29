extends SceneTree
## --script res://tests/verify_hearth_call.gd
const MAIN = preload("res://scenes/main_mode.gd")
const STEP := .025
var errors := 0
var raid: Node3D
var g: Node3D

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, what: String) -> void:
	if not ok:
		errors+=1
		push_error("Hearth Call / "+what)

func _foe(at: Vector2, hp: int, options := {}) -> Dictionary:
	var entry:={"type":"runner","portal":0,"hp":hp,"x":at.x,"z":at.y,"palette":"Moss"}
	entry.merge(options,true)
	raid._spawn(entry)
	raid.spawn_index+=1
	return raid.enemies.back()

func _press(keycode: Key, shifted := false) -> void:
	for down in [true,false]:
		var key:=InputEventKey.new()
		key.physical_keycode=keycode
		key.shift_pressed=shifted
		key.pressed=down
		root.push_input(key,true)

func _run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live(MAIN.MAP_ID,MAIN.ID)
	g=fort.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	raid=g.siege
	var skill: Node3D=g.hearth_call
	_check(not skill.cast(),"unavailable during preparation")
	g.arcade_horde.auto_spawn=false
	_check(raid.begin(),"begin")
	raid._damage(_foe(Vector2(3,3),1,{"lab_tag":1}),10,Vector2.ZERO,false)
	skill.tick(STEP)
	_check(skill.charge==0.0,"no credit for laboratory kills")
	for i in 7:
		raid._damage(_foe(Vector2(i+3,-2),1),10,Vector2.ZERO,false)
	skill.tick(STEP)
	_check(skill.charge>0.0 and skill.charge<1.0 and not skill.cast(),"partial charge")
	raid._damage(_foe(Vector2(3,-2),1),10,Vector2.ZERO,false)
	var lab:=_foe(Vector2(2,2),1,{"lab_tag":2})
	var beyond:=_foe(Vector2(16,0),1)
	skill.tick(STEP)
	_check(not skill.cast() and skill.charge==1.0 and skill.missed>0.0,"no target keeps charge")
	var near:=_foe(Vector2(3,0),100)
	var edge:=_foe(Vector2(-11,0),100)
	var boss:=_foe(Vector2(0,-5),500,{"type":"champion","bestiary":"B01-gorr"})
	var victim:=_foe(Vector2(0,7),1)
	paused=true
	_check(not skill.cast() and skill.charge==1.0,"no activation through pause")
	paused=false
	var balance: int=g.arcade_horde.sections
	var count: int=g.arcade_horde.total_kills
	_press(KEY_G)
	_check(skill.age==0.0 and skill.charge==0.0 and not skill.cast(),"G starts one wave")
	for i in 10: skill.tick(STEP)
	if DisplayServer.get_name()!="headless": await RenderingServer.frame_post_draw
	_check(near.hp==28 and near.push.x>0.0 and edge.hp==100 and victim.hp==1,"moving front and recoil")
	paused=true
	var stamp: float=skill.age
	skill.tick(STEP)
	paused=false
	_check(skill.age==stamp,"pause freezes active wave")
	for i in 27: skill.tick(STEP)
	_check(near.hp==28 and edge.hp>near.hp and edge.hp<100,"falloff and no repeat hits")
	_check(boss.hp==475 and boss.push.is_zero_approx(),"no boss knockback or lethal burst")
	_check(lab.hp==1 and beyond.hp==1,"lab and distant enemies remain intact")
	_check(victim.hp==0 and g.arcade_horde.sections==balance and g.arcade_horde.total_kills==count+1,"real death and rewards")
	_check(skill.charge==0.0,"cannot charge itself")
	raid._damage(near,100,Vector2.ZERO,false)
	for i in 24: g.tick(STEP,Vector2.ZERO)
	_check(skill.age<0.0 and not skill.visible and not raid.enemies.has(victim),"cleanup in normal simulation")
	_check(is_equal_approx(skill.charge,.05),"subsequent charge is slower")
	# Both origins share one meter. Validate both input and the actual
	# moving front, including a hero running away after casting.
	for i in 19: raid._damage(_foe(Vector2(-6,3),1),10,Vector2.ZERO,false)
	skill.tick(STEP)
	# Stay on the playable circle and away from the surviving eastern foe.
	var center:=Vector2(0,MAIN.HERO_RADIUS-2.0)
	g.position_xz=center
	var signals: RefCounted=g.arcade_horde.signals
	signals.sample(g)
	_check(skill.charge==1.0 and signals.camp_target and not signals.hero_target,"distinct reach indicators")
	_press(KEY_G,true)
	_check(skill.charge==1.0 and skill.age<0 and skill.missed>0,"empty remote cast keeps charge")
	var remote:=_foe(center+Vector2(5,0),1)
	var halo:=_foe(center+Vector2(-12,0),100)
	var away:=_foe(center+Vector2(12.1,0),100)
	signals.sample(g)
	_check(signals.camp_target and signals.hero_target and signals.alive>=4,"both origins find targets without truncating the census")
	var held: int=boss.hp
	_press(KEY_G,true)
	_check(skill.origin==center and skill.age==0 and skill.charge==0.0 and not skill.cast(),"shared charge from hero")
	g.position_xz=Vector2.ZERO
	for i in 60: skill.tick(STEP)
	_check(remote.hp==0 and halo.hp<100 and away.hp==100 and boss.hp==held,"cast position, exact radius and no damage near the fire")
	_check(skill.charge==0 and skill.age<0 and not skill.visible,"shifted wave cleanup and no recursion")
	_press(KEY_BACKSPACE)
	await process_frame
	await process_frame
	_check(fort.session!=g and fort.session.hearth_call.charge==0.0,"fresh run")
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	fort.queue_free()
	await process_frame
	print("HEARTH CALL ",MAIN.MAP_ID," errors=",errors)
	quit(1 if errors else 0)
