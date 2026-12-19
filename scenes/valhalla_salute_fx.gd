extends Node3D
## Fen-Fire: a rising ember opens into the wings of a Valkyrie. Sky and ground
## use the same material vocabulary but never a big flash over enemy silhouettes.
## One preallocated batch of solid cuts + one small batch of depth-tested light.
const CAP := 128
const GLOW_CAP := 8
const COAL := Color("#ba4020")
const RED := Color("#f34b29")
const FIRE := Color("#ff9830")
const GOLD := Color("#ffd761")
const HOT := Color("#fff4b8")
const FROST := Color("#84dbcd")
const UP := Vector3.UP
const HIT := [1.06,1.40,1.74]

var mm := MultiMesh.new()
var light_mm := MultiMesh.new()
var used := 0
var lamps := 0
var overflow := false
var origin: Vector3
var spots: Array
var apex: Vector3
var forward: Vector3
var across: Vector3
var eye := Vector3.BACK
var right := Vector3.RIGHT

func setup() -> void:
	# Two tips and unequal shoulders give each ember a sharp tail, a full belly
	# and a short bright nose. The face tones are baked; no per-spark lighting.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 5:
		var a := TAU*k/5.0
		var b := TAU*(k+1)/5.0
		var p := Vector3(.5*cos(a),.21,.5*sin(a))
		var q := Vector3(.5*cos(b),.21,.5*sin(b))
		var v := .76+.19*(.5+.5*cos(a))
		st.set_color(Color(v*.70,v*.57,v*.56)); st.add_vertex(Vector3(0,-.5,0))
		st.set_color(Color(v,v,v)); st.add_vertex(p)
		st.set_color(Color(v,v,v)); st.add_vertex(q)
		st.set_color(Color.WHITE); st.add_vertex(Vector3(0,.5,0))
		st.set_color(Color(v,v,v)); st.add_vertex(q)
		st.set_color(Color(v,v,v)); st.add_vertex(p)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	_batch(mm,st.commit(),CAP)
	var glow := QuadMesh.new()
	var shader := Shader.new()
	shader.code="""shader_type spatial;
render_mode unshaded,blend_add,depth_draw_never,cull_disabled,fog_disabled;
varying vec4 tint;
void vertex(){
	tint=COLOR;
	float sz=length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX=VIEW_MATRIX*mat4(vec4(INV_VIEW_MATRIX[0].xyz*sz,0.0),vec4(INV_VIEW_MATRIX[1].xyz*sz,0.0),vec4(INV_VIEW_MATRIX[2].xyz*sz,0.0),MODEL_MATRIX[3]);
}
void fragment(){
	vec2 d=UV*2.0-1.0; float r2=dot(d,d);
	if(r2>=1.0){ discard; }
	float h=max(0.0,1.0-r2);
	ALBEDO=tint.rgb; ALPHA=h*h*h*tint.a;
}"""
	var halo_material := ShaderMaterial.new()
	halo_material.shader=shader
	glow.material=halo_material
	_batch(light_mm,glow,GLOW_CAP)
	hide()

func _batch(batch:MultiMesh, shape:Mesh, cap:int) -> void:
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_colors=true
	batch.mesh=shape
	batch.instance_count=cap
	batch.visible_instance_count=0
	var node:=MultiMeshInstance3D.new()
	node.multimesh=batch
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func stage(a:Vector3, targets:Array, facing:Vector2) -> void:
	origin=a
	spots=targets.duplicate()
	forward=Vector3(facing.x,0,facing.y).normalized()
	across=UP.cross(forward).normalized()
	apex=origin+forward*2.65+UP*2.55
	overflow=false
	show()
	pose(0)

func cut(a:Vector3,b:Vector3,w:float,c:Color) -> void:
	var delta:=b-a
	if delta.length_squared()<.000017 or w<.009: return
	if used>=CAP:
		overflow=true
		return
	var axes:=Basis(Quaternion(UP,delta.normalized())).scaled_local(Vector3(w,delta.length(),w))
	mm.set_instance_transform(used,Transform3D(axes,(a+b)*.5))
	mm.set_instance_color(used,c)
	used+=1

func glint(p:Vector3,diam:float,c:Color,alpha:float) -> void:
	if alpha<.012 or diam<.03: return
	if lamps>=GLOW_CAP:
		overflow=true
		return
	light_mm.set_instance_transform(lamps,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*diam),p))
	light_mm.set_instance_color(lamps,Color(c,alpha))
	lamps+=1

func _rise(u:float) -> Vector3:
	# Accelerate out of the horn, turn over and come almost to rest at the apex.
	var s:=1.0-pow(1.0-clampf(u,0,1),1.75)
	return origin.lerp(apex,s)+across*(sin(s*PI)*.20)+UP*(sin(s*PI)*.36)

func _launch(t:float) -> void:
	if t<.44:
		var u:=clampf(t/.41,0,1)
		for j in 5:
			var a:=TAU*j/5.0+u*.85
			var dir:=Vector3(cos(a),0,sin(a))
			var p:=origin+dir*(.53*(1-u)) +UP*(.08+u*.10)
			cut(p+dir*.17*(1-u),p-dir*.08,.075*(1-u)+.02,FIRE)
		glint(origin+UP*.11,.50+.32*u,FIRE,u*.35)
	if t<.34 or t>=.89: return
	var h:=clampf((t-.34)/.44,0,1)
	var end:=_rise(h)
	var tail_weight:=1.0-smoothstep(.70,.89,t)
	# Oldest point is narrow/dark, the newest a hot taper: no straight laser rod.
	for i in 6:
		var v:=(6.0-i)/6.0
		var a:=_rise(maxf(0,h-.30*v))
		var b:=_rise(maxf(0,h-.30*(v-1.0/6.0)))
		cut(a,b,.035+.105*(1-v)*tail_weight,COAL.lerp(GOLD,1-v))
	var flare:=1.0+smoothstep(.72,.82,t)*.50
	cut(end-UP*.15*flare,end+UP*.14*flare,.19*flare,HOT)
	glint(end,.88*flare,FIRE,.48)
	for j in 5:
		var lag:=.085+.043*j
		var p:=_rise(maxf(0,h-lag))+across*(sin(j*3.1+h*6.0)*lag*.76)-UP*(.12+j*.027)
		cut(p-UP*.055,p+UP*.054,.048*tail_weight,FIRE if j%2 else GOLD)

func _bird(p:Vector3,t:float) -> void:
	# The wings hinge around the ember; outer feathers open a beat after the
	# shoulders. Chiselled negative spaces keep the emblem readable at play FoV.
	var s:=smoothstep(.80,1.00,t)
	var feather:=smoothstep(.88,1.1,t)
	var fade:=1.0-smoothstep(1.27,1.58,t)
	if fade<=0: return
	var c:=p+UP*(.11*s)
	var tail:=c-UP*(.52*s+.12)
	cut(tail,c+UP*.28,.24*fade,HOT)
	cut(c+UP*.06,c+UP*.35+right*.13+eye*.06,.24*fade,GOLD)
	cut(c+UP*.29+right*.055,c+UP*.21+right*.28,.15*fade,FIRE)
	for j in 2:
		var sign_x:=float(2*j-1)
		var side:=right*sign_x
		var shoulder:=c+side*(.47*s)+UP*(.04+.26*s)-eye*(.17*s)
		var tip:=c+side*(.16+1.00*s)+UP*(.06+.62*s)-eye*(.31*s)
		cut(c-UP*.10,shoulder,.245*fade,GOLD)
		cut(shoulder,tip,.23*fade,HOT)
		var a:=shoulder+side*.12*s+UP*.12*s
		cut(a,c+side*(.12+.78*feather)-UP*(.12*feather)-eye*.21,.19*fade,FIRE)
		cut(shoulder,c+side*(.14+.48*feather)-UP*.28*feather+eye*.07,.142*fade,GOLD)
		cut(c-UP*.27,c+side*(.13+.20*s)-UP*(.18+.42*s),.125*fade,FIRE)
	glint(c,.58+.64*fade,FIRE,fade*.33)

func _shell(p:Vector3,t:float) -> void:
	# Curved, asymmetric willow trails: each tail curls and drops at a different
	# depth; very sparse mint at the extremity is a cool counterpoint, not a lane.
	for j in 11:
		var delay:=.019*(j*7%5)
		var h:=(t-.805-delay)/(.67+.044*(j*3%5))
		if h<=0 or h>=1: continue
		var a:=TAU*j/11.0+.12*sin(4.0*j)
		var axis:=right*cos(a)+UP*(sin(a)*.92)+eye*(.44*sin(j*2.09))
		var span:=1.78+.17*(j*5%6)
		var fall:=.78+.22*(j%3)
		var ink:=FROST if j==3 else (RED if j%4==0 else FIRE)
		var weight:=(1-smoothstep(.62,1.0,h))*smoothstep(0,.075,h)
		for k in 4:
			var u:=maxf(0,h-(4-k)*.105)
			var v:=maxf(0,h-(3-k)*.105)
			var start:=_spark_at(p,axis,span,fall,u)
			var end:=_spark_at(p,axis,span,fall,v)
			var tangent:=end-start
			cut(start-tangent*.18,end+tangent*.15,(.030+.020*k)*weight,ink.lerp(GOLD,.24*k) if j!=3 else FROST)
		var head:=_spark_at(p,axis,span,fall,h)
		if j%2==0:
			cut(head-UP*.046*weight,head+UP*.061*weight,.065*weight,HOT)
		if j%3==1 and h>.48:
			var linger:=_spark_at(p,axis,span,fall,h-.15)-UP*.19*h
			cut(linger-UP*.047,linger+UP*.033,.048*weight,ink)

func _spark_at(center:Vector3,axis:Vector3,span:float,fall:float,u:float) -> Vector3:
	return center+axis*(span*(1-pow(1-u,2.1)))-UP*(fall*u*u)+across*(.16*u*u)

func _courier(p:Vector3,point:Vector3,k:int,t:float) -> void:
	var start:=.87+.13*k
	var u:=clampf((t-start)/(float(HIT[k])-start),0,1)
	if u<=0 or u>=1: return
	var side:=across*(.24*(k-1))
	for j in 3:
		var a:=maxf(0,u-(3-j)*.072)
		var b:=maxf(0,u-(2-j)*.072)
		var x:=p.lerp(point,a)+(UP*(.33+.25*k)+side)*sin(a*PI)
		var y:=p.lerp(point,b)+(UP*(.33+.25*k)+side)*sin(b*PI)
		cut(x,y,.045+.032*j,COAL.lerp(HOT,(j+1)/3.0))
	var orb:=p.lerp(point,u)+(UP*(.33+.25*k)+side)*sin(u*PI)
	glint(orb,.64,FIRE,.25)

func _ground(point:Vector3,k:int,t:float) -> void:
	var beat:float=HIT[k]
	var f:=(t-beat)/.63
	if t>=.79 and t<beat:
		var wind:=smoothstep(.79,beat,t)
		for j in 4:
			var a:=TAU*j/4.0+PI*.25+k*.35
			var dir:=Vector3(cos(a),0,sin(a))
			var to:=point+dir*(.90-.45*wind)+UP*.03
			cut(to+dir*.25,to-dir*.14,.065+.045*wind,FIRE)
	if f<0 or f>=1: return
	var w:=1-smoothstep(.57,1.0,f)
	var flash:=1-smoothstep(.035,.38,f)
	glint(point+UP*.17,.58+1.35*flash,FIRE,.38*flash)
	cut(point+UP*.04,point+UP*(.20+.65*flash),.36*flash,HOT)
	# Open interdigital arcs, not an opaque filled disc. The ground remains
	# visible through the wake; distant beats leave vertical sparks for overview.
	var spread:=1.0-pow(1-f,2.15)
	var r:=.26+1.57*spread
	for j in 8:
		var a:=TAU*j/8.0+.13*k
		var b:=a+.47
		var e:=point+Vector3(cos(a)*r,.062,sin(a)*r)
		var tip:=point+Vector3(cos(b)*r,.062,sin(b)*r)
		cut(e,tip,(.11+.02*(j%2))*w,GOLD if f<.26 else FIRE.lerp(COAL,f))
	for j in 7:
		var a:=TAU*j/7.0+.29*k+.13*sin(float(j*5))
		var dir:=Vector3(cos(a),0,sin(a))
		var height:=.68+.21*(j*5%4)
		var rj:=.22+.15*(j*3%5)
		var to:=point+dir*(rj+.87*spread)+UP*(.13+sin(PI*f)*height)
		var back:=maxf(0,f-.23)
		var from:=point+dir*(rj+.87*(1.0-pow(1-back,2.15)))+UP*(.13+sin(PI*back)*height)
		var wake:=maxf(0,back-.18)
		var rear:=point+dir*(rj+.87*(1.0-pow(1-wake,2.15)))+UP*(.13+sin(PI*wake)*height)
		cut(rear,from+(from-rear)*.16,.071*w,FIRE.lerp(COAL,f))
		cut(from-(to-from)*.10,to,.125*w,HOT if f<.36 else FIRE.lerp(COAL,f*.55))
		if j%2==0:
			var ember:=to-UP*(.11+.12*f)
			cut(ember-UP*.04,ember+UP*.04,.064*w,RED if j%4 else GOLD)

func pose(t:float) -> void:
	used=0
	lamps=0
	_launch(t)
	# Orient the pictorial wings towards the lens only in yaw; depth and arcs
	# remain in world space with the same gravity and normal occlusion as mobs.
	var cam:=get_viewport().get_camera_3d()
	if is_instance_valid(cam):
		var n:=cam.global_position-apex
		n.y=0
		if n.length_squared()>.001: eye=n.normalized()
	right=UP.cross(eye)
	var crest:=apex+UP*.085
	if t>=.80 and t<1.78:
		_bird(crest,t)
		_shell(crest,t)
	for k in spots.size():
		var p:Vector3=spots[k]
		_courier(crest,p,k,t)
		_ground(p,k,t)
	mm.visible_instance_count=used
	light_mm.visible_instance_count=lamps
