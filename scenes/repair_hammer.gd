extends RefCounted
## One prop per player. Both Frontier rigs have a fist at the HandR origin
## and a separate PalmR socket containing the axe and any equipped weapon.
const BEVELS = preload("res://scenes/structure_bevels.gd")
const PLATFORM = preload("res://scenes/forge_platform.gd")
const REPAIR_FX = preload("res://scenes/repair_effects.gd")
const FACE := Vector3(0,.82,.39)
var hammer: MeshInstance3D
var palm: Node3D
var _palm_visible := true
var _before := {}
var _applied := {}

static func _mesh() -> ArrayMesh:
	# A single vertex-painted surface, with the same chamfers and metals as
	# the platform. Positive Z is the striking end in the sculpt's frame.
	var batch := BEVELS.Batch.new()
	var brass := PLATFORM.BRASS
	var steel := Color("9bb2c2")
	var iron := Color("283649")
	var plain := Basis.IDENTITY
	batch.box(Vector3(0,.12,0),plain,Vector3(.069,.57,.069),Color("ad5929"))
	batch.box(Vector3(0,-.415,0),plain,Vector3(.089,.05,.089),brass)
	batch.box(Vector3(0,.46,0),plain,Vector3(.10,.12,.10),iron)
	batch.box(Vector3(0,.39,0),plain,Vector3(.11,.032,.11),brass)
	var center := Vector3(0,.73,0)
	batch.box(center,plain,Vector3(.19,.178,.30),PLATFORM.IRON)
	for side: float in [-1.0,1.0]:
		batch.box(center+Vector3(0,0,.199*side),plain,Vector3(.202,.19,.038),brass)
		batch.box(center+Vector3(0,0,.281*side),plain,Vector3(.166,.156,.051),iron)
		batch.box(center+Vector3(0,0,.35*side),plain,Vector3(.20,.187,.055),steel)
		var pin := center+Vector3(.19*side,0,0)
		batch.box(pin,Basis(Vector3.RIGHT,PI*.25),Vector3(.025,.079,.079),brass)
		batch.box(pin+Vector3(.025*side,0,0),plain,Vector3(.012,.029,.029),iron)
	batch.box(center+Vector3(0,.18,0),plain,Vector3(.086,.024,.086),brass)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = .62
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,batch.arrays())
	mesh.surface_set_material(0,paint)
	return mesh

# Capture the latest underlying animation, even if the view is drawn twice
# for one tick. Only restore a joint if it still carries our last pose.
func _pose(joint: Node3D, at: Vector3, angles: Vector3) -> void:
	if not _applied.has(joint) or not joint.transform.is_equal_approx(_applied[joint]):
		_before[joint] = joint.transform
	joint.transform = Transform3D(Basis.from_euler(angles),at)
	_applied[joint] = joint.transform

func update(game: Node3D, row: Dictionary, phase: float, guest := false) -> void:
	var parts: Dictionary = game.crew.parts if guest else game.motion_keys
	var actor: Node3D = game.crew.model if guest else game.actor
	if not is_instance_valid(actor) or parts.is_empty() or row.is_empty():
		stop(game)
		return
	var hand: Node3D = parts.HandR[0]
	if not is_instance_valid(hammer):
		palm = hand.find_child("PalmR*",true,false)
		hammer = MeshInstance3D.new()
		hammer.name = "RepairHammer"
		hammer.mesh = _mesh()
		hammer.hide()
		hand.add_child(hammer)
	if not hammer.visible:
		_palm_visible = palm.visible
		palm.hide()
		hammer.show()

	# The imported Scene turns the positive-Z sculpture through PI. Face
	# the contact with the right shoulder, without steering the camera.
	var target := REPAIR_FX.contact(game,row,guest)
	var delta := target-actor.global_position
	var distance := Vector2(delta.x,delta.z).length()
	var yaw := atan2(-delta.x,-delta.z)+asin(clampf(.51/maxf(distance,.65),0.0,1.0))
	_pose(actor,actor.position,Vector3(actor.rotation.x,yaw,actor.rotation.z))
	var point := hand.get_parent_node_3d().to_local(target)
	# Beyond arm's reach keep the fist by the shoulder, never stretch the
	# tool to the full service radius. The sparks stay on the structure.
	point = point.clamp(Vector3(-.72,.76,.38),Vector3(-.53,1.38,1.60))
	var impact := Vector3(1.05-.29*smoothstep(.78,1.29,point.y),.21,.04)
	var grip := point-Basis.from_euler(impact)*FACE

	# A long lift, accelerating downstroke, short hold at 60% and rebound.
	# The torso follows the impact a fraction later than the wrist.
	var fall := clampf((phase-.31)/.29,0.0,1.0)
	var draw := smoothstep(0,.31,phase)*(1.0-fall*fall)
	var hit := fall*fall*(1.0-smoothstep(.63,1.0,phase))
	var recoil := sin(PI*smoothstep(.63,.86,phase))
	var lean := smoothstep(.42,.65,phase)*(1.0-smoothstep(.65,1.0,phase))
	var ready: Vector3 = parts.HandR[1]+Vector3(-.03,.12,.10)
	var wrist := ready.lerp(grip,hit)+Vector3(-.13,.53,-.25)*draw
	wrist += Vector3(0,.09*recoil,.18*sin(PI*fall*fall)-.06*recoil)
	var angles := Vector3(.10,.15,.13).lerp(impact,hit)+Vector3(-1.32,-.13,.05)*draw
	angles.x -= .24*recoil
	_pose(hand,wrist,angles)

	var twist := .23*hit-.20*draw
	_pose(parts.BodyPivot[0],parts.BodyPivot[1]+Vector3(-.055*lean,.04*draw-.11*lean,.12*lean),
		parts.BodyPivot[2]+Vector3(.29*lean-.15*draw,twist,.06*lean-.05*draw))
	_pose(parts.HeadPivot[0],parts.HeadPivot[1],
		parts.HeadPivot[2]+Vector3(.13+.12*draw-.16*lean,-twist-.17,-.05*lean))
	_pose(parts.HandL[0],parts.HandL[1]+Vector3(.05*draw,.20*draw-.06*lean,.28*draw-.19*hit),
		parts.HandL[2]+Vector3(-.56*draw+.26*hit,.08*hit,-.22*draw))

func face_position() -> Vector3:
	return hammer.to_global(FACE) if is_instance_valid(hammer) else Vector3.INF

func stop(_game: Node3D) -> void:
	if is_instance_valid(hammer) and hammer.visible:
		hammer.hide()
		palm.visible = _palm_visible
	for joint in _before:
		if is_instance_valid(joint) and joint.transform.is_equal_approx(_applied[joint]):
			joint.transform = _before[joint]
	_before.clear()
	_applied.clear()
