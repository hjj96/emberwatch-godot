extends "res://scenes/forge_fx_canvas.gd"
## Flight paths are sampled in siege seconds, including delayed volleys. Only
## loaded, detachable GLB models need a node. All other ammunition is batched.
func projectile(a: Vector3,b: Vector3,age: float,delay: float,tone: Color,radius: float,arc: float,s: Dictionary={}) -> void:
	if not visible_fx: return
	var id := int(s.get("id",0))
	var mode := str(s.get("mode",""))
	if id == 16:
		var rail := int(s.get("round",1))-1
		a += a.direction_to(b).cross(UP).normalized()*rail*.194
	var split: bool = id == 54 and (mode == "direct" or s.get("shard",false))
	var carries := id in [8,9,10,11,21,22,25,28,29,36,37,38,45,50,51,52,53,54,55,56]
	if id in [22,35]:
		_cue(Layer.AREA,_shadow,age+delay,{"p":_ground(b),"r":s.get("radius",2.4)})
	if carries and not split and mode != "echo_minor":
		var row: Dictionary = combat.g.build.records.get(s.get("source",""),{})
		if _carry(row,a,b,age,delay,arc,s): return
	var ghost := mode == "echo_minor"
	if ghost and id == 5: a += UP*.86
	if ghost: _cue(Layer.FLIGHT,_echo,delay+.16,{"a":a,"b":b,"id":id})
	_cue(Layer.FLIGHT,_flight,age,{"a":a,"b":b,"arc":arc,"r":radius,"tone":tone,"id":id,
		"ghost":ghost,"shot":s,"phase":delay*15.0},delay)

func payload(row: Dictionary,a: Vector3,b: Vector3,age: float,delay: float,arc: float) -> void:
	if not visible_fx: return
	if not _carry(row,a,b,age,delay,arc,{}):
		projectile(a,b,age,delay,ICE,.56,arc)

func _carry(row: Dictionary,a: Vector3,b: Vector3,age: float,delay: float,arc: float,s: Dictionary) -> bool:
	if not is_instance_valid(row.get("node")): return false
	var id := int(row.forge_id)
	# Rounds extracted from a merged GLB use the weapon's origin. They need
	# their own centre of rotation, unlike the already centred payloads.
	var split := id < 51
	var piece := "Round" if split else "Payload"
	var launch_axis := Vector3.ZERO
	if id == 50:
		var rail := clampi(roundi((delay-.01)/.36),0,4)
		piece = "Rocket%d"%rail
		launch_axis = Vector3(.768-.385*rail,1,.66-.432*rail).normalized()
	if id == 29:
		if delay > 0.0:
			piece = "RoundL"
			launch_axis = Vector3(-.144,1,-1.174).normalized()
		else:
			launch_axis = Vector3(.15,1,-1.179).normalized()
	var original: MeshInstance3D = row.node.find_child(piece,true,false) as MeshInstance3D
	if not original: return false
	var pivot := original.mesh.get_aabb().get_center() if split else Vector3.ZERO
	# The rig owns the visibility of the loaded version. Share its mesh, with
	# the complete parent scale applied once at takeoff. No animation copy.
	var model := MeshInstance3D.new()
	model.name = "FlyingPayload"
	model.mesh = original.mesh
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.hide()
	add_child(model)
	var extra := .48 if id == 61 else .64 if id == 62 else 0.0
	if id != 22 and not (id == 25 and delay > 0):
		a = original.to_global(pivot)
	if id == 62: b = _ground(b,1.08)
	_cue(Layer.FLIGHT,_model,age+extra,{"model":model,"a":a,"b":b,"arc":arc,"duration":age,
		"axes":original.global_basis,"id":id,"shot":s,"pivot":pivot,"axis":launch_axis},delay)
	return true

func _model(c: Dictionary,_u: float,sec: float) -> void:
	var a: Vector3 = c.a
	var b := _destination(c)
	var t := minf(1.0,sec/float(c.duration))
	var back := maxf(0.0,sec-float(c.duration))
	var travel := t
	var forward := a.direction_to(b)
	var side := forward.cross(UP).normalized()
	if side.is_zero_approx(): side = Vector3.RIGHT
	var axes: Basis = c.axes
	var lift := float(c.arc)*4.0*t*(1.0-t)
	if c.id == 61 and back > 0.0:
		var v := back/.48
		travel -= v
		lift = 3.6*v*(1.0-v)
	var p := a.lerp(b,travel)+UP*lift
	match c.id:
		29,50:
			var facing := (axes*Vector3(c.axis)).normalized()
			var tangent := (b-a+UP*float(c.arc)*4*(1-2*t)).normalized()
			if not tangent.is_zero_approx():
				axes = Basis(Quaternion(facing,tangent))*axes
				var tail := p-tangent*.48
				_fire(tail,-tangent,.79,sec)
				_ribbon(tail,tail-tangent*1.72,.87,c.shot.tone,.88)
				_halo(tail,1.51,c.shot.tone,.51)
		8,9,10,11,21,22,25,28,36,37,38,45:
			axes = Basis(side,-TAU*t)*axes
			var tangent := (b-a+UP*float(c.arc)*4*(1-2*t)).normalized()
			var tone: Color = c.shot.get("tone",GOLD)
			if c.id in [11,22]:
				_fire(p-tangent*.26,-tangent,1.42,sec)
				_halo(p,2.1,EMBER,.49)
			elif c.id == 10:
				_arc(p-side*.43,p+side*.43,.08,ICE,sec)
			elif c.id == 21:
				for i in 4:
					_orb(p-tangent*(.45+.21*i)+side*sin(i*1.94)*.31,.17-i*.03,Color("c6a188"))
			else:
				_ribbon(p,p-tangent*1.96,.68,tone,.62)
				_halo(p,1.55,tone,.41)
		51,54:
			if not forward.is_zero_approx():
				axes = Basis.looking_at(forward,side.cross(forward).normalized()).scaled_local(axes.get_scale())
			if c.id == 54:
				var bundle := smoothstep(0,.27,t)
				axes = axes.scaled_local(Vector3(1-.76*bundle,1-.31*bundle,1))
		56:
			var size := 1.0+.78*t
			axes = (Basis(side,-a.distance_to(b)*log(size)/.51)*axes).scaled_local(ONE*size)
			# At launch the projectile rests forward of the rig centre.
			# Blend onto the same segment the passenger's collision uses.
			var path: Vector2 = c.shot.origin.lerp(c.shot.aim,t)
			p = p.lerp(_at(path,.66*size),smoothstep(0,.17,t))
			for j in 5:
				var w := fmod(t*4.6+.22*j,1.0)
				_orb(p-forward*(.5+w)+side*cos(j*2.7)*.55+UP*(-.22+w*(1.4-w)),.19*(1-w),ICE)
		61:
			axes = Basis(side,-TAU*(t+back/.48))*axes
			var path := forward if back == 0.0 else -forward
			for i: int in [-1,0,1]:
				var at := p+side*i*.31
				_rod(at-path*.28,at-path*1.64,.09,ICE,Shape.CONE)
			_halo(p,2.7,ICE,.59)
		62:
			axes = Basis(UP,smoothstep(.78,1.0,t)*PI*.5)*axes
			var melt := 1.0-smoothstep(.43,.64,back)
			axes = axes.scaled_local(ONE*maxf(.001,melt))
			p -= UP*(1.0-melt)*.6
			_ice_path(a,b,side,t,melt)
		_:
			axes = Basis(side,-TAU*t)*axes
	if c.id in [51,52,53,54,55]:
		_ribbon(p,p-forward*1.75,.53,ICE,.73)
		_halo(p,1.6,ICE,.36)
		for j in 4:
			var w := fmod(t*3.0+.24*j,1.0)
			_orb(p-forward*w*1.83+side*sin(j*2.7)*.28,.13*(1-w),PEARL)
	c.model.transform = Transform3D(axes,p-axes*Vector3(c.pivot))
	c.model.show()

func _ice_path(a: Vector3,b: Vector3,side: Vector3,t: float,k: float) -> void:
	var n := clampi(ceili(a.distance_to(b)/.74),3,18)
	for i in n:
		var v := (i+.5)/n
		if v > t+.04: break
		var point := _ground(a.lerp(b,v),.06)
		_draw_part(Shape.POOL,point,Vector3(2.4,.15,2.4)*k,Color("81deff81"))
		for signum: int in [-1,1]:
			var edge := point+side*signum*.96
			_rod(edge,edge+UP*(.32+.17*cos(i*4.0))*k+side*signum*.19,.28*k,ICE,Shape.CONE)

func _shadow(c: Dictionary,t: float,_sec: float) -> void:
	var p: Vector3 = c.p
	var radius := float(c.r)
	_draw_part(Shape.POOL,p,Vector3(2*radius,.12,2*radius),Color(INK,.12+.30*t))
	_ring(p+UP*.04,radius,Color(EMBER,.4+.5*t))
	_ring(p+UP*.07,radius*(1.0-t),Color(GOLD,.6))

func _echo(c: Dictionary,t: float,_sec: float) -> void:
	var p: Vector3 = c.a
	var dir := p.direction_to(c.b)
	var side := dir.cross(UP).normalized()
	if dir.is_zero_approx() or side.is_zero_approx(): return
	var k := 1.0-smoothstep(.58,1,t)
	_halo(p,2.3,MAGIC,.42*k)
	if c.id == 5:
		for i: int in [-1,1]:
			var shoulder := p+side*i*.85-dir*.12
			var tip := p+side*i*1.42-dir*.61
			_rod(p,shoulder,.14*k,MAGIC)
			_rod(shoulder,tip,.11*k,PEARL,Shape.CONE)
			_rod(tip,p-dir*(.61+.62*k),.04*k,MAGIC)
	else:
		_ring(p,.51+.16*t,Color(MAGIC,k),dir,1.7)
		_ring(p+dir*.2,.36,Color(PEARL,k),dir)

# Only direct shots can follow a moving enemy. Ground and line attacks
# keep their original world coordinates even after their target moves.
func _destination(c: Dictionary) -> Vector3:
	var s: Dictionary = c.shot
	var id := int(c.id)
	if not s.has("target") or id not in [4,5,6,7,16,20,23,26,29,33,39,40,51,54]: return c.b
	if id == 29 and (c.get("axis",Vector3.ZERO).x < 0 or c.get("phase",0.0) > 0.0): return c.b
	if id == 54 and s.get("shard",false): return c.b
	if id in [4,5,7,20,51] and s.get("radius",0.0) > 0.0: return c.b
	var foe: Dictionary = c.get("follow",s.target)
	if foe.get("hp",0) <= 0:
		if id in [23,33]:
			foe = combat.aim_rules.strongest(s.origin,s.range,s.air)
		elif id in [16,26,39]:
			var nearby: Array[Dictionary] = combat._circle(s,s.aim,4.2)
			if not nearby.is_empty(): foe = nearby[0]
		if foe.is_empty() or foe.hp <= 0: return c.b
		c.follow = foe
	return _at(foe.at,.78+float(foe.get("lift",0)))

func _flight(c: Dictionary,t: float,sec: float) -> void:
	var id := int(c.id)
	var tone: Color = c.tone
	var a: Vector3 = c.a
	var b := _destination(c)
	var d := a.direction_to(b)
	if d.is_zero_approx(): d = Vector3.DOWN
	var side := d.cross(UP).normalized()
	if side.is_zero_approx(): side = Vector3.RIGHT
	var p := a.lerp(b,t)+UP*(float(c.arc)*4*t*(1.0-t))
	var r := float(c.r)
	var angle := t*TAU
	var ghost := bool(c.ghost)
	var trail := true
	if id == 20 and c.shot.get("mode","") == "intercept":
		_draw_part(Shape.METAL,p,ONE*.51,Color("716474"))
		for i: int in [-1,1]:
			var wing := p+side*i*.53+UP*(.51+.32*sin(sec*39))
			_rod(p+UP*.2,wing,.26,INK)
			_rod(wing,wing+side*i*.66-d*.19,.28,INK,Shape.CONE)
		_halo(p,1.38,MAGIC,.54)
		return
	match id:
		4,5,6,7,16,20,31:
			_bolt(p,d,side,tone,1.28 if id == 31 else .89 if id == 16 else 1.0,ghost)
			if id == 7: _fire(p,-d,.85,sec)
			if id == 6 or id == 31: _arc(p+d*.4,p-d*.92,.038,tone,sec)
		8,28,36:
			_vial(p,UP.rotated(side,angle),.47 if id == 36 else .32)
		9,10,11,21,22,35:
			var fiery := id in [11,22,35]
			_rock(p,side,angle,.68 if id == 21 else .47,tone,fiery,ghost)
			if fiery: _fire(p,-d,1.35,sec)
			if id == 10: _arc(p+side*.46,p-side*.46,.075,ICE,sec)
		18:
			_knife(p,d,side,tone)
		23:
			var wing := side*.48+UP*(sin(sec*80)*.22)
			p += side*sin(t*PI)*sin(c.phase)*.98
			_draw_part(Shape.METAL,p,Vector3(.32,.33,.41),Color("2d4943"))
			_orb(p+d*.19+UP*.08,.2,VENOM)
			for i: int in [-1,1]: _rod(p,p+wing*i,.16,Color("eeffaabd"),Shape.FAINT)
		24,46:
			_cyclone(_ground(p),1.25 if id == 24 else .85,sec)
			trail = false
		25,37,45:
			_bomb(p,side,angle,id)
		26,39,40:
			_rod(p-d*.4,p,.18,INK)
			_rod(p,p+d*.26,.19,tone,Shape.CONE)
			_ring(p,.113,PEARL,d,1.22)
		29,50:
			var tangent := (b-a+UP*float(c.arc)*4*(1-2*t)).normalized()
			if tangent.is_zero_approx(): tangent = d
			_rod(p-tangent*.4,p+tangent*.25,.26,Color("a82f39"))
			_rod(p+tangent*.24,p+tangent*.59,.37,tone,Shape.CONE)
			for i: int in [-1,1]: _rod(p-tangent*.24,p-tangent*.56+side*i*.22,.15,GOLD,Shape.CONE)
			_fire(p-tangent*.47,-tangent,.74,sec)
		32:
			p = p.lerp(_ground(p,.78),smoothstep(0,.18,t))
			_ring(p,.76,EMBER,side,4.0)
			_ring(p,.68,GOLD,side,3.8)
			_ring(p,.59,INK,side,3.0)
			for i in 8:
				var spoke := UP.rotated(side,i*TAU/8-t*a.distance_to(b)/.75)
				_rod(p,p+spoke*.69,.086,GOLD)
				_rod(p+spoke*.68,p+spoke*1.04-d*.2,.22,EMBER,Shape.CONE)
			_orb(p,.31,INK)
			_fire(p-d*.44,-d,1.27,sec)
		33,43:
			var prev := p
			for j in 10:
				var v := j*.125
				var next := p-d*v+side*sin(v*5.0+angle)*v*.24+UP*(v*.15)
				_rod(prev,next,.27-v*.18,Color("276255"))
				_rod(prev+view.z*.09,next+view.z*.09,.093-v*.06,VENOM)
				prev = next
			_knife(p+d*.49,d,side,VENOM)
			_orb(p,.34,Color("2c8066"))
			for i: int in [-1,1]: _orb(p+side*i*.12+UP*.1,.096,GOLD)
		38:
			_monolith(p,Basis(side,angle),.55)
		42:
			_tide(_ground(p),d,side,float(c.shot.get("radius",2.1)),sec)
			trail = false
		49:
			for i in 5:
				var offset := p+UP*(i*.13-.25)
				var cone := .21+.095*sin(i*1.1)
				_rod(offset,offset+UP*.25,cone*1.55,Color("bf7840") if i%2 else Color("75422a"),Shape.GEM)
			_orb(p+UP*.34,.17,GOLD)
		51,54:
			_rod(p-d*.58,p+d*.45,.32,ICE,Shape.GEM)
			_rod(p-d*.47+view.z*.08,p+d*.45,.10,PEARL,Shape.CONE)
		_:
			var size := maxf(.22,r)
			if id in [12,13,14,15,62]:
				_draw_part(Shape.METAL,p,ONE*size*2.12,Color("413a63") if ghost else INK)
				_ring(p,size*1.1,tone,d,2.6)
				_ring(p+d*size*.48,size,tone,d,1.85)
			else:
				_orb(p,size*1.65,tone)
				_ring(p,size*1.27,PEARL,UP.rotated(side,angle),1.4)
				_ring(p,size*1.12,tone,d,1.8)
			if id == 15: _fire(p,-d,.88,sec)
	if trail:
		_ribbon(p-d*.23,p-d*1.53,.38,tone,.68)
		_halo(p,1.36,tone,.37)
		if not crowded:
			for i in 4:
				var u := fmod(.27*i+t*3.0,1.0)
				_orb(p-d*(.2+1.6*u)+side*(.21*cos(i*2.1)),.108*(1-u),tone)

func _bolt(p: Vector3,d: Vector3,side: Vector3,tone: Color,k: float,ghost: bool) -> void:
	var tail := p-d*k*.88
	var tip := p+d*k*.48
	_rod(tail,tip,.11*k,MAGIC if ghost else Color("75442c"))
	_rod(tip-d*.05,tip+d*k*.41,.32*k,tone,Shape.CONE)
	_rod(tip+view.z*.11,tip+d*k*.41,.088,PEARL,Shape.CONE)
	_rod(tip-d*.23,tip-d*.12,.16*k,GOLD)
	for i: int in [-1,1]:
		_rod(tail,tail-d*.33+side*i*.16,.16,tone,Shape.CONE)
		_rod(tail,tail-d*.33+UP*i*.16,.12,PEARL,Shape.CONE)

func _vial(p: Vector3,neck: Vector3,r: float) -> void:
	_draw_part(Shape.METAL,p,ONE*r*2,Color("48774a"))
	_draw_part(Shape.POOL,p,ONE*r*2.18,Color("d5ffb754"))
	_ring(p,r*1.04,VENOM,neck,2)
	_orb(p+view.z*r*.92+view.x*r*.23,r*.39,PEARL)
	_rod(p+neck*r*.8,p+neck*r*1.5,r*.84,Color("9dd75d"))
	_rod(p+neck*r*1.4,p+neck*r*1.72,r*.74,Color("885432"))
	_ring(p+neck*r*1.38,r*.45,GOLD,neck,1.8)

func _rock(p: Vector3,side: Vector3,angle: float,r: float,tone: Color,fiery: bool,ghost: bool) -> void:
	var turn := Basis(side,angle)
	var color := EMBER if fiery else MAGIC if ghost else tone
	_draw_part(Shape.ORB,p,ONE*r*1.84,color,turn)
	for i in 6:
		var v := turn*_dir(i*TAU/6)
		var point := p+r*(v*.54+UP*(.22 if i%2 else -.22))
		var paint := Color("755788") if ghost else Color("533535") if fiery else Color("716473")
		_draw_part(Shape.BLOCK,point,Vector3(.93,1.18,.88)*r,paint,turn*Basis(UP,i))
	_ring(p,r*.99,color,turn*UP,1.62)

func _knife(p: Vector3,d: Vector3,side: Vector3,tone: Color) -> void:
	_rod(p-d*.4,p,.12,INK)
	_rod(p-side*.24,p+side*.24,.09,GOLD)
	_rod(p,p+d*.69,.27,tone,Shape.CONE)
	_rod(p+view.z*.11,p+d*.69,.1,PEARL,Shape.CONE)

func _bomb(p: Vector3,side: Vector3,angle: float,id: int) -> void:
	var axis := UP.rotated(side,angle)
	_draw_part(Shape.METAL,p,ONE*.94,INK)
	_ring(p,.48,GOLD,axis,3)
	if id == 45:
		_helmet(p+UP*.34,side)
		return
	if id == 37:
		_rod(p+axis*.31,p+axis*.51,.77,Color("9e7042"))
		_ring(p,.48,EMBER,side,3)
	_rod(p+axis*.44,p+axis*.64,.21,Color("71513d"))
	_rod(p+axis*.64,p+axis*.81+side*.15,.073,GOLD)
	_orb(p+axis*.81+side*.15,.17,EMBER)

func _helmet(p: Vector3,side: Vector3) -> void:
	_draw_part(Shape.METAL,p,Vector3(1,.62,1),Color("727198"))
	_ring(p,.5,GOLD,UP,2.4)
	for i: int in [-1,1]:
		var tip := p+side*i*.69+UP*.16
		_rod(p+UP*.2,tip,.21,Color("ffdeb0"))
		_rod(tip,tip+UP*.4+side*i*.1,.21,PEARL,Shape.CONE)

func _fire(p: Vector3,dir: Vector3,length: float,sec: float) -> void:
	_rod(p,p+dir*length,.48,EMBER,Shape.CONE)
	_rod(p+view.z*.14,p+dir*length*.67+view.z*.11,.22,GOLD,Shape.CONE)
	if not crowded:
		for i in 4:
			var u := fmod(sec*3+.25*i,1.0)
			_orb(p+dir*u*length+_dir(2*i)*.24+UP*u*.16,.13*(1-u),GOLD)

func _cyclone(p: Vector3,r: float,sec: float) -> void:
	for i in 6:
		var k := (i+1)/6.0
		var point := p+UP*k*r*2.36+_dir(4*sec+k)*.15
		_ring(point,k*r,Color(ICE,.77),UP.rotated(_dir(sec*8+k),.22),2.1)
		_draw_part(Shape.POOL,point,Vector3(2*k,.69,2*k)*r,Color("8ceaff50"))
		_orb(point+_dir(sec*9+k*7)*r*k,.18,PEARL)

func _tide(p: Vector3,dir: Vector3,side: Vector3,width: float,sec: float) -> void:
	for i in range(-4,5):
		var spot := p+side*width*.23*i
		var h := .96+.36*sin(i*1.84+sec*9)
		_draw_part(Shape.POOL,spot+UP*h*.47,Vector3(.97,h,.97),Color("77cc52ad"))
		_orb(spot+UP*h+dir*.23,.24,VENOM)

func _monolith(p: Vector3,axis: Basis,k: float) -> void:
	_draw_part(Shape.BLOCK,p,Vector3(1.15,2.22,.81)*k,Color("71637b"),axis)
	_draw_part(Shape.BLOCK,p+axis.y*k*1.14,Vector3(.91,.34,.72)*k,Color("84748c"),axis)
	for i: int in [-1,1]:
		var mark := p+axis.z*.41*k*i
		_rod(mark+axis.y*.8*k,mark-axis.y*.76*k,.086*k,MAGIC)
		for j: int in [-1,1]:
			_rod(mark,mark+axis.x*.38*k*j+axis.y*.53*k,.086*k,MAGIC)
		_draw_part(Shape.BLOCK,p+axis.y*.91*k*i,Vector3(1.19,.12,.87)*k,Color("d6a960"),axis)
