extends RefCounted
## Bridge the gap to a rotated plinth independently of the wall courses.
const SCALE := preload("res://scenes/forge_platform.gd").FIELD_SCALE
const SNAP_RANGE := 1.10
const CAP := preload("res://scenes/forge_platform.gd").WALL_TOP
# The lower stones of forge_platform.gd stop at .496 + .487 metres.
# A broad end shoe reaches that face without moving the two-metre grid.
const STONE := .983 * SCALE
const LIP := 1.0 - STONE
const HALF_SHOE := .085 + (.983-STONE)*.5
const WALL_DEPTH := 1.5
const WALL_FACE := .24 * WALL_DEPTH
const POST_FACE := .195
const BEVELS = preload("res://scenes/structure_bevels.gd")
const INFILL = preload("res://scenes/plinth_infill.gd")
static var _meshes := {}

# Widen the reusable kit in local Z before either a ghost or a joint is made.
# Keep the end points, yaw, stone courses and contact shadows on their old grid.
static func prepare_wall(kit: Node3D) -> void:
	for part: MeshInstance3D in kit.find_children("*","MeshInstance3D",true,false):
		var source := part.mesh
		if not source: continue
		if not _meshes.has(source):
			var wide := ArrayMesh.new()
			for i in source.get_surface_count():
				var data := source.surface_get_arrays(i)
				var points: PackedVector3Array=data[Mesh.ARRAY_VERTEX]
				var normals: PackedVector3Array=data[Mesh.ARRAY_NORMAL]
				for j in points.size():
					points[j].z*=WALL_DEPTH
					normals[j]=(normals[j]/Vector3(1.,1.,WALL_DEPTH)).normalized()
				data[Mesh.ARRAY_VERTEX]=points
				data[Mesh.ARRAY_NORMAL]=normals
				wide.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
				wide.surface_set_material(i,source.surface_get_material(i))
			_meshes[source]=wide
		part.mesh=_meshes[source]

static func reach(yaw: float, tower_yaw: float, wall: bool) -> float:
	# Project the beveled corner onto the section's axis, or stop where
	# the nearer corner of the section meets the broad face first.
	var axis := Vector2.RIGHT.rotated(yaw-tower_yaw)
	var c := maxf(absf(axis.x),absf(axis.y))
	var s := minf(absf(axis.x),absf(axis.y))
	var cut := (.078 if axis.x*axis.y>0 else .098)*SCALE
	var half_width := WALL_FACE if wall else POST_FACE
	return LIP + minf((STONE+half_width*s)/c,STONE*c+(STONE-cut)*s)

# The two-metre section contributes one metre on either side of its centre.
# Both build orders and the final contact test must use the same distance.
static func spacing(yaw: float, tower_yaw: float, wall: bool) -> float:
	return 1.0 + reach(yaw,tower_yaw,wall)

static func side(section: Dictionary,tower: Dictionary) -> int:
	var local := Vector2(tower.x-section.x,tower.z-section.z).rotated(-section.yaw)
	if absf(local.y)>.002: return -1
	if absf(absf(local.x)-spacing(section.yaw,tower.yaw,section.type=="wall"))>.002: return -1
	return 0 if local.x<0 else 1

static func fit(section: Dictionary,end: int,rise: float,tower_yaw: float) -> void:
	var sockets: Vector2 = section.get("sockets",Vector2.ZERO)
	sockets[end] = CAP
	section.sockets = sockets
	var profiles: Array = section.get("joint_profiles",[Vector2.ZERO,Vector2.ZERO]).duplicate()
	profiles[end] = Vector2(tower_yaw-section.yaw,rise)
	section.joint_profiles = profiles

static func release(section: Dictionary,end: int) -> void:
	var sockets: Vector2 = section.sockets
	sockets[end] = 0
	if sockets != Vector2.ZERO:
		section.sockets = sockets
		apply(section.node,section)
		return
	section.erase("sockets")
	section.erase("joint_profiles")
	for part: MeshInstance3D in section.node.find_children("*","MeshInstance3D",true,false):
		var courses := body(part)
		if courses!=part:
			part.mesh=courses.mesh
			part.remove_child(courses)
			courses.queue_free()
		elif part.has_meta(&"joint_source"):
			part.mesh = part.get_meta(&"joint_source")

# Keep the angle-dependent collar in the original slot. A socketed wall
# carries its current bond as a separate child, so damage and repairs never
# rebuild the clipped infill or change the opposite end.
static func body(part: MeshInstance3D) -> MeshInstance3D:
	var child := part.get_node_or_null("Courses") as MeshInstance3D
	return child if child else part

static func apply(node: Node3D,row: Dictionary) -> void:
	if not row.has("sockets"): return
	for part: MeshInstance3D in node.find_children("*","MeshInstance3D",true,false):
		if part.name==&"Courses" or not part.mesh or part.get_aabb().size.y<.01: continue
		if row.type=="wall" and body(part)==part:
			var child := MeshInstance3D.new()
			child.name="Courses"
			child.mesh=part.mesh
			part.add_child(child)
		if not part.has_meta(&"joint_source"): part.set_meta(&"joint_source",part.mesh)
		var key := str(row.type,row.sockets)
		if not _meshes.has(key):
			_meshes[key] = _join_mesh(part.get_meta(&"joint_source"),row.type=="wall",row.sockets)
		# Preserve the shared wall mesh. Only the small collar varies by angle.
		var trim := SurfaceTool.new()
		trim.begin(Mesh.PRIMITIVE_TRIANGLES)
		trim.set_smooth_group(-1)
		var wall: bool = row.type=="wall"
		var filled := false
		for i in 2:
			if not row.sockets[i]: continue
			var profile: Vector2 = row.joint_profiles[i]
			var distance := spacing(0.0,profile.x,wall)
			if INFILL.add(trim,i,profile,distance,1.0+LIP,WALL_FACE if wall else POST_FACE,CAP):
				filled = true
		if not filled:
			part.mesh = _meshes[key]
			continue
		trim.generate_normals()
		trim.set_material(part.mesh.surface_get_material(0))
		part.mesh = trim.commit(_meshes[key].duplicate())

static func _join_mesh(source: Mesh,wall: bool,sockets: Vector2) -> ArrayMesh:
	var batch := BEVELS.Batch.new()
	if not wall:
		var data := source.surface_get_arrays(0)
		batch.points=data[Mesh.ARRAY_VERTEX]
		batch.normals=data[Mesh.ARRAY_NORMAL]
		batch.colors=data[Mesh.ARRAY_COLOR]
		batch.triangles=data[Mesh.ARRAY_INDEX]
	for i in 2:
		if not sockets[i]: continue
		var post := Vector3((i*2-1)*(1.0+LIP-HALF_SHOE),0,0)
		if wall:
			# Tie the end into the tower with individual courses and a timber
			# cap. The recessed core masks light through the bevels at an angle.
			var core := Vector3(HALF_SHOE-.04,CAP*.5,WALL_FACE-.035)
			batch.box(post+Vector3.UP*(CAP*.5-.03),Basis.IDENTITY,core,Color("393f4a"))
			const LAYERS := 5
			const STEP := (CAP-.14+.04)/LAYERS
			for j in LAYERS:
				var y := -.04+STEP*(j+.5)
				_block(batch,post+Vector3.UP*y,STEP*.5,Color(BEVELS.PLATFORM.SLATE[j]))
			_block(batch,post+Vector3.UP*(CAP-.07),.07,Color("764127"))
		else:
			var width := POST_FACE+.065
			batch.box(post+Vector3.UP*(CAP*.5-.02),Basis.IDENTITY,Vector3(HALF_SHOE,CAP*.5+.02,width),Color(.20,.083,.043))
			for y in [.21,.86]:
				batch.box(post+Vector3.UP*CAP*y,Basis.IDENTITY,Vector3(.067,.03,width+.013),Color(.074,.10,.14))
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,batch.arrays())
	result.surface_set_material(0,source.surface_get_material(0))
	return result

static func _block(batch: BEVELS.Batch, center: Vector3, half_height: float, color: Color) -> void:
	# Match Batch.box's cut so every end face keeps the same contact width.
	var bevel:=minf(.065,minf(HALF_SHOE,half_height)*.35)
	batch.box(center,Basis.IDENTITY,Vector3(HALF_SHOE,half_height,WALL_FACE+bevel),color)
