extends SceneTree
# Drive the actual axe chain, target AI and damage pipeline in a Frontier session.
const STEP := 1.0/60.0
const AT := Vector2(0,7)
var g: Node3D
var raid: Node3D
var errors := 0

func _initialize() -> void: _run.call_deferred()

func check(ok: bool, why: String) -> void:
	if not ok:
		errors+=1
		push_error(why)

func hold(down: bool) -> void:
	var ev:=InputEventMouseButton.new()
	ev.button_index=MOUSE_BUTTON_LEFT
	ev.position=root.get_visible_rect().get_center()
	ev.pressed=down
	root.push_input(ev,true)

func spawn(details: Dictionary) -> Dictionary:
	for prior in raid.enemies:
		if is_instance_valid(prior.node): prior.node.queue_free()
	raid.enemies.clear()
	g.position_xz=AT+Vector2.UP*1.14
	g.yaw=PI
	g.hp=100
	g.recover_at=-1.0
	raid._spawn(details.merged({"type":"orc","portal":0,"x":AT.x,"z":AT.y,"palette":"Moss"}))
	raid.spawn_index+=1
	var foe: Dictionary=raid.enemies.back()
	foe.goal=AT+Vector2.UP*4
	return foe

func chain(details: Dictionary, threat: int) -> void:
	# Keep both alive through more than one enemy attack, even for the boss.
	var foe:=spawn(details.merged({"hp":1000}))
	g.hp=300
	check(foe.threat==threat,"wrong threat fixture "+str(details))
	hold(true)
	check(g.melee_held,"left button did not reach gameplay")
	for i in 270: g.tick(STEP,Vector2.ZERO)
	hold(false)
	var hits: int=g.events.filter(func(e): return e.kind=="axeHit" and e.target==foe.id).size()
	var cancels: int=g.events.filter(func(e): return e.kind=="enemySwingInterrupted" and e.source==foe.id).size()
	var counters: int=g.events.filter(func(e): return e.kind=="heroHit" and e.source==foe.id).size()
	print("AXE CHAIN ",details," threat=",threat," hits=",hits," interrupts=",cancels," counters=",counters)
	check(hits>=7 and foe.hp==1000-(66 if threat==6 else 44)*hits,"axe damage changed "+str(details))
	if threat==1:
		var recoils: int=g.events.filter(func(e): return e.kind=="enemyRecoil" and e.id==foe.id).size()
		check(recoils==hits and cancels>0,"runner did not stagger on every hit")
	else:
		check(g.hp<300 and counters>=2,"could not hit back during combo "+str(details))
		check(cancels==(1 if threat<=3 else 0),"wrong interrupt count "+str(details))
	for i in 42: g.tick(STEP,Vector2.ZERO)

func protected_swing() -> void:
	var foe:=spawn({"bestiary":"01-drummer","hp":1000})
	# Break the first telegraph. After landing, attack the second one again.
	check(raid._hero_attack(foe),"first windup")
	raid.axe(PI)
	check(not foe.has("hero_swing") and foe.has("axe_recoil"),"unbraced orc resisted")
	for i in 60:
		g.tick(STEP,Vector2.ZERO)
		if foe.has("hero_swing"): break
	check(foe.has("hero_swing"),"no second telegraph")
	if not foe.has("hero_swing"): return
	check(foe.node.player.current_animation==&"Attack","first flinch hid the start of the next swing")
	for i in 14: g.tick(STEP,Vector2.ZERO)
	var swing: Dictionary=foe.hero_swing.duplicate()
	var at: Vector2=foe.at
	raid.axe(PI,&"overhead")
	g.tick(STEP,Vector2.ZERO)
	check(foe.get("hero_swing",{})==swing and foe.at==at and foe.stun<=0,"protected swing moved or delayed")
	check(foe.node.player.current_animation==&"Attack","hit reaction replaced attack")
	for i in 30:
		if raid.elapsed>=swing.contact: break
		g.tick(STEP,Vector2.ZERO)
	check(g.hp<100,"protected swing missed planned contact")
	# Artillery reuses the same recoil style but must still stagger.
	raid._damage(foe,13,g.position_xz,true,&"rising",0)
	check(foe.has("axe_recoil") and foe.stun>0,"tower recoil suppressed")
	if not foe.has("axe_recoil"): return
	var recoil: Dictionary=foe.axe_recoil.duplicate()
	raid.axe(PI)
	check(foe.axe_recoil==recoil,"protected hit overwrote tower control")
	for i in 75: g.tick(STEP,Vector2.ZERO)
	raid.axe(PI)
	check(foe.stun>0,"stagger not restored after chain ended")

func _run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	g=fort.session
	g._set_play_focus(true)
	g.set_physics_process(false)
	raid=g.siege
	raid.begin()
	g.arcade_horde.auto_spawn=false
	chain({"type":"runner"},1)
	chain({"type":"orc"},2)
	chain({"bestiary":"01-drummer"},2)
	chain({"bestiary":"08-reaver"},3)
	chain({"bestiary":"07-ironmaw"},4)
	chain({"bestiary":"10-troll"},5)
	chain({"type":"champion","warlord":true,"arcade_elite":true},6)
	protected_swing()
	var normal:=spawn({"bestiary":"01-drummer"})
	var initial: int=normal.hp
	hold(true)
	for i in 120: g.tick(STEP,Vector2.ZERO)
	hold(false)
	print("DEFAULT HP ",initial," -> ",normal.hp," hero=",g.hp)
	# Two 44-point hits now kill the opening drummer before his counter lands.
	var hits: int=g.events.filter(func(e): return e.kind=="axeHit" and e.target==normal.id).size()
	check(initial==82 and hits==2 and normal.hp==0 and g.hp==100,"opening drummer should fall in two hits")
	# The same drummer never becomes a hidden veteran. Even the toughest
	# tier II sapper falls in two hits. A tier III reaver has time to fight back.
	var later: Array=g.arcade_horde.plan(6).queue.filter(func(row): return row.get("bestiary","")=="01-drummer")
	check(not later.is_empty() and later.all(func(row): return row.hp==initial),"fixed drummer HP")
	var sapper:=spawn({"bestiary":"03-sapper"})
	hold(true)
	for i in 120: g.tick(STEP,Vector2.ZERO)
	hold(false)
	hits=g.events.filter(func(e): return e.kind=="axeHit" and e.target==sapper.id).size()
	check(sapper.max_hp==86 and hits==2 and sapper.hp==0,"tier II siege fighter")
	var reaver:=spawn({"bestiary":"08-reaver"})
	hold(true)
	for i in 210: g.tick(STEP,Vector2.ZERO)
	hold(false)
	hits=g.events.filter(func(e): return e.kind=="axeHit" and e.target==reaver.id).size()
	check(reaver.threat==3 and hits==ceili(reaver.max_hp/44.0) and g.hp<100 and reaver.hp==0,"reaver must retaliate before dying")
	var foe:=spawn({"type":"champion","warlord":true,"arcade_elite":true})
	foe.hp=44
	check(raid._hero_attack(foe),"lethal windup")
	var kills: int=raid.kills
	raid.axe(PI)
	check(foe.hp==0 and raid.kills==kills+1 and not foe.has("hero_swing"),"poise suppressed death")
	print("ENEMY POISE ",g.map_id," errors=",errors)
	quit(int(errors>0))
