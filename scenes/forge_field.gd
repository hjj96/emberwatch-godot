extends Node3D
## Deterministic timeline for the forge. Props and actors are disposable copies.
const PLATFORM = preload("res://scenes/forge_platform.gd")
const Gaze = preload("res://scenes/mob_gaze.gd")
const UP := Vector3.UP
const FORWARD := Vector3.RIGHT
const NEAR := Vector3.BACK
const ICE := "97eaff"
const SNOW := "f3ffff"
const GOLD := "ffbf5b"
const PURPLE := "c879ff"
const VARIANTS := ["Ash", "Moss", "RedAsh", "CreamCrest", "Slate", "Crest"]
const LANES := [Vector2(0,0), Vector2(1.9,-1.7), Vector2(2.4,1.62), Vector2(3.95,0), Vector2(5.1,-1.86), Vector2(6.0,1.65)]
const TARGET := Vector3(2.45,0,0)
const BONES := ["BodyPivot","HeadPivot","FootL","FootR","HandL","HandR"]
var kind: int
var station := Vector3(-5.1,0,0)
var tower: Node3D
var _payload: Node3D
var _loaded: Transform3D
var actors: Array[Dictionary] = []
var _pool: Array[MeshInstance3D] = []
var _used := 0
var _paint := {}
var _box := BoxMesh.new()
var _ball := SphereMesh.new()
var _ring := TorusMesh.new()
var _spire := CylinderMesh.new()
var _flash := OmniLight3D.new()
var _sun := DirectionalLight3D.new()
var _sky := Environment.new()

func setup(id: int) -> void:
	kind = id
	_ball.radius = 1.0
	_ball.height = 2.0
	_ball.radial_segments = 10
	_ball.rings = 5
	_ring.inner_radius = 0.971
	_ring.outer_radius = 1.029
	_ring.rings = 48
	_ring.ring_segments = 5
	_spire.top_radius = 0.01
	_spire.bottom_radius = 1.0
	_spire.height = 1.0
	_spire.radial_segments = 5
	if kind == 57:
		station = Vector3.ZERO
	_grove()
	tower = load("res://assets/forge/preview/%d.glb" % id).instantiate()
	add_child(tower)
	tower.position = station+UP*PLATFORM.MESH_HEIGHT
	tower.rotation.y = -2.54 if kind in [19,57,58,59] else -1.99
	tower.scale = Vector3.ONE * 1.18
	PLATFORM.attach(tower,1.0)
	_mount()
	if tower.has_node("Payload"):
		# Carry the original mesh from its mount through the entire shot.
		_payload = tower.get_node("Payload")
		_payload.reparent(self)
		_loaded = _payload.transform
	var cast: Node3D = load("res://assets/enemy-cast.glb").instantiate()
	# The book shows the same targets as the live Frontier wave.
	cast.hide()
	add_child(cast)
	preload("res://scenes/frontier_finish.gd").apply(cast)
	for skin in _cast_skins():
		var actor: Node3D = cast.find_child("Foe__runner_orc__"+skin+"*",true,false).duplicate()
		var pivot := Node3D.new()
		add_child(pivot)
		pivot.add_child(actor)
		actor.position.y = -0.8
		var shadow := actor.get_child(0) as Node3D
		shadow.reparent(self,false)
		var joints := {}
		for key in BONES:
			var part := actor.find_child(key+"*",true,false) as Node3D
			if part:
				joints[key] = [part, part.transform]
		var look := Gaze.new(skin,actors.size())
		look.bind(actor)
		actors.append({"root":pivot,"body":actor,"shadow":shadow,"base":shadow.transform,"joints":joints,"look":look})
	cast.free()
	pose(0.0)

func _mount() -> void:
	preload("res://scenes/forge_trim.gd").preview(tower,kind)

func _cast_skins() -> Array:
	return VARIANTS

func _grove() -> void:
	var camera := Camera3D.new()
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 9.54 if kind == 57 else 7.6
	camera.position = Vector3(0,15,20)
	camera.look_at(UP*1.04)
	camera.current = true
	var sky := _sky
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color("#203442")
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("#cddcf2")
	sky.ambient_light_energy = 0.54
	camera.environment = sky
	var light := _sun
	add_child(light)
	light.rotation_degrees = Vector3(-48,-35,0)
	light.light_color = Color("#ffdfae")
	light.light_energy = 0.96
	light.shadow_enabled = true
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	light.directional_shadow_max_distance = 42
	light.shadow_opacity = 0.72
	add_child(_flash)
	_flash.omni_range = 6.0
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.scale = Vector3.ONE*18
	ground.material_override = _material("567d55",false)
	add_child(ground)
	var grove: Node3D = load("res://assets/frontier-live.gltf").instantiate()
	var tree: Node3D = grove.find_child("Gather_tree-0",true,false)
	var stone: Node3D = grove.find_child("Gather_rock-0",true,false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4856
	for i in 55:
		var pine := i < 23
		var item := (tree if pine else stone).duplicate() as Node3D
		add_child(item)
		item.visible = true
		var x := rng.randf_range(-11,11)
		var z := rng.randf_range(-9.8,-5.7)
		if i % 4 == 0:
			x = (1 if i%8 else -1)*rng.randf_range(8.7,11)
			z = rng.randf_range(-6,6)
		elif not pine and i%3 == 2:
			z = rng.randf_range(4.5,6.6)
		item.position = Vector3(x,-0.05,z)
		item.rotation.y = rng.randf()*TAU
		item.scale = Vector3.ONE * (rng.randf_range(0.55,1.05) if pine else rng.randf_range(0.18,0.5))
	grove.free()
	# One static mesh for the worn track, stray pebbles and meadow blades.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 1100:
		var x := rng.randf_range(-11,11)
		var z := rng.randf_range(-8,7)
		var p := Vector3(x,0.009,z)
		var bank := absf(z-0.47*sin(x*0.81))
		if bank < 2.65 and i%3 == 0:
			continue
		var h := rng.randf_range(0.05,0.24)
		var color := Color("78a053") if i%2 else Color("98b963")
		if bank < 2.65:
			h *= 0.19
			color = Color("7e9554") if i%2 else Color("466e49")
		for blade in 3:
			var axis := _dir(blade*2.08+x)
			surface.set_color(color)
			surface.add_vertex(p - axis*0.065)
			surface.add_vertex(p + axis*0.065)
			surface.add_vertex(p + UP*h + _dir(x+blade)*0.12 + NEAR*0.04)
	var grass := MeshInstance3D.new()
	grass.mesh = surface.commit()
	var foliage := StandardMaterial3D.new()
	foliage.vertex_color_use_as_albedo = true
	foliage.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	foliage.cull_mode = BaseMaterial3D.CULL_DISABLED
	grass.material_override = foliage
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grass)

func _material(color: String, unshaded: bool) -> StandardMaterial3D:
	var key := color + str(unshaded)
	if not _paint.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(color)
		mat.roughness = 1.0
		if unshaded:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_paint[key] = mat
	return _paint[key]

func _fx(mesh: Mesh, p: Vector3, extent: Vector3, color: String, glow := true, rot := Vector3.ZERO) -> MeshInstance3D:
	if _used >= _pool.size():
		var created := MeshInstance3D.new()
		add_child(created)
		created.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pool.append(created)
	var item := _pool[_used]
	_used += 1
	item.visible = true
	item.mesh = mesh
	item.material_override = _material(color,glow)
	item.transform = Transform3D(Basis.from_euler(rot).scaled_local(extent.max(Vector3.ONE*0.001)),p)
	return item

func _dir(angle: float) -> Vector3:
	return Vector3(cos(angle),0,sin(angle))

func _line(a: Vector3, b: Vector3, width: float, color: String) -> void:
	if a.distance_squared_to(b) < 0.0001:
		return
	var rod := _fx(_box,(a+b)*0.5,Vector3(width,width,a.distance_to(b)),color)
	rod.look_at(b,FORWARD if absf(a.direction_to(b).y)>0.98 else UP)

func _halo(p: Vector3, radius: float, color: String) -> void:
	_fx(_ring,p+UP*0.04,Vector3(radius,0.8,radius),color)

func _orb(p: Vector3, radius: float, color: String, glow := true) -> void:
	_fx(_ball,p,Vector3.ONE*radius,color,glow)

func _burst(p: Vector3, age: float, color: String) -> void:
	if age < 0.0 or age > 0.55:
		return
	var t := age/0.55
	for i in 14:
		var axis := _dir(i*2.4)
		var pos := p+axis*(0.2+t*(1.0+0.38*(i%3)))+UP*(0.12+t*(4.4+0.63*(i%5))-4.5*t*t)
		_fx(_spire,pos,Vector3(0.09,0.45,0.09)*(1.0-t),color,true,Vector3(0.83,i*2.4,t*4.4))

func _shine(p: Vector3, strength: float, color: String) -> void:
	_flash.position = p
	_flash.light_color = Color(color)
	_flash.light_energy = strength

func _arc(a: Vector3, b: Vector3, t: float) -> void:
	var start := a
	for i in range(1,14):
		var end := a.lerp(b, i/13.0)
		if i<13:
			end += Vector3(0.09*sin(i*7.9),0.29*sin(4.2*i+floorf(t*32.0)),0.13*cos(i*2.18+t*32))
		_line(start,end,0.126,"278dff")
		_line(start+NEAR*0.085,end+NEAR*0.085,0.068,SNOW)
		start = end

# Each frame can be reconstructed from its time alone, including after a restart.
func pose(t: float) -> void:
	_used = 0
	_flash.light_energy = 0.0
	if _payload:
		_payload.transform = _loaded
		_payload.show()
	for i in actors.size():
		_march(i,t)
	_perform(t)
	for i in range(_used,_pool.size()):
		_pool[i].visible = false

func _perform(t: float) -> void:
	match kind:
		19: _tesla(t)
		51,52,53,54,55: _frost(t)
		56: _snowball(t)
		57: _eruption(t)
		58: _odin(t)
		59: _collapse(t)
		60: _clock(t)

func _march(i: int, t: float) -> void:
	var a := actors[i]
	var lane: Vector2 = LANES[i]
	if kind == 19 and i == 0:
		lane.x += 1.1
	var walk := t
	var roll := 0.0
	var lift := 0.0
	var yaw := 2.26
	var size := 1.26 if i == 3 else 0.98
	var push := 0.0
	var z := lane.y
	match kind:
		51,53:
			if i == 0:
				walk -= clampf(t-1.35,0,1.66)
				if kind == 53:
					push = 0.86 * smoothstep(3.01,3.38,t)
					roll = -push * sin(clampf((t-3.01)*4.0,0,PI))
		52:
			var skid := clampf(t-1.35-i*0.49,0,1.32)
			if i < 4:
				push = -1.92*smoothstep(0,1.3,skid)
				roll = -0.88*sin(skid*PI/1.32)
				yaw += TAU*smoothstep(0,1.28,skid)
		54:
			var hit := 1.35 if i == 0 else 2.19
			if i < 4:
				push = smoothstep(hit,hit+0.29,t)*0.82
				roll = -0.66*sin(clampf((t-hit)*4.3,0,PI))
		55:
			var hit := 1.35 if i == 0 else 1.96 if i < 3 else 2.57
			var jump := clampf(t-hit,0,1.04)/1.04
			lift = 8.7*jump*(1-jump)
			roll = -TAU*jump
			push = 2.6*jump
			z *= 0.86
		56:
			if i == 0:
				var jump := clampf((t-2.85)/1.19,0,1)
				size *= 0.0 if t > 1.35 and t < 2.85 else 1.0
				if t >= 2.85:
					push = t-1.35+2.42+3.46*jump
					lift = 10*jump*(1-jump)
					roll = -TAU*jump
			elif i == 3:
				push = 1.4*smoothstep(2.85,3.5,t)
				roll = -1.42*smoothstep(2.85,3.25,t)
			else:
				z *= 1.27
		60:
			walk -= clampf(t-1.05,0,2.1)*0.91
	var p := Vector3(lane.x+1.35-walk+push,0,z)
	if kind == 57:
		var angle := i*TAU/6.0+0.25
		var wave := i%3
		var age := clampf((t-1.18-wave*0.96)/0.82,0,1)
		lift = 5.2*age*(1.0-age)
		p = _dir(angle)*(3.1+wave*1.12+0.47*(1.18+wave*0.96-walk)+age*1.52)
		yaw = PI*0.5-angle
		roll = 0.72*sin(age*PI)
	elif kind == 59:
		var k := clampf((t-1.18)/1.9,0,1)
		var offset := p-TARGET
		p = TARGET+offset.rotated(UP,k*TAU)*(1.0-k*k*k)*(1.0+sin(k*PI)*0.46)
		lift = k*(1.0+0.68*sin(i*1.8+t*4.4))
		roll = k*TAU
		size *= 1.0-k*k
	elif kind == 19 and i < 3 and t > 1.44 and t < 3.38:
		roll = 0.16*sin(t*53+i)
	var pivot: Node3D = a.root
	var shadow: Node3D = a.shadow
	size *= preload("res://scenes/bestiary/threat_roster.gd").FIELD_SCALE
	pivot.visible = size > 0.06
	shadow.visible = pivot.visible and lift < 0.9
	shadow.transform = a.base
	shadow.position += p
	var phase := walk*8.6+i
	pivot.position = p+UP*(size*(0.8+0.059*absf(sin(phase)))+lift)
	pivot.rotation.z = roll
	pivot.scale = Vector3.ONE*maxf(0.01,size)
	a.body.rotation.y = yaw
	# Seekable timeline. Use preview time even when the scene is paused.
	var look: Gaze = a.look
	look.advance(t,1.,Vector2(.29,.12),absf(roll)>.1)
	look.display(a.body)
	for key: String in a.joints:
		var info: Array = a.joints[key]
		var joint: Node3D = info[0]
		joint.transform = info[1]
		var side := 1 if key.ends_with("R") else -1
		var stride := sin(phase)*side
		if key.begins_with("Foot"):
			joint.position.z += 0.2*stride
			joint.position.y += 0.16*maxf(cos(phase)*side,0.0)
		elif key.begins_with("Hand"):
			joint.rotation.x += 0.65*stride
			joint.position.z -= 0.21*stride
			joint.position.y += minf(lift,0.84)

func _tesla(t: float) -> void:
	var coil := tower.position+UP*2.85
	_halo(station,7.16,"52dcff")
	if t < 0.4 or t > 3.44:
		return
	var charge := clampf(t-0.4,0.0,1.0)
	_shine(coil,2.1*charge,ICE)
	_fx(_ring,coil,Vector3.ONE*(0.58+0.13*charge),ICE,true,Vector3(0.36,0,t*6.6))
	var first: Vector3 = actors[0].root.position
	if t < 1.44:
		_arc(coil,first,t)
		return
	var upper: Vector3 = actors[1].root.position
	var lower: Vector3 = actors[2].root.position
	if fmod(t-1.44,0.55) < 0.43:
		_arc(coil,first,t)
		_arc(first,upper,t)
		_arc(upper,lower,t)
		_shine(upper,2.8,ICE)
		_burst(lower,fmod(t-1.44,0.55),ICE)

func _frost(t: float) -> void:
	var foot := Vector3.ZERO
	var aim := foot+UP*(0.23 if kind == 51 else 0.97)
	_launch_ice(t-1.66 if kind == 53 and t >= 1.66 else t, aim)
	var age := t-1.35
	if age < 0:
		return
	_burst(aim,age,SNOW)
	match kind:
		51:
			if age < 1.66:
				for i in 7:
					var v := _dir(i*TAU/7)*0.53
					_fx(_spire,foot+v+UP*0.37,Vector3(0.27,0.83,0.27),ICE,false,v.cross(UP))
				_halo(foot,0.85,ICE)
			_burst(foot,age-1.66,ICE)
		52:
			var scale := smoothstep(0,0.33,age)
			_fx(_ball,foot+UP*0.015,Vector3(3.12,0.08,2.66)*scale,"66bbeb")
			for i in 13:
				var v := _dir(i*5.45)*(0.65+i%5*0.36)
				_line(v+UP*0.12,v+UP*0.12+Vector3(0.56,0,-0.27)*scale,0.043,ICE)
		53:
			if age < 1.66:
				for i in 9:
					var v := _dir(i*TAU/9)*0.71
					var h := (2.12 if v.z < 0 else 1.04)+0.4*(i%2)
					_fx(_spire,v+UP*h*0.5,Vector3(0.5,h,0.5),"63d9ff",false,v.cross(UP)*0.34)
			_burst(aim,age-1.66,ICE)
			_burst(foot,age-1.7,SNOW)
		54:
			for i in [1,2,3]:
				var goal: Vector3 = actors[i].root.position
				var p := aim.lerp(goal,age/0.84)
				if age < 0.84:
					_icicle(p,goal-aim,0.68)
				else:
					_burst(goal,age-0.84,ICE)
		55:
			for i in 3:
				var dt := age-i*0.61
				var h := smoothstep(0,0.25,dt)*(1.0-smoothstep(0.62,1.04,dt))*2.52
				if h < 0.01:
					continue
				var base := FORWARD*i*1.83
				_burst(base,dt,SNOW)
				_fx(_spire,base+UP*h*0.5,Vector3(0.82,h,0.92),ICE,false,Vector3(0,0,-0.23))
				_line(base+NEAR*0.69,base+UP*h+FORWARD*0.26,0.064,SNOW)

func _icicle(p: Vector3, direction: Vector3, length: float) -> void:
	var dart := _fx(_spire,p,Vector3(0.21,length,0.21),ICE)
	dart.quaternion = Quaternion(UP,direction.normalized())
	_line(p-direction.normalized()*length,p,0.074,SNOW)

func _launch_ice(t: float, aim: Vector3) -> void:
	if t < 0.45:
		return
	var u := clampf((t-0.45)/0.9,0,1)
	var lob := kind == 52 or kind == 55
	var height := 2.02 if lob else 0.29
	var target := aim
	if kind == 51:
		# Stop the tip of the bolt at the runner's boot.
		target += Vector3(-0.88,0.43,0)
	var pos := _loaded.origin.lerp(target,u)+UP*(4.0*height*u*(1-u))
	var turn := smoothstep(0,0.33,u)
	var pitch := -1.4*u*u if lob else -0.22*u
	if kind == 51:
		pitch -= 0.42*u
	var facing := -PI/2 if kind in [51,54] else -2.52
	var orientation := Basis(UP,lerpf(tower.rotation.y,facing,turn))
	var extent := _loaded.basis.get_scale()
	if kind == 54:
		# The three fangs close together before fanning out behind the first orc.
		extent.x *= 1.0-0.8*turn
		extent.y *= 1.0-0.35*turn
	_payload.transform = Transform3D(Basis(NEAR,pitch)*orientation.scaled_local(extent),pos)
	if u < 1:
		for i in 6:
			var dust := fmod(2.7*u+i/6.0,1.0)
			var trail := Vector3(-1.21*dust,0.18*sin(i*8.3)-height*(1.0-2.0*u)*dust,0.21*cos(i*3.1))
			_fx(_spire,pos+trail,Vector3(0.048,0.19,0.048)*(1.0-dust)*turn,ICE,true,Vector3(0,0,i+u*5))
		_shine(pos,1.3,ICE)
		return
	if t < 3.01 and kind == 51:
		return
	_reload_ice(smoothstep(1.37,1.64,t) if kind == 53 else smoothstep(3.14,3.7,t))

func _reload_ice(reload: float) -> void:
	_payload.visible = reload > 0.0
	if _payload.visible:
		_payload.transform = Transform3D(_loaded.basis.scaled(Vector3.ONE*reload),_loaded.origin)

func _snowball(t: float) -> void:
	if t < 0.45:
		return
	var end := Vector3(2.45,0.98,0)
	if t >= 2.85:
		_reload_ice(smoothstep(3.34,3.87,t))
		_burst(end,t-2.85,SNOW)
		_burst(end*0.86,t-2.95,ICE)
		return
	var slope := clampf((t-0.45)/0.9,0,1)
	var caught := clampf((t-1.35)/1.5,0,1)
	var start_radius := 0.76*_loaded.basis.get_scale().x
	var growth := 0.53
	var radius := start_radius+caught*growth
	var travel := 2.45
	var p := _loaded.origin.lerp(UP*radius,slope)+FORWARD*travel*caught
	p.y += 0.64*slope*(1.0-slope)
	# Roll through the catch. Integrate distance / radius as the snow builds up.
	var spin := _loaded.origin.x*slope/start_radius - travel/growth*log(radius/start_radius)
	var basis := _loaded.basis.scaled(Vector3.ONE*radius/start_radius)
	_payload.transform = Transform3D(Basis(NEAR,spin)*basis,p)
	_fx(_ball,Vector3(p.x,0.03,0),Vector3(radius,0.035,radius),"458298")
	for i in 12:
		var dust := fmod(t*1.9+i/12.0,1.0)
		_orb(p+Vector3(-dust*1.44,dust*(1.0-dust)*2.1-radius,sin(i*12.1)*0.81),0.14*(1-dust),SNOW)
	if t < 1.35:
		return
	_burst(p,t-1.35,SNOW)

func _eruption(t: float) -> void:
	var vent := tower.position+UP*2.39
	for wave in 3:
		var u := (t-0.39-0.96*wave)/0.79
		if u < 0 or u > 1.44:
			continue
		var distance := 3.1+wave*1.12
		if u < 1:
			_shine(vent,3.8*(1-u),GOLD)
			_burst(vent,u*0.66,"ffb523")
			for i in 14:
				var p := _dir(i*TAU/14+wave*0.39)*distance*u
				p += UP*(2.39*(1-u)+6.74*u*(1-u))
				_orb(p,0.22,"e6350c")
				_orb(p+NEAR*0.10+UP*0.09,0.158,GOLD)
		else:
			var r := distance+(u-1)*1.14
			_halo(station,r,"ff4b11")
			_halo(station,r-0.18,"ffbb13")
			for i in 26:
				var h := (1.44-u)*(1.57+i%4*0.59)
				_fx(_spire,_dir(i*TAU/26)*r+UP*h*0.5,Vector3(0.24,h,0.24),"ff6823" if i%2 else GOLD)

func _odin(t: float) -> void:
	if t < 0.52 or t > 3.85:
		return
	var victim: Vector3 = actors[3].root.position
	var floor_point := Vector3(victim.x,0.09,victim.z)
	var age := t-0.52
	var step := mini(4,1+int(age/0.75))
	_halo(floor_point,1.43,PURPLE)
	for i in step:
		var mark := floor_point+_dir(i*PI*0.5+t*0.73)*1.44
		_fx(_box,mark,Vector3(0.26,0.18,0.26),GOLD,true,Vector3(0,t*3,0))
		_fx(_ring,tower.position+UP*(0.39+0.58*i),Vector3.ONE*1.13,PURPLE)
	if age < 0.45:
		return
	var width := step*(0.128+0.012*sin(t*21.0))
	_line(victim,victim+UP*7,width,PURPLE)
	_line(victim+NEAR*width*0.42,victim+NEAR*width*0.42+UP*7,width*0.56,SNOW)
	for i in 3:
		var point := victim+_dir(i*TAU/3+t*4)*(0.4+width)
		_line(point+UP*1.73,point+UP*7,0.054,GOLD)
	_shine(victim+UP,step*0.65,PURPLE)
	_burst(floor_point,fmod(age,0.75),PURPLE)

func _collapse(t: float) -> void:
	var center := TARGET+UP*1.31
	if t < 1.18:
		if t < 0.28:
			return
		var u := (t-0.28)/0.90
		var orb := (tower.position+Vector3(0.95,1.78,0)).lerp(center,u)+UP*(0.96*u*(1-u))
		_orb(orb,0.48,"382352")
		for i in 5:
			_orb(orb+Vector3(-0.15*i,0.13*sin(8*(t+0.17)+i*2.2),0),0.48*(0.5-i*0.075),SNOW)
		_shine(orb,1.8,"382352")
		return
	if t < 3.14:
		var size := smoothstep(1.18,1.58,t)*(1.0-smoothstep(2.85,3.14,t))*0.88
		_orb(center,1.04*size,"110c20")
		_shine(center+UP,3.4,PURPLE)
		for j in 3:
			var r := size*(1.13+0.35*j)
			_fx(_ring,center,Vector3(r,1.37,r),PURPLE if j != 1 else SNOW,true,Vector3(0.16,0,0.39))
		for i in 19:
			var u := fmod(t*0.97+i*0.76,1)
			var p := _dir(i*2.94+u*7.3)*size*(3.28-2.26*u)
			_orb(center+p+UP*(sin(t*5+i)*0.52),0.086+0.026*(i%3),GOLD if i%3==0 else PURPLE)
		return
	_burst(center,t-3.14,PURPLE)
	# A last horned helmet tumbles out of the empty sky.
	var fall := clampf((t-3.15)/0.72,0,1)
	var pos := TARGET+UP*(0.37+3.51*(1-fall*fall)+maxf(0,sin((t-3.87)*11))*0.28*fall)
	_orb(pos,0.52,"546282",false)
	_fx(_ring,pos-UP*0.12,Vector3(0.52,2.1,0.52),GOLD)
	for side: int in [-1,1]:
		var tip := pos+FORWARD*side*0.68+UP*0.14
		_line(pos,tip,0.20,"ffe7b0")
		_line(tip,tip+UP*0.41,0.14,"ffe7b0")

func _clock(t: float) -> void:
	var time := t-clampf(t-1.05,0,2.1)*0.91
	var radius := smoothstep(0.71,1.05,t)*(1-smoothstep(3.15,3.49,t))*3.57
	if radius > 0.05:
		var hub := TARGET+UP*0.052
		_halo(TARGET,radius,GOLD)
		for i in 12:
			var tick := _dir(i*TAU/12)*radius
			_line(hub+tick,hub+tick*0.88,0.13 if i%3==0 else 0.07,GOLD)
		_line(hub,hub+_dir(time*3.14)*radius*0.84,0.09,GOLD)
		_line(hub,hub+_dir(time*0.36)*radius*0.59,0.14,GOLD)
		_shine(hub+UP*2,1.3,GOLD)
	for i in 3:
		var u := clampf((time-0.27-i*0.23)/1.51,0,1)
		if u <= 0 or u >= 1:
			continue
		var offset := 1.62*(i-1)
		var p := Vector3(5.2-u*9.34,1.2+u*(1-u)*7.22,offset*(1-u))
		_orb(p,0.28,"565764",false)
		_fx(_ring,p,Vector3.ONE*0.35,GOLD,true,Vector3(0.58,0,0))
