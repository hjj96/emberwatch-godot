extends SubViewport
## A second Stoneborn rig, built only on the first visit to the armory.
## Sample the real chain and edge curves without ever ticking the match.
const KIT = preload("res://scenes/hero/arsenal.gd")
const T = preload("res://scenes/hero/techniques.gd")
const ACTION = preload("res://scenes/hero/action.gd")
var m:=preload("res://scenes/hero_motion.gd").new()
var expression:=preload("res://scenes/hero_expression.gd").new()
var gear:=preload("res://scenes/hero/gear.gd").new()
var mantle:=preload("res://scenes/hero_mantle.gd").new()
var strokes:=preload("res://scenes/melee_impact_fx.gd").new()
var cam:=Camera3D.new()
var actor:Node3D
var joints:Dictionary={}
var clock:=0.
var next:=-1.
var tempo:=1.
var remaining:=0
var angle:=0.
var target_angle:=0.
var busy:=0.

func setup() -> void:
	size=Vector2i(850,560)
	own_world_3d=true
	transparent_bg=true
	msaa_3d=Viewport.MSAA_4X
	gui_disable_input=true
	render_target_update_mode=SubViewport.UPDATE_DISABLED
	var cast:Node3D=preload("res://assets/frontier-live-heroes.glb").instantiate()
	actor=cast.find_child("Hero_host",true,false)
	actor.get_parent().remove_child(actor)
	cast.free()
	add_child(actor)
	for key in ["HandR","HandL","BodyPivot","HeadPivot","FootL","FootR"]:
		var joint:Node3D=actor.find_child(key,true,false)
		joints[key]=[joint,joint.position,joint.rotation]
	actor.position=Vector3.ZERO
	preload("res://scenes/axe_trail.gd").setup_grip(actor)
	preload("res://scenes/frontier_finish.gd").apply(actor,true)
	expression.setup(actor)
	gear.fit(joints,actor.find_child("Floating axe*",true,false))
	mantle.fit(actor,joints.BodyPivot[0])
	add_child(strokes)
	strokes.setup(actor)
	var sky:=Environment.new()
	sky.background_mode=Environment.BG_COLOR
	sky.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color=Color("dfebff")
	sky.ambient_light_energy=.42
	cam.environment=sky
	add_child(cam)
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=3.54
	var target:=Vector3(.34,1.23,-.27)
	cam.position=target+Vector3(-3.78,2.1,-8.)
	cam.look_at(target)
	cam.current=true
	_light(Vector3(3.5,6,-5),Color("fff0d6"),1.31)
	_light(Vector3(-3.3,1.8,-1.),Color("92ccff"),.61)
	_light(Vector3(1.,2.,4.),Color("ffb849"),2.18)

func _light(p:Vector3,c:Color,power:float) -> void:
	var key:=DirectionalLight3D.new()
	add_child(key)
	key.position=p
	key.look_at(Vector3.ZERO)
	key.light_color=c
	key.light_energy=power

func select(id:int,rate:float,demonstrate:bool) -> void:
	render_target_update_mode=SubViewport.UPDATE_ALWAYS
	m.cancel_strike()
	m.weapon=id
	m.chain_step=-1
	gear.equip(id)
	tempo=rate
	strokes.clear_impact()
	remaining=T.STEPS[id].size() if demonstrate else 0
	next=clock+.17
	pose(0.)

func pose(dt:float) -> void:
	clock+=dt
	if remaining>0 and clock>=next:
		var timing:=KIT.start_chain(m,m.weapon,clock,tempo)
		next=clock+timing.y
		m.swing(0.,clock,clock+timing.x,next,false)
		remaining-=1
	var act:=m.strike_pose(clock)
	var mix:float=act.get("mix",0.)
	var breath:=sin(clock*2.7)*(1.-mix)
	var spread:=1. if not act.is_empty() or remaining>0 else 0.
	busy=lerpf(busy,spread,1.-exp(-dt*12.))
	angle=lerp_angle(angle,target_angle,1.-exp(-dt*11.))
	actor.rotation.y=angle+.082*sin(clock*1.35)-busy*.29
	for key:String in joints:
		var ref:Array=joints[key]
		var piece:Node3D=ref[0]
		piece.position=ref[1]
		piece.rotation=ref[2]
		if not act.is_empty(): ACTION.strike_joint(key,piece,act,false)
	var chest:Node3D=joints.BodyPivot[0]
	var head:Node3D=joints.HeadPivot[0]
	chest.position.y+=breath*.033
	chest.rotation.y+=breath*.049
	head.rotation.x+=breath*.044
	head.rotation.y+=.21*(1.-mix)
	joints.HandR[0].position.y+=.046*breath
	joints.HandL[0].position.y-=.049*breath
	ACTION.stance(joints,m,act,1.-mix)
	var weights:={"chest_pitch":chest.rotation.x,"chest_roll":chest.rotation.z,"chest_y":breath*.033,"sprint":0.,"settle":0.}
	expression.pose(clock,dt,m,weights,mix,{},true,{})
	mantle.follow(dt)
	var long_weapon:=m.weapon==T.SPEAR
	cam.size=2.93+(.24 if long_weapon else .19 if m.weapon==T.MAUL else 0.)+busy*(1.78 if long_weapon else 1.14)
	gear.metal.set_shader_parameter("charge",1.-smoothstep(.012,.22,absf(clock-m.strike_contact)))
	strokes.draw_tick(clock,Vector3.ZERO,m,cam)
