extends "res://scenes/forge_field.gd"
## Legend attacks use the same arena but have their own choreography.
const TEAL := "39ced0"
const LAVA := "ff792f"
const DUSK := "221934"
const RAIDERS := ["Ash", "Moss", "CreamCrest", "Ash", "CreamCrest", "Moss"]
var _weapons: Array[Node3D] = []

func _cast_skins() -> Array:
	return RAIDERS if kind == 61 or kind == 65 else VARIANTS

func setup(id: int) -> void:
	super.setup(id)
	var offset := tower.global_transform.affine_inverse()
	tower.rotation.y = -2.17
	if _payload:
		_loaded = tower.global_transform * offset * _loaded
	for actor in actors:
		_weapons.append(actor.body.find_child("Orc axe*",true,false))
	pose(0.0)

func _perform(t: float) -> void:
	if _weapons.is_empty():
		return
	match kind:
		61: _hammer(t)
		62: _longship(t)
		63: _horn(t)
		64: _kraken(t)
		65: _eclipse(t)

# Keep the body, lifted feet and contact shadow together when an attack moves a raider.
func _move(i: int, ground: Vector3, lift: float, spin: float) -> void:
	var a := actors[i]
	var root: Node3D = a.root
	root.position = ground+UP*(0.8*root.scale.y+lift)
	root.rotation.z = spin
	a.shadow.position = a.base.origin+ground
	a.shadow.visible = root.visible and lift < 1.45

func _axe(p: Vector3, spin: float) -> void:
	var rot := Vector3(0,0,spin)
	var axis := Basis(NEAR,spin)
	_fx(_box,p,Vector3(0.094,1.04,0.10),"824422",false,rot)
	_fx(_box,p+axis*Vector3(0.07,0.34,0),Vector3(0.47,0.22,0.16),"3d485c",false,rot)
	_fx(_box,p+axis*Vector3(0.32,0.34,0),Vector3(0.115,0.34,0.17),"c4e6f4",false,rot)

func _hammer(t: float) -> void:
	var fly := clampf((t-0.42)/1.01,0,1)
	var back := smoothstep(1.94,3.54,t)
	var strike := Vector3(4.55,1.08,-0.45)
	var travel := fly-back
	var p := _loaded.origin.lerp(strike,travel)
	p += UP*(_flight_arc(fly,2.1)+_flight_arc(back,0.52))
	var angle := -TAU*fly-TAU*back-0.54*travel
	_payload.transform = Transform3D(Basis(NEAR,angle)*_loaded.basis,p)
	if travel > 0.01:
		for j in 5:
			var start := p+UP*0.4+NEAR*(0.14*j)
			_line(start,start+FORWARD*(1 if t > 1.94 else -1)*(0.66+j*0.22),0.047,ICE)
		_shine(p,2.1,ICE)
	var age := t-1.43
	if age >= 0 and age < 0.59:
		_arc(strike+UP*7.0,strike,t)
		_halo(Vector3(strike.x,0,strike.z),age*5.7,ICE)
		for j in [1,3,5]:
			var landing: Vector3 = actors[j].root.position
			_arc(landing+UP*7.0,landing,t+j)
			_arc(strike,landing,t)
		_shine(strike,3.8,ICE)
	_burst(strike,age,SNOW)
	for i in actors.size():
		var victim: Vector3 = actors[i].root.position
		var shock := clampf((t-1.42-0.05*(5-i))/0.59,0,1)
		_move(i,Vector3(victim.x,0,victim.z),_flight_arc(shock,0.78),sin(shock*PI)*0.46)
		if back > 0.02 and back < 0.98 and absf(p.x-victim.x) < 1.14:
			_arc(p,victim,t+i)
		var pull := 1.87+(5-i)*0.112
		var caught := clampf((t-pull)/0.52,0,1)
		_weapons[i].visible = caught == 0.0
		if caught == 0:
			continue
		var drop := clampf((t-3.39)/0.48,0,1)
		var offset := _dir(i*2.39)*0.79+UP*(0.34*sin(i*1.72))
		var from := victim+UP*0.43
		var handle := p+offset
		var target := station+Vector3(0.65,0.36,1.58)+offset*0.83
		var axe := from.lerp(handle,caught).lerp(target,drop*drop)
		axe += UP*(_flight_arc(caught,0.66)+_flight_arc(drop,0.32))
		if caught < 1.0:
			_arc(axe,handle,t+i)
			actors[i].root.rotation.z = -sin(PI*caught)*0.51
		_axe(axe,caught*TAU+drop*PI*0.5+0.28*sin(i*4.2))
	_burst(station+FORWARD,t-3.82,GOLD)

func _flight_arc(u: float, height: float) -> float:
	return 4.0*u*(1.0-u)*height

func _longship(t: float) -> void:
	var slide := smoothstep(0.36,2.0,t)
	var turn := smoothstep(1.62,2.33,t)
	var retreat := smoothstep(3.42,4.14,t)
	var p := _loaded.origin.lerp(Vector3(1.33,1.49,0.32),slide)
	var yaw := -2.17+slide*0.72+turn*0.90
	var size := (1.18+0.13*slide)*(1.0-retreat)
	var kick := sin(PI*clampf((t-2.37)*3.2,0,1))
	p.x -= kick*0.32
	_payload.visible = size > 0.02
	_payload.transform = Transform3D(Basis(UP,yaw).scaled(Vector3.ONE*maxf(0.005,size)),p)
	for j in 15:
		var age := t-0.24-j*0.087
		var k := smoothstep(0,0.25,age)*(1.0-smoothstep(2.15,2.86,age))
		if k <= 0.01:
			continue
		var q := Vector3(-4.05+j*0.48,0.04,0.3)
		_fx(_box,q,Vector3(0.56,0.16,2.06+0.26*sin(j))*k,"68bad8",false,Vector3(0,0.10*sin(j),0))
		for s: int in [-1,1]:
			_fx(_spire,q+NEAR*s*1.04,Vector3(0.23,0.52,0.22)*k,ICE)
	for i in actors.size():
		var pos: Vector3 = actors[i].root.position
		var step := smoothstep(1.1,1.84,t)
		var side := 1 if i%2 == 0 else -1
		if i in [0,1,2]:
			pos.z = lerpf(pos.z,2.56*side,step)
			pos.x -= step*(0.41+i*0.51)
			_move(i,Vector3(pos.x,0,pos.z),_flight_arc(step,0.86),side*step*1.22)
		else:
			var impact := clampf((t-2.88-0.09*(i-3))/0.78,0,1)
			var mark := Vector3(4.15+0.73*(i-3),0,(i-4)*1.84)
			var goal := Vector3(lerpf(pos.x,mark.x,step),0,lerpf(pos.z,mark.z,step))
			_move(i,goal+FORWARD*1.77*impact,_flight_arc(impact,1.42),-PI*1.47*impact)
			var muzzle := p+Vector3(0.42,-0.46,(i-4)*0.73)
			var age := t-2.37-0.09*(i-3)
			_burst(muzzle,age,GOLD)
			if age > 0 and age < 0.51:
				var ball := muzzle.lerp(mark+UP*0.92,age/0.51)
				_line(ball-FORWARD*0.8,ball,0.14,LAVA)
				_orb(ball,0.27,"383748",false)
			_burst(mark,age-0.51,LAVA)
	if kick > 0:
		_shine(p+FORWARD,2.5*kick,GOLD)
	_burst(p,t-3.42,ICE)

func _horn(t: float) -> void:
	var mouth := tower.position+Vector3(0.55,2.25,0)
	var shock := clampf((t-0.54)/1.44,0,1)
	var roar := smoothstep(0.2,0.52,t)*(1.0-smoothstep(1.74,2.14,t))
	var flare := smoothstep(2.04,2.29,t)*(1.0-smoothstep(2.55,3.34,t))
	var finish := smoothstep(3.47,4.17,t)
	_shine(mouth,roar*3.1,ICE)
	for i in 4:
		var u := clampf((t-0.42-0.21*i)/1.37,0,1)
		if u <= 0 or u >= 1:
			continue
		var point := mouth+Vector3(12.13*u,-0.79*u,0)
		var r := 0.36+1.85*u
		_fx(_ring,point,Vector3(r,1.94,r),SNOW if i%2 else ICE,true,Vector3(0.32,0,-1.16))
	var last := Vector3(-3.74,0.083,0)
	for i in 26:
		if i/26.0 > shock or t < 0.54:
			break
		var pos := Vector3(-3.32+0.444*i,0.078,sin(i*2.35)*0.48)
		var edge := NEAR*(1.0+0.86*absf(sin(i*3.6)))
		var center := (pos+last)*0.5
		var width := (0.32+0.36*flare)*(1-finish)
		_line(last,pos,width,"352333")
		_line(last+UP*0.19,pos+UP*0.19,width*0.47,GOLD if flare > 0 else "fd6523")
		if i%2 == 0:
			_line(center,center+edge*(1 if i%4 else -1),width*0.33,"5c3833")
		for side: int in [-1,1]:
			var h := (0.36+0.29*sin(i*1.32))*flare
			var block := pos+NEAR*side*(0.6+0.85*flare)+UP*h
			_fx(_box,block,Vector3(0.54,0.33+h,0.78)*(1-finish),"604331",false,Vector3(side*(0.36+flare),i*0.25,0))
		if flare > 0:
			var h := flare*(1.55+1.27*cos(i*1.36))
			_fx(_spire,pos+UP*h*0.5,Vector3(0.43,h,0.44),LAVA if i%2 else GOLD)
			_fx(_box,pos+UP*(h+0.56)+NEAR*sin(i*7.8),Vector3.ONE*0.27*flare,"574036",false,Vector3(t*i,0,i))
		last = pos
	if flare > 0:
		_shine(TARGET+UP,flare*3.61,LAVA)
	for i in actors.size():
		var p: Vector3 = actors[i].root.position
		var flung := clampf((t-2.11-0.053*(i%3))/1.39,0,1)
		var stagger := smoothstep(0.86+0.14*i,1.21+0.14*i,t)
		var ground := Vector3(p.x+stagger*0.83+1.28*flung,0,p.z*0.72)
		_move(i,ground,_flight_arc(flung,2.96-0.22*(i%4)),-0.38*stagger-TAU*flung)
		_burst(ground,t-2.18-0.041*i,GOLD)

func _kraken(t: float) -> void:
	var lagoon := Vector3(2.18,0.03,0)
	var tide := smoothstep(0.49,1.13,t)*(1.0-smoothstep(3.65,4.18,t))
	var emerge := smoothstep(0.76,1.76,t)*(1.0-smoothstep(2.74,3.39,t))
	var slap := smoothstep(1.91,2.34,t)
	var wave := clampf((t-2.29)/1.21,0,1)
	var dive := smoothstep(0.19,0.64,t)*(1.0-smoothstep(3.25,4.06,t))
	_payload.position = _loaded.origin-UP*(dive*0.92)
	_payload.scale = _loaded.basis.get_scale()*maxf(0.002,1.0-dive)
	_payload.visible = dive < 0.99
	if t > 0.19 and t < 0.91:
		var u := (t-0.19)/0.72
		var drop := (tower.position+UP*1.73).lerp(lagoon-FORWARD*3.42,u)+UP*_flight_arc(u,1.41)
		_orb(drop,0.42,"c8f248")
		for i in 4:
			_orb(drop-FORWARD*0.23*i,0.28-0.049*i,TEAL)
	if tide <= 0.0:
		return
	_fx(_ball,lagoon,Vector3(4.54,0.086,2.17)*tide,"325d56")
	_fx(_ball,lagoon+UP*0.07,Vector3(4.26,0.097,1.97)*tide,"82c641")
	for i in 16:
		var u := fmod(t*1.27+0.363*i,1.0)
		var p := lagoon+_dir(2.39*i)*Vector3(4.04,0,1.72)*tide
		_orb(p+UP*(0.21+0.3*u),tide*0.16*(1.0-u),"dfff6e")
	if emerge > 0:
		_tentacle(emerge,slap,t)
	if wave > 0 and wave < 1.0:
		for j in 17:
			for side: int in [-1,1]:
				var pos := Vector3(-1.4+j*0.458,0.28,side*(0.14+wave*3.8))
				var h := sin(wave*PI)*(0.75+0.25*sin(j*2.95))
				_fx(_ball,pos,Vector3(0.47,h,0.49),"73c92c")
				_orb(pos+UP*(h+0.28),h*0.17,"ddff78")
	for i in actors.size():
		var p: Vector3 = actors[i].root.position
		var step := smoothstep(0.43,1.87,t)
		var jump := clampf((t-2.25-0.032*i)/1.33,0,1)
		var side := 1 if i%2 else -1
		var ground := Vector3(lerpf(p.x,0.12+i*1.05,step),0,p.z*(1.0-0.46*step)+side*jump*0.67)
		_move(i,ground,_flight_arc(jump,2.76-i*0.16),side*TAU*jump)
		_burst(ground,t-2.31-0.036*i,"dfff6e")

func _tentacle(emerge: float, slap: float, t: float) -> void:
	var anchor := Vector3(-1.25,-0.41,0.72)
	var swing := sin(t*3.21)*0.38
	var a := Vector3(-1.54+swing,5.97,1.05).lerp(Vector3(0.72,1.64,0.6),slap)
	var b := Vector3(3.38+swing,6.12,1.12).lerp(Vector3(4.39,0.08,-0.32),slap)
	var tip := Vector3(1.9+swing,3.58,0.92).lerp(Vector3(6.76,0.51,0.1),slap)
	var prev := anchor
	for j in 32:
		var u := (j+1)/32.0
		var p := anchor.bezier_interpolate(a,b,tip,u*emerge)
		var width := (0.92-u*0.78)*emerge
		_orb(p,width,"32a799" if j%2 else "228f86",false)
		_line(prev,p,width*1.32,"228f86")
		if j%2 == 0:
			var sucker := p+NEAR*width*0.85+UP*width*0.34
			_orb(sucker,width*0.43,"b5fbe3")
			_orb(sucker+Vector3(0,0.14,0.22)*width,width*0.22,"35204d")
		prev = p
	_burst(anchor+UP,t-0.83,"bffd64")
	_shine(anchor+UP,1.36,TEAL)

func _eclipse(t: float) -> void:
	var night := smoothstep(0.28,1.18,t)*(1.0-smoothstep(3.12,4.15,t))
	_sun.light_energy = lerpf(0.96,0.068,night)
	_sky.ambient_light_energy = lerpf(0.54,0.19,night)
	_sky.ambient_light_color = Color("cddcf2").lerp(Color("8795ff"),night)
	var sun := Vector3(0.92,3.09,-1.36)
	var appear := smoothstep(0.0,0.36,t)*(1.0-smoothstep(3.22,4.03,t))
	var axis := Vector3(0.0,0.57,0.82)
	if appear > 0.0:
		var ring := 0.83*appear
		_orb(sun,ring,"ff9d24")
		_orb(sun+axis*0.28,ring*night,"151325")
		_fx(_ring,sun+axis*0.04,Vector3.ONE*(ring+0.06),GOLD,true,Vector3(0.97,0,0))
		for j in 12:
			var a := j*TAU/12+t*0.22
			var ray := FORWARD*cos(a)+Vector3(0,0.82,-0.57)*sin(a)
			_line(sun+ray*(ring+0.1),sun+ray*(ring+0.29),0.065,GOLD)
	var beam := smoothstep(1.02,1.45,t)*(1.0-smoothstep(2.35,2.87,t))
	tower.rotation.y = -2.17+night*0.81
	var mouth := tower.to_global(Vector3(0.65,1.81,-0.515))
	var goal := Vector3(8.72,0.43,0.17)
	var end := mouth.lerp(goal,smoothstep(1.07,1.59,t))
	var rebound := smoothstep(2.72,2.98,t)*(1.0-smoothstep(3.25,3.89,t))
	if night > 0.01:
		_shine(mouth,1.5*night+2*beam,LAVA)
		for j in 9:
			var u := fmod(t*1.12+j/9.0,1.0)
			var pos := sun.lerp(mouth,u)
			_orb(pos+UP*(0.16*sin(j*3+t*18)),night*0.094,GOLD)
	if beam > 0.0:
		_line(mouth,end,beam*1.02,"fd430c")
		_line(mouth+axis*0.25*beam,end+axis*0.25*beam,beam*0.75,"ffb309")
		_line(mouth+axis*0.48*beam,end+axis*0.48*beam,beam*0.49,"fff9ce")
		for i in 7:
			var u := fmod(t*1.37+i/7.0,1)
			var pos := mouth.lerp(end,u)
			_fx(_ring,pos,Vector3.ONE*beam*(0.66+0.55*u),"ffcd3c",true,Vector3(0.27,0,-1.11))
		_burst(end,fmod(t-1.02,0.47),GOLD)
	for i in 23:
		var u := i/23.0
		var burn := smoothstep(1.13+u*0.46,1.51+u*0.46,t)
		if burn < 0.01:
			continue
		var p := Vector3(-3.74+i*0.54,0.05,0.0)
		_fx(_box,p,Vector3(0.67,0.095,2.1+0.76*sin(i*1.62))*burn,"38242e")
		var h := (0.66+0.39*sin(i*3.71+t*17))*(night*0.89+rebound*2.52)
		for side: int in [-1,1]:
			var flame := p+NEAR*(0.42+0.32*cos(i))*side+UP*h*0.5
			_fx(_spire,flame,Vector3(0.34,h,0.3)*burn,LAVA if i%2 else GOLD,true,Vector3(0.12,0,0.17*side))
	if rebound > 0:
		_shine(TARGET+UP,4.68*rebound,LAVA)
	for i in actors.size():
		var p: Vector3 = actors[i].root.position
		var side := 1 if i%2 else -1
		var strike := clampf((t-1.2-0.07*i)/0.93,0,1)
		var lift := _flight_arc(strike,1.29)
		var throw_back := smoothstep(2.86,3.66,t)
		var ground := Vector3(p.x+1.36*strike+1.9*throw_back,0,p.z*0.63+side*strike)
		_move(i,ground,lift+_flight_arc(throw_back,1.37),-strike*1.12-TAU*throw_back)
