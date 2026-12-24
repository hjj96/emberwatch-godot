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
	fort._open_live()
	var game: Node3D = fort.session
	var id: String = game.map_id
	_verify(game.terrain, id)
	for row: Dictionary in game.data.instanceSets:
		if row.colors == null: continue
		var batch: MultiMeshInstance3D = game.batches.get(row.key)
		if not batch or not batch.multimesh.use_colors:
			_require(false, id + "/missing tinted batch " + row.key)
			continue
		_verify_batch(batch, id + "/" + row.key)
	_require(colored_surfaces >= 65, "missing expected instance tint surfaces: %d" % colored_surfaces)
	for error in failures:
		printerr(error)
	print("MAP_PALETTE ", id, " tinted_surfaces=", colored_surfaces, " ok=", failures.is_empty())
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
				var ground := node.get_active_material(0) as ShaderMaterial
				_require(ground != null and ground.shader == preload("res://scenes/meadow_ground.gdshader"), context + "/meadow shader")
				_require((node.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR) != 0, context + "/ground vertex paint")
	_require(found_sky and found_ground, context + "/missing sky or ground")

func _verify_batch(inst: MultiMeshInstance3D, context: String) -> void:
	var mesh := inst.multimesh.mesh
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as StandardMaterial3D
		_require(mat != null and mat.vertex_color_use_as_albedo, context + "/ignored batch tint")
		colored_surfaces += 1
