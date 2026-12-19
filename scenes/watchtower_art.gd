extends RefCounted
## Low-poly wood kit: tiers reuse the same cut timber and roofless platform.
const HEIGHTS := [4.1,6.45]
const DARK := Color("#6a462f")
const OAK := Color("#986742")
const RUNG := Color("#ddb480")
const IRON := Color("#59615c")
const PANEL := Color("#658577")
const LIGHT := Color("#efbd73")
const PLANKS := [Color("#aa754a"),Color("#bd8958"),Color("#936542"),Color("#c59764")]

static func height(tier:int) -> float:
	return HEIGHTS[clampi(tier-1,0,1)]

static func _mat(color:Color, metal := .0, glow := .0) -> StandardMaterial3D:
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=color
	mat.roughness=.77
	mat.metallic=metal
	if glow>0:
		mat.emission_enabled=true
		mat.emission=color
		mat.emission_energy_multiplier=glow
	return mat

static func block(root:Node3D, at:Vector3, dimension:Vector3, material:Material) -> MeshInstance3D:
	var prop:=MeshInstance3D.new()
	var mesh:=BoxMesh.new()
	mesh.size=dimension
	prop.mesh=mesh
	prop.material_override=material
	root.add_child(prop)
	prop.position=at
	return prop

static func beam(root:Node3D, a:Vector3, b:Vector3, width:float, depth:float, paint:Material) -> MeshInstance3D:
	var n:=block(root,(a+b)*.5,Vector3(width,a.distance_to(b),depth),paint)
	n.basis=Basis(Quaternion(Vector3.UP,a.direction_to(b)))
	return n

static func make(tier:int) -> Node3D:
	var root:=Node3D.new()
	root.name="Watchtower_II" if tier==2 else "Watchtower_I"
	var H:=height(tier)
	var leg:=_mat(OAK)
	var brace:=_mat(DARK)
	var ash:=_mat(RUNG)
	var peg:=_mat(IRON,.24)
	var banner:=_mat(PANEL)
	var gold:=_mat(LIGHT,.23,.15)
	var stone:=_mat(Color("#7c8175"))
	var boards:Array[Material]=[]
	for tone in PLANKS: boards.append(_mat(tone))
	for x in [-1,1]:
		for z in [-1,1]:
			var foot:=Vector3(float(x),.12,float(z))
			var peak:=Vector3(x*.95,H+.66,z*.91)
			var footing:=block(root,Vector3(foot.x,.105,foot.z),Vector3(.51,.21,.56),stone)
			footing.rotation.y=float(x*z)*.17
			var post:=beam(root,foot,peak,.245,.242,leg)
			post.rotation.y=x*z*.041
			block(root,Vector3(peak.x,H+.61,peak.z),Vector3(.319,.11,.327),brace)
			for p in [1.32,H-.39]:
				block(root,Vector3(lerpf(foot.x,peak.x,p/H),p,lerpf(foot.z,peak.z,p/H)),Vector3(.28,.11,.27),peg)
	for z in [-1,1]:
		for elevation in [1.44,H-.18]:
			block(root,Vector3(0,elevation,z*.92),Vector3(2.12,.18,.20),leg)
		if z>0:
			beam(root,Vector3(-.96,1.52,z*.96),Vector3(.99,H-.22,z*.92),.15,.145,brace)
			beam(root,Vector3(.94,1.52,z*.95),Vector3(-.96,H-.21,z*.92),.15,.145,leg)
	for x in [-1,1]:
		for elevation in [1.44,H-.18]:
			block(root,Vector3(x*.96,elevation,0),Vector3(.19,.168,2.1),leg)
		beam(root,Vector3(x*.99,.28,.97),Vector3(x*.94,H-.22,-.91),.144,.146,brace)
		if tier==2:
			block(root,Vector3(x*.96,3.55,0),Vector3(.17,.18,2.09),leg)
			beam(root,Vector3(x*.94,3.54,.9),Vector3(x*.94,H-.12,-.91),.13,.137,leg)
		block(root,Vector3(x*.96,H+.58,.019),Vector3(.17,.145,2.13),boards[0])
		for z in [-.63,-.25,.25,.64]:
			block(root,Vector3(x*.96,H+.31,z),Vector3(.087,.48,.095),brace)
	block(root,Vector3(0,H+.58,.93),Vector3(2.04,.148,.17),boards[1])
	for x in [-.64,-.25,.25,.64]:
		block(root,Vector3(x,H+.29,.93),Vector3(.087,.47,.091),brace)
	for k in range(8):
		var x:float=(k-3.5)*.277
		block(root,Vector3(x,H-.085,0),Vector3(.269,.17,2.17 + .02*sin(k*2.7)),boards[k%4])
	# Ladder has its own ash colour and two raised rails framing the gap.
	for x in [-.37,.37]:
		beam(root,Vector3(x,.12,-1.69),Vector3(x,H+.23,-1.18),.124,.142,ash)
		var pin:=block(root,Vector3(x,H-.16,-1.18),Vector3(.151,.17,.164),peg)
		pin.rotation.x=-.07
	for i in range(floori(H/.29)):
		var h:=.22+float(i)*.29
		block(root,Vector3(0,h,lerpf(-1.69,-1.18,h/(H+.23))),Vector3(.78,.089,.133),ash)
	for x in [-.73,.73]:
		block(root,Vector3(x,H+.56,-.92),Vector3(.34,.132,.16),leg)
	# Small sea-green sign under the top rung, not a decorative house roof.
	var sign:=block(root,Vector3(.66,H-.44,-1.0),Vector3(.35,.52,.06),banner)
	sign.rotation.z=.045
	var tally:=block(root,Vector3(.66,H-.39,-1.045),Vector3(.12,.12,.02),gold)
	tally.rotation.z=PI*.25
	if tier==2: block(root,Vector3(.66,H-.55,-1.043),Vector3(.14,.041,.022),gold)
	return root

static func scout_kit(parent: Node3D) -> Node3D:
	# A sea-green round shield and a short brass spyglass distinguish the scout
	# from the field crew, without replacing the existing Viking face/rig.
	var sash:=Node3D.new()
	parent.add_child(sash)
	var shield:=CylinderMesh.new()
	shield.top_radius=.355
	shield.bottom_radius=.355
	shield.height=.10
	shield.radial_segments=12
	var prop:=MeshInstance3D.new()
	prop.mesh=shield
	prop.material_override=_mat(PANEL)
	sash.add_child(prop)
	prop.rotation.x=PI*.5
	prop.position=Vector3(0,.84,.39)
	block(sash,Vector3(0,.84,.454),Vector3(.12,.12,.07),_mat(LIGHT,.35))
	var hand:Node3D=parent.find_child("HandR*",true,false)
	if hand:
		var scope:=block(hand,Vector3(.0,.06,-.18),Vector3(.16,.16,.34),_mat(LIGHT,.38))
		block(scope,Vector3(0,0,-.17),Vector3(.195,.194,.08),_mat(IRON,.4))
	return sash
