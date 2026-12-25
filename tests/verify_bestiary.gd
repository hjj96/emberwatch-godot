extends SceneTree
## godot --headless --path . --script res://tests/verify_bestiary.gd
const DIR := "res://assets/bestiary/models/"
const MODELS := [
	"01-drummer", "02-horn", "03-sapper", "04-trapper", "05-cook", "06-climber",
	"07-ironmaw", "08-reaver", "09-abyss", "10-troll", "11-stinger", "12-hexer",
	"13-stump", "14-toad", "15-cap", "B01-gorr", "B02-matriarch"
]
const SAMPLES := 17
var errors: Array[String] = []
var clips := 0
var textures := 0
var loops := 0
var current := ""

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> bool:
	if not ok:
		errors.append("%s %s" % [current, message])
	return ok

func pose(sk: Skeleton3D) -> PackedVector3Array:
	var sample := PackedVector3Array()
	for i in sk.get_bone_count():
		var tr := sk.get_bone_global_pose(i)
		check(tr.is_finite(), "nonfinite transform on " + sk.get_bone_name(i))
		sample.append(tr.origin)
		sample.append(tr.basis.x)
		sample.append(tr.basis.y)
		sample.append(tr.basis.z)
	return sample

func delta(a: PackedVector3Array, b: PackedVector3Array) -> float:
	var d := 0.0
	for i in a.size():
		d = maxf(d, a[i].distance_to(b[i]))
	return d

func check_animations(ap: AnimationPlayer, sk: Skeleton3D, boss: bool) -> void:
	var expected := ["Move", "Attack", "Hurt", "Death"]
	if boss:
		expected.append("Skill")
	var all_clips := ap.get_animation_list()
	all_clips.erase("RESET")
	check(all_clips.size() == expected.size(), "unexpected clips %s" % [all_clips])
	var previous := {}
	for name: String in expected:
		if not check(ap.has_animation(name), "missing " + name):
			continue
		var animation := ap.get_animation(name)
		if not check(animation.length > 0.0 and animation.get_track_count() > 0, "empty " + name):
			continue
		if name == "Move":
			if check(animation.loop_mode == Animation.LOOP_LINEAR, "Move loop mode %s" % animation.loop_mode):
				loops += 1
		else:
			check(animation.loop_mode == Animation.LOOP_NONE, "unexpected loop on " + name)
		ap.stop()
		sk.reset_bone_poses()
		ap.play(name)
		var samples := PackedVector3Array()
		var first := PackedVector3Array()
		var max_delta := 0.0
		for i in SAMPLES:
			ap.seek(animation.length * i / (SAMPLES - 1.0), true)
			ap.advance(0)
			var sample := pose(sk)
			if i == 0:
				first = sample
			max_delta = maxf(max_delta, delta(first, sample))
			samples.append_array(sample)
			if name == "Move" and i == SAMPLES - 1:
				check(delta(first, sample) < 0.002, "Move seam is not continuous")
		check(max_delta > 0.0001, "static animation " + name)
		for other: String in previous:
			check(delta(previous[other], samples) > 0.0001, "duplicate %s and %s" % [other, name])
		previous[name] = samples
		clips += 1

func check_mesh(obj: MeshInstance3D, sk: Skeleton3D) -> void:
	check(obj.get_node_or_null(obj.skeleton) == sk, "missing skeleton binding")
	check(obj.skin != null and obj.skin.get_bind_count() > 0, "missing skin")
	if not check(obj.mesh != null and obj.mesh.get_surface_count() == 1, "missing mesh surface"):
		return
	var arrays := obj.mesh.surface_get_arrays(0)
	for slot in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_COLOR,
			Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
		check(arrays[slot] != null and arrays[slot].size() > 0, "missing attribute %d" % slot)
	var mat := obj.get_active_material(0) as BaseMaterial3D
	if not check(mat != null, "missing material"):
		return
	var color := mat.albedo_texture
	var orm: Texture2D
	if mat is ORMMaterial3D:
		orm = (mat as ORMMaterial3D).orm_texture
	elif mat is StandardMaterial3D:
		orm = (mat as StandardMaterial3D).roughness_texture
		check((mat as StandardMaterial3D).metallic_texture != null, "missing metallic texture")
	check(color != orm, "albedo and ORM must be different textures")
	for tex: Texture2D in [color, orm]:
		if check(tex != null and tex.get_width() == 1024 and tex.get_height() == 1024, "missing or invalid atlas"):
			textures += 1

func test_model(file: String) -> void:
	current = file
	var start := errors.size()
	var scene := load(DIR + file) as PackedScene
	if not check(scene != null, "import failed"):
		return
	var node := scene.instantiate()
	root.add_child(node)
	var meshes := node.find_children("*", "MeshInstance3D", true, false)
	var rigs := node.find_children("*", "Skeleton3D", true, false)
	var players := node.find_children("*", "AnimationPlayer", true, false)
	if check(meshes.size() == 1 and rigs.size() == 1 and players.size() == 1, "invalid scene structure"):
		var sk := rigs[0] as Skeleton3D
		check(sk.get_bone_count() > 1, "empty skeleton")
		check_mesh(meshes[0], sk)
		check_animations(players[0], sk, file.begins_with("B"))
		print("PASS " if errors.size() == start else "FAIL ", file, " bones=", sk.get_bone_count(),
			" clips=", players[0].get_animation_list())
	node.free()

func target(at: Vector3, tower := true) -> Node3D:
	var node := Node3D.new()
	root.add_child(node)
	node.global_position = at
	if tower:
		node.add_to_group(&"emberwatch_towers")
	return node

func test_skill(id: String, hit: float, rate: float, duration: float) -> void:
	current = id
	var scene := load("res://scenes/bestiary/%s.tscn" % id) as PackedScene
	if not check(scene != null, "missing boss scene"):
		return
	var boss = scene.instantiate()
	root.add_child(boss)
	boss.position = Vector3(10, 1, 1.4)
	boss.rotation.y = 1.27
	var point: Vector3 = boss.to_global(Vector3(0, 0, -9 if id == "B02" else -6.78))
	var center := target(point)
	var side := target(point + Vector3.RIGHT * 2.7)
	var outside := target(point + Vector3.RIGHT * (boss.radius + 0.1))
	var mob := target(point, false)
	var removed := target(point)
	check(not boss.cast(point, [mob]), "mob must not trigger the skill")
	check(boss.cast(point, [center, side, outside, mob, removed, center]), "valid cast")
	check(boss.player.current_animation == "Skill", "skill animation did not start")
	check(not boss.cast(point, [center]), "double cast")
	removed.free()
	# Step the controller without yielding a frame so the hit boundary is deterministic.
	boss._process(hit - 0.001)
	check(boss.fire_rate_factor(center) == 1.0, "effect applied early")
	boss.position += Vector3.RIGHT * 11.0
	boss._process(0.002)
	check(boss.fire_rate_factor(center) == rate, "incorrect effect at ground impact")
	check(boss.fire_rate_factor(side) == (rate if id == "B02" else 1.0), "wave timing")
	boss._process(0.45)
	check(boss.fire_rate_factor(side) == rate, "missed second tower")
	check(boss.fire_rate_factor(outside) == 1.0, "effect outside radius")
	check(boss.fire_rate_factor(mob) == 1.0 and boss.affected.size() == 2, "wrong target set")
	boss._process(duration - 0.453)
	check(boss.fire_rate_factor(center) == rate, "effect expired early")
	boss._process(0.004)
	check(boss.fire_rate_factor(center) == 1.0, "effect failed to expire")
	boss._process(0.45)
	check(boss.affected.is_empty(), "targets left after effect")
	check(not boss.cast(point, [center]), "ignored cooldown")
	boss._process(8.0)
	boss.position -= Vector3.RIGHT * 11.0
	check(boss.cast(point, [center, side]), "second cast after cooldown")
	boss._process(hit + 0.5)
	center.remove_from_group(&"emberwatch_towers")
	side.free()
	boss._process(0.01)
	check(boss.affected.is_empty(), "despawned towers kept effect")
	boss.cancel()
	for node in [center, outside, mob, boss]:
		node.free()

func run() -> void:
	for model in MODELS:
		test_model(model + ".glb")
	test_skill("B01", 1.1, 0.0, 1.25)
	test_skill("B02", 1.35, 0.5, 4.0)
	current = "TOTAL"
	check(clips == 70 and loops == 17 and textures == 34, "wrong kit totals")
	for message in errors:
		printerr("ERROR ", message)
	print("BESTIARY models=", MODELS.size(), " clips=", clips, " loops=", loops,
			" atlases=", textures, " skills=2 errors=", errors.size(), " ok=", errors.is_empty())
	quit(0 if errors.is_empty() else 1)
