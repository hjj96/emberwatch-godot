extends SceneTree
## Run against real imported kits. Forge motion must see the unmodified GLB
## first, and its moving parts, materials and muzzle must survive the finish.
const BEVELS = preload("res://scenes/structure_bevels.gd")
const MOTION = preload("res://scenes/forge_motion.gd")
const WATCH = preload("res://scenes/watchtower_art.gd")
var failures := PackedStringArray()
var before := 0
var after := 0
var rigs := 0
var max_inset := 0.0
const EPS := .00005

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, why: String) -> void:
	if not ok:
		failures.append(why)
		push_error(why)

func triangles(mesh: Mesh) -> int:
	var total := 0
	for i in mesh.get_surface_count():
		var count: int = mesh.surface_get_array_index_len(i)
		total += count if count > 0 else mesh.surface_get_array_len(i)
	return total / 3

func verify(model: Node3D, label: String, masonry := false) -> void:
	var old := {}
	var transforms := {}
	var paints := {}
	var changed := 0
	for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		old[part] = part.mesh
		transforms[part] = part.transform
		paints[part] = []
		for i in part.mesh.get_surface_count():
			paints[part].append(part.get_active_material(i))
		before += triangles(part.mesh)
	BEVELS.apply(model,masonry)
	for part: MeshInstance3D in old:
		var original: Mesh = old[part]
		check(part.transform == transforms[part], label + " moved joint")
		check(part.mesh.get_surface_count() == original.get_surface_count(), label + " surface count")
		var bounds := original.get_aabb()
		check(BEVELS.bounds(part).is_equal_approx(bounds), label + " changed focus bounds")
		after += triangles(part.mesh)
		if original == part.mesh: continue
		changed += 1
		check((part.mesh as ArrayMesh).custom_aabb.is_equal_approx(bounds), label + " changed culling bounds")
		# Removing a corner can bring the extreme vertex inwards. Along any
		# axis, the maximum projection of the two-axis cut is 2/sqrt(3).
		var actual := part.mesh.get_aabb()
		var low := actual.position - bounds.position
		var high := bounds.end - actual.end
		var delta := low.max(high)
		var inset := delta[delta.max_axis_index()]
		max_inset = maxf(inset, max_inset)
		check(inset <= .065 * 2.0 / sqrt(3.0) + EPS, label + " excessive cut: " + str(inset))
		check(bounds.grow(EPS).encloses(actual), label + " enlarged bounds")
		check(BEVELS._finish(original,masonry) == part.mesh, label + " uncached mesh")
		for i in part.mesh.get_surface_count():
			check(part.get_active_material(i) == paints[part][i], label + " changed material")
			var data := part.mesh.surface_get_arrays(i)
			var allowed := bounds.grow(EPS)
			for point: Vector3 in data[Mesh.ARRAY_VERTEX]:
				if not point.is_finite() or not allowed.has_point(point):
					check(false, label + " vertex outside the source bounds: " + str(point))
					break
			check(data[Mesh.ARRAY_NORMAL].size() == data[Mesh.ARRAY_VERTEX].size(), label + " lost normals")
			if original.surface_get_arrays(i)[Mesh.ARRAY_COLOR] != null:
				check(data[Mesh.ARRAY_COLOR].size() == data[Mesh.ARRAY_VERTEX].size(), label + " lost pigment")
	check(changed > 0, label + " no finished parts")

func run() -> void:
	for kit in ["live-kits","storey-v430"]:
		var stash: Node3D = load("res://assets/%s.glb" % kit).instantiate()
		var names := ["Kit_wall","Kit_fence"] if kit == "live-kits" else ["Storey_frame","Storey_wall","Storey_deck","Storey_stairs"]
		for label: String in names:
			var model := stash.find_child(label,true,false) as Node3D
			check(model != null,label + " missing")
			if model: verify(model,label,label.ends_with("wall"))
		stash.free()
	for tier in [1,2]:
		var tower := WATCH.make(tier)
		for part: MeshInstance3D in tower.find_children("*","MeshInstance3D",true,false):
			check(triangles(part.mesh) == 44, "watchtower bevel missing")
		tower.free()
	var beam := BEVELS.block(Vector3(.5,2,.75))
	check(beam == BEVELS.block(Vector3(.5,2,.75)), "uncached watchtower timber")
	# Godot's front face is clockwise. Check every face, corner and strip.
	for i in range(0,BEVELS.TRIS.size(),3):
		var data := beam.surface_get_arrays(0)
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		var a := points[ix[i]]
		var b := points[ix[i+1]]
		var c := points[ix[i+2]]
		check((c-a).cross(b-a).dot(a) > 0.0, "back-facing bevel")
	var artillery := preload("res://assets/artillery-v430.glb").instantiate()
	for id in range(1,66):
		var row := {"forge_id":id,"ammo":6}
		var model: Node3D
		if id <= 3:
			row.type = ["turret","catapult","cannon"][id-1]
			model = artillery.find_child("Artillery_"+row.type+"*",true,false).duplicate(0)
		else:
			model = load("res://assets/forge/preview/%d.glb" % id).instantiate()
			model.scale = Vector3.ONE*.88
		root.add_child(model)
		row.node = model
		var rig := MOTION.fit(row)
		check(not rig.is_empty(),"missing rig %d" % id)
		var aim := Vector2(.6,.8)
		var start := MOTION.muzzle(row,aim)
		verify(model,"rig %d" % id)
		var shot := MOTION.fire(row,aim,1.0,2.0)
		check(shot.is_equal_approx(start),"muzzle moved %d" % id)
		model.free()
		rigs += 1
	artillery.free()
	check(rigs == 65 and after < before, "coverage or geometry budget")
	print("STRUCTURE BEVELS rigs=",rigs," source=",before," finished=",after," max inset=",max_inset," failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
