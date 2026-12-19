extends Node3D
## Stage hardware near the four real arrival points; no fake units.
const Tide = preload("res://scenes/orc_tide.gd")
const FLAGS := [Color("#8ec9e9"),Color("#e7a767"),Color("#ce8be4"),Color("#c1d479")]
var g: Node3D
var stones: Array[Mesh] = []
var glyphs: Array[MeshInstance3D] = []
var braziers: Array[MeshInstance3D] = []
var sector_posts := [Vector2(-8,-6),Vector2(-8,10),Vector2(8,-6),Vector2(8,10)]

func setup(game: Node3D) -> void:
	g=game
	if DisplayServer.get_name()=="headless": return
	for c in [Color("#4b5662"),Color("#5e676a"),Color("#687076")]:
		var rock:=BoxMesh.new()
		rock.material=_mat(c)
		stones.append(rock)
	for i in range(4):
		_arch(i)
	for i in range(4):
		var inside: Vector2=sector_posts[i]
		var rig:=Node3D.new()
		add_child(rig)
		rig.position=_world(inside,1.55)
		rig.rotation.y=PI if i in [1,3] else 0
		_brazier(rig,Color("#ffc276"))
		var pole:=BoxMesh.new()
		pole.size=Vector3(.09,3.8,.09)
		pole.material=_mat(Color("#573d35"))
		_add(rig,pole,Vector3(0,1.08,0))
		var panel:=PlaneMesh.new()
		panel.size=Vector2(.94,1.32)
		panel.orientation=PlaneMesh.FACE_Z
		var cloth:=_mat(Color("#2a7776") if i in [0,3] else Color("#4b6685"))
		cloth.cull_mode=BaseMaterial3D.CULL_DISABLED
		panel.material=cloth
		_add(rig,panel,Vector3(0,2.08,.12))
		var rune:=BoxMesh.new()
		rune.size=Vector3(.35,.34,.037)
		rune.material=_mat(Color("#daa86d"))
		_add(rig,rune,Vector3(0,2.06,.143)).rotation.z=PI*.25

func _world(at: Vector2,lift: float) -> Vector3:
	return Vector3(at.x,g.ground(at)+lift,at.y)

func _mat(c: Color,glow := false) -> StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=c
	m.roughness=.92
	if glow:
		m.emission_enabled=true
		m.emission=c
		m.emission_energy_multiplier=.71
	return m

func _add(root: Node3D,mesh: Mesh,point: Vector3) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	root.add_child(node)
	node.position=point
	return node

func _arch(i: int) -> void:
	var direction: Vector2=Tide.DIRECTIONS[i]
	var p: Vector2=Tide.ORIGINS[i]
	var root:=Node3D.new()
	add_child(root)
	root.position=_world(p,.08)
	root.rotation.y=atan2(direction.x,direction.y)
	for sign_side in [-1,1]:
		for j in range(4):
			var pos:=Vector3(float(sign_side)*(3.22-.12*j),.40+j*.65,0)
			var piece:=_add(root,stones[(i+j)%3],pos)
			piece.scale=Vector3(1.02-.085*j,.72,.95-.12*j)
			piece.rotation=Vector3(.08*cos(j*2.9),.24*sin(i+j),float(sign_side)*(-.09+j*.027))
		var lamp:=CylinderMesh.new()
		lamp.radial_segments=7
		lamp.height=.28
		lamp.top_radius=.20
		lamp.bottom_radius=.12
		lamp.material=_mat(FLAGS[i],true)
		var fire:=_add(root,lamp,Vector3(float(sign_side)*3.16,2.87,.35))
		fire.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for j in range(5):
		var piece:=_add(root,stones[(i+j)%3],Vector3((j-2.0)*1.03,3.30+sin(j*PI*.25)*.46,0))
		piece.scale=Vector3(1.13,.70,.70)
		piece.rotation.z=(2.0-j)*.16
	var plate:=BoxMesh.new()
	plate.size=Vector3(.50,.50,.30)
	plate.material=_mat(FLAGS[i],true)
	var crest:=_add(root,plate,Vector3(0,3.92,.17))
	crest.rotation.z=PI*.25
	glyphs.append(crest)

func _brazier(root: Node3D,color: Color) -> void:
	var basin:=CylinderMesh.new()
	basin.radial_segments=8
	basin.top_radius=.44
	basin.bottom_radius=.29
	basin.height=.29
	basin.material=_mat(Color("#3a3540"))
	_add(root,basin,Vector3(0,0,0))
	var flame:=PrismMesh.new()
	flame.size=Vector3(.36,.58,.29)
	flame.material=_mat(color,true)
	var node:=_add(root,flame,Vector3(0,.35,0))
	node.rotation.z=.13
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	braziers.append(node)

func tick(time: float,active: Dictionary) -> void:
	for i in range(glyphs.size()):
		var amount:=1.0+.10*sin(time*5.0+i)
		glyphs[i].scale=Vector3.ONE*(amount if active.has(i) else .68)
		braziers[i].scale.y=.91+.16*sin(time*8.6+i*1.4)+.09*sin(time*13.4+i)
