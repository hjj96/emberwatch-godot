extends SceneTree
## godot --headless --path . --script res://tools/bake_road_stones.gd
## Sample the actual triangles so a small pebble follows the visible slope.
const ROAD = preload("res://scenes/road_stones.gd")
const MEADOW = preload("res://scenes/meadow.gd")
const SPAN := MEADOW.SPAN
const CELL := .40
var rng := RandomNumberGenerator.new()
var used := {}
var output := PackedFloat32Array()

func _initialize() -> void:
	var scene: Node3D = load("res://assets/frontier-live.gltf").instantiate()
	var surface := scene.find_child("Stoneborn*worn*earth*",true,false) as MeshInstance3D
	var arrays := surface.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var mask: Image = MEADOW.FRONTIER.get_image()
	if mask.is_compressed(): mask.decompress()
	rng.seed = 73485
	for i in range(0,indices.size(),3):
		var a := vertices[indices[i]]
		var ab := vertices[indices[i+1]] - a
		var ac := vertices[indices[i+2]] - a
		var normal := ac.cross(ab)
		if normal.y < 0.0: normal = -normal
		# Density in plan view. Slope does not increase the number of stones.
		var attempts := floori(normal.y * 1.05 + rng.randf())
		if attempts == 0: continue
		normal = normal.normalized()
		if normal.y < .91: continue
		for j in attempts:
			var u := rng.randf()
			var v := rng.randf()
			if u+v > 1.0:
				u = 1.0-u
				v = 1.0-v
			_sample(a+u*ab+v*ac,normal,mask)
	scene.free()
	if output.is_empty():
		push_error("No stones found on Frontier")
		quit(1)
		return
	var file := FileAccess.open(ROAD.PATH,FileAccess.WRITE)
	if not file:
		push_error("Could not save "+ROAD.PATH)
		quit(1)
		return
	file.store_buffer(output.to_byte_array())
	file.close()
	print("Trail stones ",output.size()/ROAD.STRIDE)
	quit()

func _sample(pos: Vector3, normal: Vector3, mask: Image) -> void:
	var p := Vector2(pos.x,pos.z)
	if p.length() < 2.45 or maxf(absf(p.x),absf(p.y)) > SPAN*.5 - .5: return
	var pixel := Vector2i((p/SPAN+Vector2.ONE*.5)*Vector2(mask.get_size()))
	var zone := mask.get_pixelv(pixel)
	if zone.b > .03: return
	var apron := p.length() < MEADOW.HEARTH_RADIUS-.49
	var offset := zone.g*9.0
	if not apron and offset > 1.27: return
	# Small, irregular runs of gravel with some bare, worn clay down the middle.
	var patch := .75 + .15*sin(p.x*1.38+p.y*.65) + .13*cos(p.y*1.67-p.x*.27)
	if rng.randf() > patch * (.73 if apron or offset<.42 else 1.0): return
	var radius := .055 + .14*pow(rng.randf(),1.72)
	var cell := Vector2i((p/CELL).floor())
	for x in range(-1,2):
		for z in range(-1,2):
			for other: Vector3 in used.get(cell+Vector2i(x,z),[]):
				if p.distance_to(Vector2(other.x,other.y)) < radius+other.z+.015: return
	if not used.has(cell): used[cell] = []
	used[cell].append(Vector3(p.x,p.y,radius))
	output.append_array(PackedFloat32Array([pos.x,pos.y,pos.z,normal.x,normal.z,radius]))
