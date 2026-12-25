extends SceneTree
## --headless --script res://tests/verify_melee_sockets.gd
const ACTOR = preload("res://scenes/bestiary/bestiary_actor.gd")
const SOCKET = preload("res://scenes/bestiary/melee_socket.gd")
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, reason: String) -> void:
	if ok: return
	errors += 1
	push_error(reason)

# Compare the baked socket to a real vertex rigidly weighted to its joint.
# Four decimal places give less than 0.1 mm of rounding error.
func on_mesh(mesh: MeshInstance3D, joint: StringName, offset: Vector3) -> bool:
	var skin := mesh.skin
	for slot in skin.get_bind_count():
		if skin.get_bind_name(slot) != joint: continue
		var bind := skin.get_bind_pose(slot)
		var data := mesh.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var joints: PackedInt32Array = data[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
		for i in vertices.size():
			if joints[i * 4] != slot or weights[i * 4] < .999: continue
			if (bind * vertices[i]).distance_to(offset) < .0001: return true
	return false

func examine(id: String) -> void:
	if not SOCKET.TIPS.has(id):
		check(false, id + " missing socket")
		return
	var model := ACTOR.new(id, 0)
	root.add_child(model)
	var foe := {"node":model, "bestiary":id, "strike":-1.0,
		"actor_attack":{"start":.5, "contact":1.0, "end":1.39}}
	var tip: Array = SOCKET.TIPS[id]
	check(on_mesh(model._mesh, tip[0], tip[1]), id + " tip misses strike mesh")
	check(SOCKET.sample(foe) == Vector3.INF, id + " trail while walking")
	var path := 0.0
	var last := Vector3.ZERO
	for step in range(-4, 5):
		if step == 0: foe.strike = 1.0
		model.pose(foe, Vector2.ZERO, 0, 0, 1.0 + step * .04)
		var point := SOCKET.sample(foe)
		check(point.is_finite(), id + " missing sample")
		if step != -4: path += last.distance_to(point)
		last = point
		if step == 0:
			check(point.z < -.1, id + " tip behind attacker at impact")
			model.transform = Transform3D(Basis(Vector3.UP, 1.35).scaled(Vector3.ONE * .69), Vector3(3, 5, 9))
			var moved := SOCKET.sample(foe)
			check(moved.is_equal_approx(model.transform * point), id + " world transform drift")
			var scale := clampf(model.crown_height * .69 / 1.9, .55, 2.5)
			check(is_equal_approx(SOCKET.size_factor(foe), scale), id + " wrong effect scale")
			model.transform = Transform3D.IDENTITY
	check(path > .10, id + " tip stationary around impact")
	model._sample(&"Hurt", .1)
	check(SOCKET.sample(foe) == Vector3.INF, id + " trail during interruption")
	model.free()
	check(SOCKET.sample(foe) == Vector3.INF, id + " stale socket after despawn")
	check(SOCKET.size_factor(foe) == 1.0, id + " stale effect scale after despawn")

func run() -> void:
	check(SOCKET.sample({}) == Vector3.INF, "missing actor")
	for id: String in ACTOR.ROSTER.UNITS:
		examine(id)
	print("MELEE SOCKETS models=%d errors=%d" % [ACTOR.ROSTER.UNITS.size(), errors])
	quit(1 if errors else 0)
