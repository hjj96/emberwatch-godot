@tool
extends RefCounted
## A small hemisphere at each vertex in the bind pose. Only the import step
## traces rays. Store visibility in unused colour alpha, independent of atlas,
## LOD and bone animation. Eyeballs need their own signed depth in that slot.

static func bake(arrays: Array, reach: float) -> void:
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var marks: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var colour: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var triangles := PackedVector3Array()
	triangles.resize(index.size())
	for i in index.size(): triangles[i] = positions[index[i]]
	var hull := TriangleMesh.new()
	hull.create_from_faces(triangles)
	for i in positions.size():
		if marks[i].x>2.: continue
		var n := normals[i]
		var t := n.cross(Vector3.FORWARD if absf(n.z)<.62 else Vector3.UP).normalized()*.804
		var s := n.cross(t)
		var p := positions[i]+n*reach*.018
		var v := n*.595
		var blocked := 0.
		for direction: Vector3 in [n,v+t,v-t,v+s,v-s]:
			var hit := hull.intersect_segment(p,p+direction*reach)
			if hit: blocked += 1.-p.distance_to(hit.position)/reach
		colour[i].a = clampf(1.-blocked*.2,0.,1.)
	arrays[Mesh.ARRAY_COLOR] = colour
