extends Node3D
## Presentation of the authoritative spawn queue; never delays or changes arrivals.
const LEAD := .74
const WAKE := .92
const CURTAIN := preload("res://scenes/rift_curtain.gdshader")
var raid: Node3D
var g: Node3D
var slots: Array[Dictionary]=[]
var arrived := {}
var charge_index := -1

func setup(live_raid: Node3D, live: Node3D) -> void:
	raid=live_raid
	g=live
	for p in g.data.meta.portals:
		var tint:=Color.from_string(str(p.get("color","")),Color("#a77ee9")).lerp(Color("#9c68d5"),.24)
		var base:=Node3D.new()
		base.name="RaidRift_"+str(p.id)
		var at:=Vector2(p.x,p.z)
		base.position=Vector3(at.x,g.ground(at)+.05,at.y)
		base.rotation.y=atan2(-at.x,-at.y)
		add_child(base)
		var face:=MeshInstance3D.new()
		var card:=QuadMesh.new()
		card.size=Vector2(3.55,3.98)
		face.mesh=card
		face.position.y=1.89
		var material:=ShaderMaterial.new()
		material.shader=CURTAIN
		material.set_shader_parameter("tint",tint)
		face.material_override=material
		face.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		base.add_child(face)
		var sweep:=MeshInstance3D.new()
		var ring:=TorusMesh.new()
		ring.inner_radius=.91
		ring.outer_radius=1.0
		ring.rings=32
		ring.ring_segments=8
		sweep.mesh=ring
		sweep.position.y=.12
		sweep.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var glow:=StandardMaterial3D.new()
		glow.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		sweep.material_override=glow
		base.add_child(sweep)
		base.hide()
		slots.append({"base":base,"face":material,"sweep":sweep,"glow":glow,"tint":tint,"phase":"idle"})

func relocate(points: Array) -> void:
	for i in range(points.size()):
		var at: Vector2=points[i]
		var base: Node3D=slots[i].base
		base.position=Vector3(at.x,g.ground(at)+.05,at.y)
		var direction: Vector2=preload("res://scenes/orc_tide.gd").DIRECTIONS[i]
		base.rotation.y=atan2(-direction.x,-direction.y)

func reset() -> void:
	arrived.clear()
	charge_index=-1
	for slot in slots:
		slot.base.hide()
		slot.phase="idle"

func first_arrival(index: int, elapsed: float) -> void:
	if not arrived.has(index): arrived[index]=elapsed

func _smooth(value: float) -> float:
	var t:=clampf(value,0.0,1.0)
	return t*t*(3.0-2.0*t)

func tick() -> void:
	if raid.phase!="wave":
		if not arrived.is_empty() or charge_index>=0: reset()
		return
	charge_index=-1
	var aperture:=0.0
	if raid.spawn_index<raid.opening.queue.size() and raid.enemies.size()<int(raid.opening.cap):
		var next: Dictionary=raid.opening.queue[raid.spawn_index]
		var due:=float(next.startAt)+float(raid.departure_delay)
		var left: float=due-raid.elapsed
		var index:=int(next.portal)
		if left>=-.00001 and left<=LEAD and not arrived.has(index):
			charge_index=index
			var span:=maxf(.12,minf(LEAD,due))
			aperture=.045+.89*_smooth(1.0-left/span)
	for i in slots.size():
		var slot: Dictionary=slots[i]
		var age: float=raid.elapsed-float(arrived.get(i,-100.0))
		var opened:=arrived.has(i)
		var crest:=opened and age<WAKE
		var phase: String="surge" if crest else "open" if opened else "charge" if charge_index==i else "idle"
		slot.phase=phase
		if phase=="idle":
			slot.base.hide()
			continue
		var power:=1.0-_smooth(age/WAKE) if crest else 0.0
		var face: ShaderMaterial=slot.face
		face.set_shader_parameter("aperture",1.0 if opened else aperture)
		face.set_shader_parameter("surge",power)
		face.set_shader_parameter("clock_sec",raid.elapsed)
		slot.base.scale.x=1.84 if g.fort_test and g.fort_test.orc_tide else 1.0
		slot.base.show()
		slot.sweep.visible=crest
		if crest:
			var radius:=1.35+2.55*(1.0-power)
			slot.sweep.scale=Vector3(radius,.25,radius)
			var color: Color=slot.tint
			slot.glow.albedo_color=Color(color.r,color.g,color.b,.43*power)
