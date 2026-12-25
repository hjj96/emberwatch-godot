extends RefCounted

const CAMP_DECALS := preload("res://scenes/camp_decals.gd")
const SKY_SHADER := preload("res://scenes/map_palette.gdshader")

static func restore_world(root: Node3D) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		CAMP_DECALS.discard_baked_actor_shadow(node)
		match String(node.name).replace("_", " "):
			"Clearing sky":
				_restore_sky(node)
			"Stoneborn worn earth", "Reedwater surface":
				_set_vertex_surfaces(node)

static func _restore_sky(node: MeshInstance3D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = SKY_SHADER
	mat.set_shader_parameter("sunset_amount", .34)
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func _set_vertex_surfaces(node: MeshInstance3D) -> void:
	if not node.mesh: return
	for surface in node.mesh.get_surface_count():
		if not (node.mesh.surface_get_format(surface) & Mesh.ARRAY_FORMAT_COLOR): continue
		var source := node.get_active_material(surface) as StandardMaterial3D
		if not source or source.vertex_color_use_as_albedo: continue
		var mat := source.duplicate() as StandardMaterial3D
		mat.vertex_color_use_as_albedo = true
		node.set_surface_override_material(surface, mat)

static func restore_batch_colors(instance: MultiMeshInstance3D, transforms: Array) -> void:
	CAMP_DECALS.restore_ink(instance, transforms)
	if not instance.multimesh.use_colors: return
	var original := instance.multimesh.mesh as ArrayMesh
	if not original: return
	# MultiMeshInstance3D has no per-surface override. Duplicate the mesh
	# resource, not instance geometry; keep the imported marker unchanged.
	var painted: ArrayMesh
	for surface in original.get_surface_count():
		var source := original.surface_get_material(surface) as StandardMaterial3D
		if not source or source.vertex_color_use_as_albedo: continue
		if not painted:
			painted = original.duplicate() as ArrayMesh
		var mat := source.duplicate() as StandardMaterial3D
		mat.vertex_color_use_as_albedo = true
		painted.surface_set_material(surface, mat)
	if painted:
		instance.multimesh.mesh = painted
