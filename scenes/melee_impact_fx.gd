extends Node3D
## Short-lived 3D ribbons and sparks. One batched mesh, no lights, collision,
## gameplay clock changes, screen flashes, or per-particle nodes.
const STYLES := [&"side",&"rising",&"overhead"]
const MAX_HITS := 9
const MAX_INCOMING := 3
const INCOMING_LIFE := .31
const INCOMING_COPPER := Color("#ce6240")
const INCOMING_EMBER := Color("#f89553")
const INCOMING_CREAM := Color("#ffe4ab")
const INK := Color("#d4843b")
const GOLD := Color("#ffc967")
const CORE := Color("#fff5d5")
var geometry := ImmediateMesh.new()
var paint := StandardMaterial3D.new()
var hits: Array[Dictionary]=[]
var incoming: Array[Dictionary]=[]
var renderer: MeshInstance3D
var visible_last := false

func setup() -> void:
	renderer=MeshInstance3D.new()
	renderer.mesh=geometry
	renderer.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(renderer)
	paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.cull_mode=BaseMaterial3D.CULL_DISABLED
	paint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.vertex_color_use_as_albedo=true
	paint.no_depth_test=false
	renderer.hide()

func clear_impact() -> void:
	hits.clear()
	incoming.clear()
	if not renderer: return
	geometry.clear_surfaces()
	renderer.hide()
	visible_last=false

func contact(at: Vector3, direction: Vector2, style: StringName, time: float, ground_y: float, primary: bool) -> void:
	if style not in STYLES: return
	if hits.size()>=MAX_HITS: hits.pop_front()
	hits.append({"at":at,"toward":direction.normalized() if direction.length_squared()>.01 else Vector2.UP,
		"style":style,"time":time,"ground":ground_y,"primary":primary})

func enemy_contact(impact: Dictionary) -> void:
	if incoming.size()>=MAX_INCOMING: incoming.pop_front()
	incoming.append(impact)

func draw_tick(time: float, at: Vector3, motion: RefCounted, camera: Camera3D) -> void:
	if not renderer: return
	for i in range(hits.size()-1,-1,-1):
		var hit: Dictionary=hits[i]
		var cutoff:=.413 if hit.style==&"overhead" and hit.primary and float(hit.ground)>(hit.at as Vector3).y-2.0 else .30 if hit.style!=&"overhead" else .39
		if time-float(hit.time)>=cutoff: hits.remove_at(i)
	for i in range(incoming.size()-1,-1,-1):
		if time-float(incoming[i].timestamp)>=INCOMING_LIFE: incoming.remove_at(i)
	var kind: Variant=motion.get("strike_style")
	var style:=StringName(kind) if kind!=null else &""
	var cross: float=motion.strike_contact
	var age:=time-cross
	var trail: bool=style in STYLES and motion.strike_from>=0 and age>=-.06 and age<=.19
	if not trail and hits.is_empty() and incoming.is_empty():
		if visible_last:
			geometry.clear_surfaces()
			renderer.hide()
			visible_last=false
		return
	geometry.clear_surfaces()
	geometry.surface_begin(Mesh.PRIMITIVE_TRIANGLES,paint)
	if trail: _trail(at,motion.strike_yaw,style,age)
	for hit in hits:
		var life:=time-float(hit.time)
		if life<0.0 or life>=.46: continue
		_sparks(hit,life,camera)
	for impact in incoming:
		var life:=time-float(impact.timestamp)
		if life>=0.0: _enemy_sparks(impact,life,camera)
	geometry.surface_end()
	renderer.show()
	visible_last=true

func _tip(style: StringName, angle: float, u: float, blend: float) -> Vector3:
	var ahead:=Vector3(-sin(angle),0,-cos(angle))
	var right:=Vector3(cos(angle),0,-sin(angle))
	match style:
		&"overhead":
			var elev:=lerpf(1.40,-.81,u)
			return Vector3.UP*1.04+ahead*(cos(elev)*2.12*blend)+Vector3.UP*(sin(elev)*1.32*blend)+right*(.38-u*.72)
		&"rising":
			var sweep:=lerpf(-1.12,1.22,u)
			return ahead*(cos(sweep)*2.20*blend)+right*(sin(sweep)*1.80*blend)+Vector3.UP*(.40+1.93*u)
		_:
			var sweep:=lerpf(1.62,-1.35,u)
			return ahead*(cos(sweep)*2.22*blend)+right*(sin(sweep)*1.85*blend)+Vector3.UP*(1.15-.25*u)

func _trail(at: Vector3, angle: float, style: StringName, age: float) -> void:
	var head:=clampf(inverse_lerp(-.06,.107,age),.025,1.0)
	var tail:=maxf(0.0,head-.53+smoothstep(.090,.20,age)*.49)
	var fade:=smoothstep(-.06,-.018,age)*(1.0-smoothstep(.082,.19,age))
	for i in range(12):
		var a:=float(i)/12.0
		var b:=float(i+1)/12.0
		var lo:=lerpf(tail,head,a)
		var hi:=lerpf(tail,head,b)
		var f:=sin(PI*(a*.91+.08))
		var e:=sin(PI*(b*.91+.08))
		var inner_a:=at+_tip(style,angle,lo,1.0-f*.16)
		var outer_a:=at+_tip(style,angle,lo,1.0)
		var inner_b:=at+_tip(style,angle,hi,1.0-e*.16)
		var outer_b:=at+_tip(style,angle,hi,1.0)
		_quad(inner_a,outer_a,outer_b,inner_b,Color(INK,fade*f*.45),Color(CORE,fade*f*.85),Color(CORE,fade*e*.85),Color(INK,fade*e*.45))

func _sparks(hit: Dictionary, age: float, camera: Camera3D) -> void:
	var style: StringName=hit.style
	var origin: Vector3=hit.at
	var tow: Vector2=hit.toward
	var dir:=Vector3(tow.x,0,tow.y)
	var side:=Vector3(-tow.y,0,tow.x)
	var strength:=1.00 if hit.primary else .66
	var span:=0.41 if style==&"overhead" else .32
	var t:=clampf(age/span,0.0,1.0)
	var alpha:=1.0-smoothstep(.15,1.0,t)
	var saw:=7 if hit.primary else 4
	if style==&"overhead" and hit.primary: saw=11
	if t<1.0:
		for i in range(saw):
			var phase:=float(i)*2.39996
			var sideways:=cos(phase)*lerpf(1.6,4.6,float((i*3)%11)/10.0)
			var forward:=1.55+sin(phase)*2.9
			var rise:=lerpf(.40,3.8,float((i*5)%11)/10.0)
			if style==&"rising": rise+=2.35
			if style==&"overhead": forward+=1.25; rise+=.56
			var vel: Vector3=(side*sideways+dir*forward+Vector3.UP*rise)*strength
			var point:=origin+vel*(age+.025)-Vector3.UP*age*age*5.2
			var speed_dir: Vector3=(vel-Vector3.UP*age*10.4).normalized()
			var view:=point.direction_to(camera.global_position)
			var wing:=speed_dir.cross(view).normalized()
			if wing.length_squared()<.01: wing=camera.global_basis.x
			var length:=lerpf(.27,.088,t)*strength*(1.25 if i%3==0 else .96)
			var width:=lerpf(.054,.014,t)*strength
			var hot:=Color(CORE if i%3!=1 else GOLD,alpha)
			_quad(point-speed_dir*length,point+wing*width,point+speed_dir*length*.68,point-wing*width,
				Color(INK,0),hot,Color(GOLD,alpha*.20),hot)
		if age<.10 and hit.primary:
			var spread:=.46*(1.0-smoothstep(.01,.105,age))
			var up:=camera.global_basis.y*spread
			var right:=camera.global_basis.x*spread
			_quad(origin-up,origin+right,origin+up,origin-right,Color(GOLD,0),Color(GOLD,.61*alpha),Color(CORE,.72*alpha),Color(GOLD,.38*alpha))
	if style==&"overhead" and hit.primary and float(hit.ground)>origin.y-2.0:
		var wave_f:=clampf(age/.42,0.0,1.0)
		var wave_alpha:=smoothstep(0.0,.07,age)*(1.0-smoothstep(.10,.42,age))*.59
		var center:=Vector3(origin.x,float(hit.ground)+.08,origin.z)
		var rad:=.59+wave_f*1.27
		for i in range(16):
			var a:=float(i)/16.0*TAU
			var b:=float(i+1)/16.0*TAU
			var x:=Vector3(cos(a),0,sin(a))
			var y:=Vector3(cos(b),0,sin(b))
			_quad(center+x*(rad-.18),center+x*rad,center+y*rad,center+y*(rad-.18),Color(INK,0),Color(GOLD,wave_alpha),Color(GOLD,wave_alpha),Color(INK,0))

# The incoming contact is a close body accent, not the hero's wide golden
# swing effects. Both share the same depth-tested mesh and draw submission.
func _enemy_sparks(impact: Dictionary, age: float, camera: Camera3D) -> void:
	var at: Vector3=impact.at
	var tow: Vector2=impact.away
	var direction:=Vector3(tow.x,0,tow.y)
	var cross:=Vector3(-tow.y,0,tow.x)
	var profile: StringName=impact.style
	var heavy:=profile==&"overhead"
	var upper:=profile==&"rising"
	var strength: float=impact.strength
	var t:=clampf(age/INCOMING_LIFE,0.0,1.0)
	var alpha:=1.0-smoothstep(.12,1.0,t)
	var count:=8 if heavy else 6
	for i in count:
		var u:=float(i)*2.39996323
		var forward:=.93+sin(u)*.54
		var spread:=sin(u+1.03)*(3.32 if profile==&"side" else 2.45)
		var rise: float=(1.03+.77*cos(u))+(1.95 if upper else -.52 if heavy else .15)
		var speed:=direction*forward+cross*spread+Vector3.UP*rise
		speed*=lerpf(.72,1.14,strength)
		var point:=at+speed*(age+.037)-Vector3.UP*age*age*3.2
		var along: Vector3=(speed-Vector3.UP*age*6.4).normalized()
		var wing:=along.cross(point.direction_to(camera.global_position)).normalized()
		if wing.length_squared()<.01: wing=camera.global_basis.x
		var length:=lerpf(.24,.065,t)*lerpf(.80,1.15,strength)
		var side:=wing*lerpf(.058,.018,t)
		var hot:=INCOMING_CREAM if i%3==0 else INCOMING_EMBER
		_quad(point-along*length,point+side,point+along*length*.29,point-side,
			Color(INCOMING_COPPER,0),Color(hot,alpha),Color(INCOMING_EMBER,alpha*.52),Color(hot,alpha))
	if age>=.091: return
	var flash:=1.0-smoothstep(.015,.091,age)
	# A finite, asymmetric glint at the armor plane, smaller than the face.
	var edge:=cross*.23*flash
	var stem:=Vector3.UP*(.27 if heavy else .18)*flash
	var drift:=direction*.12*flash
	_quad(at-stem*.7,at+edge-drift,at+stem,at-edge*.77+drift,
		Color(INCOMING_COPPER,0),Color(INCOMING_EMBER,.69*flash),
		Color(INCOMING_CREAM,.82*flash),Color(INCOMING_COPPER,.24*flash))

func _vert(at: Vector3,color: Color) -> void:
	geometry.surface_set_color(color)
	geometry.surface_add_vertex(at)

func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3, ac: Color,bc: Color,cc: Color,dc: Color) -> void:
	_vert(a,ac)
	_vert(b,bc)
	_vert(c,cc)
	_vert(a,ac)
	_vert(c,cc)
	_vert(d,dc)
