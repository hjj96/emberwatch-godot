extends RefCounted
## The Warlord already owns arrival, fury and defeat. Read those states here
## so an early wave, a long defence or a paused draft cannot move the eclipse.
const EMBERS := 48
var phase := Vector2.ZERO # x: eclipse, y: fury
var sparks: MultiMeshInstance3D
var crown: MeshInstance3D
var _ink: ShaderMaterial
var _last := -1.0
var _active := false
var _fury_at := -5.0

func sample(g: Node3D) -> void:
	var leader: RefCounted=g.arcade_horde.warlord
	var boss: Dictionary=leader.boss
	var present:bool=not boss.is_empty() and boss.hp>0
	var now: float=g.now
	var dt:=maxf(0.,now-_last) if _last>=0. else 0.
	_last=now
	if not present and phase==Vector2.ZERO and not _active: return
	phase.x=move_toward(phase.x,1. if present else 0.,dt/(4.8 if present else 3.2))
	var furious: bool=present and leader.furious
	if furious and phase.y==0.: _fury_at=now
	phase.y=move_toward(phase.y,1. if furious else 0.,dt/(.81 if furious else 1.8))
	_active=present
	if not present:
		if sparks: sparks.hide()
		return
	if DisplayServer.get_name()=="headless": return
	if not sparks: _build(g)
	sparks.global_position=boss.node.global_position
	sparks.visible=true
	crown.visible=boss.parts.has("HeadPivot")
	if crown.visible: crown.sample(boss.parts.HeadPivot[0],now,phase.y)
	_ink.set_shader_parameter("clock",now)
	_ink.set_shader_parameter("phase",phase)
	_ink.set_shader_parameter("surge",1.-smoothstep(.0,1.17,now-_fury_at) if furious else 0.)

func _build(g: Node3D) -> void:
	sparks=MultiMeshInstance3D.new()
	sparks.name="WarlordEmbers"
	sparks.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.mesh=QuadMesh.new()
	batch.instance_count=EMBERS
	for i in EMBERS: batch.set_instance_transform(i,Transform3D.IDENTITY)
	sparks.multimesh=batch
	sparks.custom_aabb=AABB(Vector3(-3.,-.3,-3.),Vector3(6.,4.8,6.))
	_ink=ShaderMaterial.new()
	_ink.shader=preload("res://scenes/warlord_embers.gdshader")
	sparks.material_override=_ink
	g.add_child(sparks)
	crown=preload("res://scenes/warlord_crown.gd").new()
	sparks.add_child(crown)
	crown.build()
