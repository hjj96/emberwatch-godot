extends RefCounted
## Shared, single-segment bevels on structural timber, metal and dressed stone.
## Only call on building prototypes or on a finished rig, after ForgeParts
## has used the original exporter triangle offsets to separate moving parts.
const PLATFORM = preload("res://scenes/forge_platform.gd")
# Packed RGB8 swatches imported from Kit_wall and Storey_wall. The cap has
# a fifth pigment. Leave timber, ironwork, moss and contact shadows intact.
const WALL_SLATE := {
	0x151b18: 2, 0x202723: 0, 0x2f3529: 4, 0x494e3d: 3, 0x3a4a40: 1
}
static var _cache := {}
static var _blocks := {}

# Eight corners in XYZ bit order, three vertices per corner (X, Y, Z faces).
# Each line gives two broad faces and four edge strips. Last line closes the
# corners. The interpolated face normals round the profile without more rings.
const TRIS := [
	0,6,18,0,18,12,3,21,9,3,15,21,1,4,5,1,5,2,7,11,10,7,8,11,13,17,16,13,14,17,19,22,23,19,23,20,
	1,13,16,1,16,4,7,22,19,7,10,22,2,8,6,2,6,0,14,18,20,14,12,18,5,9,11,5,3,9,17,23,21,17,21,15,
	2,5,11,2,11,8,14,23,17,14,20,23,0,12,13,0,13,1,3,16,15,3,4,16,6,19,18,6,7,19,9,21,22,9,22,10,
	0,1,2,3,5,4,6,8,7,9,10,11,12,14,13,15,16,17,18,19,20,21,23,22
]
const SIGNS := [
	Vector3(-1,-1,-1), Vector3(1,-1,-1), Vector3(-1,1,-1), Vector3(1,1,-1),
	Vector3(-1,-1,1), Vector3(1,-1,1), Vector3(-1,1,1), Vector3(1,1,1)
]

class Batch:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var triangles := PackedInt32Array()
	var blocks := 0

	func box(pivot: Vector3, axes: Basis, half: Vector3, paint: Color) -> void:
		var first := points.size()
		# Width follows the shortest side, even on a long diagonal brace.
		var cut := minf(half[half.min_axis_index()] * .35, .065)
		var core := half - Vector3.ONE * cut
		for sign_vector: Vector3 in SIGNS:
			var corner := pivot + axes * (core * sign_vector)
			for axis in 3:
				var normal: Vector3 = axes[axis] * sign_vector[axis]
				points.append(corner + normal * cut)
				normals.append(normal)
				colors.append(paint)
		for index: int in TRIS:
			triangles.append(first + index)
		blocks += 1

	func arrays() -> Array:
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = points
		data[Mesh.ARRAY_NORMAL] = normals
		data[Mesh.ARRAY_COLOR] = colors
		data[Mesh.ARRAY_INDEX] = triangles
		return data

static func block(dimensions: Vector3) -> Mesh:
	if not _blocks.has(dimensions):
		var batch := Batch.new()
		batch.box(Vector3.ZERO, Basis.IDENTITY, dimensions * .5, Color.WHITE)
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, batch.arrays())
		_blocks[dimensions] = mesh
	return _blocks[dimensions]

# RenderingServer uses custom_aabb for culling but get_aabb() still reports
# the new vertex extrema. A chamfer on a tilted beam can shorten that span.
static func bounds(part: MeshInstance3D) -> AABB:
	var mesh := part.mesh as ArrayMesh
	if mesh and mesh.custom_aabb.has_volume(): return mesh.custom_aabb
	return part.get_aabb()

# The GLB kits use six rectangular grids in +X,-X,+Y,-Y,+Z,-Z order.
# Their central quads recover the original oriented box, including tilted beams.
# The same test accepts a plain 12-triangle block or a 108-triangle rounded one.
static func _box(out: Batch, v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, ix: PackedInt32Array, start: int, step: int) -> bool:
	if start + 6 * step > ix.size(): return false
	var middle := start + (step - 6) / 2
	var a := ix[middle]
	if n[a].dot(n[ix[middle + step]]) > -.997: return false
	var centers := PackedVector3Array()
	for face in 6:
		var k := middle + face * step
		var point := Vector3.ZERO
		for j in 6:
			var p := ix[k+j]
			if c[p] != c[a]: return false
			point += v[p]
		centers.append(point / 6.0)
	var total := centers[0] + centers[1]
	if total.distance_squared_to(centers[2] + centers[3]) > .000001 or total.distance_squared_to(centers[4] + centers[5]) > .000001:
		return false
	var axes := Basis(centers[0]-centers[1], centers[2]-centers[3], centers[4]-centers[5])
	var half := Vector3(axes.x.length(), axes.y.length(), axes.z.length()) * .5
	if half[half.min_axis_index()] < .014: return false
	axes = Basis(axes.x.normalized(), axes.y.normalized(), axes.z.normalized())
	if axes.determinant() < .9999: return false
	# Avoid replacing a drum, gem, or the end of one part plus the next.
	for i in 3:
		if axes[i].dot(n[ix[middle + step * 2 * i]]) < .996: return false
	out.box(total * .5, axes, half, c[a])
	return true

# Rough masonry already has an irregular ring around each block. Let adjacent
# facets share part of their lighting while keeping the hand-cut stone planes.
static func _stone(points: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray) -> void:
	var sums := {}
	for i in points.size():
		var p := points[i]
		sums[p] = sums.get(p, Vector3.ZERO) + normals[i]
	for i in points.size():
		var around: Vector3 = sums[points[i]]
		if around.dot(normals[i]) > 0.0:
			normals[i] = normals[i].lerp(around.normalized(), .53).normalized()

		# Use the platform's slate and the same raised rim / shaded foot.
		# Bake this into the shared mesh once, without an extra material pass.
		var swatch := colors[i].to_rgba32() >> 8
		if not WALL_SLATE.has(swatch): continue
		var ink := Color(PLATFORM.SLATE[WALL_SLATE[swatch]])
		var bottom := points[i].y < PLATFORM.STONE_HEIGHT * .5
		# Rounded faces catch more sky light than the flat plinth.
		ink = ink.darkened(.17 if bottom else .075)
		var up := normals[i].y
		if up < 0:
			ink = ink.darkened((.42 if bottom else .22) * smoothstep(0,.60,-up))
		else:
			ink = ink.lightened(smoothstep(.04,.55,up) * (.16 - .08 * smoothstep(.7,1,up)))
		colors[i] = ink

static func _surface(data: Array, masonry: bool, limits: AABB) -> Array:
	var v: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var c: PackedColorArray = data[Mesh.ARRAY_COLOR]
	var ix := PackedInt32Array()
	if data[Mesh.ARRAY_INDEX] != null:
		ix = data[Mesh.ARRAY_INDEX]
	else:
		ix.resize(v.size())
		for i in v.size(): ix[i] = i
	var out := Batch.new()
	var kept := {}
	var i := 0
	while i < ix.size():
		if _box(out, v, n, c, ix, i, 54):
			i += 324
		elif _box(out, v, n, c, ix, i, 6):
			i += 36
		else:
			for j in 3:
				var p := ix[i+j]
				if not kept.has(p):
					kept[p] = out.points.size()
					out.points.append(v[p])
					out.normals.append(n[p])
					out.colors.append(c[p])
				out.triangles.append(kept[p])
			i += 3
	if out.blocks == 0 and not masonry: return data
	# Imported positions can be quantized. Never let a reconstructed edge
	# protrude past the former extremes, including on oblique braces.
	for j in out.points.size():
		out.points[j] = out.points[j].clamp(limits.position, limits.end)
	if masonry: _stone(out.points, out.normals, out.colors)
	return out.arrays()

static func _finish(source: Mesh, masonry: bool) -> Mesh:
	if _cache.has(source): return _cache[source]
	var mesh := ArrayMesh.new()
	var changed := false
	for i in source.get_surface_count():
		var data := source.surface_get_arrays(i)
		var material := source.surface_get_material(i) as BaseMaterial3D
		# Leave shadows, unlit ornament, UV meshes and projectile FX alone.
		if material and not material.transparency and material.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED and data[Mesh.ARRAY_COLOR] != null and data[Mesh.ARRAY_TEX_UV] == null and data[Mesh.ARRAY_NORMAL] != null:
			var result := _surface(data, masonry, source.get_aabb())
			if not is_same(data, result):
				changed = true
				data = result
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		mesh.surface_set_material(i, source.surface_get_material(i))
	if changed:
		# Preserve the original footprint used for focus and placement.
		mesh.custom_aabb = source.get_aabb()
	_cache[source] = mesh if changed else source
	return _cache[source]

static func apply(root: Node3D, masonry := false) -> void:
	if root.has_meta(&"structure_bevels"): return
	root.set_meta(&"structure_bevels", true)
	var parts := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D: parts.append(root)
	for part: MeshInstance3D in parts:
		if part.name == &"TimberPlatform" or not part.mesh is ArrayMesh: continue
		var finished := _finish(part.mesh, masonry)
		if part.mesh == finished: continue
		# The forge's local shader overrides carry the shot flash for this rig.
		var overrides: Array[Material] = []
		for i in part.mesh.get_surface_count():
			overrides.append(part.get_surface_override_material(i))
		part.mesh = finished
		for i in overrides.size():
			if overrides[i]: part.set_surface_override_material(i, overrides[i])
