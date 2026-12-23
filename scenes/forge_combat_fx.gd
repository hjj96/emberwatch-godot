extends Node3D
## Short-lived world effects. Gameplay runs on the siege clock independently.
const LIMIT := 210
var combat: Node3D
var visible_fx := false
var paints := {}
var sphere := SphereMesh.new()
var box := BoxMesh.new()
var hoop := TorusMesh.new()
var spike := CylinderMesh.new()

func setup(layer: Node3D) -> void:
	combat = layer
	visible_fx = DisplayServer.get_name() != "headless"
	sphere.radius = .5
	sphere.height = 1.0
	sphere.radial_segments = 8
	sphere.rings = 4
	hoop.inner_radius = .96
	hoop.outer_radius = 1.04
	hoop.rings = 24
	hoop.ring_segments = 5
	spike.top_radius = 0.02
	spike.bottom_radius = .47
	spike.height = 1.0
	spike.radial_segments = 5

func clear() -> void:
	for child in get_children():
		child.hide()
		child.queue_free()

func _at(p: Vector2, height: float) -> Vector3:
	return combat.battle._world(p,height)

func _create(mesh: Mesh, p: Vector3, size: Vector3, tone: Color, glow := true) -> MeshInstance3D:
	if not visible_fx or get_child_count() >= LIMIT:
		return null
	var key := tone.to_html()+str(glow)
	if not paints.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = tone
		if glow: m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paints[key] = m
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = paints[key]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.position = p
	node.scale = size
	return node

func _fade(node: Node3D, age: float) -> void:
	if not is_instance_valid(node): return
	var t := node.create_tween()
	t.tween_property(node,"scale",node.scale*.04,age).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	t.tween_callback(node.queue_free)

func beam(a: Vector3,b: Vector3,tone: Color,width: float,age: float) -> void:
	if a.distance_squared_to(b)<.001: return
	var node := _create(box,(a+b)*.5,Vector3(width,width,a.distance_to(b)),tone)
	if not node: return
	var up := Vector3.RIGHT if absf(a.direction_to(b).dot(Vector3.UP))>.97 else Vector3.UP
	var size := node.scale
	node.look_at(b,up)
	node.scale = size
	var t := node.create_tween()
	t.tween_property(node,"scale",Vector3(.007,.007,size.z),age).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(node.queue_free)

func projectile(a: Vector3,b: Vector3,age: float,delay: float,tone: Color,radius: float,arc: float) -> void:
	var model := _create(sphere,a,Vector3.ONE*radius*2.0,tone)
	if model: _fly(model,a,b,age,delay,arc)

func payload(row: Dictionary,a: Vector3,b: Vector3,age: float,delay: float,arc: float) -> void:
	if not visible_fx: return
	var original: Node3D = row.node.get_node_or_null("Payload")
	if not original:
		projectile(a,b,age,delay,Color("#9be2fc"),.56,arc)
		return
	var model: Node3D = original.duplicate(0)
	add_child(model)
	model.position = a
	model.scale *= 1.12
	model.rotation.y = row.node.rotation.y
	_fly(model,a,b,age,delay,arc)

func _fly(model: Node3D,a: Vector3,b: Vector3,age: float,delay: float,arc: float) -> void:
	var tween := model.create_tween()
	if delay > 0.0:
		model.hide()
		tween.tween_interval(delay)
		tween.tween_callback(model.show)
	tween.tween_method(func(t:float): model.position = a.lerp(b,t)+Vector3.UP*(sin(t*PI)*arc),0.0,1.0,age)
	tween.tween_callback(model.queue_free)

func circle(at: Vector2,radius: float,tone: Color,life: float) -> void:
	var width := maxf(.4,radius)
	var node := _create(hoop,_at(at,.1),Vector3(width,.58,width),tone)
	if not node: return
	node.rotation.y = .37
	var t := node.create_tween()
	t.tween_property(node,"scale",Vector3(width*1.08,.04,width*1.08),life)
	t.tween_callback(node.queue_free)

func burst(at: Vector2,radius: float,tone: Color,major: bool) -> void:
	if not visible_fx: return
	var width := maxf(.55,radius)
	circle(at,width,tone,.57 if major else .32)
	var count := 12 if major else 5
	for i in count:
		var theta := TAU*i/count
		var point := at + Vector2.from_angle(theta)*width*.36
		var size := .16 + .10*(i%3)
		var chip := _create(spike if major else box,_at(point,.6),Vector3(size,size*3,size),tone)
		if not chip: continue
		var exit := point+Vector2.from_angle(theta)*width*.72
		var t := chip.create_tween().set_parallel(true)
		t.tween_property(chip,"position",_at(exit,.2+size*(3 if major else 1)),.37).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		t.tween_property(chip,"rotation",Vector3(theta,.3,theta*.71),.38)
		t.chain().tween_callback(chip.queue_free)

func gravity(at: Vector2,radius: float,tone: Color) -> void:
	circle(at,radius,tone,.85)
	_fade(_create(sphere,_at(at,1.0),Vector3.ONE*radius*.52,Color("#211329")),.72)
	for i in 7:
		var from := at+Vector2.from_angle(i*TAU/7)*radius
		projectile(_at(from,.27),_at(at,1.1),.6,.02*i,tone,.18,.45)

func stone(at: Vector2,tone: Color) -> void:
	var node := _create(box,_at(at,1.15),Vector3(1.0,2.4,.84),Color("#67627e"),false)
	if not node: return
	circle(at,1.1,tone,1.18)
	var tween := node.create_tween()
	tween.tween_interval(.83)
	tween.tween_property(node,"rotation:z",1.46,.32)
	tween.tween_callback(node.queue_free)

func warning(from: Vector2,to: Vector2,tone: Color,age: float,id: int) -> void:
	var a := _at(from,.16)
	var b := _at(to,.16)
	beam(a,b,tone,.07,age)
	if id == 65:
		var sun := _at(from+from.direction_to(to)*2.1,4.7)
		_fade(_create(sphere,sun,Vector3.ONE*1.54,Color("#ffb021")),age+.58)
		var disk := _create(sphere,sun+Vector3(.03,0,.2),Vector3.ONE*1.33,Color("#1b1529"))
		if disk:
			disk.scale *= .3
			var t := disk.create_tween()
			t.tween_property(disk,"scale",Vector3.ONE*1.33,age*.86)
			t.tween_interval(.61)
			t.tween_callback(disk.queue_free)
	if id == 64:
		var point := from.lerp(to,.20)
		circle(point,1.65,tone,age+.6)
		_tentacle(point,to,age)

func _tentacle(root: Vector2,tip: Vector2,age: float) -> void:
	if not visible_fx: return
	var group := Node3D.new()
	add_child(group)
	var a := _at(root,.12)
	var b := _at(root.lerp(tip,.28),6.1)
	var c := _at(root.lerp(tip,.54),6.8)
	var d := _at(root.lerp(tip,.65),3.7)
	var last := a
	var parts: Array[Node3D] = []
	for n in range(1,19):
		var u := n/18.0
		var point := a.bezier_interpolate(b,c,d,u)
		var girth := lerpf(1.34,.29,u)
		var part := _create(sphere,last.lerp(point,.62),Vector3(girth,girth,maxf(girth,point.distance_to(last)+girth*.35)),Color("#339d81"),false)
		if part:
			var size := part.scale
			part.look_at(point, Vector3.FORWARD if absf(last.direction_to(point).dot(Vector3.UP))>.97 else Vector3.UP)
			part.scale = size
			part.reparent(group)
			parts.append(part)
		last = point
	var t := group.create_tween()
	t.tween_method(func(k: float):
		for n in parts.size():
			var u := (n+1)/18.0
			var rise := a.bezier_interpolate(b,c,d,u)
			var ground := _at(root.lerp(tip,u),.37)
			parts[n].global_position = rise.lerp(ground,k) if k >= 0 else a.lerp(rise,1.0+k)
	,-1.0,0.0,age*.65)
	t.tween_method(func(k: float):
		for n in parts.size():
			var u := (n+1)/18.0
			parts[n].global_position = a.bezier_interpolate(b,c,d,u).lerp(_at(root.lerp(tip,u),.37),k)
	,0.0,1.0,age*.35)
	t.tween_interval(.32)
	t.tween_callback(group.queue_free)

func line_attack(s: Dictionary) -> void:
	if not visible_fx: return
	var from: Vector2 = s.origin
	var to: Vector2 = s.aim
	var tone: Color = s.tone
	var kind: String = s.draw
	var a: Vector3 = s.get("muzzle",_at(from,.62))
	var b := _at(to,.64)
	match kind:
		"eclipse":
			beam(a,b,Color("#ff6f20"),1.14,.67)
			beam(a+Vector3.UP*.15,b+Vector3.UP*.15,Color("#fff5a8"),.53,.61)
		"horn","aftershock","ridge","mill","jet","dragon","hydra","toxic_wave","kraken":
			var count := 11 if kind in ["horn","aftershock"] else 7
			for i in count:
				var p := from.lerp(to,(i+.6)/count)
				if kind == "horn":
					circle(p,1.17,Color("#ffc96b"),.34)
					_fade(_create(box,_at(p,.08),Vector3(.56,.23,1.2),Color("#5e301f"),false),.86)
				var height := 1.8 if kind in ["aftershock","ridge","horn"] else .75
				var node := _create(spike,_at(p,height*.42),Vector3(.8,height+(i%3)*.33,.75),tone)
				_fade(node,.68 if kind != "kraken" else .5)
			if kind not in ["kraken","ridge","aftershock","horn"]:
				beam(a,b,tone,.51,.31)
		"ship","snowball","wheel","cyclone":
			if kind != "ship": projectile(a,b,.38,0.0,tone,.48,.12)
			burst(to,float(s.radius),tone,kind != "ship")
		_:
			beam(a,b,tone,.22,.33)

func mushroom(at: Vector2,radius: float,tone: Color) -> void:
	if not visible_fx: return
	burst(at,radius,tone,true)
	var trunk := _create(spike,_at(at,1.58),Vector3(1.34,3.8,1.34),Color("#ae55e9"))
	_fade(trunk,1.26)
	for i in 9:
		var theta := TAU*i/9.0
		var point := at + Vector2.from_angle(theta)*1.21
		_fade(_create(sphere,_at(point,3.6),Vector3(1.72,1.93,1.72),tone),1.26)
	_fade(_create(sphere,_at(at,4.2),Vector3(3.2,1.88,3.2),Color("#ecabff")),1.24)
