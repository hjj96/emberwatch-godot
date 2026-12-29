extends RefCounted
## Low, embedded stones. No bodies, navigation shapes, per-frame scripts or shadow passes.
const PATH := "res://assets/meadow/frontier-stones.resbin"
const MAIN = preload("res://scenes/main_mode.gd")
const STRIDE := 6 # XYZ + horizontal components of the surface normal + radius.
const TILE := 16.0
const LIMIT := 46.0

static func apply(root: Node3D) -> void:
	var stream := FileAccess.get_file_as_bytes(PATH).to_float32_array()
	if stream.is_empty() or stream.size()%STRIDE != 0:
		push_error("Missing or incomplete road stone data")
		return
	var holder := Node3D.new()
	holder.name = "RoadStones"
	root.add_child(holder)
	var mesh := _pebble()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4193
	var groups := {}
	for i in range(0,stream.size(),STRIDE):
		var pos := Vector3(stream[i],stream[i+1],stream[i+2])
		var key := Vector2i(floori(pos.x/TILE),floori(pos.z/TILE))
		var normal := Vector3(stream[i+3],0,stream[i+4])
		normal.y = sqrt(maxf(0,1.0-normal.length_squared()))
		var basis := Basis(Quaternion(Vector3.UP,normal))*Basis(Vector3.UP,rng.randf()*TAU)
		var scale := Vector3(1,rng.randf_range(.68,1.14),rng.randf_range(.56,.95))*stream[i+5]
		if maxf(absf(pos.x),absf(pos.z))>MAIN.MAP_LIMIT: continue
		if not groups.has(key): groups[key] = []
		var local := pos-Vector3(key.x*TILE,0,key.y*TILE)
		groups[key].append(Transform3D(basis.scaled_local(scale),local))
	for key: Vector2i in groups:
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = groups[key].size()
		for i in batch.instance_count: batch.set_instance_transform(i,groups[key][i])
		var tile := MultiMeshInstance3D.new()
		tile.multimesh = batch
		tile.position = Vector3(key.x*TILE,0,key.y*TILE)
		tile.visibility_range_end = LIMIT
		tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(tile)

static func _pebble() -> ArrayMesh:
	var material := ShaderMaterial.new()
	material.shader = preload("res://scenes/road_stones.gdshader")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(material)
	# Buried foot, chipped rim and tilted crown. Clockwise from above.
	var rim := PackedVector3Array([Vector3(.98,.13,-.09),Vector3(.71,.20,.63),
		Vector3(-.06,.15,.96),Vector3(-.84,.12,.58),Vector3(-.93,.19,-.27),
		Vector3(-.38,.13,-.88),Vector3(.44,.16,-.81)])
	var crown := PackedVector3Array([Vector3(.64,.36,-.03),Vector3(.36,.43,.48),
		Vector3(-.15,.42,.55),Vector3(-.51,.39,.33),Vector3(-.66,.47,-.15),
		Vector3(-.28,.45,-.58),Vector3(.26,.41,-.49)])
	var center := Vector3(-.07,.51,.02)
	for i in rim.size():
		var j := (i+1)%rim.size()
		var a := Vector3(rim[i].x,-.44,rim[i].z)*.95
		var b := Vector3(rim[j].x,-.44,rim[j].z)*.95
		for point: Vector3 in [a,b,rim[j], a,rim[j],rim[i], rim[i],rim[j],crown[j],
				rim[i],crown[j],crown[i], center,crown[i],crown[j]]:
			st.set_smooth_group(-1)
			st.add_vertex(point)
	st.generate_normals()
	st.index()
	return st.commit()
