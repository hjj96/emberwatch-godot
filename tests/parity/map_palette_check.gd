extends SceneTree

var failures: PackedStringArray = []
var colored_surfaces := 0

func _initialize() -> void:
	call_deferred("_test")

func _require(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func _test() -> void:
	var fort = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	for id in ["compact", "frontier"]:
		fort._open_live(id, "normal")
		_verify(fort.session.terrain, id + "/normal")
		for inst in fort.session.batches.values():
			_verify_batch(inst, id + "/normal")
		fort._open_map(id)
		_verify(fort.arena, id + "/replay")
		for inst in fort.arena.find_children("*", "MultiMeshInstance3D", true, false):
			_verify_batch(inst, id + "/replay")
	_require(colored_surfaces >= 187, "missing expected instance tint surfaces: %d" % colored_surfaces)
	for error in failures:
		printerr(error)
	print("MAP_PALETTE maps=2 modes=2 tinted_surfaces=", colored_surfaces, " ok=", failures.is_empty())
	quit(0 if failures.is_empty() else 1)

func _verify(world: Node3D, context: String) -> void:
	var found_sky := false
	var found_ground := false
	for node in world.find_children("*", "MeshInstance3D", true, false):
		match String(node.name).replace("_", " "):
			"Clearing sky":
				found_sky = true
				_require(node.material_override is ShaderMaterial, context + "/sky override")
				_require(node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, context + "/sky shadow")
			"Stoneborn worn earth":
				found_ground = true
				_require(node.get_active_material(0).vertex_color_use_as_albedo, context + "/ground vertex paint")
	_require(found_sky and found_ground, context + "/missing sky or ground")

func _verify_batch(inst: MultiMeshInstance3D, context: String) -> void:
	if not inst.multimesh.use_colors: return
	var mesh := inst.multimesh.mesh
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as StandardMaterial3D
		_require(mat != null and mat.vertex_color_use_as_albedo, context + "/ignored batch tint")
		colored_surfaces += 1
