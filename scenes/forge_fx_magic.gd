extends "res://scenes/forge_fx_strikes.gd"
## Large spell silhouettes. The centre of every disk stays over the real hit.
## Only sparks and the rising plume travel outside the damaging volume.

# Hold a jagged trunk for several frames. The branches curl away from the
# same spine, rather than producing a new random bolt on every render.
func _fork(a: Vector3,b: Vector3,w: float,sec: float,fade: float,arch := 0.0) -> void:
	var length := a.distance_to(b)
	if fade < .015 or length < .01: return
	var dir := (b-a)/length
	var right := view.z.cross(dir).normalized()
	if right.is_zero_approx(): right = view.x
	var side := dir.cross(right)
	var amplitude := minf(length*.11,.65)
	var count_steps := 6 if crowded else 12
	var beat := floorf(sec*15.0)+a.x*3.0
	var prev := a
	for i in range(1,count_steps+1):
		var u := float(i)/count_steps
		var point := a.lerp(b,u)
		if i < count_steps:
			point += UP*(arch*4.0*u*(1.0-u))
			point += (right*sin(beat+4.43*i)+side*cos(beat*.63+3.68*i)*.74)*amplitude
		_rod(prev,point,w*fade,ARC_BLUE)
		_rod(prev+view.z*w*.4,point+view.z*w*.4,w*.53*fade,PEARL)
		_streak(prev,point,6.6*w,ICE,.73*fade)
		if not crowded and i%3 == 2:
			var branch := right*(1.0 if i%2 else -1.0)+side*sin(beat+i)
			var elbow := point+(branch*1.1+dir*.53)*amplitude
			var tip := elbow+(branch*.76+dir*(1.4+.84*cos(beat+i)))*amplitude
			_rod(point,elbow,w*.44*fade,ICE)
			_rod(elbow,tip,w*.35*fade,PEARL,Shape.CONE)
			_streak(point,elbow,w*3.7,ARC_BLUE,.91*fade)
		prev = point

func _thunder(c: Dictionary,t: float,sec: float) -> void:
	var a: Vector3 = c.a
	var b: Vector3 = c.b
	var fade := 1.0-smoothstep(.55,1.0,t)
	var paired: bool = c.id == 19 and not a.is_equal_approx(c.shot.muzzle)
	var coil: Vector3 = c.shot.muzzle if c.id == 19 else a
	if c.id == 61:
		_begin_blast(c.shot.radius)
		a += UP*2.7
	elif paired:
		a += UP*1.34
		b += UP*1.34
		_fork(coil,a,.26,sec,fade,1.18)
		_fork(a,a-UP*1.48,.19,sec,fade)
		_fork(b,b-UP*1.48,.19,sec,fade)
		_wave(_ground(a),.31+t*1.24,ICE,fade)
		_halo(a,3.8,ARC_BLUE,.81*fade)
	_fork(a,b,.29 if c.id == 61 else .24,sec,fade,0.0 if c.id == 61 else .68)
	_ribbon(a,b,1.69,ARC_BLUE,.57*fade)
	var ground := _ground(b,.12)
	_wave(ground,.41+t*1.35,ICE,fade)
	_halo(b,3.48,ICE,.68*fade)
	_illuminate(LightSlot.SPELL,b,ARC_BLUE,3.4*fade,5.6)
	if c.id == 19:
		_halo(coil,3.95,ICE,.82*fade)
		_wave(coil,.43+1.53*t,PEARL,fade,view.z)
		if not crowded:
			# Opposite charges orbit the conductor on tilted loops.
			for j: int in [-1,1]:
				var normal := UP.rotated(view.x,j*.66)
				var edge := view.x.rotated(normal,j*sec*12.)
				var node := coil+edge*1.03
				_ring(coil,1.03,Color(ICE,fade),normal,1.37)
				_orb(node,.32*fade,PEARL)
				_streak(node,node+normal.cross(edge)*.83,.41,ICE,fade)
	if not crowded:
		for i in 5:
			var ray := _dir(i*TAU/5+1.4)
			var end := ground+ray*(.8+1.19*t)
			_arc(ground,end,.079*fade,ICE,sec)
			_streak(end,end+UP*fade*.76,.24,ICE,fade)

func _allfather(c: Dictionary,t: float,sec: float) -> void:
	var a: Vector3 = c.a
	var b: Vector3 = c.b
	var step := int(c.shot.get("beam_step",0))
	var fade := 1.0-smoothstep(.66,1.0,t)
	var w := float(c.width)*(1.12+.4*step)*fade
	var eye := b+UP*(3.28+.19*step)
	var span := (1.51+.21*step)*fade
	_rod(a,b,w*1.98,Color(GOLD,.3*fade),Shape.FAINT)
	_rod(a,b,w*.64,PEARL)
	_streak(a,b,2.1+2*w,GOLD,.86*fade)
	_runes(_ground(b,.13),1.2+.65*t+.3*step,GOLD,fade,-sec*2.6)
	_wave(_ground(b),.66+1.85*t,GOLD,.94*(1.0-t))
	_halo(b,3.65,GOLD,.71*fade)
	_illuminate(LightSlot.SPELL,b,GOLD,2.8*fade,5.1)
	# Paint the eyelids in the view plane. The shaft continues behind the pupil.
	eye += view.z*.58
	_runes(eye,span*.96,GOLD,fade*.9,sec*1.7,view.z)
	for signum: int in [-1,1]:
		var edge := eye-view.x*span
		for i in range(1,9):
			var u := i/8.0
			var next := eye+span*(view.x*(2*u-1)+view.y*signum*sin(PI*u)*.46)
			_streak(edge,next,.64,GOLD,fade)
			_rod(edge,next,.083*span,GOLD)
			edge = next
	_draw_part(Shape.ORB,eye,Vector3(.88,.88,.36)*span,Color("3b1937"),view)
	_ring(eye+view.z*.11*span,.36*span,Color(GOLD,fade),view.z,2.65)
	_draw_part(Shape.ORB,eye+view.z*.21*span,Vector3(.16,.68,.13)*span,PEARL,view)
	if not crowded:
		for i in 7:
			var axis := view.y.rotated(view.z,(i-3)*.36)
			var edge := eye+axis*span
			var tip := edge+axis*(.27+.23*(i%2)+step*.17)*span
			_rod(edge,tip,.15*span,GOLD,Shape.CONE)
			_streak(edge,tip,.33*span,GOLD,fade)
	_streak(eye-view.x*span*1.43,eye+view.x*span*1.43,.34,GOLD,fade)

func _gravity(c: Dictionary,t: float,sec: float) -> void:
	var bomb: bool = c.id == 45
	var k := (.38+.62*smoothstep(0,.24,t))*(1.0-smoothstep(.73,1,t))
	var p: Vector3 = c.p+UP*(k*(1.04 if bomb else 1.43))
	var radius := float(c.r)
	var hue := Color("ff4392") if bomb else Color("8c40ff")
	var rim := GOLD if bomb else Color("ff9cfc")
	var mass := k*(1.06 if bomb else 1.39)
	var tilt := view.x.rotated(view.z,-.31)
	var normal := view.z.rotated(tilt,1.21)
	_mist(p,6.8*k,Color("170827"),.92)
	_orb(p,2.0*mass,Color("0c0420"))
	_draw_part(Shape.ACCRETION,p+view.z*(1.015*mass),ONE*7.4*mass,Color(hue.lerp(rim,.36),k),view)
	if mass>singularity.w and _camera and _camera.is_position_in_frustum(p):
		singularity=Vector4(p.x,p.y,p.z,mass)
	_wave(_ground(p),radius*(1.0-fmod(t*2,1.0)),hue,k*.72)
	_wave(p,mass*1.72,rim,.87*k,normal)
	_ring(p,mass*1.48,Color(rim,.86*k),normal,2.1)
	_illuminate(LightSlot.SPELL,p,hue,3.2*k,6.0)
	# A tilted accretion disk passes both behind and in front of the sphere.
	# Streaks stretch as they accelerate into the inner orbit.
	for i in (2 if crowded else 4):
		var belt := mass*(1.14+i*.36)
		var prev := p
		for j in range(0,9):
			var u := float(j)/8
			var ray := tilt.rotated(normal,i*2.4+sec*(7.4-i*.64)-u*2.8)
			var at := p+ray*belt*(1.0+u*.36)
			if j:
				_streak(prev,at,(.91-u*.56)*k,hue if i%2 else rim,(.71-u*.47)*k)
				_rod(prev,at,(.13-.092*u)*k,hue if i%2 else rim)
			prev = at
	if not bomb and not crowded:
		# Matter crossing the inner disk feeds a narrow bipolar jet.
		for j: int in [-1,1]:
			var pole := p+normal*j*mass
			var tip := pole+normal*j*mass*(1.23+.31*cos(15.*sec))
			_rod(pole,tip,.33*k,Color(rim,.53*k),Shape.FAINT)
			_streak(pole,tip,.67*k,hue,k)
			_orb(pole,.29*k,rim)
	if bomb: _helmet(p+UP*(mass+.15),view.x)
	if crowded: return
	for i in 15:
		var age := fmod(i*.372+t,1.0)
		var axis := _dir(i*2.4+age*(2.5+age*3.7))
		var v := p+axis*radius*(1.0-.82*age)+UP*(sin(PI*age)*1.5-1.6*(1-age))
		var size := (.13+.067*(i%4))*k
		_draw_part(Shape.BLOCK,v,Vector3(.87,1.33,1)*size,Color("624472"),Basis(axis,sec*6))
		_streak(v,v-axis.cross(UP)*.88,.27,hue,k*.9)

func _mushroom(c: Dictionary,t: float,sec: float) -> void:
	var p: Vector3 = c.p
	var rise := 1.0-pow(1.0-minf(1,t*1.95),3)
	var bloom := smoothstep(.08,.47,t)
	var fade := 1.0-smoothstep(.59,1.0,t)
	var k := rise*fade
	var cap := p+UP*(5.2*rise+1.31*t)
	var pink := Color("ff488f")
	var purple := Color("9228e9")
	var r := float(c.r)
	_begin_blast(r)
	_wave(p,r*(1.0-pow(1-t,6)),PEARL,fade)
	_runes(p+UP*.04,r*.94,MAGIC,fade*.92,sec*.52)
	_illuminate(LightSlot.SPELL,p+UP*1.9,pink,5.65*fade,7.5)
	# The stem flares at the ground and again where it rolls into the cap.
	_rod(p,cap,2.8*k,Color(pink,.54),Shape.FAINT)
	_rod(cap,p.lerp(cap,.41),3.6*k,purple,Shape.CONE)
	_rod(p,cap,1.16*k,Color("fff1aa"))
	_streak(p,cap,3.49*k,PEARL,.9*fade)
	_halo(cap,8.2*k,pink,.68*fade)
	_wave(cap,4.24*bloom,PEARL,.97*fade)
	_ring(p.lerp(cap,.54),2.06*k,Color(MAGIC,fade),UP,3.5)
	var n := 6 if crowded else 12
	for i in n:
		var ray := _dir(i*TAU/n+sec*.19)
		var roll := sin(i*2.7+sec*5.1)
		var point := cap+ray*(.47+1.78*bloom+.27*roll)+UP*roll*.34
		var cloud := Vector3(2.33,1.92+.4*roll,2.33)*k
		var ember := Color("ff632b").lerp(pink,.5+.44*roll)
		_draw_part(Shape.CINDERS,point,cloud,Color(purple.lerp(pink,.45+.25*roll),.18+.26*bloom))
		_draw_part(Shape.CINDERS,point+UP*.51*k,cloud*.87,Color(ember,.74))
		_mist(point+UP*1.01,2.7*k,Color("ffb55e"),.92*fade)
		_streak(p+ray*.39,point,.72*k,GOLD,.76*fade)
		var tip := cap+ray*1.27*bloom+UP*(1.0+.45*cos(i*3.47+sec*5))
		_draw_part(Shape.CINDERS,tip,ONE*(1.89+.44*roll)*k,Color("ffb649").lerp(ember,.51+.35*roll))
		_rod(p+ray*.75,cap+ray*1.45*k,.22*k,Color("ffbc50"),Shape.CONE)
		if crowded: continue
		var foot := p+ray*r*(1.0-pow(1-t,4))
		_mist(foot+UP*t,2.34,Color("643474"),fade*.91)
		var spark := foot+UP*(t*(1.0-t)*(9.8+i%4*3.7))
		_rod(spark,spark-ray*.32-UP*.61*(1-t*2),.15*fade,GOLD,Shape.CONE)
		if i%3 == 0: _arc(foot,point,.083*k,MAGIC,sec)
	_draw_part(Shape.CINDERS,cap+UP*k*1.17,Vector3(3.2,2.05,3.2)*k,Color("ff8d52"))
	if not crowded:
		# A second pressure front climbs the stem as the cap rolls out.
		var lift := smoothstep(.19,.75,t)
		var belt := p.lerp(cap,lift*.73)
		for i in 8:
			var edge := belt+_dir(i*TAU/8+sec)*(1.1+lift)
			var lobes := Vector3(1.24,.54,1.24)*sin(PI*lift)
			_draw_part(Shape.CINDERS,edge,lobes,Color("ff7e64"))
	_wave(cap-UP*.73,2.84*bloom,GOLD,fade)
	_helmet(p.lerp(c.b,t)+UP*8.15*sin(t*PI),view.x)
