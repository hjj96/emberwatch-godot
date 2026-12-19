extends Node3D
## Short-lived 3D ribbons and sparks. One batched mesh, no lights, collision,
## gameplay clock changes, screen flashes, or per-particle nodes.
const STYLES := [&"side",&"rising",&"overhead"]
const MAX_HITS := 9
const MAX_INCOMING := 3
const INCOMING_LIFE := .34
const MAX_DUST := 4
const DUST_LIFE := .32
const DUST_LARGE := Color("#b59a72")
const DUST_BRIGHT := Color("#d9bc8d")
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
var dust: Array[Dictionary]=[]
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
	dust.clear()
	if not renderer: return
	geometry.clear_surfaces()
	renderer.hide()
	visible_last=false

func contact(at: Vector3, direction: Vector2, style: StringName, time: float, ground_y: float, primary: bool, surface:=&"metal") -> void:
	if style not in STYLES: return
	if hits.size()>=MAX_HITS: hits.pop_front()
	hits.append({"at":at,"toward":direction.normalized() if direction.length_squared()>.01 else Vector2.UP,
		"style":style,"time":time,"ground":ground_y,"primary":primary,"surface":surface})

func enemy_contact(impact: Dictionary) -> void:
	if incoming.size()>=MAX_INCOMING: incoming.pop_front()
	incoming.append(impact)

func recovery_contact(at: Vector3, away: Vector2, style: StringName, phase: StringName, strength: float, time: float) -> void:
	if not at.is_finite() or strength<.14 or phase not in [&"brace",&"return"]: return
	if dust.size()>=MAX_DUST: dust.pop_front()
	dust.append({"at":at,"away":away,"style":style,"phase":phase,"strength":clampf(strength,0,1),"time":time})

func draw_tick(time: float, at: Vector3, motion: RefCounted, camera: Camera3D) -> void:
	if not renderer: return
	for i in range(hits.size()-1,-1,-1):
		var hit: Dictionary=hits[i]
		var cutoff:=.413 if hit.style==&"overhead" and hit.primary and float(hit.ground)>(hit.at as Vector3).y-2.0 else .30 if hit.style!=&"overhead" else .39
		if time-float(hit.time)>=cutoff: hits.remove_at(i)
	for i in range(incoming.size()-1,-1,-1):
		if time-float(incoming[i].timestamp)>=INCOMING_LIFE: incoming.remove_at(i)
	for i in range(dust.size()-1,-1,-1):
		if time-float(dust[i].time)>=DUST_LIFE: dust.remove_at(i)
	var kind: Variant=motion.get("strike_style")
	var style:=StringName(kind) if kind!=null else &""
	var cross: float=motion.strike_contact
	var age:float=(motion.strike_visual_time(time) if motion.has_method("strike_visual_time") else time)-cross
	var trail: bool=style in STYLES and motion.strike_from>=0 and age>=-.06 and age<=.19
	if not trail and hits.is_empty() and incoming.is_empty() and dust.is_empty():
		if visible_last:
			geometry.clear_surfaces()
			renderer.hide()
			visible_last=false
		return
	geometry.clear_surfaces()
	geometry.surface_begin(Mesh.PRIMITIVE_TRIANGLES,paint)
	# Paint the soil puffs behind the crisp, very short metal accents.
	for step in dust:
		var life:=time-float(step.time)
		if life>=0.0: _recovery_dust(step,life,camera)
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
	var kind:StringName=hit.surface
	var metal:=kind==&"metal"
	var bone:=kind==&"bone"
	var ink:=INK if metal else Color("#97764f") if bone else Color("#a56548")
	var edge:=GOLD if metal else Color("#e8d09a") if bone else Color("#e8ac77")
	var core:=CORE if metal else Color("#ffedc8") if bone else Color("#ffd7a3")
	var saw:=(8 if metal else 5) if hit.primary else 3
	if style==&"overhead" and hit.primary: saw+=2
	if t<1.0:
		for i in range(saw):
			var phase:=float(i)*2.39996
			var sideways:=cos(phase)*lerpf(1.6,4.6,float((i*3)%11)/10.0)
			var forward:=2.05+sin(phase)*1.82
			var rise:=lerpf(.40,3.8,float((i*5)%11)/10.0)
			if style==&"rising": rise+=2.35
			if style==&"overhead": forward+=1.25; rise+=.56
			var vel: Vector3=(side*sideways+dir*forward+Vector3.UP*rise)*strength
			var point:=origin+vel*(age+.025)-Vector3.UP*age*age*5.2
			var speed_dir: Vector3=(vel-Vector3.UP*age*10.4).normalized()
			var view:=point.direction_to(camera.global_position)
			var wing:=speed_dir.cross(view).normalized()
			if wing.length_squared()<.01: wing=camera.global_basis.x
			var length:=lerpf(.28 if metal else .155 if bone else .125,.055,t)*strength*(1.25 if i%3==0 else .96)
			var width:=lerpf(.054,.014,t)*strength
			var hot:=Color(core if i%3!=1 else edge,alpha)
			_quad(point-speed_dir*length,point+wing*width,point+speed_dir*length*.68,point-wing*width,
				Color(ink,0),hot,Color(edge,alpha*.20),hot)
		if age<.10 and hit.primary:
			var spread:=.46*(1.0-smoothstep(.01,.105,age))
			var up:=camera.global_basis.y*spread
			var right:=camera.global_basis.x*spread
			_quad(origin-up,origin+right,origin+up,origin-right,Color(edge,0),Color(edge,.61*alpha),Color(core,.72*alpha),Color(edge,.38*alpha))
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
	# Metal flakes leave the armor on the striking side; not all points
	# fly into the silhouette (where correct depth occlusion hides them).
	var count:=9 if heavy else 7
	var eye:=camera.global_position
	var camera_right:=camera.global_basis.x
	for i in count:
		var u:=float(i)*2.39996323
		var forward: float=-1.24+sin(u)*.95
		var spread:=sin(u+1.03)*(4.45 if profile==&"side" else 3.02)
		var rise: float=(1.03+.77*cos(u))+(2.65 if upper else -1.72 if heavy else .15)
		var speed:=direction*forward+cross*spread+Vector3.UP*rise
		speed*=lerpf(.82,1.18,strength)
		var point:=at+speed*(age+.042)-Vector3.UP*age*age*3.2
		var along: Vector3=(speed-Vector3.UP*age*6.4).normalized()
		var wing:=along.cross(point.direction_to(eye)).normalized()
		if wing.length_squared()<.01: wing=camera_right
		var length:=lerpf(.32,.08,t)*lerpf(.91,1.21,strength)
		if i%4==0: length*=1.24
		var side:=wing*lerpf(.066,.015,t)
		var hot:=INCOMING_CREAM if i%3==0 else INCOMING_EMBER
		_quad(point-along*length,point+side,point+along*length*.33,point-side,
			Color(INCOMING_COPPER,0),Color(hot,alpha),Color(INCOMING_EMBER,alpha*.67),Color(hot,alpha))
	if age>=.11: return
	# Two short crossing shards: vertical on a chop, rising on an uppercut,
	# horizontal on a side blow. No whole-character flash.
	var flash:=1.0-smoothstep(.021,.11,age)
	var stem:=Vector3.UP*(.33 if heavy or upper else .17)*flash
	var edge:=cross*(.16 if heavy else .34)*flash
	var drift:=direction*.15*flash
	_quad(at-stem*.71,at+edge-drift,at+stem,at-edge*.77+drift,
		Color(INCOMING_COPPER,0),Color(INCOMING_EMBER,.69*flash),
		Color(INCOMING_CREAM,.96*flash),Color(INCOMING_COPPER,.24*flash))
	var offset:=at-direction*.115
	_quad(offset-stem*.61-edge*.76,offset+stem*.08-edge*.36,offset+stem*.66+edge*.69,offset-stem*.08+edge*.36,
		Color(INCOMING_COPPER,0),Color(INCOMING_EMBER,.58*flash),
		Color(INCOMING_CREAM,.72*flash),Color(INCOMING_EMBER,.31*flash))

func _recovery_dust(step: Dictionary, age: float, camera: Camera3D) -> void:
	var t:=clampf(age/DUST_LIFE,0.0,1.0)
	var strength: float=step.strength
	var planted: bool=step.phase==&"brace"
	var heavy: bool=step.style==&"overhead"
	var alpha: float=(1.0-smoothstep(.15,1.0,t))*lerpf(.38,.63,strength)*(1.0 if planted else .51)
	var away: Vector2=step.away
	var forward:=Vector3(away.x,0,away.y)
	var lateral:=Vector3(-away.y,0,away.x)
	var world_right:=camera.global_basis.x
	var at: Vector3=step.at
	var scale:=lerpf(.71,1.12,strength)*(1.08 if heavy else 1.0)
	for i in (3 if planted else 2):
		var sign:= -.90 if i==0 else .84 if i==1 else .05
		var point:=at+forward*(.08+t*.49)*(1.0 if planted else -.48)*scale+lateral*sign*(.09+t*.27)*scale
		point.y+=.045+t*(.15 if planted else .095)+float(i)*.035
		var width:=world_right*(.15+.18*t)*scale*(1.0-absf(sign)*.16)
		var height:=Vector3.UP*(.074+.092*t)*scale
		var fill:=Color(DUST_BRIGHT if i==1 else DUST_LARGE,alpha*(.78 if i==1 else 1.0))
		var fade:=Color(DUST_LARGE,0)
		var a:=point-width-height*.32
		var b:=point-height
		var c:=point+width-height*.05
		var d:=point+height
		_feather(point,a,b,fill,fade)
		_feather(point,b,c,fill,fade)
		_feather(point,c,d,fill,fade)
		_feather(point,d,a,fill,fade)

func _feather(center: Vector3, low: Vector3, high: Vector3, tint: Color, fade: Color) -> void:
	_vert(center,tint)
	_vert(low,fade)
	_vert(high,fade)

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
