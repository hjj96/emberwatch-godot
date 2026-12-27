extends Node3D
## Two shared draws, independent of projectile effects and their wave clock.
## The live clock works during preparation and stops in modal menus.
const TONES := {"fusion":Color("#ffb32f"), "damage":Color("#ff4235"),
	"rate":Color("#46efbb"), "range":Color("#429cff"), "size":Color("#6dcaff")}
const LIFE := {"fusion":.86,"damage":.66,"rate":.72,"range":.80,"size":.78}
const LIMIT := 4
const UP := Vector3.UP

class Pulse:
	var key := ""
	var kind := ""
	var start := -1.0
	var origin := Vector3.ZERO

var game: Node3D
var pulses: Array[Pulse] = []
var solids: MultiMesh
var glows: MultiMesh
var pieces := 0
var lights := 0
var view := Basis.IDENTITY

func setup(live: Node3D) -> void:
	game = live
	set_process(false)
	for i in LIMIT: pulses.append(Pulse.new())
	solids = _pool(BoxMesh.new(),LIMIT*100,false)
	glows = _pool(QuadMesh.new(),LIMIT*32,true)

func _pool(mesh: Mesh, capacity: int, glow: bool) -> MultiMesh:
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if glow:
		var texture := GradientTexture2D.new()
		texture.width = 64
		texture.height = 64
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(.5,.5)
		texture.fill_to = Vector2(1,.5)
		texture.gradient = Gradient.new()
		texture.gradient.offsets = PackedFloat32Array([0,.27,.68,1])
		texture.gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,.48),Color(1,1,1,.08),Color(1,1,1,0)])
		paint.albedo_texture = texture
		paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var pool := MultiMesh.new()
	pool.transform_format = MultiMesh.TRANSFORM_3D
	pool.use_colors = true
	pool.mesh = mesh
	pool.instance_count = capacity
	pool.visible_instance_count = 0
	var batch := MultiMeshInstance3D.new()
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.multimesh = pool
	batch.material_override = paint
	add_child(batch)
	return pool

func play(rig: Dictionary, kind: String) -> void:
	# A second upgrade on the same tower replaces its previous pulse.
	var slot := pulses[0]
	for pulse in pulses:
		if pulse.key == rig.id:
			slot = pulse
			break
		if pulse.start < slot.start: slot = pulse
	slot.key = rig.id
	slot.kind = kind
	slot.start = game.now
	slot.origin = Vector3(rig.x,game.build.mounts.datum(rig),rig.z)
	set_process(true)

func _process(_delta: float) -> void:
	pieces = 0
	lights = 0
	view = game.cam.global_basis.orthonormalized()
	for pulse in pulses:
		if pulse.key.is_empty(): continue
		var t: float = (game.now-pulse.start)/LIFE[pulse.kind]
		if t>=1 or not game.build.records.has(pulse.key) or game.build.records[pulse.key].hp<=0:
			pulse.key = ""
			pulse.start = -1.0
			continue
		_draw_pulse(pulse.origin,pulse.kind,t)
	solids.visible_instance_count = pieces
	glows.visible_instance_count = lights
	if pieces==0: set_process(false)

func _glow(p: Vector3, size: float, color: Color) -> void:
	glows.set_instance_transform(lights,Transform3D(view.scaled_local(Vector3(size,size,1)),p))
	glows.set_instance_color(lights,color)
	lights += 1

func _stroke(a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var d := b-a
	var axes := Basis(Quaternion(UP,d.normalized()))
	solids.set_instance_transform(pieces,Transform3D(axes.scaled_local(Vector3(width,d.length(),width)),(a+b)*.5))
	solids.set_instance_color(pieces,color)
	pieces += 1

func _ray(angle: float) -> Vector3:
	return Vector3(cos(angle),0,sin(angle))

func _ring(center: Vector3, radius: float, offset: float, width: float, color: Color) -> void:
	for i in 24:
		var a := offset+TAU*i/24
		var b := a+TAU/24*(.55 if i%6==5 else 1.03)
		_stroke(center+_ray(a)*radius,center+_ray(b)*radius,width,color)

func _draw_pulse(base: Vector3, kind: String, t: float) -> void:
	var fade := 1.0-smoothstep(.57,1.0,t)
	var tone := Color(TONES[kind],fade)
	var light := tone.lightened(.70)
	var rise := 1.0-(1.0-t)*(1.0-t)
	var top := base+UP*(2.96+rise*.76)+view.z*.66
	var ground := base+UP*.11
	_glow(top,1.64,Color(tone,fade*.56))
	_glow(base+UP*1.35+view.z*.78,3.8,Color(tone,fade*(.72-.4*t)))
	_ring(ground,1.1+.44*rise,t*.68,.043,tone)
	match kind:
		"fusion":
			# Two interlocking lozenges rise out of a shower of forge sparks.
			_ring(base+UP*(.24+2.2*rise),1.48-.51*rise,-t,.033,light)
			for i in 2:
				var x := view.x*(.24 if i==0 else .13)
				var y := view.y*(.36 if i==0 else .20)
				var ink := tone if i==0 else light
				_stroke(top-y,top+x,.057,ink)
				_stroke(top+x,top+y,.057,ink)
				_stroke(top+y,top-x,.057,ink)
				_stroke(top-x,top-y,.057,ink)
			for i in 21:
				var dir := _ray(i*2.4+t*.38)
				var f := float((i*13)%21)/21
				var p := base+dir*(.92+sin(t*PI)*(.44+.68*f))+UP*(.32+rise*(.9+f*3.0)-.44*t*t)
				_stroke(p,p+(UP+dir*.25)*(.09+f*.23),.036+.02*f,light if i%3==0 else tone)
				_glow(p,.38,Color(tone,fade*.84))
		"damage":
			# Crossed blades and an outward impact burst.
			for side in range(-1,2,2):
				var blade := (view.y+view.x*side).normalized()
				var guard := (view.y-view.x*side).normalized()
				var grip := top-blade*.18
				_stroke(top-blade*.36,top+blade*.40,.095,tone)
				_stroke(grip-guard*.15,grip+guard*.15,.055,light)
			for i in 14:
				var dir := _ray(TAU*i/14)
				var p := base+dir*(1.0+rise*.86)+UP*(.4+rise*(1.0+float(i%3)*.65))
				var tail := p-(dir+UP*.84)*(.48-.29*t)
				_stroke(tail,p,.08,tone)
				_stroke(p,p+(p-tail)*.29,.041,light)
				_glow(p,.45,Color(tone,fade*.8))
		"rate":
			# Three chevrons and two accelerating helical trails.
			for i in 3:
				var tip := top+view.y*(.29-.22*i)
				var ink := light if i==0 else tone
				for side in range(-1,2,2):
					_stroke(tip,tip+view.x*(.25*side)-view.y*.16,.07,ink)
			for j in 2:
				var start := t*t*TAU*1.3+PI*j
				var head := base+UP*(1.0+1.6*t)+_ray(start)*1.32
				_glow(head,.82,tone)
				for i in 19:
					var next := base+UP*(1.0+1.6*t-.047*(i+1))+_ray(start-.16*(i+1))*1.32
					_stroke(head,next,.082-i*.003,light if i<3 else Color(tone,fade*(1.0-i*.04)))
					head = next
		"size","range":
			# A sight expands with a second wave along the ground.
			var radius := .20+rise*.12
			for i in 16:
				var a := TAU*i/16
				var b := a+TAU/16
				_stroke(top+view*Vector3(cos(a),sin(a),0)*radius,top+view*Vector3(cos(b),sin(b),0)*radius,.05,tone)
			_ring(ground+UP*.11,1.23+rise*1.42,0,.053,tone)
			for i in 4:
				var angle := TAU*i/4
				var tick := view*Vector3(cos(angle),sin(angle),0)
				_stroke(top+tick*.13,top+tick*.46,.058,light)
				var dir := _ray(angle)
				var tip := ground+dir*(1.48+rise*1.42)+UP*.11
				_glow(tip,.57,tone)
				for side in range(-1,2,2):
					_stroke(tip,tip-dir*.27+dir.cross(UP)*(.19*side),.058,light)
