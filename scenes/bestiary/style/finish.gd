@tool
extends RefCounted
## Shared across a whole wave, including the two bosses with wrapper scenes.
const Carving = preload("res://scenes/bestiary/style/carving.gd")
const Faces = preload("res://scenes/bestiary/style/faces.gd")
const Shape = preload("res://scenes/bestiary/style/silhouettes.gd")
const Chiefs = preload("res://scenes/bestiary/style/chiefs.gd")
const Outfit = preload("res://scenes/bestiary/style/outfit.gd")
const PAINT = preload("res://scenes/bestiary/style/vellum.gdshader")
const Colours = preload("res://scenes/bestiary/style/pigments.gd")
const BRUSH = preload("res://assets/meadow/brush-field.png")
const PATTERNS = preload("res://scenes/bestiary/style/brushwork.svg")
const BAKED := &"frontier_portrait_v3"
static var _cache := {}

static func build(id: String, obj: MeshInstance3D, contacts := false) -> ArrayMesh:
	# A new asset can be previewed before its eye and impact sockets
	# are authored. In that case leave the original imported model intact.
	if not Carving.Sockets.TIPS.has(id) or not Carving.Eyes.CATALOGUE.data.has(id): return null
	if not obj.skin or not obj.mesh or obj.mesh.get_surface_count()!=1: return null
	var skin := obj.mesh.surface_get_material(0) as BaseMaterial3D
	if not skin or not skin.albedo_texture: return null
	var cut := Carving.new(obj,id)
	if cut.pieces.is_empty(): return null
	if not Faces.carve(id,cut):
		push_warning("Missing face socket for "+id)
		return null
	Shape.shape(id,cut)
	if id.begins_with("B"): Chiefs.apply(id,cut)
	else: Outfit.apply(id,cut)
	var mat := ShaderMaterial.new()
	mat.shader = PAINT
	mat.set_shader_parameter(&"paint",skin.albedo_texture)
	mat.set_shader_parameter(&"orm",skin.orm_texture if skin is ORMMaterial3D else skin.roughness_texture)
	Colours.apply(id,cut,mat)
	mat.set_shader_parameter(&"brush",BRUSH)
	mat.set_shader_parameter(&"patterns",PATTERNS)
	var result := cut.finish(obj.mesh.get_aabb().size.y*.152 if contacts else 0.)
	result.surface_set_material(0,mat)
	return result

static func bake(id: String, obj: MeshInstance3D) -> void:
	# Keep the raw atlas and bind-space bounds available to preview tools,
	# collision sizing and hit targets. Bake once, outside the wave clock.
	var mesh := build(id,obj,true)
	if mesh: obj.set_meta(BAKED,mesh)

static func apply(id: String, obj: MeshInstance3D) -> void:
	if obj.has_meta(BAKED):
		obj.mesh = obj.get_meta(BAKED)
		return
	# Projects opened before this post-import step still have old .scn files.
	if not _cache.has(id): _cache[id] = build(id,obj)
	if _cache[id]: obj.mesh = _cache[id]
