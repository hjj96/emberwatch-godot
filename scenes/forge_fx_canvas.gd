extends Node3D
## Rebuild only the live silhouettes, from the same clock used for damage.
## Geometry is pooled by shape, not by shot. An entire battery shares each draw.
const DANGER = preload("res://scenes/danger_zone.gd")
const MARKS = preload("res://scenes/impact_marks.gd")
const UP := Vector3.UP
const ONE := Vector3.ONE
const GOLD := Color("ffbf5b")
const ICE := Color("8bddff")
const PEARL := Color("f5fcff")
const EMBER := Color("ff6a21")
const INK := Color("25213a")
const VENOM := Color("cafa59")
const MAGIC := Color("df90ff")
enum Shape {
	ROD, CONE, GEM, METAL, ORB, RING, FAINT, POOL, AURA, BLOCK, STREAK, WAVE,
	MIST, RUNES, ACCRETION, CINDERS, CRYSTAL, DROPLET, FLAME_JET, DANGER_ZONE,
}
const SHADERS := {
	Shape.AURA: preload("res://scenes/forge_radiance.gdshader"),
	Shape.WAVE: preload("res://scenes/forge_radiance.gdshader"),
	Shape.MIST: preload("res://scenes/forge_mist.gdshader"),
	Shape.ACCRETION: preload("res://scenes/forge_accretion.gdshader"),
	Shape.CINDERS: preload("res://scenes/forge_cinders.gdshader"),
	Shape.CRYSTAL: preload("res://scenes/forge_crystal.gdshader"),
	Shape.DROPLET: preload("res://scenes/forge_venom.gdshader"),
	Shape.FLAME_JET: preload("res://scenes/forge_flame.gdshader"),
}
enum Layer { FLIGHT, AREA, DEBRIS }
const BUDGET := [192, 160, 112]
var combat: Node3D
var visible_fx := false
var batches: Array[MultiMesh] = []
var count := PackedInt32Array()
var clips: Array = [[], [], []]
var view := Basis.IDENTITY
var crowded := false
# Merge identical targets only, preserving each distinct attack boundary.
var danger_spots: Dictionary[Vector3,float] = {}
# Local coordinates for the parts of one moving round. Never scale the
# world-space destination, trail path, artillery mount or the next clip.
var _shot_pivot := Vector3.ZERO
var _shot_scale := 1.0
var _blast_gain := 1.0

var night := 0.0
var shade: ColorRect
var skipped := 0
var last_frame := -1.0
# At most one muzzle, one impact and one sustained spell can light the
# battlefield at once, regardless of battery size. No shadows or timers.
enum LightSlot { MUZZLE, IMPACT, SPELL }
var lights: Array[OmniLight3D] = []
var _strength := PackedFloat32Array()
var _camera: Camera3D
var marks: MARKS
var _animated: Array[ShaderMaterial] = []
var singularity:=Vector4.ZERO

func _begin_round(point: Vector3, shot: Dictionary) -> void:
	_shot_pivot=point
	_shot_scale=shot.get("projectile_scale",1.0)

# Radius is the rendered footprint in world units. Keep starter impacts
# unchanged, then taper the additive layers and their local flash together.
func _begin_blast(radius: float) -> void:
	_blast_gain = 1.0 - .23*smoothstep(2.25,3.5,radius)

func setup(layer: Node3D, force_draw := false) -> void:
	combat = layer
	visible_fx = force_draw or DisplayServer.get_name() != "headless"
	set_process(false)
	if not visible_fx: return
	if DisplayServer.get_name()!="headless":
		marks=MARKS.new()
		combat.add_child(marks)
		marks.setup(combat.battle)
	var rods := CylinderMesh.new()
	rods.radial_segments = 6
	rods.height = 1.0
	rods.bottom_radius = 0.5
	rods.top_radius = 0.5
	var shard := CylinderMesh.new()
	shard.top_radius = .008
	shard.bottom_radius = .5
	shard.height = 1.0
	shard.radial_segments = 5
	var ball := SphereMesh.new()
	ball.radius = .5
	ball.height = 1.0
	ball.radial_segments = 8
	ball.rings = 4
	var loop := TorusMesh.new()
	loop.inner_radius = .978
	loop.outer_radius = 1.022
	loop.rings = 28
	loop.ring_segments = 5
	_batch(rods, 1536)
	_batch(shard, 768)
	_batch(shard, 512, true)
	_batch(ball, 512, true)
	_batch(ball, 768)
	_batch(loop, 384, false, true)
	_batch(rods, 1024, false, true)
	_batch(ball, 512, false, true)
	_batch(QuadMesh.new(), 256, false, true)
	_batch(BoxMesh.new(), 384, true)
	# One shared set of light strokes, shock fronts and smoke per battlefield.
	_batch(QuadMesh.new(), 1024, false, true)
	_batch(QuadMesh.new(), 256, false, true)
	_batch(QuadMesh.new(), 384, false, true)
	_batch(_rune_wheel(), 96, false, true)
	_batch(QuadMesh.new(),32,false,true)
	var cloud:=SphereMesh.new()
	cloud.radius=.5
	cloud.height=1.
	cloud.radial_segments=14
	cloud.rings=7
	_batch(cloud,512)
	var prism:=CylinderMesh.new()
	prism.radial_segments=6
	prism.rings=2
	prism.height=1.
	prism.top_radius=.5
	prism.bottom_radius=.5
	_batch(prism,768)
	_batch(ball,512)
	var flame:=prism.duplicate() as CylinderMesh
	flame.rings=5
	_batch(flame,768)
	_batch(DANGER.tile(),BUDGET[Layer.FLIGHT],false,true)
	for slot in LightSlot.size():
		var lamp := OmniLight3D.new()
		lamp.shadow_enabled = false
		lamp.light_specular = .47
		lamp.omni_attenuation = 1.16
		lamp.hide()
		add_child(lamp)
		lights.append(lamp)
		_strength.append(0.0)

func _material(shape: int, lit: bool, translucent: bool) -> Material:
	if shape == Shape.DANGER_ZONE:
		var warning := ShaderMaterial.new()
		warning.shader=DANGER.INK
		warning.render_priority=1
		warning.set_shader_parameter("pooled",true)
		warning.set_shader_parameter("terrain",combat.g.build.tower_range.ground_texture(combat.g))
		warning.set_shader_parameter("conform",true)
		return warning
	if SHADERS.has(shape):
		var ink:=ShaderMaterial.new()
		ink.shader=SHADERS[shape]
		if shape == Shape.MIST: ink.render_priority=-1
		if shape == Shape.ACCRETION: ink.render_priority=2
		if shape in [Shape.AURA,Shape.WAVE]:
			ink.set_shader_parameter("wave",shape==Shape.WAVE)
		elif shape != Shape.CRYSTAL:
			ink.set_shader_parameter("brush",preload("res://assets/meadow/brush-field.png"))
		if shape != Shape.AURA: _animated.append(ink)
		return ink
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if lit else BaseMaterial3D.SHADING_MODE_UNSHADED
	if translucent:
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if shape == Shape.RUNES:
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	elif shape == Shape.STREAK:
		paint.albedo_texture = _stroke_texture()
		paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	return paint

func _batch(mesh: Mesh, capacity: int, lit := false, translucent := false) -> void:
	var shape := batches.size()
	var pool := MultiMesh.new()
	pool.transform_format = MultiMesh.TRANSFORM_3D
	pool.use_colors = true
	pool.mesh = mesh
	pool.instance_count = capacity
	pool.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.multimesh = pool
	node.material_override = _material(shape,lit,translucent)
	add_child(node)
	batches.append(pool)
	count.append(0)

# Constant-width core, soft penumbra and feathered ends for joining pieces
# of a curved trail. Generated once on load, also works without HDR or bloom.
static var _stroke_map: ImageTexture

static func _stroke_texture() -> ImageTexture:
	if not _stroke_map:
		var pixels := Image.create_empty(64,32,false,Image.FORMAT_RGBA8)
		for y in 32:
			var v := absf(y-15.5)/15.5
			var light := .56*pow(1.0-v,2.4)+.44*(1.0-smoothstep(.04,.19,v))
			for x in 64:
				var end := smoothstep(0,.15,minf(x,63-x)/63.0)
				pixels.set_pixel(x,y,Color(1,1,1,light*end))
		_stroke_map = ImageTexture.create_from_image(pixels)
	return _stroke_map

func clear() -> void:
	if marks: marks.reset()
	for lane: Array in clips:
		for clip: Dictionary in lane:
			_dispose(clip)
		lane.clear()
	for pool in batches: pool.visible_instance_count = 0
	danger_spots.clear()
	count.fill(0)
	for lamp in lights: lamp.hide()
	_strength.fill(0)
	singularity=Vector4.ZERO
	last_frame = -1.0
	skipped = 0
	_night(0.0)
	set_process(false)

func _dispose(clip: Dictionary) -> void:
	if clip.has("model") and is_instance_valid(clip.model):
		clip.model.hide()
		clip.model.queue_free()

func _at(p: Vector2, height: float) -> Vector3:
	return combat.battle._world(p,height)

func _ground(p: Vector3, height := .09) -> Vector3:
	return _at(Vector2(p.x,p.z),height)

func _cue(layer: Layer, render: Callable, life: float, clip: Dictionary, delay := 0.0) -> void:
	if not visible_fx: return
	var lane: Array = clips[layer]
	if lane.size() >= BUDGET[layer]:
		_dispose(lane.pop_front())
		skipped += 1
	clip.render = render
	clip.start = float(combat.battle.elapsed) + delay
	clip.life = maxf(life,.001)
	lane.append(clip)
	set_process(true)
	last_frame = -1.0

# The base kits have authoritative live projectile arrays in the siege.
# The subclass samples them alongside the forge clips, including after reset.
func _standard_rounds() -> bool:
	return false

func _process(_delta: float) -> void:
	if not visible_fx: return
	var now: float = combat.battle.elapsed
	if now == last_frame: return
	last_frame = now
	for material in _animated: material.set_shader_parameter("clock",now)
	danger_spots.clear()
	count.fill(0)
	_strength.fill(0)
	singularity=Vector4.ZERO
	_camera = get_viewport().get_camera_3d()
	if _camera: view = _camera.global_basis.orthonormalized()
	night = 0.0
	# A volley can end in a single layer (e.g. only lightning or only
	# eruptions). Keep headroom for every hit as the projectiles expire.
	crowded = (clips[Layer.FLIGHT].size() >= 8
		or clips[Layer.AREA].size() >= 7
		or clips[Layer.DEBRIS].size() >= 8)
	var any := _standard_rounds()
	for lane: Array in clips:
		for i in range(lane.size()-1,-1,-1):
			var clip: Dictionary = lane[i]
			var sec := now - float(clip.start)
			if sec >= clip.life or (clip.has("shot") and clip.shot.has("stopped_at")):
				_dispose(clip)
				lane.remove_at(i)
				continue
			any = true
			if sec >= 0.0:
				clip.render.call(clip,sec/float(clip.life),sec)
				_shot_scale=1.0
				_blast_gain=1.0
	for spot: Vector3 in danger_spots:
		var at:=Vector2(spot.x,spot.y)
		_draw_part(Shape.DANGER_ZONE,_at(at,.11),Vector3(spot.z,1.,spot.z),Color(1.,1.,1.,danger_spots[spot]))
	for i in batches.size():
		batches[i].visible_instance_count = count[i]
	for slot in lights.size(): lights[slot].visible = _strength[slot] > 0
	_night(night)
	set_process(any)

# Behind the HUD, separate from the shared day-cycle Environment. Overlapping
# eclipses take the darkest contribution rather than multiplying into black.
func _night(strength: float) -> void:
	if strength > 0.0 and not shade:
		var layer := CanvasLayer.new()
		layer.layer = -1
		add_child(layer)
		shade = ColorRect.new()
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(shade)
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if shade:
		shade.visible = strength > 0.0
		shade.color = Color(.08,.065,.22,strength*.34)

func _draw_part(shape: Shape,p: Vector3,size: Vector3,paint: Color,axes := Basis.IDENTITY) -> void:
	var index := count[shape]
	var buffer := batches[shape]
	if index >= buffer.instance_count:
		skipped += 1
		return
	count[shape] = index + 1
	if _shot_scale!=1.0:
		p=_shot_pivot+(p-_shot_pivot)*_shot_scale
		size*=_shot_scale
	if _blast_gain < 1.0:
		match shape:
			Shape.AURA,Shape.WAVE,Shape.STREAK,Shape.RUNES:
				paint.a *= _blast_gain
	buffer.set_instance_color(index,paint)
	buffer.set_instance_transform(index,Transform3D(axes.scaled_local(size.max(ONE*.001)),p))

func _dir(angle: float) -> Vector3:
	return Vector3(cos(angle),0,sin(angle))

func _halo(p: Vector3,diameter: float,tone: Color,power := .5) -> void:
	_draw_part(Shape.AURA,p,ONE*diameter,Color(tone,power),view)

func _ribbon(a: Vector3,b: Vector3,width: float,tone: Color,power: float) -> void:
	# Stretch a radial gradient across the projection of the firing line.
	# The normal faces the active camera, even in the overhead view.
	var axis := a.direction_to(b)
	var cross_axis := view.z.cross(axis).normalized()
	if cross_axis.is_zero_approx(): return
	var frame := Basis(axis,cross_axis,axis.cross(cross_axis))
	var size := Vector3(a.distance_to(b)*1.31,width,1)
	_draw_part(Shape.AURA,(a+b)*.5,size,Color(tone,power),frame)

func _streak(a: Vector3,b: Vector3,width: float,tone: Color,alpha := 1.0) -> void:
	var axis := b-a
	var length := axis.length()
	if length < .001 or width < .001 or alpha < .005: return
	axis /= length
	var across := view.z.cross(axis).normalized()
	if across.is_zero_approx(): return
	var axes := Basis(axis,across,axis.cross(across))
	_draw_part(Shape.STREAK,(a+b)*.5,Vector3(length*1.14,width,1),Color(tone,alpha),axes)

func _wave(p: Vector3,r: float,tone: Color,alpha: float,normal := UP) -> void:
	if r < .01 or alpha < .01: return
	_draw_part(Shape.WAVE,p,ONE*(2.12*r),Color(tone,alpha),Basis(Quaternion(Vector3.BACK,normal)))

func _mist(p: Vector3,d: float,tone: Color,alpha: float) -> void:
	_draw_part(Shape.MIST,p,ONE*d,Color(tone,alpha),view)

func _orb(p: Vector3,d: float,tone: Color) -> void:
	_draw_part(Shape.ORB,p,ONE*d,tone)

func _ring(p: Vector3,r: float,tone: Color,normal := UP,thickness := 1.0) -> void:
	_draw_part(Shape.RING,p,Vector3(r,thickness,r),tone,Basis(Quaternion(UP,normal)))

func _rod(a: Vector3,b: Vector3,w: float,paint: Color,shape := Shape.ROD) -> void:
	var axis := b-a
	var length := axis.length()
	if length < .001 or w < .001: return
	_draw_part(shape,(a+b)*.5,Vector3(w,length,w),paint,Basis(Quaternion(UP,axis/length)))

func _arc(a: Vector3,b: Vector3,width: float,tone: Color,sec: float) -> void:
	var prev := a
	var n := 5 if crowded else 10
	var shift := floorf(sec*22.0)
	var spread := minf(a.distance_to(b)*.09,.36)
	for i in range(1,n+1):
		var next := a.lerp(b,float(i)/n)
		if i < n:
			next += (_dir(shift+i*4.1)+UP*sin(i*7.0+shift))*spread
		_rod(prev,next,width,tone)
		if not crowded:
			var offset := view.z*width*.42
			_rod(prev+offset,next+offset,width*.53,PEARL)
			if i%4 == 2: _rod(next,next+_dir(shift+i)*spread*2.7,width*.6,ICE,Shape.CONE)
		prev = next

func _illuminate(slot: LightSlot,p: Vector3,tone: Color,power: float,reach: float) -> void:
	power *= _blast_gain
	if power < .08: return
	var score := power
	if _camera:
		var distance := p.distance_squared_to(_camera.global_position)
		if distance > 3600.0 or _camera.is_position_behind(p): return
		score /= 1.0+distance*.006
	if score <= _strength[slot]: return
	_strength[slot] = score
	var lamp := lights[slot]
	lamp.position = p
	lamp.light_color = tone
	lamp.omni_range = reach*1.21
	lamp.light_energy = power

# A single reusable mesh instead of a separate instance for every engraved
# stroke. Each stave is drawn in the radial/tangential frame of its sector.
static func _rune_wheel() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shapes := [
		[Vector2(0,-1),Vector2(-1,0),Vector2(0,1),Vector2(1,0),Vector2(0,-1)],
		[Vector2(-1,0),Vector2(0,1),Vector2(1,0),Vector2(0,1),Vector2(0,-1)],
		[Vector2(-1,-1),Vector2(-1,1),Vector2(1,-1),Vector2(1,1)],
		[Vector2(-1,1),Vector2(.6,.32),Vector2(-.6,-.32),Vector2(1,-1)],
	]
	for i in 16:
		var a := i*TAU/16
		var ray := Vector3(cos(a),sin(a),0)
		var right := ray.cross(Vector3.BACK)
		var last: Vector3
		var path: Array = shapes[i%4]
		for j in path.size():
			var point: Vector3 = ray*(.85+.092*path[j].y)+right*(.057*path[j].x)
			if j and not (i%4 == 1 and j == 3): _stroke(tool,last,point,.023)
			last = point
		for edge in [.71,.99]:
			var p := ray*float(edge)
			for j in range(1,5):
				var to := p.rotated(Vector3.BACK,TAU/64)
				if j != 4 or i%4 != 0: _stroke(tool,p,to,.013)
				p = to
	return tool.commit()

static func _stroke(tool: SurfaceTool,a: Vector3,b: Vector3,width: float) -> void:
	var side := (b-a).normalized().cross(Vector3.BACK)*(.5*width)
	for v in [a-side,a+side,b+side,a-side,b+side,b-side]: tool.add_vertex(v)

func _runes(p: Vector3,r: float,tone: Color,fade: float,angle: float,normal := UP) -> void:
	if crowded or r < .1 or fade < .03: return
	var axis := Basis(Quaternion(Vector3.BACK,normal))*Basis(Vector3.BACK,angle)
	_draw_part(Shape.RUNES,p,ONE*r,Color(tone,fade),axis)
