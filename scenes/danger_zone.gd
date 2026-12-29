extends MeshInstance3D
## A locked footprint. Its edge never travels while the inward teeth count
## down to contact. Flying rounds use the same mesh in the shared FX batch.
const INK = preload("res://scenes/danger_zone.gdshader")
const GROUP := &"frontier_attack_marks"
static var _tile: PlaneMesh
var radius := 0.0
var aperture := PI
var paint := ShaderMaterial.new()

static func tile() -> PlaneMesh:
	if not _tile:
		_tile=PlaneMesh.new()
		_tile.size=Vector2(2.1,2.1)
		_tile.subdivide_width=11
		_tile.subdivide_depth=11
	return _tile

func _init() -> void:
	mesh=tile()
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	paint.shader=INK
	paint.render_priority=1
	material_override=paint
	extra_cull_margin=1.5
	add_to_group(GROUP)
	hide()

func mark(reach: float, spread := PI, live: Node3D = null) -> void:
	radius=reach
	aperture=spread
	# Siege actors have a visual scale. Reach is already in world metres.
	var parent_scale: Vector3=get_parent_node_3d().global_basis.get_scale()
	scale=Vector3(reach,1.,reach)/parent_scale
	paint.set_shader_parameter("spread",spread)
	if live:
		paint.set_shader_parameter("terrain",live.build.tower_range.ground_texture(live))
		paint.set_shader_parameter("conform",true)
	progress(0.)
	show()

func progress(value: float) -> void:
	paint.set_shader_parameter("advance",clampf(value,0.,1.))
