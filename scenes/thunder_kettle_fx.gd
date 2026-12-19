extends Node3D
## A giant turquoise pressure crest, drawn with one buffer (max 48 strokes).
var mm:=MultiMesh.new()
func setup()->void:
	var gem:=BoxMesh.new()
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	gem.material=mat
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.mesh=gem
	mm.instance_count=48
	mm.visible_instance_count=0
	var draw:=MultiMeshInstance3D.new()
	draw.multimesh=mm
	draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(draw)
	hide()
func mark(i:int,a:Vector3,b:Vector3,r:float,col:Color)->void:
	var d:=b-a
	var z:=d.normalized()
	var x:=Vector3.UP.cross(z)
	if x.length_squared()<.005: x=Vector3.RIGHT.cross(z)
	x=x.normalized()
	var basis:=Basis(x,z.cross(x).normalized(),z).scaled_local(Vector3(r,r,maxf(.001,d.length())))
	mm.set_instance_transform(i,Transform3D(basis,(a+b)*.5))
	mm.set_instance_color(i,col)
func pose(s:Dictionary,g:Node3D)->void:
	var f:Vector2=s.front
	var side:=Vector2(-f.y,f.x)
	var age:float=s.age
	var i:=0
	var at:Vector2=s.at
	if age<.64:
		var h:=Vector3(at.x,g.ground(at)+1.2,at.y)
		var fw:=Vector3(f.x,0,f.y)
		var sx:=Vector3(side.x,0,side.y)
		var glow:=lerpf(.18,.72,age/.64)
		for k in 12:
			var a:=TAU*k/12+age*2.7
			var b:=TAU*(k+.65)/12+age*2.7
			mark(i,h+fw*.83+(sx*cos(a)+Vector3.UP*sin(a))*glow,h+fw*.83+(sx*cos(b)+Vector3.UP*sin(b))*glow,.064,Color("#edc27a"));i+=1
	else:
		var run:=clampf((age-.64)/1.20,0,1)
		var alpha:=clampf((1-run)*6,.10,1)
		var c:=at+f*(.93+run*10.8)
		for row in 2:
			var old:=Vector3.ZERO
			for k in 13:
				var u:float=(k-6.0)/6.0
				var p:=c+side*u*(1.15+1.00*run)-f*(u*u*.57+row*.43)
				var h:float=g.ground(p)+.12+sin(PI*(1.0+u)*.5)*(.76 if row==0 else .30)*alpha
				var cur:=Vector3(p.x,h,p.y)
				if k>0:
					mark(i,old,cur,(.15 if row==0 else .085)*alpha,Color("#b2f3e7") if row==0 else Color("#5892b2"));i+=1
				old=cur
		for k in 7:
			var u:float=(k-3.0)/3.0
			var p:=c+side*(u*1.85)-f*(.21+u*u*.6)
			var a:=Vector3(p.x,g.ground(p)+.16,p.y)
			var d:=Vector3(-f.x,.0,-f.y)*(.24+.09*(k%3))+Vector3.UP*(.40+.22*(k%2))*alpha
			mark(i,a,a+d,.077*alpha,Color("#edc27a"));i+=1
	mm.visible_instance_count=i
