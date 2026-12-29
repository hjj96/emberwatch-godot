@tool
extends RefCounted
## Assemble the costume and the original rigid-weighted islands into the same
## skinned surface. Work in bind space. Neither a hand grip nor an animation
## track needs to know which parts have been tailored.
const Sockets = preload("res://scenes/bestiary/melee_socket.gd")
const Eyes = preload("res://scenes/bestiary/eye_rig.gd")
const Contact = preload("res://scenes/bestiary/style/contact.gd")

class Piece:
	var joint: StringName
	var box: AABB
	var indices := PackedInt32Array()
	var cut := false
	var brow := 0.
	var track := 0

	func center() -> Vector3:
		return box.get_center()

var pieces: Array[Piece] = []
var extras: Array[Piece] = []
var binds := {}
var points := PackedVector3Array()
var normals := PackedVector3Array()
var colours := PackedColorArray()
var marks := PackedVector2Array()
var uv := PackedVector2Array()
var grain := PackedByteArray()
var joints := PackedInt32Array()
var weights := PackedFloat32Array()
var source: ImporterMesh
var fine := PackedInt32Array()
var coarse := PackedInt32Array()
var original_count: int
var contact: Vector3

func _init(obj: MeshInstance3D, id: String) -> void:
	source = ImporterMesh.from_mesh(obj.mesh)
	var arrays := source.get_surface_arrays(0)
	points = arrays[Mesh.ARRAY_VERTEX]
	original_count = points.size()
	normals = arrays[Mesh.ARRAY_NORMAL]
	colours = arrays[Mesh.ARRAY_COLOR]
	uv = arrays[Mesh.ARRAY_TEX_UV]
	joints = arrays[Mesh.ARRAY_BONES]
	weights = arrays[Mesh.ARRAY_WEIGHTS]
	marks.resize(points.size())
	for i in obj.skin.get_bind_count():
		binds[obj.skin.get_bind_name(i)] = i
	var tip: Array = Sockets.TIPS[id]
	if not binds.has(tip[0]): return
	contact = obj.skin.get_bind_pose(binds[tip[0]]).affine_inverse()*tip[1]
	var roots := Eyes._islands(points,arrays[Mesh.ARRAY_INDEX])
	var islands := {}
	for i in points.size():
		# Two neighbouring joints can share a seam, e.g. a spider's knee.
		var root := Vector2i(roots[i],joints[4*i])
		if not islands.has(root):
			var part := Piece.new()
			part.joint = obj.skin.get_bind_name(joints[i*4])
			part.box = AABB(points[i],Vector3.ZERO)
			islands[root] = part
			pieces.append(part)
		var island: Piece = islands[root]
		island.box = island.box.expand(points[i])
		island.indices.append(i)

func tint(part: Piece, colour: Color, metal := 0.) -> void:
	for i in part.indices:
		marks[i] = Vector2(1.,metal)
		colours[i] = colour

func fit(part: Piece, scale: Vector3, offset := Vector3.ZERO) -> void:
	var center := part.center()
	for i in part.indices:
		points[i] = center+(points[i]-center)*scale+offset
		normals[i] = (normals[i]/scale).normalized()
	part.box.size *= scale
	part.box.position = center+offset-part.box.size*.5

# Shorten against an anchor (e.g. the sole), never against world zero.
func trim(part: Piece, scale: Vector3, anchor: Vector3) -> void:
	fit(part,scale,(part.center()-anchor)*(scale-Vector3.ONE))

# A clenched hand and its mirrored partner scale around the striking
# surface itself. Keep trail origins on the same vertex after tailoring.
func grip(part: Piece, scale: Vector3) -> void:
	var anchor := contact
	anchor.x = signf(part.center().x)*absf(contact.x)
	trim(part,scale,anchor)

func _vertex(bone: int, p: Vector3, n: Vector3, colour: Color, mark: Vector2) -> void:
	points.append(p)
	normals.append(n)
	colours.append(colour)
	marks.append(mark)
	uv.append(Vector2.ZERO)
	joints.append(bone)
	weights.append(1.)
	for k in 3:
		joints.append(0)
		weights.append(0.)

func _strip(indices: PackedInt32Array, start: int, sides: int, step: int, top: int, low: bool, high: bool) -> void:
	for j in range(0,sides,step):
		var a := start+j
		var b := start+(j+step)%sides
		if not low:
			indices.append(a)
			indices.append(b)
			indices.append(a+top)
		if not high:
			indices.append(b)
			indices.append(b+top)
			indices.append(a+top)

# The six-meridian distance silhouette shares the close mesh's vertices.
func eye(bone: int, center: Vector3, radius: Vector3, iris: Color, inward: float, lid: Vector2, track: int) -> void:
	const SIDES := 12
	const RINGS := 8
	var start := points.size()
	for k in RINGS+1:
		var lat := PI*(float(k)/RINGS-.5)
		for j in SIDES:
			var a := TAU*j/SIDES
			var sphere := Vector3(cos(lat)*sin(a),sin(lat),-cos(lat)*cos(a))
			iris.a = .5-.5*sphere.z
			var xy := Vector2(4.+sphere.x+inward,sphere.y-.111)
			_vertex(bone,center+sphere*radius,(sphere/radius).normalized(),iris,xy)
			uv[points.size()-1] = lid
		if k>0:
			_strip(fine,start+(k-1)*SIDES,SIDES,1,SIDES,k==1,k==RINGS)
		if k>0 and k%2==0:
			_strip(coarse,start+(k-2)*SIDES,SIDES,2,2*SIDES,k==2,k==RINGS)
	if track>0:
		grain.resize(4*points.size())
		for i in range(start,points.size()): grain[4*i+3]=Eyes.TRACK_BASE+track

# A rolled hem or collar. The two bevels catch the sky and ground colours.
func band(joint: StringName, p: Vector3, radius: Vector3, colour: Color, metal := 0.) -> void:
	const SIDES := 16
	var start := points.size()
	for k in 4:
		var y: float = [-1.,-.53,.58,1.][k]
		var w := .92 if k==0 or k==3 else 1.
		for j in SIDES:
			var a := TAU*j/SIDES
			var axis := Vector3(sin(a),0.,-cos(a))
			var n := (axis+Vector3.UP*(y if w<1. else 0.)).normalized()
			_vertex(binds[joint],p+(axis*w+Vector3.UP*y)*radius,n,colour,Vector2(1.,metal))
		if k>0:
			_strip(fine,start+(k-1)*SIDES,SIDES,1,SIDES,false,false)
			_strip(coarse,start+(k-1)*SIDES,SIDES,2,SIDES,false,false)
	_record(start,&"Band")

# Convex folded panels in bind space. Orient each facet independently so the
# same motif works on the front and back and on both sides of the rig.
func panel(joint: StringName, border: PackedVector3Array, peak: Vector3, colour: Color,
		normal := Vector3.FORWARD, metal := 0.) -> void:
	var start := points.size()
	for j in border.size():
		var a := border[j]
		var b := border[(j+1)%border.size()]
		var n := (b-peak).cross(a-peak).normalized()
		var reverse := n.dot(normal)<0.
		if reverse: n = -n
		if n.is_zero_approx(): continue
		var first := points.size()
		for p: Vector3 in [peak,b if reverse else a,a if reverse else b]:
			_vertex(binds[joint],p,n,colour,Vector2(1.,metal))
		for k in 3:
			fine.append(first+k)
			coarse.append(first+k)
	_record(start,&"Panel")

func badge(joint: StringName, p: Vector3, w: float, h: float, colour: Color, metal := .6) -> void:
	var side := Vector3.RIGHT*w
	var tip := Vector3.UP*h
	panel(joint,[p+tip,p+side,p-tip,p-side],p+Vector3.FORWARD*w*.44,colour,Vector3.FORWARD,metal)

# A diagonal strip wrapped around the existing, rounded torso.
func sash(joint: StringName, p: Vector3, size: Vector3, dye: Color, side := 1.) -> void:
	const STEPS := 16
	var start := points.size()
	for j in STEPS+1:
		for k in 2:
			var u := .143 if k==0 else -.143
			var r := sqrt(1.-u*u)
			var bottom := asin(((.713-p.y)/size.y-.74*u)/(.673*r))
			var t := lerpf(bottom,PI-bottom,j/float(STEPS))
			var n := Vector3((.74*sin(t)*r-.673*u)*side,.673*sin(t)*r+.74*u,-cos(t)*r)
			_vertex(binds[joint],p+n*size,(n/size).normalized(),dye,Vector2(1.,0.))
	for step: int in [1,2]:
		var dest := fine if step==1 else coarse
		for j in range(0,STEPS,step):
			var a := start+2*j
			var b := start+2*(j+step)
			if side<0.:
				var prior := a
				a = b
				b = prior
			dest.append_array(PackedInt32Array([a,a+1,b,b,a+1,b+1]))
	_record(start,&"Sash")

func _record(first: int, kind: StringName) -> void:
	if points.size()==first: return
	var piece := Piece.new()
	piece.joint = kind
	piece.box = AABB(points[first],Vector3.ZERO)
	for i in range(first,points.size()):
		piece.box = piece.box.expand(points[i])
		piece.indices.append(i)
	extras.append(piece)

func _indices(old: PackedInt32Array, removed: PackedByteArray, detail: PackedInt32Array) -> PackedInt32Array:
	var result := PackedInt32Array()
	for i in range(0,old.size(),3):
		if removed[old[i]] or removed[old[i+1]] or removed[old[i+2]]: continue
		result.append(old[i])
		result.append(old[i+1])
		result.append(old[i+2])
	result.append_array(detail)
	return result

func finish(reach: float) -> ArrayMesh:
	# Strip the old sockets from every LOD, including the simplified triangles
	# that bridge two islands. Unused source vertices are packed out below.
	var removed := PackedByteArray()
	removed.resize(original_count)
	for part in pieces:
		if part.cut:
			for i in part.indices: removed[i] = 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var index := _indices(source.get_surface_arrays(0)[Mesh.ARRAY_INDEX],removed,fine)
	var lods := {}
	for lod in source.get_surface_lod_count(0):
		var old := source.get_surface_lod_indices(0,lod)
		lods[source.get_surface_lod_size(0,lod)] = _indices(old,removed,coarse)
	var remap := PackedInt32Array()
	remap.resize(points.size())
	var count := 0
	for i in points.size():
		if i<original_count and removed[i]: continue
		remap[i] = count
		if i!=count:
			points[count] = points[i]
			normals[count] = normals[i]
			colours[count] = colours[i]
			marks[count] = marks[i]
			uv[count] = uv[i]
			for k in 4:
				joints[count*4+k] = joints[i*4+k]
				weights[count*4+k] = weights[i*4+k]
				grain[count*4+k] = grain[i*4+k]
		count += 1
	for i in index.size(): index[i] = remap[index[i]]
	for key in lods:
		var stream: PackedInt32Array = lods[key]
		for i in stream.size(): stream[i] = remap[stream[i]]
	arrays[Mesh.ARRAY_VERTEX] = points.slice(0,count)
	arrays[Mesh.ARRAY_NORMAL] = normals.slice(0,count)
	arrays[Mesh.ARRAY_COLOR] = colours.slice(0,count)
	arrays[Mesh.ARRAY_TEX_UV] = uv.slice(0,count)
	arrays[Mesh.ARRAY_TEX_UV2] = marks.slice(0,count)
	arrays[Mesh.ARRAY_CUSTOM0] = grain.slice(0,count*4)
	arrays[Mesh.ARRAY_BONES] = joints.slice(0,count*4)
	arrays[Mesh.ARRAY_WEIGHTS] = weights.slice(0,count*4)
	arrays[Mesh.ARRAY_INDEX] = index
	if reach>0.: Contact.bake(arrays,reach)
	var mesh := ArrayMesh.new()
	var layout := Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],lods,layout)
	mesh.surface_set_name(0,source.get_surface_name(0))
	return mesh
