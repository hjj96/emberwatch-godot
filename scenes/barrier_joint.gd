extends RefCounted
## Tower plinths stay put even when the weapon changes. Fit the end of the
## kit to the plinth and step the parapet back out of the swept volume.
const SCALE := preload("res://scenes/forge_platform.gd").FIELD_SCALE
const SNAP_RANGE := 1.10
const STEP := .80
const CAP := .86
# The lower stones of forge_platform.gd stop at .496 + .487 metres.
# A broad end shoe reaches that face without moving the two-metre grid.
const STONE := .983 * SCALE
const LIP := 1.0 - STONE
const HALF_SHOE := .085 + (.983-STONE)*.5
const WALL_FACE := .24
const POST_FACE := .195
const BEVELS = preload("res://scenes/structure_bevels.gd")
const INFILL = preload("res://scenes/plinth_infill.gd")
static var _meshes := {}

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
	# Snap down in 5 cm increments so ordinary slopes share the same mesh.
	var sockets: Vector2 = section.get("sockets",Vector2.ZERO)
	sockets[end] = clampf(floorf((rise+.95*SCALE)*20.0)/20.0,.30,CAP*SCALE)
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
		if part.has_meta(&"joint_source"): part.mesh = part.get_meta(&"joint_source")

static func crown(sockets: Vector2) -> Vector2:
	return Vector2(-1.0+(STEP if sockets.x else 0.0),1.0-(STEP if sockets.y else 0.0))

static func cap_height(sockets: Vector2) -> float:
	return minf(sockets.x,sockets.y) if sockets.x*sockets.y>0 else maxf(sockets.x,sockets.y)

static func height(row: Dictionary,local_x: float,full: float) -> float:
	var sockets: Vector2 = row.sockets
	if sockets.x*sockets.y>0: return cap_height(sockets)
	var span := crown(sockets)
	if local_x<span.x and sockets.x: return sockets.x
	if local_x>span.y and sockets.y: return sockets.y
	return full-CAP+cap_height(sockets)

static func apply(node: Node3D,row: Dictionary) -> void:
	if not row.has("sockets"): return
	for part: MeshInstance3D in node.find_children("*","MeshInstance3D",true,false):
		if not part.mesh or part.get_aabb().size.y<.01: continue # contact shadow
		if not part.has_meta(&"joint_source"): part.set_meta(&"joint_source",part.mesh)
		var key := str(row.type,row.sockets)
		if not _meshes.has(key):
			_meshes[key] = _step_mesh(part.get_meta(&"joint_source"),row.type=="wall",row.sockets)
		# Preserve the shared stepped mesh. Only the small collar varies by angle.
		var trim := SurfaceTool.new()
		trim.begin(Mesh.PRIMITIVE_TRIANGLES)
		trim.set_smooth_group(-1)
		var wall: bool = row.type=="wall"
		var filled := false
		for i in 2:
			if not row.sockets[i]: continue
			var profile: Vector2 = row.joint_profiles[i]
			var distance := spacing(0.0,profile.x,wall)
			if INFILL.add(trim,i,profile,distance,1.0+LIP,WALL_FACE if wall else POST_FACE,cap_height(row.sockets)):
				filled = true
		if not filled:
			part.mesh = _meshes[key]
			continue
		trim.generate_normals()
		trim.set_material(part.mesh.surface_get_material(0))
		part.mesh = trim.commit(_meshes[key].duplicate())

static func _step_mesh(source: Mesh,wall: bool,sockets: Vector2) -> ArrayMesh:
	var data := source.surface_get_arrays(0)
	var v: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var span := crown(sockets)
	# The third and fourth courses overlap slightly. Keep each stone intact,
	# including its bevels, by following shared positions down to its base.
	var upper := {}
	if wall:
		for p in v:
			if p.y>.90: upper[p]=true
		var previous := 0
		while previous!=upper.size():
			previous=upper.size()
			for i in range(0,ix.size(),3):
				var a := v[ix[i]]
				var b := v[ix[i+1]]
				var c := v[ix[i+2]]
				if upper.has(a) or upper.has(b) or upper.has(c):
					upper[a]=true
					upper[b]=true
					upper[c]=true
	var cap := cap_height(sockets)
	var low := sockets.x*sockets.y>0
	for i in v.size():
		var p := v[i]
		if wall and upper.has(p) and not low:
			p.x = lerpf(span.x,span.y,clampf(p.x*.5+.5,0.0,1.0))
			p.y -= CAP-cap
		else:
			if wall: p.x = clampf(p.x,-1.0,1.0)
			elif sockets[0 if p.x<0 else 1]: p.x=clampf(p.x,-.85,.85)
			p.y *= cap/(1.845 if wall and low else .88 if wall else .966)
		v[i] = p
	data[Mesh.ARRAY_VERTEX]=v
	# Keep the shoe in the existing surface. The box bevel takes 35% of
	# its shortest half-axis, leaving exactly the contact width above.
	var batch := BEVELS.Batch.new()
	batch.points=v
	batch.normals=data[Mesh.ARRAY_NORMAL]
	batch.colors=data[Mesh.ARRAY_COLOR]
	batch.triangles=ix
	var bevel := minf(.065,minf(HALF_SHOE,cap*.5+.02)*.35)
	var width := (WALL_FACE if wall else POST_FACE)+bevel
	for i in 2:
		if not sockets[i]: continue
		var post := Vector3((i*2-1)*(1.0+LIP-HALF_SHOE),0,0)
		var color := Color(BEVELS.PLATFORM.SLATE[0]).darkened(.17) if wall else Color(.20,.083,.043)
		batch.box(post+Vector3.UP*(cap*.5-.02),Basis.IDENTITY,Vector3(HALF_SHOE,cap*.5+.02,width),color)
		if not wall:
			for y in [.21,.86]:
				batch.box(post+Vector3.UP*cap*y,Basis.IDENTITY,Vector3(.067,.03,width+.013),Color(.074,.10,.14))
	data=batch.arrays()
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	result.surface_set_material(0,source.surface_get_material(0))
	return result
