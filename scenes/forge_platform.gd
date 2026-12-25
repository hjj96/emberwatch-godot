extends RefCounted
## A single timber skid shared by every rig and placement preview. The
## world-space footprint must fit a 2 m grid cell even on a rotated deck.
const HEIGHT := .34
const BOARDS := ["b46736","96502c","ad6031","884629","a35a30","be733e"]
const IRON := Color("425569")
const BRASS := Color("f6b351")
static var _timber: ArrayMesh

static func attach(model: Node3D) -> MeshInstance3D:
	var base := model.get_node_or_null("TimberPlatform") as MeshInstance3D
	if base: return base
	# Starter kits can include a flat, translucent contact shadow. It
	# belongs on the ground, below the legs, even in the preview.
	for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if not part.mesh or part.get_aabb().size.y > .001: continue
		var paint := part.get_active_material(0) as BaseMaterial3D
		if paint and paint.transparency: part.position.y -= HEIGHT / model.scale.y
	if not _timber: _timber = _build()
	base = MeshInstance3D.new()
	base.name = "TimberPlatform"
	base.mesh = _timber
	# Models use .88 in the field and 1.18 in the book. Never scale the
	# platform height twice or increment the elevation on a fusion.
	base.scale = Vector3.ONE / model.scale
	base.position.y = -HEIGHT * base.scale.y
	model.add_child(base)
	return base

static func _face(tool: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,ink: Color) -> void:
	tool.set_color(ink)
	tool.set_normal((c-a).cross(b-a).normalized())
	for point in [a,b,c,a,c,d]: tool.add_vertex(point)

# Chamfer the exposed top edges so a narrow highlight survives at play scale.
static func _beam(tool: SurfaceTool,p: Vector3,size: Vector3,ink: Color,bevel := .014) -> void:
	var half := size*.5
	var side := []
	var crown := []
	for corner in [Vector3(-1,0,-1),Vector3(1,0,-1),Vector3(1,0,1),Vector3(-1,0,1)]:
		side.append(p+corner*half+Vector3.UP*(half.y-bevel))
		crown.append(p+corner*(half-Vector3.ONE*bevel)+Vector3.UP*half.y)
	var down := Vector3.DOWN*(size.y-bevel)
	for i in 4:
		var j := (i+1)%4
		_face(tool,side[i]+down,side[j]+down,side[j],side[i],ink.darkened(.11))
		if bevel>0: _face(tool,side[i],side[j],crown[j],crown[i],ink.lightened(.18))
	_face(tool,crown[0],crown[1],crown[2],crown[3],ink)
	_face(tool,side[3]+down,side[2]+down,side[1]+down,side[0]+down,ink.darkened(.36))

static func _build() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Two sleepers and a recessed lower frame keep the planking seated on
	# uneven ground. The ends of the six sawn planks are deliberately uneven.
	for signum in [-1,1]:
		_beam(tool,Vector3(.68*signum,.069,0),Vector3(.34,.24,1.94),Color("764127"))
		_beam(tool,Vector3(0,.085,.70*signum),Vector3(1.82,.20,.25),Color("643622"))
	for i in 6:
		var center := Vector3(0,HEIGHT-.078,(i-2.5)*.32)
		var ink := Color(BOARDS[i]).darkened(.14)
		_beam(tool,center,Vector3(1.91+.022*(i%3),.156,.309),ink,.021)
		for j in 2:
			var start := Vector3(-.72+.12*((i+2*j)%5),HEIGHT+.002,center.z-.078+j*.133)
			var line := Vector3(.66+.12*((3*i+j)%5),0,.012*sin(i*3+j))
			var width := Vector3.BACK*.015
			_face(tool,start,start+line,start+line+width*.21,start+width,ink.darkened(.23))
	for x in [-1,1]:
		for z in [-1,1]:
			var corner := Vector3(.68*x,0,.961*z)
			_beam(tool,corner+Vector3.UP*.206,Vector3(.186,.277,.054),IRON,.009)
			_beam(tool,Vector3(.68*x,HEIGHT+.016,.812*z),Vector3(.19,.035,.35),IRON,.009)
			_beam(tool,Vector3(.68*x,HEIGHT+.046,.77*z),Vector3(.085,.04,.085),BRASS,.012)
			_beam(tool,Vector3(.68*x,.222,.989*z),Vector3(.076,.076,.02),BRASS,.006)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = .83
	tool.set_material(paint)
	tool.index()
	return tool.commit()
