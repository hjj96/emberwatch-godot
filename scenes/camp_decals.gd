extends RefCounted
## v430's exporter replaces custom web shaders (including their opacity) with
## opaque white StandardMaterial/.88. Only identify the two known quad layouts;
## never recolor an object merely for being white. No per-frame or per-pixel CPU work.
const INK := preload("res://scenes/camp_ink.gdshader")

static func _bare_card(mesh: Mesh, span: Vector2) -> bool:
	if not mesh is ArrayMesh or mesh.get_surface_count() != 1: return false
	var box := mesh.get_aabb()
	if absf(box.size.z) > .001 or not Vector2(box.size.x, box.size.y).is_equal_approx(span): return false
	if box.get_center().length_squared() > .000001: return false
	if mesh.surface_get_array_len(0) != 4 or mesh.surface_get_array_index_len(0) != 6: return false
	var mat := mesh.surface_get_material(0) as StandardMaterial3D
	return mat != null and mat.albedo_color.is_equal_approx(Color.WHITE) and is_equal_approx(mat.roughness,.88) and mat.albedo_texture == null and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED

static func discard_baked_actor_shadow(node: MeshInstance3D) -> void:
	# Two static web shadow stamps record the heroes' *initial* positions. The
	# native sun already tracks their real geometry, including walking/jumping.
	if absf(node.position.y - .022) > .001 or absf(node.transform.basis.z.y) < .99: return
	if not _bare_card(node.mesh, Vector2(1.7,1.42)): return
	node.hide()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_meta(&"camp_decal", &"obsolete_actor_stamp")

static func restore_ink(batch: MultiMeshInstance3D, transforms: Array) -> void:
	if transforms.size() < 16 or batch.multimesh.use_colors: return
	if not _bare_card(batch.multimesh.mesh, Vector2(2,2)): return
	var y_normal := absf(float(transforms[9]))
	var role := &""
	if y_normal > .99 and absf(float(transforms[13]) - .036) < .001:
		if absf(float(transforms[12])) < .01 and absf(float(transforms[14])) < .01 and absf(float(transforms[0])) > 3.0:
			role = &"hearth_ground"
		else:
			role = &"replay_ground"
	elif y_normal < .15 and Vector3(transforms[12],transforms[13],transforms[14]).distance_to(Vector3(0,1.13,0)) < .1:
		role = &"hearth_air"
	if role == &"": return
	var mat := ShaderMaterial.new()
	mat.shader = INK
	mat.set_shader_parameter(&"ink_kind", 1 if role == &"hearth_ground" else (2 if role == &"hearth_air" else 0))
	batch.material_override = mat
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.set_meta(&"camp_decal", role)
