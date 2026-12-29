extends RefCounted
## Dress the legacy templates before the crowd renderer duplicates them.
## A paired eye still occupies one draw and one slide pivot.
const EYE = preload("res://scenes/orcs/raider_eye.gdshader")
const HIDE = preload("res://scenes/bestiary/style/wild_hide.gdshader")
const Gear = preload("res://scenes/orcs/raider_mesh.gd")
const Cloth = preload("res://scenes/orcs/raider_gear.gdshader")
const Brush = preload("res://assets/meadow/brush-field.png")
const PATTERNS = preload("res://scenes/bestiary/style/brushwork.svg")
const Print = preload("res://scenes/bestiary/style/print.gd").Plate
enum Surface { BAT, WINGS, SPIDER, SKELETON, SLATE, MOSS }
static var _paints := {}
static var _pairs := {}
static var _stone: ShaderMaterial
static var _talon: ArrayMesh

static func _eye(iris: Color, radius: Vector3, facing: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = EYE
	mat.set_shader_parameter(&"radius",radius)
	mat.set_shader_parameter(&"iris",iris)
	mat.set_shader_parameter(&"facing",facing)
	return mat

static func pair(part: MeshInstance3D, spider: bool) -> void:
	if not _pairs.has(spider):
		var radius := Vector3(.126,.113,.079) if spider else Vector3(.103,.111,.063)
		var center := Vector3(0.,.124,-.795) if spider else Vector3(.023,1.982,.456)
		var spacing := .146
		var m := _eye(Color("ff9c36") if spider else Color("f56343"), radius, -1. if spider else 1.)
		m.set_shader_parameter(&"eyelid",Color("3b2338") if spider else Color("553934"))
		m.set_shader_parameter(&"center",center)
		m.set_shader_parameter(&"spacing",spacing)
		m.set_shader_parameter(&"lid",.33 if spider else .44)
		var sphere := SphereMesh.new()
		sphere.radius = 1.
		sphere.height = 2.
		sphere.radial_segments = 12
		sphere.rings = 7
		var shell := SurfaceTool.new()
		for side: float in [-1.,1.]:
			var tr := Transform3D(Basis.from_scale(radius),center+Vector3.RIGHT*side*spacing)
			shell.append_from(sphere,0,tr)
		_pairs[spider] = shell.commit()
		_pairs[spider].surface_set_material(0,m)
	part.mesh = _pairs[spider]

static func _shade(part: MeshInstance3D, kind: Surface, plate: int) -> void:
	var stock := part.mesh.surface_get_material(0) as BaseMaterial3D
	if not stock: return
	# All moss pieces share their source palette, regardless of patch size.
	var key := stock as Resource if kind==Surface.MOSS else part.mesh
	if _paints.has(key):
		part.material_override = _paints[key]
		return
	var frame := part.mesh.get_aabb()
	var coat := ShaderMaterial.new()
	coat.shader = HIDE
	coat.set_shader_parameter(&"surface",kind)
	coat.set_shader_parameter(&"brush",Brush)
	coat.set_shader_parameter(&"patterns",PATTERNS)
	coat.set_shader_parameter(&"illustration",plate)
	coat.set_shader_parameter(&"painted",stock.vertex_color_use_as_albedo)
	coat.set_shader_parameter(&"tint",stock.albedo_color)
	if kind==Surface.SLATE: coat.set_shader_parameter(&"accent",Color("93ad55"))
	if kind==Surface.WINGS: coat.set_shader_parameter(&"accent",Color("d76676"))
	if kind==Surface.SPIDER: coat.set_shader_parameter(&"accent",Color("c64437"))
	coat.set_shader_parameter(&"center",Vector3.ZERO if kind==Surface.MOSS else frame.get_center())
	coat.set_shader_parameter(&"radius",Vector3.ONE if kind==Surface.MOSS else frame.size.max(Vector3.ONE*.01)*.5)
	_paints[key] = coat
	part.material_override = coat

static func spider(lights: MeshInstance3D) -> void:
	pair(lights,true)
	for node in lights.get_parent().get_children():
		if node is MeshInstance3D and node!=lights and node.mesh and node.mesh.get_aabb().size.z>1.5:
			_shade(node,Surface.SPIDER,Print.SPIDER)
	# All eight foot targets belong to the lower-leg pivots. Follow the
	# original tip (+Y in this mesh) and open a gap at the shell instead.
	var rig := lights.find_parent("Foe_*") as Node3D
	if not rig: return
	if not _talon:
		var kit := Gear.new()
		kit.tube([Vector3.UP*-.406,Vector3.UP*-.291,Vector3.UP*-.149,
				Vector3.UP*.163,Vector3.UP*.315],
				[.002,.136,.143,.072,.002],Color("593445"),Gear.HIDE,7)
		kit.detail = 1
		kit.tube([Vector3.UP*-.241,Vector3.UP*-.17],[.15,.151],Color("a95238"),Gear.HIDE,7)
		_talon = kit.bake()
		var coat := ShaderMaterial.new()
		coat.shader = Cloth
		coat.set_shader_parameter(&"brush",Brush)
		coat.set_shader_parameter(&"patterns",PATTERNS)
		_talon.surface_set_material(0,coat)
	for root in rig.find_children("Carved upper spider leg*","MeshInstance3D",true,false):
		root.hide()
	for leg in rig.find_children("Floating lower spider leg*","MeshInstance3D",true,false):
		leg.mesh = _talon

static func bat(model: Node3D) -> void:
	for side in ["L","R"]:
		var eye := model.find_child("Stoneborn eye globe "+side+"*",true,false) as MeshInstance3D
		if not eye: continue
		var mat := _eye(Color("d28d55"),eye.mesh.get_aabb().size*.5,-1.)
		mat.set_shader_parameter(&"eyelid",Color("61364f"))
		mat.set_shader_parameter(&"lid",.53)
		mat.set_shader_parameter(&"inward",.105 if side=="L" else -.105)
		eye.material_override = mat
		for detail in eye.get_parent().find_children("*","MeshInstance3D",true,false):
			if detail!=eye: detail.hide()
		var brow := model.find_child("Stoneborn bat brow "+side+"*",true,false) as MeshInstance3D
		if brow:
			brow.position.y -= .044
			brow.position.z -= .052
	for node in model.find_children("Bat *","MeshInstance3D",true,false):
		if String(node.name).contains("membrane"): _shade(node,Surface.WINGS,Print.BAT)
		elif String(node.name).contains("cranium"): _shade(node,Surface.BAT,Print.CHEEK)

static func guardian(model: Node3D) -> void:
	for part in model.find_children("*","MeshInstance3D",true,false):
		var title := String(part.name)
		if title.begins_with("Ancient slate"): _shade(part,Surface.SLATE,Print.GUARDIAN)
		elif title.begins_with("Hewn stone"): _shade(part,Surface.SLATE,Print.CHEEK)
		elif title.begins_with("Grounded boot") or title.begins_with("Floating stone"):
			_shade(part,Surface.SLATE,Print.FAULT)
		elif title.begins_with("Moss"): _shade(part,Surface.MOSS,0)
	for eye in model.find_children("Glowing oval eye *","MeshInstance3D",true,false):
		if not _stone:
			_stone = _eye(Color("f5ac38"),eye.mesh.get_aabb().size*.5,1.)
			_stone.set_shader_parameter(&"eyelid",Color("514945"))
			_stone.set_shader_parameter(&"lid",.384)
		eye.material_override = _stone
		eye.scale *= Vector3(1.37,1.23,1.64)
		eye.position.z += .011

static func scarf(model: Node3D) -> void:
	var chest := model.find_child("Chest*",true,false) as Node3D
	var body := model.find_child("Skeleton bone and cloth*",true,false) as MeshInstance3D
	if not chest or not body: return
	_shade(body,Surface.SKELETON,0)
	var kit := Gear.new()
	var pine := Color("227364")
	kit.loft([Vector4(.294,1.266,.292,0),Vector4(.386,1.33,.364,0),
		Vector4(.346,1.482,.338,0),Vector4(.213,1.534,.219,0)],pine,Gear.WOOL,14)
	kit.plate([Vector3(-.292,1.376,.207),Vector3(.32,1.374,.223),
		Vector3(.095,1.165,.435)],Vector3(.03,1.301,.402),pine,Gear.WOOL)
	kit.detail = 1
	kit.stud(Vector3(-.203,1.368,.31),.075,Gear.BRASS,Gear.PLATE,Gear.FACE,4)
	var scarf := MeshInstance3D.new()
	scarf.name = "ForestMantle"
	scarf.mesh = kit.bake()
	var mat := ShaderMaterial.new()
	mat.shader = Cloth
	mat.set_shader_parameter(&"brush",Brush)
	mat.set_shader_parameter(&"patterns",PATTERNS)
	scarf.material_override = mat
	scarf.transform = chest.global_transform.affine_inverse()*body.global_transform
	chest.add_child(scarf)
