extends RefCounted
## Dress only an installed rig. Its blueprint, flying payload and shared GLB
## retain their own materials. Both shield bosses share a single draw.
const FINISH = preload("res://scenes/forge_trim.gdshader")
const PLATFORM = preload("res://scenes/forge_platform.gd")
const PARTS = preload("res://scenes/forge_parts.gd")
enum Mount { POST, AXLE, TRUNNION }
enum Surface { FRAME, LUMINOUS, LIMB, CANNON, BASE_CANNON, MEDALLION, ARM, ROTOR }
enum Mark { IRON, FIRE, VENOM, STORM, SORCERY, ICE, TIDE, SUN, DISC, BELL }
const PALETTE := ["fdb04e","ff5618","a4ef39","54cfff","bc70ff","97fff9","41f1d2","ffcf53","ffc355","ffa842"]
const MARKS := {
	Mark.FIRE:[7,11,15,17,22,25,27,29,32,35,37,41,47,50,57,65,70,73,91,95],
	Mark.VENOM:[4,8,12,18,23,28,33,36,40,42,43,48,49,71,81,88],
	Mark.STORM:[6,10,14,19,24,31,39,46,61,74,84,87,90],
	Mark.SORCERY:[5,9,13,20,30,34,38,44,45,59,72,82,89,93],
	Mark.ICE:[51,52,53,54,55,56,62,75,85,92],
	Mark.TIDE:[64,68,94],
	Mark.SUN:[58,60,63],
	Mark.DISC:[66,69,76],
	Mark.BELL:[67,77,78,79,80,86],
}
static var _paints := {}
static var _seals := {}
static var _crests := {}
static var _spindle: MultiMesh

static func _paint(mark: int, finish: Surface) -> ShaderMaterial:
	var key := Vector2i(mark,finish)
	if not _paints.has(key):
		var paint := ShaderMaterial.new()
		paint.shader = FINISH
		paint.set_shader_parameter("enamel",Color(PALETTE[mark]))
		paint.set_shader_parameter("finish",finish)
		_paints[key] = paint
	return _paints[key]

# The book stages intact GLBs, some with a separate Payload. Leave the
# payload in its original hierarchy so the demo can lift and reparent it.
static func preview(model: Node3D, id: int) -> void:
	install(model,{"id":id,"loaded":true})

static func install(model: Node3D, rig: Dictionary) -> void:
	var id: int = rig.id
	var mark := Mark.IRON
	for glyph: int in MARKS:
		if id in MARKS[glyph]:
			mark = glyph
			break
	var glints := {}
	for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if part.name == &"TimberPlatform" or not part.mesh: continue
		var finish := Surface.FRAME
		if id in PARTS.BOWS and (not rig.has("head") or part == rig.get("Left") or part == rig.get("Right")):
			finish = Surface.LIMB
		elif part == rig.get("Arm") or (id == 2 and rig.has("Arm") and rig.Arm.is_ancestor_of(part)):
			finish = Surface.ARM
		elif id in [26,39,40] and part == rig.get("Rotor"):
			finish = Surface.ROTOR
		elif id in [3,12,13,14,15,53]:
			finish = Surface.BASE_CANNON if id == 3 else Surface.CANNON
		for surface in part.mesh.get_surface_count():
			var old := part.get_active_material(surface) as StandardMaterial3D
			if not old or not old.vertex_color_use_as_albedo or old.transparency: continue
			var unlit := old.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
			var kind := Surface.LUMINOUS if unlit else finish
			var paint := _paint(mark,kind)
			# One local material per active finish, shared by all its moving
			# joints. A shot cannot light an adjacent gun of the same type.
			if kind != Surface.FRAME and rig.has("head"):
				if not glints.has(kind): glints[kind] = paint.duplicate()
				paint = glints[kind]
			part.set_surface_override_material(surface,paint)
	rig.glints = glints.values()
	_mount_plates(model,rig,mark)
	if id in [1,18,20,31]: _mount_spindle(model)

# These four bows omit the iron post found on the other ballistas.
# Bridge the 0.23 m gap from saddle to rotating stock. Both the pin
# and its brass collar are fixed to the support and share one draw.
static func _mount_spindle(model: Node3D) -> void:
	if not _spindle:
		var cylinder := CylinderMesh.new()
		cylinder.radial_segments = 8
		cylinder.rings = 0
		cylinder.height = 1.0
		var metal := StandardMaterial3D.new()
		metal.vertex_color_use_as_albedo = true
		metal.metallic = .28
		cylinder.material = metal
		_spindle = MultiMesh.new()
		_spindle.transform_format = MultiMesh.TRANSFORM_3D
		_spindle.use_colors = true
		_spindle.mesh = cylinder
		_spindle.instance_count = 2
		_spindle.set_instance_transform(0,Transform3D(Basis.from_scale(Vector3(.42,.34,.42)),Vector3.UP*1.08))
		_spindle.set_instance_color(0,Color("3d5060"))
		_spindle.set_instance_transform(1,Transform3D(Basis.from_scale(Vector3(.49,.06,.49)),Vector3.UP*1.14))
		_spindle.set_instance_color(1,Color("e39845"))
	var pin := MultiMeshInstance3D.new()
	pin.name = "TraverseSpindle"
	pin.multimesh = _spindle
	model.add_child(pin)

static func _mount_plates(model: Node3D,rig: Dictionary,mark: int) -> void:
	var id: int = rig.id
	var mount := Mount.TRUNNION
	if id in PARTS.SLINGS or id in [49,57,61,62,64]: mount = Mount.AXLE
	elif id >= PARTS.FIRST_JOINTED or id in PARTS.BOWS or id in [17,19,32,34,43,44,50,58,65]: mount = Mount.POST
	var plates := MultiMesh.new()
	plates.transform_format = MultiMesh.TRANSFORM_3D
	plates.use_custom_data = true
	plates.use_colors = true
	plates.instance_count = 2
	var legend := id in [61,62,63,64,65,94,95]
	var key := Vector2i(mark,int(legend))
	if not _seals.has(key): _seals[key] = _shield(mark,legend)
	plates.mesh = _seals[key]
	for i in 2:
		var side := 1.0 if i == 0 else -1.0
		var point := Vector3(0,.625,.407*side)
		var turn := PI*i
		var size := .303
		if mount == Mount.AXLE:
			point = Vector3(.778*side,.671,.16)
			turn = PI*.5*side
			size = .36
			if id == 57:
				point = Vector3(.94*side,.564,0)
				size = .30
		elif mount == Mount.TRUNNION:
			point = Vector3(.694*side,.584,.112)
			turn = PI*.5*side
			size = .323
		plates.set_instance_color(i,Color.WHITE)
		plates.set_instance_transform(i,Transform3D(Basis(Vector3.UP,turn).scaled(Vector3.ONE*size),point))
	var pair := MultiMeshInstance3D.new()
	pair.name = "Runic fittings"
	pair.multimesh = plates
	pair.material_override = _paint(mark,Surface.MEDALLION)
	pair.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The A-frame follows the targeting head, the other supports stay put.
	var carrier: Node3D = rig.get("head",model) if mount == Mount.AXLE and id not in [49,57] else model
	carrier.add_child(pair)
	var plinth := model.get_node_or_null("TimberPlatform")
	if plinth: _inlay(plinth,key)
	rig.fittings = plates
	charge(rig,1.0,1.0)

# Four sloped, enamelled bosses on the stationary stone crown. They stay
# readable as the weapon traverses, including on the far side of a wall.
# All four faces and all duplicates of the same design share one resource.
static func _inlay(plinth: Node3D, key: Vector2i) -> void:
	if not _crests.has(key):
		var faces := MultiMesh.new()
		faces.transform_format = MultiMesh.TRANSFORM_3D
		faces.use_custom_data = true
		faces.use_colors = true
		faces.mesh = _seals[key]
		faces.instance_count = 4
		for i in 4:
			var side := Basis(Vector3.UP,i*PI*.5)
			var center := side * Vector3(0,PLATFORM.STONE_HEIGHT-.35,.928)
			var tilt := side * Basis(Vector3.RIGHT,-.26)
			faces.set_instance_transform(i,Transform3D(tilt.scaled_local(Vector3(.39,.39,.30)),center))
			faces.set_instance_color(i,Color.WHITE)
			faces.set_instance_custom_data(i,Color(0,1,1))
		_crests[key] = faces
	var seal := MultiMeshInstance3D.new()
	seal.name = "ElementCrest"
	seal.multimesh = _crests[key]
	seal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	seal.material_override = _paint(key.x,Surface.MEDALLION)
	plinth.add_child(seal)

static func charge(rig: Dictionary,age: float,fraction: float) -> void:
	# Pulse on release. The engraved ring relights as the weapon reloads.
	var flash := 1.0-smoothstep(0,1.0,maxf(age/.28,fraction))
	var power := smoothstep(.16,1.0,fraction) if rig.loaded else 0.0
	var key := Color(flash,power,0.0)
	if rig.get("seal_light") == key: return
	rig.seal_light = key
	for i in 2: rig.fittings.set_instance_custom_data(i,key)
	for paint: ShaderMaterial in rig.glints:
		paint.set_shader_parameter(&"ignition",Vector2(flash,power))

# The fittings use a short lathe profile for a chamfered iron rim, a
# painted wood field and a raised brass edge. UV.y marks the luminous cuts.
static func _band(tool: SurfaceTool, outer: float, z: float, inner: float, depth: float, color: Color, glow := 0.0) -> void:
	tool.set_color(color)
	tool.set_uv(Vector2(1.0,glow))
	for i in 12:
		var a := Vector3(cos(i*PI/6),sin(i*PI/6),0.0)
		var b := Vector3(cos((i+1)*PI/6),sin((i+1)*PI/6),0.0)
		var p := a*outer+Vector3.BACK*z
		var q := b*outer+Vector3.BACK*z
		var r := a*inner+Vector3.BACK*depth
		var s := b*inner+Vector3.BACK*depth
		if outer>0.0:
			for v in [p,r,q]: tool.add_vertex(v)
		if inner>0.0:
			for v in [q,r,s]: tool.add_vertex(v)

static func _rune(tool: SurfaceTool, points: Array) -> void:
	tool.set_color(Color.WHITE)
	tool.set_uv(Vector2(1,1))
	for i in range(0,points.size()-2,2):
		var p := Vector3(points[i],points[i+1],.269)
		var q := Vector3(points[i+2],points[i+3],.269)
		var side := p.direction_to(q).cross(Vector3.BACK)*.081
		var cap := Vector3.BACK.cross(side)*.64
		p -= cap
		q += cap
		for v in [p+side,p-side,q+side,q+side,p-side,q-side]: tool.add_vertex(v)

static func _shield(mark: int,legend: bool) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	_band(tool,0.0,-.27,.91,-.22,Color("34333c"))
	_band(tool,.91,-.22,1.0,.03,Color("36445c"))
	_band(tool,1.0,.03,.91,.20,Color("db8736" if legend else "6f8599"))
	_band(tool,.91,.20,.82,.20,Color("f9ce70" if legend else "d58d44"))
	_band(tool,.82,.20,.73,.11,Color("633823"))
	_band(tool,.73,.11,.67,.13,Color.WHITE,.64)
	_band(tool,.67,.13,0,.24,Color("213148"))
	if mark == Mark.IRON:
		_band(tool,.47,.21,.38,.30,Color("cc8134"))
		_band(tool,.38,.30,.22,.46,Color("a9bece"))
		_band(tool,.22,.46,0,.48,Color.WHITE,.76)
	else:
		match mark:
			Mark.DISC:
				_rune(tool,[0,.44,.32,.32,.44,0,.32,-.32,0,-.44,-.32,-.32,-.44,0,-.32,.32,0,.44])
				_rune(tool,[-.10,0,.10,0])
			Mark.BELL:
				_rune(tool,[-.42,-.09,-.26,.27,0,.46,.26,.27,.42,-.09,-.42,-.09,0,-.44,.42,-.09])
			Mark.FIRE:
				_rune(tool,[-.33,.12,-.37,-.2,-.08,-.47,.20,-.42,.38,-.15,.27,.17,-.06,.51,-.12,.10,-.28,-.08])
			Mark.VENOM:
				_rune(tool,[0,.52,-.35,-.06,-.27,-.34,0,-.47,.27,-.34,.35,-.06,0,.52])
			Mark.STORM: _rune(tool,[.21,.52,-.24,-.02,.21,.04,-.23,-.51])
			Mark.SORCERY: _rune(tool,[0,.51,.36,0,0,-.51,-.36,0,0,.51])
			Mark.ICE:
				_rune(tool,[0,.53,0,-.53])
				_rune(tool,[-.43,.26,.43,-.26])
				_rune(tool,[-.43,-.26,.43,.26])
			Mark.TIDE: _rune(tool,[-.41,.4,-.23,-.35,.23,.35,.41,-.4])
			Mark.SUN:
				_rune(tool,[0,-.53,0,.5])
				_rune(tool,[-.36,.1,0,.47,.36,.1])
	tool.generate_normals()
	tool.index()
	return tool.commit()
