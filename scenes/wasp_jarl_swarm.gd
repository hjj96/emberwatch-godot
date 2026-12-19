extends Node3D
## 12 faceted amber motes and 24 aqua wings share one instance buffer.
## These are legendary little rune spirits, not particle nodes or projectiles.
var mm:=MultiMesh.new()
var crown:=MeshInstance3D.new()
const PIVOT:=Vector3(0,1.85,-.63)
func load_crown(mesh:Mesh) -> void:
	crown.mesh=mesh
	crown.visible=false
func setup()->void:
	var gem:=SphereMesh.new()
	gem.radial_segments=5
	gem.rings=2
	gem.radius=.5
	gem.height=1.0
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	gem.material=mat
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_colors=true
	mm.mesh=gem
	mm.instance_count=36
	mm.visible_instance_count=0
	var v:=MultiMeshInstance3D.new()
	v.multimesh=mm
	v.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(v)
	crown.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(crown)
	hide()
func pose(origin:Vector3,pts:Array[Vector3],t:float)->void:
	if pts.is_empty():
		crown.hide()
		mm.visible_instance_count=0
		return
	var fly:=clampf(t/.48,0,1)
	crown.visible=fly<1
	if fly<1:
		var mid:=origin.lerp(pts[0],fly)+Vector3.UP*(sin(fly*PI)*1.76)
		var rot:=Basis(Vector3.UP,fly*3.1).scaled_local(Vector3.ONE*lerpf(1,.70,fly))
		crown.transform=Transform3D(rot,mid-rot*PIVOT)
	var fade:=clampf((1.91-t)/.37,0,1)
	var n:=0
	for k in pts.size()*4:
		var idx:=k%pts.size()
		var angle:=TAU*k*.381966+t*(7.2+.22*(k%3))
		var u:=clampf((t-.025*(k%4))/.48,0,1)
		var dest:=pts[idx]
		var radius:=.28+.28*fposmod(k*.318,1)
		var p:=origin.lerp(dest,u)+Vector3.UP*(sin(PI*u)*1.76)
		p+=Vector3(cos(angle)*radius,sin(angle*1.41)*.20,sin(angle)*radius)*(.1+.90*u)
		var b:=Basis(Vector3.UP,-angle).scaled_local(Vector3(.24,.15,.32)*maxf(.001,fade))
		mm.set_instance_transform(n,Transform3D(b,p))
		mm.set_instance_color(n,Color("#ffc354") if k%4 else Color("#fff09e"))
		n+=1
		for sign_side in [-1,1]:
			var sx:=float(sign_side)
			var out:=Vector3(cos(angle),0,sin(angle))*sx*.13
			var wing:=(Basis(Vector3.UP,-angle)*Basis(Vector3.FORWARD,sx*(.58+.52*sin(t*25+k)))).scaled_local(Vector3(.23,.045,.12)*maxf(.001,fade))
			mm.set_instance_transform(n,Transform3D(wing,p+out+Vector3.UP*.056))
			mm.set_instance_color(n,Color("#a6f2e8"))
			n+=1
	mm.visible_instance_count=n
