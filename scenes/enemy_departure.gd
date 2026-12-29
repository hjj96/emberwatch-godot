extends RefCounted
## Runs only after the body has settled. A dead actor has no gameplay record,
## and owns this last tween, so leaving a run also cancels its effect.
const BURN = preload("res://scenes/ember_fall.gdshader")
const FLAKES = preload("res://scenes/ember_motes.gdshader")
const Clans = preload("res://scenes/orcs/raider_clans.gd")
const CreaturePaint = preload("res://scenes/bestiary/style/vellum.gdshader")
const Flash = preload("res://scenes/hit_flash.gd")
const LIMIT := 24
static var cloud: MultiMesh
var body: Node3D
var passes: Array[ShaderMaterial] = []
var grouped := false
var scale_hint: float
var pivot: Skeleton3D

static func finish(collapse: Tween, model: Node3D, size: float, rig: Skeleton3D = null) -> void:
	var fade := new()
	fade.body = model
	fade.pivot = rig
	fade.scale_hint = clampf(size,.75,3.1)
	collapse.tween_callback(fade._begin)
	collapse.tween_method(fade._advance,0.,1.,.57+.13*fade.scale_hint)
	collapse.tween_callback(model.queue_free)

# Match the base paint of the imported skin, including the Frontier finish.
# Materials are local to a single dead actor or one shared rigid draw group.
static func surface(src: Material, batch: bool) -> ShaderMaterial:
	var mat:=ShaderMaterial.new()
	mat.shader=BURN
	mat.set_shader_parameter(&"batched",batch)
	if src is BaseMaterial3D:
		mat.set_shader_parameter(&"painted",src.vertex_color_use_as_albedo)
		mat.set_shader_parameter(&"tint",src.albedo_color)
		if src.albedo_texture: mat.set_shader_parameter(&"paint",src.albedo_texture)
	elif src is ShaderMaterial:
		# Clan equipment and forged blades have vertex dyes, not a tint
		# uniform. Losing those dyes turns the whole suit white at rest.
		if src.shader==CreaturePaint:
			mat.set_shader_parameter(&"paint",src.get_shader_parameter(&"paint"))
			mat.set_shader_parameter(&"carved",true)
		elif src.shader==Clans.EYE:
			var eyelid: Variant=src.get_shader_parameter(&"eyelid")
			mat.set_shader_parameter(&"tint",eyelid if eyelid is Color else Color("3a2627"))
		elif src.shader in [Clans.EQUIPMENT,Clans.STEEL] or (src.shader==Clans.FACE and int(src.get_shader_parameter(&"part")) not in [2,3,4]):
			mat.set_shader_parameter(&"painted",true)
		else:
			for key in [&"painted",&"tint"]:
				var value: Variant=src.get_shader_parameter(key)
				if value!=null: mat.set_shader_parameter(key,value)
	return mat

func _begin() -> void:
	grouped=body.has_meta(&"crowd_skin")
	if grouped:
		body.set_meta(&"ember_age",0.)
		body.get_meta(&"crowd_skin").settle(body.get_meta(&"crowd_joints"))
	var cache:={}
	for part: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
		if not part.mesh or not part.is_visible_in_tree() or not part.mesh.get_surface_count(): continue
		var src:=part.get_active_material(0)
		# The flash uses gameplay time. A pause on the lethal hit can
		# leave the temporary white override on the settled body.
		if src==Flash.WHITE:
			src=part.get_meta(&"flash_previous") if part.has_meta(&"flash_previous") else part.get_surface_override_material(0)
			if not src: src=part.mesh.surface_get_material(0)
		if src is BaseMaterial3D and src.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
			part.hide()
			continue
		if not cache.has(src):
			cache[src]=surface(src,false)
			passes.append(cache[src])
		part.material_overlay=null
		part.material_override=cache[src]
	if body.get_tree().get_node_count_in_group(&"enemy_sparks")<LIMIT:
		_sparks()

func _advance(age: float) -> void:
	if grouped: body.set_meta(&"ember_age",age)
	for paint in passes: paint.set_shader_parameter(&"age",age)

func _sparks() -> void:
	if not cloud:
		cloud=MultiMesh.new()
		cloud.transform_format=MultiMesh.TRANSFORM_3D
		cloud.use_custom_data=true
		cloud.mesh=BoxMesh.new()
		cloud.instance_count=28
		for i in cloud.instance_count:
			cloud.set_instance_transform(i,Transform3D.IDENTITY)
			cloud.set_instance_custom_data(i,Color(fposmod(.618*i,.999),fposmod(.373*i,.997),
				fposmod(.851*i,.991),float(i)/cloud.instance_count))
	var flakes:=MultiMeshInstance3D.new()
	flakes.multimesh=cloud
	flakes.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flakes.extra_cull_margin=3.5
	flakes.top_level=true
	var shader:=ShaderMaterial.new()
	shader.shader=FLAKES
	shader.set_shader_parameter(&"span",scale_hint)
	flakes.material_override=shader
	passes.append(shader)
	body.add_child(flakes)
	flakes.add_to_group(&"enemy_sparks")
	var point:=body.global_position
	if pivot:
		var root:=pivot.get_bone_children(pivot.find_bone(&"Motion"))[0]
		point=pivot.global_transform*pivot.get_bone_global_pose(root).origin
	elif absf(body.global_basis.y.normalized().y)<.5:
		point+=body.global_basis.y*.87
	else:
		point.y+=.24
	flakes.global_position=point
