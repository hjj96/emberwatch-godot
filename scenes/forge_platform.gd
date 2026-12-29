extends RefCounted
## A stone plinth with a timber deck shared by all rigs and previews. The
## world-space footprint must fit a 2 m grid cell even on a rotated deck.
const FIELD_SCALE := .70
# Actual top of Kit_wall after bevels, measured from its ground pivot.
# Keep the weapon and footprint at field scale, including in placement ghosts.
const WALL_TOP := 1.842
const STONE_HEIGHT := WALL_TOP / FIELD_SCALE
const MESH_HEIGHT := STONE_HEIGHT + .34
const HEIGHT := MESH_HEIGHT * FIELD_SCALE
const BLOCK_HEIGHT := HEIGHT + 1.45 * FIELD_SCALE
const MOUNT_RADIUS := .58 * FIELD_SCALE
const SLATE := ["637284","78818c","596579","717f91","667282","818688"]
const BOARDS := ["b46736","96502c","ad6031","884629","a35a30","be733e"]
const IRON := Color("425569")
const BRASS := Color("f6b351")
static var _platform: ArrayMesh
static var _deck: ArrayMesh
static var sill_outline := PackedVector2Array()

static func platform_mesh() -> ArrayMesh:
	if not _platform: _platform = _build()
	return _platform

# Used separately while the weapon and deck fall off a shattered foundation.
static func deck_mesh() -> ArrayMesh:
	if not _deck: _deck = _build(false)
	return _deck

static func attach(model: Node3D, scale_factor := FIELD_SCALE) -> MeshInstance3D:
	var base := model.get_node_or_null("TimberPlatform") as MeshInstance3D
	if base: return base
	# Starter kits can include a flat, translucent contact shadow. It
	# belongs on the ground, below the legs, even in the preview.
	for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if not part.mesh or part.get_aabb().size.y > .001: continue
		var paint := part.get_active_material(0) as BaseMaterial3D
		if paint and paint.transparency: part.position.y -= MESH_HEIGHT / model.scale.y
	base = MeshInstance3D.new()
	base.name = "TimberPlatform"
	base.mesh = platform_mesh()
	# Cancel the asset-specific import scale for the plinth. Apply the field
	# scale to the whole assembly exactly once, including muzzle markers.
	base.scale = Vector3.ONE / model.scale
	base.position.y = -MESH_HEIGHT * base.scale.y
	model.add_child(base)
	model.scale *= scale_factor
	return base

static func _face(tool: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,ink: Color) -> void:
	tool.set_color(ink)
	tool.set_normal((c-a).cross(b-a).normalized())
	for point in [a,b,c,a,c,d]: tool.add_vertex(point)

# Timber and ashlar share an eight-corner profile. Rounded edge normals
# bridge each chamfer while the large painted fronts keep their flat finish.
static func _course(tool: SurfaceTool,p: Vector3,half: Vector3,ink: Color,bevel: float,stone: bool) -> void:
	var rim: Array[Vector3] = []
	var top: Array[Vector3] = []
	for corner: Vector3 in [Vector3(-1,0,-1),Vector3(1,0,-1),Vector3(1,0,1),Vector3(-1,0,1)]:
		var chip := (.078 if corner.x*corner.z>0 else .098) if stone else minf(minf(half.x,half.z)*.4,bevel*2.35)
		var first := Vector3(0,0,chip) if corner.x*corner.z>0 else Vector3(chip,0,0)
		for cut: Vector3 in [first,Vector3(chip,0,chip)-first]:
			var edge := p+corner*(half-cut)
			rim.append(edge+Vector3.UP*(half.y-bevel))
			top.append(edge-corner*bevel*.8+Vector3.UP*half.y)
	# Between the stone courses and the deck, the sill is recessed.
	# Follow the real beam ends, including the notches and iron straps.
	if not stone and absf(p.y-(STONE_HEIGHT+.12))<half.y:
		var footprint := PackedVector2Array()
		for edge in rim: footprint.append(Vector2(edge.x,edge.z))
		sill_outline = footprint if sill_outline.is_empty() else Geometry2D.merge_polygons(sill_outline,footprint)[0]
	var shade := ink.darkened(.42 if p.y<.3 else .22) if stone else ink.darkened(.19)
	var down := Vector3.DOWN*(2*half.y-bevel)
	var sides: Array[Vector3] = []
	for i in 8:
		sides.append(Vector3.UP.cross(rim[(i+1)%8]-rim[i]).normalized())
	for i in 8:
		var j := (i+1)%8
		# The short diagonals interpolate most of the turn, so broad stone
		# and wood faces stay planar instead of looking inflated.
		var weight := .77 if i%2==0 else .08
		var a := sides[i].lerp(sides[(i+7)%8],weight).normalized()
		var b := sides[i].lerp(sides[j],weight).normalized()
		for index in [0,1,2,0,2,3]:
			var k: int = i if index==0 or index==3 else j
			var normal := a if k == i else b
			tool.set_normal(normal)
			tool.set_color(shade if index<2 else ink)
			tool.add_vertex(rim[k]+down if index<2 else rim[k])
		# The top edge carries a narrower, brighter band towards the crown.
		for index in [0,1,2,0,2,3]:
			var k: int = i if index==0 or index==3 else j
			var normal := a if k == i else b
			tool.set_normal(normal.lerp(Vector3.UP,.76 if index>=2 else .21).normalized())
			tool.set_color(ink.lightened(.16))
			tool.add_vertex(top[k] if index>=2 else rim[k])
	for i in [1,3,5]:
		_face(tool,top[0],top[i],top[i+1],top[i+2],ink.lightened(.08) if stone else ink)
		_face(tool,rim[0]+down,rim[i+2]+down,rim[i+1]+down,rim[i]+down,ink.darkened(.3))

static func _beam(tool: SurfaceTool,p: Vector3,size: Vector3,ink: Color,bevel := .014) -> void:
	_course(tool,p,size*.5,ink,bevel,false)

static func _stone(tool: SurfaceTool,p: Vector3,half: Vector3,ink: Color) -> void:
	_course(tool,p,half,ink,.05,true)

# The preview and the fracture library use exactly the same bond.
const COURSES := 5
const STEP := (STONE_HEIGHT-.334)/COURSES

static func blocks() -> Array:
	var blocks := []
	for x in [-1,1]:
		for z in [-1,1]:
			var tint := int(x>0) + 2*int(z>0)
			blocks.append([Vector3(.496*x,.134,.496*z),Vector3(.487,.20,.487),Color(SLATE[tint]).darkened(.13)])
	# Alternate the bond between courses rather than stretching the old blocks.
	for course in COURSES:
		var y := .334+STEP*(course+.5)+.007
		for x in [-1,1]:
			for z in [-1,1]:
				var tint := (int(x>0)+2*int(z>0)+course)%SLATE.size()
				var half := Vector3(.304 if course%2==0 else .453,STEP*.5-.007,.304 if course%2==0 else .453)
				var offset := .919-half.x
				blocks.append([Vector3(offset*x,y,offset*z),half,Color(SLATE[tint])])
		if course%2==1: continue
		for front: Vector3 in [Vector3.FORWARD,Vector3.RIGHT,Vector3.BACK,Vector3.LEFT]:
			blocks.append([Vector3.UP*y+front*.618,Vector3(.298,STEP*.5-.007,.298),Color("48586e")])
	return blocks

static func _foundation(tool: SurfaceTool) -> void:
	_beam(tool,Vector3.UP*(STONE_HEIGHT*.5-.04),Vector3(1.71,STONE_HEIGHT,1.71),Color("393f4a"))
	for block: Array in blocks():
		_stone(tool,block[0],block[1],block[2])
	seals(tool)

static func seals(tool: SurfaceTool) -> void:
	for front: Vector3 in [Vector3.FORWARD,Vector3.RIGHT,Vector3.BACK,Vector3.LEFT]:
		var side := Vector3.UP.cross(front)
		var center := Vector3.UP*(STONE_HEIGHT-STEP*.5)+front*.618
		# A little brass lozenge set into the centre block on each face.
		var seal := center+front*.30
		for i in 3:
			var r := [.124,.086,.041][i] as float
			_face(tool,seal+Vector3.UP*r,seal+side*r,seal-Vector3.UP*r,seal-side*r,[IRON,BRASS,IRON][i])
			seal += front*.003

static func _build(with_stone := true) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	if with_stone: _foundation(tool)
	var sill := Vector3.UP*STONE_HEIGHT
	for signum in [-1,1]:
		_beam(tool,sill+Vector3(.68*signum,.091,0),Vector3(.34,.196,1.94),Color("764127"))
		_beam(tool,sill+Vector3(0,.085,.70*signum),Vector3(1.82,.20,.25),Color("643622"))
	for i in 6:
		var center := Vector3(0,MESH_HEIGHT-.078,(i-2.5)*.32)
		var ink := Color(BOARDS[i]).darkened(.14)
		_beam(tool,center,Vector3(1.91+.022*(i%3),.156,.309),ink,.021)
		for j in 2:
			var start := Vector3(-.72+.12*((i+2*j)%5),MESH_HEIGHT+.002,center.z-.078+j*.133)
			var line := Vector3(.66+.12*((3*i+j)%5),0,.012*sin(i*3+j))
			var width := Vector3.BACK*.015
			_face(tool,start,start+line,start+line+width*.21,start+width,ink.darkened(.23))
	for x in [-1,1]:
		for z in [-1,1]:
			var corner := Vector3(.68*x,STONE_HEIGHT,.961*z)
			_beam(tool,corner+Vector3.UP*.206,Vector3(.186,.277,.054),IRON,.009)
			_beam(tool,Vector3(.68*x,MESH_HEIGHT+.016,.812*z),Vector3(.19,.035,.35),IRON,.009)
			_beam(tool,Vector3(.68*x,MESH_HEIGHT+.046,.77*z),Vector3(.085,.04,.085),BRASS,.012)
			_beam(tool,Vector3(.68*x,STONE_HEIGHT+.222,.989*z),Vector3(.076,.076,.02),BRASS,.006)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = .83
	tool.set_material(paint)
	tool.index()
	return tool.commit()
