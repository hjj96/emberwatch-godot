extends Node3D
## Bounded scene-space particles. Reuses two batched meshes throughout the siege.
const DUST := 110
const CHIPS := 72
var dust: MultiMesh
var chips: MultiMesh
var filaments: Array[Dictionary] = []
var shrapnel: Array[Dictionary] = []
var dust_id := 0
var chip_id := 0
var time := 0.0
var palette := [Color("#ac9268"),Color("#c3aa82"),Color("#a98767"),Color("#baa47a")]
var random := RandomNumberGenerator.new()

func setup() -> void:
	random.seed=441197
	var shape:=QuadMesh.new()
	shape.size=Vector2.ONE
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://scenes/orc_tide_dust.gdshader")
	shape.material=mat
	dust=_batch(shape,DUST)
	var ember:=BoxMesh.new()
	var brass:=StandardMaterial3D.new()
	brass.vertex_color_use_as_albedo=true
	brass.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	ember.material=brass
	chips=_batch(ember,CHIPS)

func _batch(shape: Mesh, amount: int) -> MultiMesh:
	var multi:=MultiMesh.new()
	multi.transform_format=MultiMesh.TRANSFORM_3D
	multi.use_colors=true
	multi.mesh=shape
	multi.instance_count=amount
	for i in range(amount):
		multi.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))
	var layer:=MultiMeshInstance3D.new()
	layer.multimesh=multi
	layer.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(layer)
	return multi

func step(at: Vector3,forward: Vector2,heavy: bool) -> void:
	var v:=Vector3(-forward.x,.16,-forward.y)
	_smoke(at,v,1.06 if heavy else .66, .35 if heavy else .27, .61)

# Burst from the supporting boot once, even at very high frame rates.
func land(at: Vector3,forward: Vector2) -> void:
	var direction:=Vector3(forward.x,0,forward.y)
	for side in [-1.0,1.0]:
		var drift:Vector3=direction.cross(Vector3.UP)*side*1.52-direction*.88
		_smoke(at,drift+Vector3.UP*.13,1.24,.49,.43)

func _smoke(at: Vector3,drift: Vector3,diameter: float,opacity: float,life: float) -> void:
	var i := dust_id%DUST
	var plume := {"i":i,"p":at,"v":drift,"s":diameter,"alpha":opacity,"life":life,"born":time,"tone":palette[i%palette.size()]}
	if dust_id<DUST: filaments.append(plume)
	else: filaments[i]=plume
	dust_id+=1

func pulse(at: Vector3,tone: Color, strength: float, burst := false) -> void:
	for i in range(5 if burst else 2):
		var a:=random.randf_range(0,TAU)
		var heading:=Vector3(cos(a),0,sin(a))
		var v:=heading * random.randf_range(.8,2.4) * strength
		_smoke(at+heading*random.randf_range(.1,.40),v+Vector3.UP*.2,1.05*strength,.36,1.08)
	for i in range(10 if burst else 4):
		var heading:=Vector3(random.randf_range(-1,1),random.randf_range(.55,1.45),random.randf_range(-1,1))
		var j:=chip_id%CHIPS
		var bit:={"i":j,"p":at+Vector3.UP*.17,"v":heading*random.randf_range(2.4,4.7)*strength,
			"s":random.randf_range(.03,.085)*strength,"tone":tone.lerp(Color("#fff4d2"),random.randf()*.5),"born":time,"life":random.randf_range(.22,.55)}
		if chip_id<CHIPS: shrapnel.append(bit)
		else: shrapnel[j]=bit
		chip_id+=1

func tick(dt: float) -> void:
	time+=dt
	for row in filaments:
		var age: float=time-row.born
		if age>float(row.life)+dt: continue
		var f:=clampf(age/float(row.life),0,1)
		var size: float=row.s*(.44+f*1.03)
		var p: Vector3=row.p+row.v*age+Vector3.UP*f*.27
		var tone: Color=row.tone
		tone.a=float(row.alpha)*smoothstep(0,.17,f)*(1.0-smoothstep(.27,1.,f))
		dust.set_instance_color(row.i,tone)
		dust.set_instance_transform(row.i,Transform3D(Basis.from_scale(Vector3(size,size*.73,size) if f<1.0 else Vector3.ZERO),p))
	for row in shrapnel:
		var age: float=time-row.born
		if age>float(row.life)+dt: continue
		var f:=clampf(age/float(row.life),0,1)
		var s: float=row.s*(1.0-f*.79)
		var p: Vector3=row.p+row.v*age-Vector3.UP*age*age*5.7
		var basis:=Basis.from_euler(Vector3(age*9.0,age*14.0,age*17.0)).scaled(Vector3(s,s*.66,s*1.75) if f<1.0 else Vector3.ZERO)
		chips.set_instance_color(row.i,row.tone)
		chips.set_instance_transform(row.i,Transform3D(basis,p))
