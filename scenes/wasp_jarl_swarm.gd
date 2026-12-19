extends Node3D
## Six readable little striped spirits, not dozens of gold sparks. The first
## pair locks onto the leading mage's casting hand; the rest peel off in pairs.
const ART=preload("res://scenes/valhalla_salute_art.gd")
const PIVOT:=Vector3(0,1.96,-.63)
var bodies:=MultiMesh.new()
var wings:=MultiMesh.new()
var crown:=MeshInstance3D.new()
func _buffer(mm:MultiMesh,mesh:Mesh,count:int)->void:
	mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=mesh
	mm.instance_count=count;mm.visible_instance_count=0
	var draw:=MultiMeshInstance3D.new();draw.multimesh=mm;draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(draw)
func setup()->void:
	var art:=ART.new()
	var root:=Node3D.new()
	art.paint=StandardMaterial3D.new()
	art.paint.vertex_color_use_as_albedo=true;art.paint.vertex_color_is_srgb=true;art.paint.roughness=.8
	art.paint.emission_enabled=true;art.paint.emission=Color("#372412");art.paint.emission_energy_multiplier=.34
	art._begin()
	var dark:=Color("#4e423a");var honey:=Color("#efb453");var sun:=Color("#f8ce75")
	# Deliberately oversize, rounded faceted insect: segmented abdomen + head.
	art.tube(Vector3(0,0,.26),Vector3(0,.01,.14),.008,.081,6,dark)
	art.tube(Vector3(0,.01,.15),Vector3(0,.012,.08),.082,.109,7,honey)
	art.tube(Vector3(0,.012,.083),Vector3(0,.017,.025),.113,.113,7,dark)
	art.tube(Vector3(0,.017,.03),Vector3(0,.022,-.047),.111,.102,7,sun)
	art.tube(Vector3(0,.022,-.046),Vector3(0,.031,-.103),.103,.073,7,dark)
	art.tube(Vector3(0,.031,-.092),Vector3(0,.046,-.186),.081,.058,7,honey)
	art._piece(root,"Body")
	var body:Mesh=root.get_node("Body").mesh
	_buffer(bodies,body,6)
	art.paint=StandardMaterial3D.new()
	art.paint.vertex_color_use_as_albedo=true;art.paint.vertex_color_is_srgb=true
	art.paint.cull_mode=BaseMaterial3D.CULL_DISABLED
	art.paint.emission_enabled=true;art.paint.emission=Color("#5b685a");art.paint.emission_energy_multiplier=.36
	art._begin()
	var p0:=Vector3(.028,.052,-.026);var tip:=Vector3(.31,.11,.14)
	var a:=Vector3(.22,.10,-.009);var b:=Vector3(.18,.083,.15);var mid:=Vector3(.18,.122,.066)
	art._face(p0,a,mid,Color("#d2dfc9"));art._face(a,tip,mid,Color("#ece9cc"))
	art._face(tip,b,mid,Color("#cddfce"));art._face(b,p0,mid,Color("#9dbbb4"))
	art._piece(root,"Wing")
	var wing:Mesh=root.get_node("Wing").mesh
	_buffer(wings,wing,12);root.free()
	crown.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(crown);hide()
func load_crown(mesh:Mesh)->void:
	crown.mesh=mesh;crown.hide()
func pose(origin:Vector3,pts:Array[Vector3],t:float)->void:
	if pts.is_empty():
		crown.hide();bodies.visible_instance_count=0;wings.visible_instance_count=0;return
	var fly:=clampf((t-.125)/.355,0,1)
	crown.visible=t>=.125 and t<.49
	var release:=origin+Vector3.UP*.15
	if crown.visible:
		var mid:=release.lerp(pts[0],fly)+Vector3.UP*(sin(fly*PI)*1.70)
		var rot:=Basis(Vector3.UP,fly*2.15).scaled_local(Vector3.ONE*lerpf(1,.72,fly))
		crown.transform=Transform3D(rot,mid-rot*PIVOT)
	if t<.395:
		bodies.visible_instance_count=0;wings.visible_instance_count=0;return
	var n:=0
	var lead:Vector3=pts[0]
	const RADIUS:=.48
	for idx in mini(3,pts.size()):
		var seek:float=smoothstep(.57+.14*idx,1.04+.095*idx,t) if idx>0 else 0.
		var target:Vector3=lead.lerp(pts[idx],seek)
		# Offset to the casting hand instead of orbiting an opaque cloud around a face.
		var clockwise:float=1.0 if idx%2==0 else -.82
		var field:float=1.0-smoothstep(1.51+.025*idx,1.91,t)
		var born:=smoothstep(.395+.044*idx,.54+.024*idx,t)
		for j in 2:
			var angle:float=(t-.48)*6.8*clockwise+j*PI+idx*1.72
			var r:float=RADIUS*(.62+born*.52)+idx*.050
			var p:=target+Vector3(cos(angle)*r,.095+sin(angle*1.23+idx)*.23,sin(angle)*r)+Vector3.UP*(1-field)*.52
			p=lead.lerp(p,born)+Vector3.UP*sin(born*PI)*.2
			var movement:=Vector3(-sin(angle)*clockwise,cos(angle*1.23+idx)*.33,cos(angle)*clockwise)
			var body_rot:=Basis.looking_at(movement,Vector3.UP)*Basis(Vector3.FORWARD,clockwise*.27)
			var size:=clampf(born*field,.01,1.0)*(1.38 if idx==0 else 1.09)
			bodies.set_instance_transform(n,Transform3D(body_rot.scaled_local(Vector3.ONE*size),p))
			for k in 2:
				var flip:=float(k*2-1)
				var flap:=.68+.46*sin(t*25+n*1.75)
				var wb:=body_rot*Basis(Vector3.BACK,flip*flap)*Basis(Vector3.UP,0 if k==1 else PI)
				wings.set_instance_transform(n*2+k,Transform3D(wb.scaled_local(Vector3.ONE*size),p))
			n+=1
	bodies.visible_instance_count=n;wings.visible_instance_count=n*2
