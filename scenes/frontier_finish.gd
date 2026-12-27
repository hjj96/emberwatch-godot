extends RefCounted
## Dress the source rig once, before the crowd renderer copies its materials.
## Never edit the shared GLB or any of the overlay slots used by combat.
const SHADER = preload("res://scenes/frontier_finish.gdshader")
const BRUSH = preload("res://assets/meadow/brush-field.png")
const KINDS := {"Skin":0,"Beard":1,"Leather":2,"CastDetail.Leather":2,"Cloth":3,
	"Hero steel":4,"Hero helmet rim":5,"Hero gold":6,"CastDetail.Gold":6,"Hero ivory":7}

static func apply(model: Node3D, hero := false) -> void:
	var finishes:Dictionary={}
	for part:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if not part.mesh or part.mesh.get_surface_count()!=1 or part.material_override: continue
		var src:=part.get_active_material(0) as StandardMaterial3D
		if not src or src.albedo_texture or src.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED: continue
		var kind:int=KINDS.get(src.resource_name,-1)
		if hero and part.find_parent("Floating axe*"): kind=8
		if kind<0: continue
		if not finishes.has(src):
			var coat:=ShaderMaterial.new()
			coat.shader=SHADER
			coat.set_shader_parameter("tint",src.albedo_color)
			coat.set_shader_parameter("painted",src.vertex_color_use_as_albedo)
			coat.set_shader_parameter("brush",BRUSH)
			coat.set_shader_parameter("finish",kind)
			coat.set_shader_parameter("hero",hero)
			finishes[src]=coat
		part.material_override=finishes[src]
	if not hero: preload("res://scenes/orcs/raider_clans.gd").dress(model)
