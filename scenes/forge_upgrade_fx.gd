extends Node3D
## Rings, runes, energy ribbons and sparks share two draws across all towers.
## The live clock works during preparation and stops in modal menus.
const ETCH = preload("res://scenes/fusion_etch.gdshader")
const PLATFORM = preload("res://scenes/forge_platform.gd")
const FUSION_TONES := {2:Color("#299aff"), 3:Color("#b956ff"), 4:Color("#ffb32f")}
const TONES := {"fusion":FUSION_TONES[2], "damage":Color("#ff4235"),
	"rate":Color("#46efbb"), "range":Color("#429cff"), "size":Color("#6dcaff")}
const LIFE := {"fusion":.86,"damage":.66,"rate":.72,"range":.80,"size":.78}
const LIMIT := 4
const UP := Vector3.UP
const MAX_PARTS := 4

# Copy only the mesh and its current pose. The source tower can be removed
# immediately without moving a live muzzle, collision shape or aim marker.
class FlyingPart:
	extends MeshInstance3D
	var pose := Transform3D.IDENTITY
	var pivot := Vector3.ZERO

	func take(part: MeshInstance3D) -> void:
		mesh = part.mesh
		for i in mesh.get_surface_count():
			set_surface_override_material(i,part.get_active_material(i))
		pose = part.global_transform
		pivot = mesh.get_aabb().get_center()
		global_transform = pose
		show()

	func release() -> void:
		hide()
		mesh = null

class Pulse:
	var key := ""
	var kind := ""
	var start := -1.0
	var origin := Vector3.ZERO
	var tier := 0
	var source := Vector3.ZERO
	var parts: Array[FlyingPart] = []
	var etched: Array[MeshInstance3D] = []
	var overlay := ShaderMaterial.new()

	func clear() -> void:
		for part in parts: part.release()
		for part in etched:
			if is_instance_valid(part): part.queue_free()
		etched.clear()
		key = ""
		tier = 0
		start = -1.0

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
	solids = _pool(BoxMesh.new(),LIMIT*180,false)
	glows = _pool(QuadMesh.new(),LIMIT*48,true)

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
	if kind == "fusion":
		play_fusion(rig)
	else:
		_begin(rig,kind)

func _begin(rig: Dictionary, kind: String) -> Pulse:
	# A second upgrade on the same tower replaces its previous pulse.
	var slot := pulses[0]
	for pulse in pulses:
		if pulse.key == rig.id:
			slot = pulse
			break
		if pulse.start < slot.start: slot = pulse
	slot.clear()
	slot.key = rig.id
	slot.kind = kind
	slot.start = game.now
	slot.origin = Vector3(rig.x,game.build.mounts.datum(rig),rig.z)
	set_process(true)
	return slot

func play_fusion(rig: Dictionary, donor: Dictionary = {}) -> void:
	var pulse := _begin(rig,"fusion")
	pulse.tier = rig.fusion_depth+1
	pulse.overlay.shader = ETCH
	pulse.overlay.set_shader_parameter("tint",FUSION_TONES[pulse.tier])
	pulse.overlay.set_shader_parameter("deck_y",pulse.origin.y+PLATFORM.HEIGHT)
	pulse.overlay.set_shader_parameter("progress",0.0)
	for part: MeshInstance3D in rig.node.find_children("*","MeshInstance3D",true,false):
		if not part.mesh or part.name in [&"TimberPlatform",&"FusionEtch"]: continue
		# Follow the animated joints without taking the alarm overlay used
		# by defense damage or changing the material of another tower.
		var echo := MeshInstance3D.new()
		echo.name = &"FusionEtch"
		echo.mesh = part.mesh
		echo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		echo.material_override = pulse.overlay
		part.add_child(echo)
		pulse.etched.append(echo)
	if donor.is_empty(): return
	pulse.source = donor.node.global_position+UP*.65
	var count := 0
	for part: MeshInstance3D in donor.node.find_children("*","MeshInstance3D",true,false):
		if not part.mesh or not part.visible or part.get_aabb().size.y < .02: continue
		if part.name in [&"TimberPlatform",&"FusionEtch"]: continue
		if count == pulse.parts.size():
			var fragment := FlyingPart.new()
			fragment.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(fragment)
			pulse.parts.append(fragment)
		pulse.parts[count].take(part)
		count += 1
		if count == MAX_PARTS: break

func _process(_delta: float) -> void:
	pieces = 0
	lights = 0
	view = game.cam.global_basis.orthonormalized()
	for pulse in pulses:
		if pulse.key.is_empty(): continue
		var t: float = (game.now-pulse.start)/LIFE[pulse.kind]
		if t>=1 or not game.build.records.has(pulse.key) or game.build.records[pulse.key].hp<=0:
			pulse.clear()
			continue
		_draw_pulse(pulse,t)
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

func _draw_pulse(pulse: Pulse, t: float) -> void:
	var base := pulse.origin
	var kind := pulse.kind
	var fade := 1.0-smoothstep(.57,1.0,t)
	var tone := Color(FUSION_TONES[pulse.tier] if kind == "fusion" else TONES[kind],fade)
	var light := tone.lightened(.70)
	var rise := 1.0-(1.0-t)*(1.0-t)
	var top := base+UP*(2.96+rise*.76)+view.z*.66
	var ground := base+UP*.11
	_glow(top,1.64,Color(tone,fade*.56))
	_glow(base+UP*1.35+view.z*.78,3.8,Color(tone,fade*(.72-.4*t)))
	_ring(ground,1.1+.44*rise,t*.68,.043,tone)
	match kind:
		"fusion":
			pulse.overlay.set_shader_parameter("progress",t)
			if not pulse.parts.is_empty() and pulse.parts[0].mesh:
				_transfer(pulse,t,tone)
			if pulse.tier >= 3:
				_runic_wave(ground,t,tone)
			if pulse.tier == 4:
				_light_column(ground,t,tone)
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

func _transfer(pulse: Pulse, t: float, tone: Color) -> void:
	if t >= .57:
		for part in pulse.parts: part.release()
		return
	var target := pulse.origin+UP*(PLATFORM.HEIGHT+.65)
	var source := pulse.source
	var delta := target-source
	var height := clampf(delta.length()*.28,.9,2.45)
	var side := delta.cross(UP).normalized()
	var fade := 1.0-smoothstep(.42,.57,t)
	# Two interwoven strands. Pin their ends to the decks, even on slopes.
	for strand in 2:
		var last := source
		for i in range(1,21):
			var u := i/20.0
			var arc := sin(PI*u)
			var twist := TAU*(u*1.6-t*3.0)+strand*PI
			var point := source.lerp(target,u)+UP*height*arc
			point += (side*cos(twist)+UP*sin(twist))*.26*arc
			_stroke(last,point,.05,Color(tone.lightened(.53*strand),fade))
			if i%4==0: _glow(point,.8,Color(tone,fade*.64))
			last = point
	for i in pulse.parts.size():
		var part := pulse.parts[i]
		if not part.mesh: continue
		var u := smoothstep(.04*i,.44+.04*i,t)
		var arc := sin(u*PI)
		var center := (part.pose*part.pivot).lerp(target,u)
		center += arc*(UP*height+_ray(i*2.4+u*PI)*.52)
		var axes := Basis(UP,TAU*u)*part.pose.basis.scaled(Vector3.ONE*(1.0-.94*u))
		part.global_transform = Transform3D(axes,center-axes*part.pivot)
		_glow(center,.92,Color(tone,fade*.85))

func _runic_wave(ground: Vector3, t: float, tone: Color) -> void:
	var wave := smoothstep(.26,.92,t)
	_ring(ground+UP*.08,1.14+wave*2.15,-t,.07-wave*.045,tone)
	for i in 8:
		var ray := _ray(TAU*i/8+t*.77)
		var tangent := ray.cross(UP)*.17
		var center := ground+ray*1.46+UP*(.45+1.72*wave)
		var tip := center+UP*.28
		_stroke(center-UP*.28,tip,.047,tone)
		for sign_x in range(-1,2,2):
			var arm := tangent*sign_x
			_stroke(tip if i%2 else center,center+arm+UP*(.19 if i%2==0 else .03),.047,tone)

func _light_column(ground: Vector3, t: float, tone: Color) -> void:
	var rise := smoothstep(.23,.55,t)
	var end := ground+UP*(3.0+rise*5.0)
	var strength := rise*(1.0-smoothstep(.62,.98,t))
	for i in 7:
		var point := ground.lerp(end,(i+1)/7.0)
		_glow(point,3.0,Color(tone,strength*.6))
		var ray := _ray(TAU*i/7+t*2.6)
		var root := ray*(.72+rise*.42)
		_stroke(ground+root,end+root*.36,.12,Color(tone,strength*.52))
	_stroke(ground,end,.36,Color(tone.lightened(.72),strength*.68))
