extends SceneTree
## Launch the real controller, collision solver, mesh, motion keys and damage path.
## godot --headless --path . --script res://tests/verify_hero_arsenal.gd
const T = preload("res://scenes/hero/techniques.gd")
const KIT = preload("res://scenes/hero/arsenal.gd")
const FX = preload("res://scenes/melee_impact_fx.gd")
var fort:Node3D
var g:Node3D
var kit:RefCounted
var center:Vector2
var errors:=0
var checks:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool,what:String) -> void:
	checks+=1
	if ok: return
	errors+=1
	push_error(what)

func step(dt:float) -> void:
	g.tick(dt,Vector2.ZERO)
	g._update_view(dt)

func target(offset:Vector2) -> Dictionary:
	var f:Dictionary=fort._rune_fixture(g,center+offset,"runner")
	f.hp=5000
	return f

func reposition(f:Dictionary,offset:Vector2) -> void:
	f.at=center+offset
	f.goal=f.at
	f.stun=300.
	f.push=Vector2.ZERO
	f.erase("axe_recoil")
	f.lift=0.

func open() -> void:
	fort._open_live()
	g=fort.session
	g.set_physics_process(false)
	g._set_play_focus(true)
	kit=g.hero_kit
	kit.dynamic_camera=true
	g.siege.begin()
	g.arcade_horde.auto_spawn=false
	if not g.melee_fx:
		g.melee_fx=FX.new()
		g.add_child(g.melee_fx)
		g.melee_fx.setup(g.actor)
	for x in range(-29,30,3):
		for z in range(-29,30,3):
			var p:=Vector2(x,z)
			if p.distance_to(g.camp_center)>g.MAIN.HERO_RADIUS-6.: continue
			if not g._blocked(p,p,0.,6.0,"",false) and g._surface(p,g.data.wet)<.03:
				if not g.siege._line_clear(p,p+Vector2.UP*5.,"",.78): continue
				center=p
				g.position_xz=p
				g.yaw=0.
				g._update_view(.016,true)
				return
	check(false,"no clear terrain fixture")

func visible_weapon(id:int) -> bool:
	for i in kit.T.NAMES.size():
		if g.hero_gear.slots[i].visible!=(i==id): return false
	return true

func strikes() -> void:
	var foe:=target(Vector2.UP*1.55)
	var m:RefCounted=g.hero_motion
	for w in T.NAMES.size():
		check(kit.equip(w) and visible_weapon(w),"exclusive equipped mesh %d"%w)
		step(.40)
		for index in T.STEPS[w].size():
			reposition(foe,Vector2.UP*1.55)
			var code:="%d.%d"%[w,index]
			var hp:int=foe.hp
			check(g.attack("") and m.chain_step==index and not g.attack(""),code+" accepted once")
			var deadline:float=g.attack_at
			var wind:float=g.contact_at-g.now
			step(wind*.67)
			step(wind*.33-.002)
			check(foe.hp==hp and g.contact_at>=0.,code+" no early damage")
			step(.00201)
			var lost:int=hp-foe.hp
			check(g.contact_at<0. and lost==T.STEPS[w][index].damage[0],code+" contact damage %d"%lost)
			check(m.contact_hold>0. and g.hero_camera.impulse==g.now,code+" contact response")
			check(is_equal_approx(m.strike_pose(g.now).u,1.) and is_equal_approx(m.strike_pose(g.now+.01).u,1.),code+" impact hold")
			var trail:RefCounted=g.melee_fx.axe
			var mesh:Node3D=g.hero_gear.slots[w]
			var end:Vector3=mesh.to_global(trail.tip)
			var local:Vector3=g.actor.to_local(end)
			var accent:RefCounted=g.melee_fx.technique
			var reach:float=T.STEPS[w][index].reach
			check(is_equal_approx(accent.along,reach),code+" effect uses attack range")
			if w==T.MAUL and index==1:
				check(end.distance_to(accent.contact)<.12,code+" shockwave centred on hammer head")
			check(local.z<-1.4 and absf(local.x)<.26 and local.y>-.11,code+" point on target "+str(local))
			check(trail.points.size()>=2 and trail.points[-1].distance_to(end)<.005,code+" attached trail")
			check(g.melee_fx.geometry.get_surface_count()==1,code+" one batched mesh")
			step(deadline-g.now+.0001)
			check(g.now>=deadline and hp-foe.hp==lost and m.strike_pose(g.now).is_empty(),code+" no repeated damage")
		check(m.chain_next==0,"chain resets on finisher")
	g.yaw=PI
	step(.9)
	check(g.attack(""),"miss accepted")
	step(g.contact_at-g.now+.002)
	check(m.contact_hold==0. and g.siege.last_axe_impacts.is_empty(),"no hitstop on miss")
	step(g.attack_at-g.now+.01)
	var stamp:float=g.now
	step(.55)
	check(not g.melee_fx.technique.active(stamp+.55),"accent expiry")
	g.yaw=0.
	check(kit.equip(T.SWORD) and g.attack(""),"can queue weapon")
	check(kit.equip(T.MAUL) and kit.pending==T.MAUL and kit.weapon==T.SWORD and visible_weapon(T.SWORD),"no early swap")
	check(not kit.dash(Vector2.RIGHT),"dash must not cancel pending contact")
	var cool:float=g.attack_at
	step(g.contact_at-g.now+.002)
	check(kit.weapon==T.SWORD and kit.move.damage[0]==27 and g.attack_at==cool,"snapshot attack while switching")
	step(cool-g.now+.003)
	check(visible_weapon(T.MAUL) and kit.weapon==T.MAUL and kit.pending<0 and g.hero_motion.chain_next==0,"equip after recovery")

func shapes() -> void:
	var front:=Vector2.UP
	var axe:Dictionary=T.STEPS[T.AXE][0]
	check(T.contains(axe,front*2.,front) and not T.contains(axe,front*2.01,front),"axe reach")
	for sign_side in [-1.,1.]:
		check(T.contains(axe,front.rotated(sign_side*deg_to_rad(44.)),front) and
			not T.contains(axe,front.rotated(sign_side*deg_to_rad(46.)),front),"axe 90 degree sweep")
		check(not T.contains(T.STEPS[T.AXE][2],front.rotated(sign_side*deg_to_rad(35.)),front),"vertical cut stays narrow")
	var f:Dictionary=T.STEPS[T.SPEAR][2]
	check(T.contains(f,front*3.19,front) and not T.contains(f,front*3.21,front),"spear reach")
	check(T.contains(f,Vector2(.44,-2),front) and not T.contains(f,Vector2(.46,-2),front) and
		not T.contains(f,Vector2.DOWN,front),"spear width and line")
	check(T.contains(T.STEPS[T.SWORD][2],Vector2.DOWN*1.8,front) and not T.contains(T.STEPS[T.SWORD][0],Vector2.DOWN,front),"spin exclusivity")
	check(T.contains(T.STEPS[T.MAUL][1],Vector2(1.3,-1.43),front) and not T.contains(T.STEPS[T.MAUL][1],Vector2(1.3,-.15),front),"maul centred on head")
	var foes:Array[Dictionary]=[]
	for i in 7: foes.append(target(front.rotated(i*TAU/7)*1.5))
	check(g.siege.axe(0.,&"side",T.STEPS[T.SWORD][2])==3,"three targets per spin")
	for i in 7: reposition(foes[i],front*(.8+i*.58))
	check(g.siege.axe(0.,&"overhead",f)==3,"pierces front ranks only")
	for chain:Array in T.STEPS:
		for attack:Dictionary in chain:
			var cap:=3 if attack==chain.back() and chain!=T.STEPS[T.AXE] else 2
			check(attack.damage.size()==cap,"contact cap for "+str(attack))
	for i in 7: reposition(foes[i],Vector2.RIGHT*6.)
	reposition(foes[0],front*2.35)
	var p:=center+front*1.15
	var cell:=Vector2i((p/5.).floor())
	var wall:=[p.x-.55,p.y,p.x+.55,p.y,.19,2.,null]
	g.buckets.get_or_add(cell,[]).append(wall)
	check(g.siege.axe(0.,&"overhead",f)==0,"cannot stab through cover")
	reposition(foes[0],Vector2.RIGHT*6.)
	check(kit.dash(front),"dash towards wall")
	step(.23)
	check(center.distance_to(g.position_xz)<1. and g.position_xz.y>p.y and kit.charged_until<g.now,"wall stopped dash before charge")
	g.buckets[cell].erase(wall)

func aiming() -> void:
	check(kit.equip(T.SPEAR),"select spear")
	var foe:=target(Vector2(.87,-2.16))
	check(g.attack(""),"thrust assist")
	var lock:float=g.hero_motion.strike_yaw
	check(lock<-.18 and lock>=-PI*.10 and g.yaw==0.,"assist within 18 degrees, camera untouched")
	var hp:int=foe.hp
	g.yaw=-.73
	step(g.contact_at-g.now+.002)
	check(foe.hp==hp-37 and g.hero_motion.strike_yaw==lock and g.yaw==-.73,"target locked at wind-up")
	reposition(foe,Vector2(.86,-2.14))
	var near:=target(Vector2(-.33,-.78))
	check(kit.thrust_heading(0.)==0.,"straight thrust overrides angled target")
	reposition(near,Vector2.DOWN*2.)
	reposition(foe,Vector2(1.38,-1.91))
	check(kit.thrust_heading(0.)==0.,"no side or rear auto-target")
	reposition(foe,Vector2(.86,-2.14))
	var p:=center+Vector2(.43,-1.07)
	var wall:=[p.x-.6,p.y,p.x+.6,p.y,.20,2.,null]
	g.buckets.get_or_add(Vector2i((p/5.).floor()),[]).append(wall)
	check(kit.thrust_heading(0.)==0.,"no assist through cover")

func buffered_dodge() -> void:
	# In the slash cone, outside the dodge lane. Crowd separation can
	# otherwise add an unrelated displacement to the hero at the end.
	var foe:=target(Vector2(1.02,-1.27))
	var before:int=foe.hp
	check(kit.equip(T.SWORD) and g.attack(""),"sword before buffered dodge")
	var ready:float=g.attack_at
	g.melee_held=true
	check(kit.dash(Vector2.ZERO,true) and not kit.dashing(),"press during the cut is remembered")
	g.yaw=PI*.5
	step(g.contact_at-g.now+.001)
	check(foe.hp<before and not kit.dashing() and g.contact_at<0.,"land the queued hit first")
	before=foe.hp
	step(.061)
	check(kit.dashing() and kit.dash_direction==Vector2.UP and g.attack_at==ready,"remember direction, preserve recovery")
	g.cancel_melee_input()
	step(.27)
	check(g.position_xz.distance_to(center+Vector2.UP*KIT.DASH_LENGTH)<.003 and foe.hp==before,"one hit then one dodge")
	check(not kit.dash(Vector2.LEFT,true),"no buffered action during cooldown")
	step(3.)
	g.position_xz=center
	g.yaw=0.
	check(kit.equip(T.MAUL) and g.attack(""),"heavy swing")
	check(not kit.dash(Vector2.UP,true),"no stale dodge during a long windup")
	step(g.contact_at-g.now-.08)
	check(kit.dash(Vector2.LEFT,true),"late dodge accepted")
	g.cancel_melee_input()
	step(.19)
	check(not kit.dashing() and kit.dash_ready<g.now,"clearing input also clears the dodge")

func dash_and_perks() -> void:
	var m:RefCounted=g.hero_motion
	check(kit.equip(T.SWORD) and kit.dash(Vector2.ZERO),"forward dash")
	g.jump()
	check(not kit.dash(Vector2.LEFT) and g.jump_buffer<=g.now and not g.attack(""),"no stacked dash, jump or early strike")
	step(.09)
	check(kit.dashing() and g.hero_camera.shift.length()>.1,"camera leads a dash")
	check(g.melee_fx.technique.track.size()>2 and g.melee_fx.technique.track.size()<=14,"capped boot trail")
	step(.13)
	check(absf(g.position_xz.distance_to(center)-KIT.DASH_LENGTH)<.003,"frame independent dash")
	check(g.attack("") and kit.move.charged and kit.move.power==1.25,"charged first strike")
	step(.4)
	check(g.attack("") and not kit.move.charged and kit.move.power==1.,"one charge per dash")
	step(.4)
	check(not kit.dash(Vector2.RIGHT),"dash cooldown")
	g.position_xz=center
	step(2.4)
	g.jump()
	step(.04)
	check(not kit.dash(Vector2.LEFT),"no dash in midair")
	step(1.)
	kit.award_through(19)
	check(not kit.spend(-1) and not kit.spend(5),"invalid category")
	for skill in 5:
		for i in 3: check(kit.spend(skill),"allocate point")
		check(kit.rune(skill),"third rank passive")
	check(kit.max_health()==136 and g.hp==136 and kit.dash_period()==2.25,"stats applied")
	check(is_equal_approx(kit.power(true),1.24*1.20) and is_equal_approx(kit.tempo(),1.15),"multipliers")
	g.hp=38
	var front:=target(Vector2.UP*1.7)
	var back:=target(Vector2.DOWN*1.8)
	for index in 3:
		reposition(front,Vector2.UP*1.7)
		reposition(back,Vector2.DOWN*1.8)
		var hp:int=front.hp
		check(g.attack("") and m.chain_step==index,"combo with upgrades")
		var period:float=g.attack_at-g.now
		check(is_equal_approx(period,float(T.STEPS[T.SWORD][index].period)/1.15),"tempo recomputes duration")
		step(g.contact_at-g.now+.002)
		var damage:=roundi(T.STEPS[T.SWORD][index].damage[0]*1.24*(1.2 if index==2 else 1.))
		check(hp-front.hp==damage,"actual upgraded damage")
		check(g.hp==(50 if index==2 else 38),"heal once on confirmed finisher, double below half")
		step(g.attack_at-g.now+.003)
	reposition(front,Vector2.RIGHT*7.)
	reposition(back,Vector2.LEFT*7.)
	for i in 3:
		check(g.attack(""),"miss chain")
		step(g.contact_at-g.now+.001)
		step(g.attack_at-g.now+.001)
	check(g.hp==50,"missed finisher does not heal")
	check(g.attack(""),"open dash link")
	step(.16)
	var original:float=g.attack_at
	check(kit.dash(Vector2.RIGHT) and g.attack_at==original,"cancel recovery without resetting attack timer")
	step(.25)
	check(g.attack("") and m.chain_step==1 and is_equal_approx(kit.move.power,1.24*1.50),"rank three dash charge and retained combo")
	var saved:int=kit.points
	check(g.hurt_hero(500,"probe") and g.hp==0 and g.contact_at<0. and not kit.dashing(),"death cancels buffered combat")
	check(not kit.spend(0) and not kit.equip(3) and not kit.dash(Vector2.RIGHT),"downed inputs")
	g._revive_hero(true)
	check(kit.points==saved and g.hp==75 and kit.weapon==T.SWORD,"revive preserves mastery and maximum health")

func hearth_orbit() -> void:
	# The real Frontier collider is as high as a tree to keep jumpers out.
	# Orbit next to it in shoulder view, without touching the map's physics.
	g.overhead=false
	g.position_xz=Vector2(-1.6,.7)
	g.distance=6.9
	g.pitch=.5
	g.yaw=-PI
	g._update_view(.016,true)
	check(g._blocked(Vector2(-2,0),Vector2.ZERO,3.),"hearth still stops a jump")
	var focus:Vector3=g.actor.position+Vector3.UP*(2.35-g.hero_camera.close_frame(g))
	var shortest:=INF
	for i in 121:
		g.yaw=-PI-PI*i/120.
		g.now+=1./60.
		g._update_camera(1./60.,false)
		shortest=minf(shortest,g.cam.position.distance_to(focus))
	check(shortest>6.5,"hearth cannot push camera into helmet")
	var mid:Vector2=g.position_xz+Vector2.RIGHT*3.
	var pillar:=[mid.x,mid.y,mid.x,mid.y,.51,100.,null,"rock"]
	g.buckets.get_or_add(Vector2i((mid/5.).floor()),[]).append(pillar)
	g.yaw=PI*.5
	g._update_camera(.016,true)
	check(g.cam.position.distance_to(focus)<3.5,"opaque cover still blocks camera")

func director() -> void:
	var cam:Camera3D=g.cam
	var c:RefCounted=g.hero_camera
	var m:RefCounted=g.hero_motion
	g.overhead=false
	g.distance=4.5
	g.pitch=.32
	g.yaw=-PI*.50
	g._update_view(.016,true)
	var before:=cam.global_position
	g.pace=Vector2.RIGHT*(g.HERO_RUN_SPEED*g.arcade_horde.SPEED)
	for i in 45:
		g.now+=1./60.
		g._update_camera(1./60.,false)
	# Camera lead follows velocity. Require at least 35 ms of travel ahead.
	check(c.shift.x>g.pace.x*.035 and c.zoom>.07,"sprint widens shot with direction lead")
	var floor_pixel:=cam.unproject_position(g.actor.global_position)
	check(floor_pixel.y<g.field_hud.size.y-g.field_hud.RIBBON_TOP,"ankles clear of card ribbon")
	var first:=cam.global_position
	for i in 5: target(Vector2.RIGHT.rotated(TAU*i/5.)*2.)
	for i in 48:
		g.now+=1./60.
		g._update_camera(1./60.,false)
	check(c.pitch_lift>.28 and cam.global_position.y>first.y+.5,"close pack raises chase camera")
	check(is_equal_approx(g.pitch,.32) and is_equal_approx(g.distance,4.5),"framing never rewrites player input")
	kit.equip(T.MAUL)
	m.strike_yaw=g.yaw
	c.impact(g)
	g.now+=.02
	g._update_camera(.02,false)
	check(c.roll!=0. and absf(c.roll)<.022,"bounded response to contact")
	kit.dynamic_camera=false
	g._update_camera(.016,false)
	check(c.roll==0. and c.zoom==0. and c.shift==Vector3.ZERO and c.pitch_lift==0.,"steady camera is an opt out")
	g.pace=Vector2.ZERO
	for i in 60:
		g.now+=1./60.
		g._update_camera(1./60.,false)
	check(before.distance_to(cam.global_position)<.01,"drift free reset")
	kit.dynamic_camera=true
	g.select_build_slot(0)
	g._update_camera(.016,false)
	var locked:Vector2=g.build.aim_point()
	c.impact(g)
	for i in 30:
		g.now+=1./60.
		g._update_camera(1./60.,false)
	check(c.shift==Vector3.ZERO and c.zoom==0. and c.roll==0. and c.pitch_lift==0.,"construction lock")
	check(locked.distance_to(g.build.aim_point())<.01,"steady placement ray at minimum zoom")

func run() -> void:
	fort=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for test:Callable in [strikes,shapes,aiming,buffered_dodge,dash_and_perks,hearth_orbit,director]:
		open()
		test.call()
		fort._leave_live()
		await process_frame
	await fort.menu.stop_music_for_exit()
	fort.queue_free()
	await process_frame
	print("HERO ARSENAL 11 strikes, mesh, reach, charges, runes and camera checks=",checks," errors=",errors)
	quit(1 if errors else 0)
