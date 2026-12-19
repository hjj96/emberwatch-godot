extends Node3D
## One MultiMesh (128 low-poly strokes) per simultaneous volley; invisible slots
## aren't drawn. Geometry is refreshed only while a volley is on screen.
const CAP:=128
const GOLD:=Color("#ffe39a")
const PALETTE:=[Color("#72ded5"),Color("#ffc96d"),Color("#f18e78")]
var mm:=MultiMesh.new()
var used:=0
var origin:Vector3
var spots:Array
var apex:Vector3
var forward:Vector3
func setup() -> void:
	var shape:=BoxMesh.new()
	shape.size=Vector3.ONE
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	shape.material=mat
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.mesh=shape
	mm.instance_count=CAP
	mm.visible_instance_count=0
	var node:=MultiMeshInstance3D.new()
	node.multimesh=mm
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	hide()

func stage(a:Vector3,targets:Array,facing:Vector2) -> void:
	origin=a
	spots=targets.duplicate()
	forward=Vector3(facing.x,0,facing.y)
	apex=origin+forward*2.7+Vector3.UP*2.6
	show()
	pose(0)

func stroke(a:Vector3,b:Vector3,w:float,c:Color) -> void:
	var delta:=b-a
	if used>=CAP or delta.length_squared()<.00001 or w<.003: return
	var axes:=Basis(Quaternion(Vector3.UP,delta.normalized())).scaled_local(Vector3(w,delta.length(),w))
	mm.set_instance_transform(used,Transform3D(axes,(a+b)*.5))
	mm.set_instance_color(used,c)
	used+=1

func halo(center:Vector3,r:float,w:float,c:Color,u:Vector3,v:Vector3) -> void:
	for i in 12:
		var a:=TAU*i/12.0
		var b:=a+TAU/12.0*.80
		stroke(center+r*(u*cos(a)+v*sin(a)),center+r*(u*cos(b)+v*sin(b)),w,c)

func pose(t:float) -> void:
	used=0
	if t<.44:
		var h:=clampf(t/.44,0,1)
		halo(origin+Vector3.UP*(.20+h*.45),.44*(1-.65*h),.046,GOLD,Vector3.RIGHT,Vector3.BACK)
	if t>=.36 and t<.87:
		var h:=clampf((t-.36)/.42,0,1)
		stroke(origin.lerp(apex,maxf(0,h-.28)),origin.lerp(apex,h)+Vector3.UP*.03,.085,GOLD)
	if t>=.71 and t<1.78:
		var h:=clampf((t-.71)/.22,0,1)
		var fade:=clampf((1.78-t)/.32,0,1)
		var normal:=forward
		var camera:=get_viewport().get_camera_3d()
		if is_instance_valid(camera):
			var facing:=camera.global_position-apex
			facing.y=0.0
			if facing.length_squared()>.0001: normal=facing.normalized()
		var right:=Vector3.UP.cross(normal).normalized()
		var up:=Vector3.UP
		# A splitting antler rune with three readable facets, facing along the lane.
		var rise:=lerpf(.70,1.0,h)
		var nav:=apex+up*(.23*h)
		stroke(nav-up*.93*rise,nav+up*.35*rise,.15*fade,GOLD)
		for i in 2:
			var side:=float(i*2-1)
			var elbow:=nav+(right*side*.62+up*.35)*h
			var tip:=nav+(right*side*1.07+up*.71)*h
			stroke(nav-up*.18*h,elbow,.132*fade,PALETTE[i*2])
			stroke(elbow,tip,.097*fade,PALETTE[i*2])
			stroke(elbow,elbow+(up*.35-right*side*.04)*h,.092*fade,GOLD)
		# Two alternating sets of arcing tails, not a uniform disk of sticks.
		for j in 8:
			var age:=clampf((t-.72-.07*(j%2))/.78,0,1)
			if age<=0 or age>=1: continue
			var angle:=j*TAU/8+.15
			var axis:=right*cos(angle)+up*sin(angle)
			var bloom:=nav+axis*(.64+age*1.12)-up*.65*age*age
			stroke(bloom-axis*(.24*(1-age)+.12)+up*.14*age,bloom,.085*(1-age)+.018,PALETTE[j%3])
			stroke(bloom,bloom+axis*.068,.10*(1-age)+.017,GOLD)
	for k in spots.size():
		var beat:=1.06+.34*k
		var point:Vector3=spots[k]
		var tone:Color=PALETTE[k]
		if t>=.70 and t<beat:
			var h:=clampf((t-.70)/(beat-.70),0,1)
			halo(point,1.14-.35*h,.051,tone,Vector3.RIGHT,Vector3.BACK)
			var a:=apex.lerp(point,maxf(0,h-.17))+Vector3.UP*.25
			stroke(a,apex.lerp(point,h),.064,tone)
		var f:=(t-beat)/.56
		if f>=0 and f<1:
			var ease:=1.0-pow(1.0-f,2.0)
			halo(point+Vector3.UP*.05,.48+1.40*ease,.09*(1.0-f),tone,Vector3.RIGHT,Vector3.BACK)
			for j in 7:
				var a:=j*TAU/7+k*.68
				var away:=Vector3(cos(a),0,sin(a))
				var p:=point+away*(.30+ease*(.54+(j%3)*.10))+Vector3.UP*(.16+sin(f*PI)*(.70+.23*(j%3)))
				stroke(p,p+(away*.17+Vector3.UP*.24)*(1-f),.088*(1-f),GOLD if j%2==0 else tone)
	mm.visible_instance_count=used
