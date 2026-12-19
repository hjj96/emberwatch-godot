extends RefCounted
## Low-poly props sized to existing character joints. No crowd impostors.
static var steel := _paint(Color("#4b596a"))
static var brass := _paint(Color("#e1a15b"))
static var walnut := _paint(Color("#674036"))
static var deep := _paint(Color("#142f41"))
static var teal := _paint(Color("#397681"))
static var raven := _paint(Color("#e3ccb1"))

static func _paint(tone: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color=tone
	m.roughness=.83
	return m

static func _mesh(parent: Node3D, shape: PrimitiveMesh, at: Vector3, paint: Material) -> MeshInstance3D:
	var n:=MeshInstance3D.new()
	n.mesh=shape
	n.material_override=paint
	parent.add_child(n)
	n.position=at
	return n

static func _disc(parent: Node3D,radius: float,height: float,at: Vector3,paint: Material) -> void:
	var shape:=CylinderMesh.new()
	shape.top_radius=radius
	shape.bottom_radius=radius
	shape.height=height
	shape.radial_segments=12
	shape.rings=0
	_mesh(parent,shape,at,paint).rotation.x=PI*.5

static func shield(body: Node3D) -> void:
	var root:=Node3D.new()
	root.name="TideShield"
	body.add_child(root)
	root.position=Vector3(-.18,-.045,-.38)
	root.rotation=Vector3(.12,.12,-.16)
	_disc(root,.465,.067,Vector3.ZERO,walnut)
	_disc(root,.475,.038,Vector3(0,0,-.045),steel)
	_disc(root,.415,.038,Vector3(0,0,-.069),teal)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for triangle in [
		[Vector2(0,-.26),Vector2(-.26,.14),Vector2(-.055,.052)],
		[Vector2(0,-.26),Vector2(.055,.052),Vector2(.26,.14)],
		[Vector2(0,-.11),Vector2(-.07,.08),Vector2(.115,.13)],
	]:
		for v in triangle:
			st.set_normal(Vector3.FORWARD)
			st.add_vertex(Vector3(v.x,v.y,-.097))
	var mark:=MeshInstance3D.new()
	mark.mesh=st.commit()
	mark.material_override=raven
	root.add_child(mark)
	_disc(root,.086,.055,Vector3(0,.01,-.11),brass)
	for i in range(6):
		var a:=TAU*i/6.0
		_disc(root,.025,.02,Vector3(cos(a)*.441,sin(a)*.441,-.07),brass)

static func standard(grip: Node3D,id: int) -> Node3D:
	var root:=Node3D.new()
	root.name="TideStandard"
	grip.add_child(root)
	root.position=Vector3(.01,-.11,.07)
	var shaft:=CylinderMesh.new()
	shaft.radial_segments=7
	shaft.rings=0
	shaft.top_radius=.025
	shaft.bottom_radius=.039
	shaft.height=2.42
	_mesh(root,shaft,Vector3(0,.81,0),walnut)
	var point:=CylinderMesh.new()
	point.radial_segments=5
	point.rings=0
	point.top_radius=.006
	point.bottom_radius=.069
	point.height=.235
	_mesh(root,point,Vector3(0,2.095,0),brass)
	var spar:=BoxMesh.new()
	spar.size=Vector3(.80,.038,.045)
	_mesh(root,spar,Vector3(0,1.82,0),walnut)
	var m:=ShaderMaterial.new()
	m.shader=preload("res://scenes/orc_tide_flag.gdshader")
	m.set_shader_parameter("phase",float(id)*1.48)
	m.set_shader_parameter("cloth",Color("#89392c") if id%2==0 else Color("#a44e2e"))
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(5):
		for j in range(8):
			var a:=Vector2(i/5.0,j/8.0)
			var b:=Vector2((i+1)/5.0,(j+1)/8.0)
			for uv in [a,Vector2(b.x,a.y),b,a,b,Vector2(a.x,b.y)]:
				st.set_uv(uv)
				st.add_vertex(Vector3((uv.x-.5)*.69,1.81-uv.y*.97,-.017))
	st.generate_normals()
	var flag:=MeshInstance3D.new()
	flag.mesh=st.commit()
	flag.material_override=m
	root.add_child(flag)
	return root
