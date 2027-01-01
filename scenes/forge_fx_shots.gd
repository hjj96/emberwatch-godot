extends "res://scenes/forge_fx_trails.gd"
## Flight paths are sampled in siege seconds, including delayed volleys. Only
## loaded, detachable GLB models need a node. All other ammunition is batched.
const RIG_SCALE := preload("res://scenes/forge_platform.gd").FIELD_SCALE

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

func payload(row: Dictionary,a: Vector3,b: Vector3,age: float,delay: float,arc: float,s: Dictionary={}) -> void:
	if not visible_fx: return
	if not _carry(row,a,b,age,delay,arc,s):
		projectile(a,b,age,delay,ICE,.56,arc,s)

func _carry(row: Dictionary,a: Vector3,b: Vector3,age: float,delay: float,arc: float,s: Dictionary) -> bool:
	if not is_instance_valid(row.get("node")): return false
	var id := int(row.forge_id)
	# Rounds extracted from a merged GLB use the weapon's origin. They need
	# their own centre of rotation, unlike the already centred payloads.
	var split := id < 51
	var piece := "Round" if split else "Payload"
	var launch_axis := Vector3.ZERO
	if id == 50:
		var rail: int = s.rail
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
	var extra: float = s.return_time if id == 61 else .64 if id == 62 else 0.0
	if id != 22 and not (id == 25 and delay > 0):
		a = original.to_global(pivot)
	if id == 62: b = _ground(b,1.08)
	_cue(Layer.FLIGHT,_model,age+extra,{"model":model,"a":a,"b":b,"arc":arc,"duration":age,
		"axes":original.global_basis.scaled_local(ONE/RIG_SCALE),"id":id,"shot":s,"pivot":pivot,"axis":launch_axis},delay)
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
	var axes: Basis = c.axes.scaled_local(ONE*float(c.shot.get("projectile_scale",1.0)))
	# Use the size captured on launch. The rune charge swells clear of
	# the barrel. Larger payloads keep their launch size for the whole trip.
	if c.id < 56:
		var boost := .83 if c.id == 22 else .55 if c.id in [21,36,45] else .37
		axes = axes.scaled_local(ONE*(1.0+boost*smoothstep(.03,.31,t)))
	var lift := float(c.arc)*4.0*t*(1.0-t)
	var returning := 0.0
	if c.id == 61 and back > 0.0:
		returning = back/c.shot.return_time
		travel -= returning
		lift = 3.6*returning*(1.0-returning)
	var p := a.lerp(b,travel)+UP*lift
	if c.id not in [56,62]: _flight_trail(c,b,p,side,t,sec)
	match c.id:
		29,50:
			var facing := (axes*Vector3(c.axis)).normalized()
			var tangent := (b-a+UP*float(c.arc)*4*(1-2*t)).normalized()
			if not tangent.is_zero_approx():
				axes = Basis(Quaternion(facing,tangent))*axes
				var tail := p-tangent*.48
				_fire(tail,-tangent,1.34,sec)
				_halo(tail,2.1,c.shot.tone,.61)
		8,9,10,11,21,22,25,28,36,37,38,45:
			axes = Basis(side,-TAU*t)*axes
			var tangent := (b-a+UP*float(c.arc)*4*(1-2*t)).normalized()
			if c.id in [11,22]:
				_fire(p-tangent*.26,-tangent,2.23,sec)
				_halo(p,2.5,EMBER,.49)
				if c.id == 22: _bolide(p,sec,1.16)
			elif c.id == 10:
				_arc(p-side*.78,p+side*.78,.11,ICE,sec)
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
			_rut(p,forward,side,a.distance_to(b)*t,size,true)
			if not crowded:
				for i in 4:
					var arc := UP.rotated(side,i*PI*.5-a.distance_to(b)*log(size)/.51)
					var rim := p+arc*.58*size
					_rod(rim,rim+arc*.29*size,.22,ICE,Shape.CRYSTAL)
					_mist(rim-forward*.31,1.14*size,ICE,.52)
			for j in 5:
				var w := fmod(t*4.6+.22*j,1.0)
				_orb(p-forward*(.5+w)+side*cos(j*2.7)*.55+UP*(-.22+w*(1.4-w)),.19*(1-w),ICE)
		61:
			axes = Basis(side,-TAU*(t+returning))*axes
			# A charged rim catches the turning hammerhead on both passes.
			_wave(p,1.43+.13*sin(sec*39),ICE,.87,side)
			_halo(p,3.8,ICE,.73)
			if not crowded:
				# Spiral arms trace the head's spin. Their shared angle also
				# keeps the return stroke continuous across the turnaround.
				var spin := -TAU*(t+returning)
				# An indigo flash distinguishes the returning strike.
				if back>0.:
					var charge := sin(PI*returning)
					_runes(p,1.58*charge,MAGIC,charge,spin,view.z)
				for signum: int in [-1,1]:
					var tip := p+UP.rotated(side,spin)*signum*1.12
					_arc(tip,tip+(UP.rotated(side,spin+1.25)*signum)*1.25,.079,ICE,sec)
					for i in 7:
						var u := float(i+1)/7
						var next := p+UP.rotated(side,spin+u*2.7)*signum*(1.12+.78*u)
						_streak(tip,next,1.12-.76*u,ICE,1.0-u*.84)
						tip = next
		62:
			axes = Basis(UP,smoothstep(.78,1.0,t)*PI*.5)*axes
			var melt := 1.0-smoothstep(.43,.64,back)
			axes = axes.scaled_local(ONE*maxf(.001,melt))
			p -= UP*(1.0-melt)*.6
			_ice_path(a,b,side,t,melt)
			if not crowded and back>.0:
				# Three ports flare in firing order during the broadside.
				for i in range(-1,2):
					var pulse := 1.-smoothstep(.0,.16,absf(back-.11-abs(i)*.12))
					if pulse<.02: continue
					var port := p+side*i*.85+forward*.69
					_halo(port,1.95,GOLD,pulse)
					_rod(port,port+forward*1.35*pulse,.42*pulse,EMBER,Shape.FLAME_JET)
			if back < .18:
				_bow_spray(p,forward,side,sec,smoothstep(0,.15,t)*(1.0-back/.18))
		_:
			axes = Basis(side,-TAU*t)*axes
	if not crowded and c.id in [28,36,37,38,45,50,55]:
		_begin_round(p,c.shot)
		_payload_detail(c,p,axes.orthonormalized(),side,t,sec)
		_shot_scale=1.0
	c.model.transform = Transform3D(axes,p-axes*Vector3(c.pivot))
	c.model.show()

# These accents share the moving payload's axes and captured scale. The
# original mesh remains the silhouette when a battery fills the screen.
func _payload_detail(c: Dictionary,p: Vector3,axes: Basis,side: Vector3,t: float,sec: float) -> void:
	var lift := smoothstep(.02,.28,t)
	var dir := (Vector3(c.b)-Vector3(c.a)+UP*float(c.arc)*4*(1-2*t)).normalized()
	if dir.is_zero_approx(): return
	match c.id:
		28,36:
			# The mortar opens its fins on descent. The cauldron sheds
			# heavier globules as its mouth swings past the horizon.
			var mortar: bool = c.id==28
			var spill := smoothstep(.34,.84,t) if mortar else lift
			for i in (3 if mortar else 5):
				var radial := side.rotated(dir,TAU*i/(3 if mortar else 5)+sec*5.)
				var root := p+radial*(.27 if mortar else .56)
				if mortar:
					var fin := root+radial*(.23+.42*spill)-dir*.54
					_rod(root+dir*.23,fin,.29*lift,Color("77d333"),Shape.CONE)
					_streak(root,fin,.24,VENOM,lift)
				else:
					var u := fposmod(sec*2.1+i*.39,1.)
					var tip := root+(radial-dir)*(.31+u)-UP*(u*u*1.1)
					_draw_part(Shape.DROPLET,tip,ONE*.49*(1.-u)*spill,VENOM)
					_streak(root,tip,.31,VENOM,spill*(1.-u))
		37:
			# The bands burn along the seams before the delayed shatter.
			for i in 5:
				var axis := axes.x.rotated(axes.y,i*TAU/5)
				var pin := p+axis*.57
				_rod(pin-axes.y*.36,pin+axes.y*.36,.085*lift,EMBER)
				_streak(pin,pin+axis*(.32+.78*t),.26,GOLD,lift*t)
		38:
			_runes(p,.91*lift,MAGIC,.79*lift,sec*3.4,side)
			for k: int in [-1,1]:
				var edge := p+axes.y*k*.83
				_wave(edge,.64*lift,GOLD,.76,axes.y)
				_orb(edge,.19*lift,PEARL)
		45:
			# Loose stones spiral inward towards the gravity bomb.
			for i in 6:
				var u := fmod(sec*1.62+i*.17,1.)
				var radial := view.x.rotated(view.z,i*TAU/6+sec*7.)
				var tip := p+radial*(1.96-u)*lift
				_draw_part(Shape.BLOCK,tip,ONE*.24*lift,Color("63426d"),axes)
				_streak(tip,tip+radial.rotated(view.z,-1.)*.81,.29,MAGIC,lift)
			_wave(p,1.38*lift,MAGIC,.81,view.z)
		50:
			# A pair of corkscrewing sparks in the colour of this rocket.
			for k: int in [-1,1]:
				var tip := p-dir*.63+side.rotated(dir,sec*19.)*k*.58*lift
				_rod(tip,tip-dir*1.15,.19*lift,c.shot.tone,Shape.CONE)
				_streak(tip,tip-dir*1.49,.36,c.shot.tone,lift)
		55:
			# Three crystal lances foreshadow the three rising ridges.
			for i in 3:
				var ray := side.rotated(dir,TAU*i/3+sec*7.)
				var tip := p+ray*.68*lift
				_rod(tip-dir*.79,tip+dir*.21,.34*lift,ICE,Shape.CRYSTAL)
				_streak(tip-dir*1.19,tip,.31,PEARL,lift)

func _ice_path(a: Vector3,b: Vector3,side: Vector3,t: float,k: float) -> void:
	var n := clampi(ceili(a.distance_to(b)/.74),3,18)
	for i in n:
		var v := (i+.5)/n
		if v > t+.04: break
		var point := _ground(a.lerp(b,v),.06)
		_draw_part(Shape.POOL,point,Vector3(2.4,.15,2.4)*k,Color("81deff81"))
		for signum: int in [-1,1]:
			var edge := point+side*signum*.96
			var crest := edge+UP*(.54+.29*cos(i*4.0))*k+side*signum*.32
			_rod(edge,crest,.39*k,ICE,Shape.CRYSTAL)
			if not crowded:
				_streak(edge,crest,.45*k,PEARL)
				if i%2: _mist(crest,1.31,ICE,.52*k)

# The ship skims over the ice. Two fans of crystals rise from the runners
# and settle as the hull swings round to fire the broadside.
func _bow_spray(p: Vector3,dir: Vector3,side: Vector3,sec: float,k: float) -> void:
	if k < .001: return
	var base := _ground(p,.21)
	var n := 3 if crowded else 7
	for signum: int in [-1,1]:
		var prev := p.lerp(base,.56)+dir*.66
		var ray := side*signum
		for i in range(1,n+1):
			var u := float(i)/n
			var fade := k*(1-.79*u)
			var at := base+dir*(.71-2.47*u)+ray*(.47+.71*u)
			var crest := at+(ray*.94+UP*(1.74+.61*sin(u*6.4+sec*27)))*fade
			_streak(prev,crest,1.13*k,ICE,fade)
			_rod(at,crest,.52*fade,ICE,Shape.CRYSTAL)
			if not crowded:
				_orb(crest+ray*.19,.14*fade,PEARL)
				_mist(crest,1.52*fade,ICE,.75*fade)
			prev = crest

func _shadow(c: Dictionary,t: float,sec: float) -> void:
	var p: Vector3 = c.p
	var radius := float(c.r)
	_draw_part(Shape.POOL,p,Vector3(2*radius,.12,2*radius),Color(INK,.12+.30*t))
	_ring(p+UP*.04,radius,Color(EMBER,.4+.5*t))
	_wave(p+UP*.07,radius*(1.0-t),GOLD,.81)
	if not crowded:
		for i in 4:
			var axis := _dir(i*PI*.5+sec*1.72)
			var at := p+axis*radius+UP*.09
			_rod(at,at-axis*.46,.21,EMBER,Shape.CONE)
			_halo(at,.64,GOLD,.63)

func _echo(c: Dictionary,t: float,_sec: float) -> void:
	var p: Vector3 = c.a
	var dir := p.direction_to(c.b)
	var side := dir.cross(UP).normalized()
	if dir.is_zero_approx() or side.is_zero_approx(): return
	var k := 1.0-smoothstep(.58,1,t)
	_halo(p,3.3,MAGIC,.59*k)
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

func _destination(c: Dictionary) -> Vector3:
	return combat.destination(c,c.shot)

func _flight(c: Dictionary,t: float,sec: float) -> void:
	var id := int(c.id)
	var tone: Color = c.tone
	var a: Vector3 = c.a
	var b := _destination(c)
	var from: Vector3 = c.shot.get("turn_point",a)
	var d := from.direction_to(b)
	if d.is_zero_approx(): d = Vector3.DOWN
	var side := d.cross(UP).normalized()
	if side.is_zero_approx(): side = Vector3.RIGHT
	var p := a.lerp(b,t)+UP*(float(c.arc)*4*t*(1.0-t))
	if c.shot.has("turn_at"): p = combat.redirected_point(c.shot,a,b,t)
	var r := float(c.r)
	var angle := t*TAU
	var ghost := bool(c.ghost)
	var trail := true
	_begin_round(p,c.shot)
	if id == 20:
		_raven(p,d,side,sec)
		if c.shot.get("mode","") != "intercept": _bolt(p,d,side,tone,.92,ghost)
		_shot_scale=1.0
		_flight_trail(c,b,p,side,t,sec)
		return
	match id:
		4,5,6,7,16,31:
			_bolt(p,d,side,tone,1.63 if id == 31 else 1.08 if id == 16 else 1.27,ghost)
			if id == 7: _fire(p,-d,1.45,sec)
			if id == 6 or id == 31: _arc(p+d*.59,p-d*1.34,.066,tone,sec)
		8,28,36:
			_vial(p,UP.rotated(side,angle),.47 if id == 36 else .32)
		9,10,11,21,22,35:
			var fiery := id in [11,22,35]
			_rock(p,side,angle,.88 if id == 21 else .64,tone,fiery,ghost)
			if fiery: _fire(p,-d,2.23,sec)
			if id in [22,35]: _bolide(p,sec,.88)
			if id == 10: _arc(p+side*.46,p-side*.46,.075,ICE,sec)
			if id == 35 and not crowded:
				_wave(p+d*.46,.92+.61*t,EMBER,.78,d)
				for i in 4:
					var ray := _dir(i*PI*.5+sec*8.)
					var chip := p+ray*.89-d*.69
					_draw_part(Shape.CINDERS,chip,ONE*.41,GOLD)
					_streak(chip,chip-d*1.35,.43,EMBER)
		18:
			_knife(p,d,side,tone)
		23:
			p += side*sin(t*PI)*sin(c.phase)*.98
			_beetle(p,d,side,sec,1.54)
			for k: int in [-1,1]:
				var horn := p+(d*.63+side*k*.19+UP*.27)
				_rod(p+d*.31,horn,.12,GOLD,Shape.CONE)
				_orb(horn,.12,VENOM)
			if not crowded:
				var spread := sin(t*PI)
				for i in 3:
					var spin := i*TAU/3+sec*13+float(c.phase)
					var escort := p+(side*cos(spin)+UP*sin(spin))*.88*spread-d*(.68+.21*i)
					_beetle(escort,d,side,sec+i,.69*spread)
		24,46:
			var eye := _ground(p)
			_cyclone(eye,1.25 if id == 24 else .85,sec)
			if not crowded:
				if id==46:
					var crown := eye+UP*3.21
					var tip := crown+_dir(sec*11.)*1.31
					_arc(eye,tip,.13,ICE,sec)
					_wave(crown,1.36,ICE,.94)
					_halo(tip,2.37,PEARL,.67)
				else:
					# Uprooted splinters climb into the vortex at its foot.
					for i in 6:
						var u := fmod(sec*2.+i*.44,1.)
						var ray := _dir(i*TAU/6+sec*8.)
						var chip := eye+ray*(1.97-1.46*u)+UP*(.17+u*1.47)
						_draw_part(Shape.BLOCK,chip,Vector3(.21,.16,.46),Color("77452d"),Basis(ray,sec*11.))
						_streak(chip,chip+ray.cross(UP)*.88,.33,PEARL,.84)
			trail = false
		25,37,45:
			_bomb(p,side,angle,id)
		26,39,40:
			var gauge := 1.85 if id == 40 else 1.38
			_rod(p-d*.44*gauge,p,.19*gauge,INK)
			_rod(p,p+d*.29*gauge,.22*gauge,tone,Shape.CONE)
			_ring(p,.119*gauge,PEARL,d,1.7)
			if id == 40:
				_orb(p+d*.15,.38,VENOM)
				_ring(p-d*.36,.21,VENOM,d,2.1)
				if c.shot.get("round",0)==2:
					# The volatile third capsule has a segmented casing.
					for i in 5:
						var fin := p+side.rotated(d,angle+i*TAU/5)*.42
						_rod(fin,fin-d*.73,.21,VENOM,Shape.CONE)
						_streak(fin,fin-d*1.1,.24,VENOM)
		29,50:
			var tangent := (b-a+UP*float(c.arc)*4*(1-2*t)).normalized()
			if tangent.is_zero_approx(): tangent = d
			_rod(p-tangent*.4,p+tangent*.25,.26,Color("a82f39"))
			_rod(p+tangent*.24,p+tangent*.59,.37,tone,Shape.CONE)
			for i: int in [-1,1]: _rod(p-tangent*.24,p-tangent*.56+side*i*.22,.15,GOLD,Shape.CONE)
			_fire(p-tangent*.47,-tangent,.74,sec)
		32:
			p = p.lerp(_ground(p,.78),smoothstep(0,.18,t))
			_shot_pivot=p
			_ring(p,.76,EMBER,side,4.0)
			_ring(p,.68,GOLD,side,3.8)
			_ring(p,.59,INK,side,3.0)
			for i in 8:
				var spoke := UP.rotated(side,i*TAU/8-t*a.distance_to(b)/.75)
				_rod(p,p+spoke*.69,.086,GOLD)
				_rod(p+spoke*.68,p+spoke*1.04-d*.2,.22,EMBER,Shape.CONE)
			_orb(p,.48,INK)
			_wave(p,1.03,EMBER,.95,side)
			_fire(p-d*.44,-d,1.91,sec)
			_shot_scale=1.0
			_rut(p,d,side,a.distance_to(b)*t,1.0,false)
			if not crowded:
				# Sparks leave at the contact patch, opposite the current
				# direction even after a ricochet.
				var base := _ground(p,.12)
				for i in 7:
					var u := fmod(sec*3.+i*.43,1.)
					var end := base+(side*cos(i*3.1)*1.13-d*1.65)*u+UP*u*(1.-u)*3.7
					_streak(base,end,.33,EMBER,1.-u)
					_orb(end,.19*(1.-u),GOLD)
			trail = false
		33,43:
			var prev := p
			for j in 10:
				var v := j*.235
				var next := p-d*v+side*sin(v*4.8+angle)*v*.31+UP*(v*.15)
				_rod(prev,next,.39-v*.148,Color("276255"))
				_rod(prev+view.z*.16,next+view.z*.16,.132-v*.049,VENOM)
				prev = next
			_orb(p,.54,Color("21584b"))
			for i: int in [-1,1]:
				_orb(p+side*i*.21+UP*.14,.143,GOLD)
				_rod(p+d*.2+side*i*.18,p+d*.49+side*i*.15-UP*.17,.123,PEARL,Shape.CONE)
				_rod(p+d*.38,p+d*.76+side*i*.15,.082,VENOM,Shape.CONE)
			_rod(p,p+d*.4,.089,VENOM)
			if id==33:
				# A steel blade projects beyond the jaws.
				_rod(p+d*.32,p+d*1.29,.27,PEARL,Shape.GEM)
				_rod(p+d*.46+side*.34,p+d*.46-side*.34,.135,GOLD)
				_streak(p+d*.39,p+d*1.35,.28,VENOM)
		38:
			_monolith(p,Basis(side,angle),.55)
		42:
			var width := float(c.shot.get("radius",2.1))
			_tide(_ground(p),d,side,width,sec)
			if not crowded:
				for k: int in [-1,1]:
					var curl := _ground(p+side*k*width,.13)
					_wave(curl,.84,VENOM,.68)
					_mist(curl+UP*.72,2.12,Color("6ab52e"),.49)
			trail = false
		49:
			for i in 5:
				var offset := p+UP*(i*.13-.25)
				var cone := .21+.095*sin(i*1.1)
				_rod(offset,offset+UP*.25,cone*1.55,Color("bf7840") if i%2 else Color("75422a"),Shape.GEM)
			_orb(p+UP*.34,.17,GOLD)
			# Amber sap separates from the scales, carrying pine needles.
			for i in (4 if crowded else 9):
				var ray := _dir(i*2.4+sec*11.)
				var base := p+UP*(i%3-1)*.15
				_rod(base,base+ray*.39+UP*.19,.25,Color("ac5820") if i%2 else GOLD,Shape.CONE)
				if not crowded:
					var tip := p+(ray-UP*.27)*.71-d*.68
					_rod(p+ray*.28,tip,.16,Color("32864c"),Shape.CONE)
					_orb(tip,.13,GOLD)
		44:
			_orb(p,.72,PEARL)
			for i in (3 if crowded else 7):
				var ray := side.rotated(d,angle+i*TAU/(3 if crowded else 7))
				var hue := Color.from_hsv(i*.145,.72,1.)
				var tip := p+ray*.81-d*.39
				_rod(p+d*.39,tip,.28,hue,Shape.GEM)
				_streak(tip,tip-d*.91,.36,hue,.84)
			for i in 3:
				_wave(p-d*.57*i,.48+.17*i,Color.from_hsv(.03+i*.32,.7,1),.83,d)
		48:
			_orb(p,.65,Color("124337"))
			_wave(p,.59,VENOM,.91,view.z)
			for i in (2 if crowded else 4):
				var ray := side.rotated(d,angle+i*PI*.5)
				var tip := p+ray*.87-d*.38
				_rod(p,tip,.18,VENOM,Shape.CONE)
				_orb(tip,.26,VENOM)
				if not crowded: _arc(tip,p-d*1.21,.071,VENOM,sec)
		59:
			var mass := .44+.29*t
			_orb(p,2.*mass,Color("160e2a"))
			if crowded: _ring(p,mass,MAGIC,view.z,1.7)
			else: _draw_part(Shape.ACCRETION,p+view.z*(1.015*mass),ONE*7.4*mass,Color("d473ff"),view)
		60:
			_orb(p,1.16,INK)
			_ring(p,.61,GOLD,view.z,2.7)
			var clock := p+view.z*.59
			if not crowded:
				for i in 12:
					var tick := view.y.rotated(view.z,i*TAU/12)
					_rod(clock+tick*.47,clock+tick*(.72 if i%3==0 else .58),.066,GOLD)
			_rod(clock,clock+view.y.rotated(view.z,-.81)*.33,.096,GOLD)
			_rod(clock,clock+view.y.rotated(view.z,-angle)*.45,.095,PEARL)
			_orb(clock,.16,GOLD)
		51,54:
			_rod(p-d*.58,p+d*.45,.32,ICE,Shape.CRYSTAL)
			_rod(p-d*.47+view.z*.08,p+d*.45,.10,PEARL,Shape.CONE)
		_:
			var size := maxf(.325,r*1.23)
			if id in [12,13,14,15,62]:
				_draw_part(Shape.METAL,p,ONE*size*2.12,Color("413a63") if ghost else INK)
				_ring(p,size*1.1,tone,d,2.6)
				_ring(p+d*size*.48,size,tone,d,1.85)
			else:
				_orb(p,size*1.65,tone)
				_ring(p,size*1.27,PEARL,UP.rotated(side,angle),1.4)
				_ring(p,size*1.12,tone,d,1.8)
			if id == 15: _fire(p,-d,1.46,sec)
	_shot_scale=1.0
	if trail: _flight_trail(c,b,p,side,t,sec)

# Silhouetted escorts stay tied to the shot so pausing or interception
# removes the whole flock at once.
func _raven(p: Vector3,d: Vector3,side: Vector3,sec: float) -> void:
	var flap := sin(sec*25)
	_rod(p+d*.28,p-d*.83,.61,INK,Shape.CONE)
	_orb(p+d*.29,.44,INK)
	_rod(p+d*.44,p+d*.78,.18,GOLD,Shape.CONE)
	for i: int in [-1,1]:
		var shoulder := p+side*i*.64+UP*(.34+.42*flap)
		var tip := shoulder+side*i*.88-d*.44+UP*.51*flap
		_rod(p,shoulder,.42,INK)
		_rod(shoulder,tip,.45,INK,Shape.CONE)
		_streak(shoulder,tip,.48,MAGIC)
		if crowded: continue
		_orb(p+d*.36+side*i*.17+UP*.105,.114,MAGIC)
		for j in 3:
			var feather := shoulder.lerp(tip,j*.28)
			var end := feather-d*(.81-.12*j)-UP*.11
			_rod(feather,end,.28,Color("3c3057"),Shape.CONE)
			_streak(end,end-d*.58,.35,MAGIC,.68)

func _beetle(p: Vector3,d: Vector3,side: Vector3,sec: float,k: float) -> void:
	if k<.04: return
	var flap := sin(sec*60)
	_draw_part(Shape.METAL,p,ONE*.48*k,Color("193e38"))
	_orb(p+(d*.21+UP*.09)*k,.27*k,VENOM)
	for i: int in [-1,1]:
		var wing := p+(side*i*.58+UP*(.11+.31*flap)-d*.21)*k
		_rod(p,wing,.27*k,Color("eeffaabd"),Shape.FAINT)
		_rod(p,wing,.082*k,Color("fbffd6"),Shape.CONE)
		if not crowded: _orb(wing,.11*k,VENOM)

# A curtain of detached fragments streams upward in the meteor's wake.
# The falling core itself remains on the collision-tested path.
func _bolide(p: Vector3,sec: float,k: float) -> void:
	_wave(p+UP*.24,1.08*k,GOLD,.86)
	_halo(p+UP*.61,3.8*k,EMBER,.81)
	if crowded: return
	for j in 6:
		var cycle := fposmod(sec*2.7+j*.39,1)
		var axis := _dir(j*TAU/6+sec*3.1)
		var root := p+axis*k*.52
		var point := root+k*(axis*(.31+.52*cycle)+UP*(.54+2.6*cycle))
		_rod(root,point,.67*k*(1-.79*cycle),EMBER,Shape.FLAME_JET)
		_streak(root,point,.78*k,GOLD,1-.56*cycle)
		_draw_part(Shape.BLOCK,point,ONE*k*.27*(1-cycle),Color("5d2425"),Basis(axis,sec*8))
		_streak(point,point+UP*.84*k,.36,EMBER,1.0-cycle)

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
	_draw_part(Shape.DROPLET,p,ONE*r*1.92,VENOM)
	_draw_part(Shape.POOL,p,ONE*r*2.18,Color("d5ffb754"))
	_ring(p,r*1.04,VENOM,neck,2)
	_orb(p+view.z*r*.92+view.x*r*.23,r*.39,PEARL)
	_rod(p+neck*r*.8,p+neck*r*1.5,r*.84,Color("9dd75d"))
	_rod(p+neck*r*1.4,p+neck*r*1.72,r*.74,Color("885432"))
	_ring(p+neck*r*1.38,r*.45,GOLD,neck,1.8)

func _rock(p: Vector3,side: Vector3,angle: float,r: float,tone: Color,fiery: bool,ghost: bool) -> void:
	var turn := Basis(side,angle)
	var color := EMBER if fiery else MAGIC if ghost else tone
	_draw_part(Shape.CINDERS if fiery else Shape.ORB,p,ONE*r*1.84,color,turn)
	for i in 6:
		var v := turn*_dir(i*TAU/6)
		var point := p+r*(v*.54+UP*(.22 if i%2 else -.22))
		var paint := Color("755788") if ghost else Color("533535") if fiery else Color("716473")
		_draw_part(Shape.BLOCK,point,Vector3(.93,1.18,.88)*r,paint,turn*Basis(UP,i))
	_ring(p,r*.99,color,turn*UP,1.62)

func _knife(p: Vector3,d: Vector3,side: Vector3,tone: Color) -> void:
	_rod(p-d*.53,p,.15,INK)
	_rod(p-side*.31,p+side*.31,.11,GOLD)
	_rod(p,p+d*.86,.35,tone,Shape.CONE)
	_rod(p+view.z*.14,p+d*.86,.13,PEARL,Shape.CONE)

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
	_rod(p,p+dir*length*1.24,.72,EMBER,Shape.FLAME_JET)
	if not crowded:
		for i in 4:
			var u := fmod(sec*3+.25*i,1.0)
			_orb(p+dir*u*length+_dir(2*i)*.24+UP*u*.16,.13*(1-u),GOLD)

func _cyclone(p: Vector3,r: float,sec: float) -> void:
	var segments := 12 if crowded else 39
	var prev := p
	var wisp := p
	var angle := sec*13
	for i in range(1,segments+1):
		var k := float(i)/segments
		var center := p+UP*k*r*3.92+_dir(angle*.39+k)*.57*k*k
		var radial := _dir(angle-k*TAU*2.46)
		var point := center+radial*r*(.12+k*k*1.17+.21*k)
		var fade := 1.0-smoothstep(.79,1.05,k)
		_streak(prev,point,.53+.74*k,ICE,.92*fade)
		_rod(prev,point,.16+k*.27,Color(ICE,.56*fade),Shape.FAINT)
		if not crowded:
			var gust := center-radial*r*(.23+1.23*k)*1.12
			_streak(wisp,gust,.37+.29*k,PEARL,sin(k*PI)*.93)
			wisp = gust
		if i%4 == 0:
			_draw_part(Shape.POOL,center,Vector3(2.49*k,.89,2.49*k)*r,Color("78c4ef52"))
			var splinter := point+radial*(.28+.47*k)
			_draw_part(Shape.BLOCK,splinter,Vector3(1,.83,1.54)*(.12+.18*k),Color("815039"),Basis(radial,angle+i))
			if not crowded:
				_streak(splinter,splinter+radial.cross(UP)*r*.77,.37,GOLD,.79)
				_mist(center,r*(1.3+1.36*k),Color("458ac1"),.61*fade)
				if i%12==0: _arc(center-radial*.7,point+UP*.42,.072,ICE,sec)
		prev = point
	_wave(p+UP*.04,r*.85,ICE,.68)

func _tide(p: Vector3,dir: Vector3,side: Vector3,width: float,sec: float) -> void:
	var prev := Vector3.ZERO
	for i in range(-4,5):
		var spot := p+side*width*.23*i
		var h := 1.83+.58*sin(i*1.27+sec*9)
		var lip := spot+UP*h+dir*.53
		_rod(spot-dir*.68,lip-dir*.49,width*.34,Color("479b60ac"),Shape.FAINT)
		_rod(lip-dir*.52,lip,width*.26,Color("8adf49bd"),Shape.FAINT)
		if i > -4:
			_rod(prev,lip,.21,VENOM)
			_streak(prev,lip,1.12,VENOM,.84)
		var foam := fposmod(sec*2.9+.38*i,1.0)
		_draw_part(Shape.DROPLET,lip+dir*1.14*foam+UP*1.32*foam*(1.7-foam),ONE*.39*(1-foam),VENOM)
		var spill := lip+dir*.24-UP*h*(.27+.18*sin(i*2.7+sec*11))
		_rod(lip,spill,.17,VENOM,Shape.CONE)
		if not crowded:
			_orb(spill,.16,VENOM)
			_orb(lip+UP*.12,.13,Color("f4ffae"))
		prev = lip

func _monolith(p: Vector3,axis: Basis,k: float) -> void:
	_draw_part(Shape.BLOCK,p,Vector3(1.15,2.22,.81)*k,Color("71637b"),axis)
	_draw_part(Shape.BLOCK,p+axis.y*k*1.14,Vector3(.91,.34,.72)*k,Color("84748c"),axis)
	for i: int in [-1,1]:
		var mark := p+axis.z*.41*k*i
		_rod(mark+axis.y*.8*k,mark-axis.y*.76*k,.086*k,MAGIC)
		for j: int in [-1,1]:
			_rod(mark,mark+axis.x*.38*k*j+axis.y*.53*k,.086*k,MAGIC)
		_draw_part(Shape.BLOCK,p+axis.y*.91*k*i,Vector3(1.19,.12,.87)*k,Color("d6a960"),axis)
