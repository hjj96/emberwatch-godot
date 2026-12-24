extends Node3D
## Presentation of the authoritative spawn queue; never delays or changes arrivals.
const LEAD := .74
const WAKE := .92
const REINFORCEMENT_WAKE := .58
const CURTAIN := preload("res://scenes/rift_curtain.gdshader")
var raid: Node3D
var g: Node3D
var slots: Array[Dictionary]=[]
var arrived := {}
var charge_index := -1
var observed_spawns := 0
var reinforcement_times := {}
var observed_packets := {}

func setup(live_raid: Node3D, live: Node3D) -> void:
	raid=live_raid
	g=live
	var perimeter:=is_instance_valid(g.raid_forest)
	var count:int=g.raid_forest.gates.size() if perimeter else g.data.meta.portals.size()
	for i in count:
		var p:Dictionary=g.data.meta.portals[i%4]
		var tint:=Color.from_string(str(p.get("color","")),Color("#a77ee9")).lerp(Color("#9c68d5"),.24)
		var base:=Node3D.new()
		base.name="RaidRift_"+str(p.id)+"_"+str(i)
		var at:=Vector2(p.x,p.z)
		if perimeter: at=g.raid_forest.gates[i].get("start",at)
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

func schedule_changed() -> void:
	observed_packets.clear()
	observed_spawns=0

func reset() -> void:
	arrived.clear()
	reinforcement_times.clear()
	schedule_changed()
	charge_index=-1
	for slot in slots:
		slot.base.hide()
		slot.phase="idle"

func _gate(entry: Dictionary) -> int:
	var gate:=int(entry.get("gate",entry.portal))
	return gate if gate%4==int(entry.portal) else int(entry.portal)

func first_arrival(index: int, elapsed: float, spawn: Vector2) -> void:
	if is_instance_valid(g.raid_forest):
		slots[index].base.position=Vector3(spawn.x,g.ground(spawn)+.05,spawn.y)
	if not arrived.has(index): arrived[index]=elapsed

func _smooth(value: float) -> float:
	var t:=clampf(value,0.0,1.0)
	return t*t*(3.0-2.0*t)

func _observe_departures() -> void:
	# Presentation listens to actual dispatched entries, not their authored due
	# time. A reinforcement held at the live cap doesn't pulse prematurely.
	var queue: Array=raid.opening.queue
	var reached:=mini(raid.spawn_index,queue.size())
	while observed_spawns<reached:
		var entry: Dictionary=queue[observed_spawns]
		observed_spawns+=1
		var packet:=int(entry.get("raid_pack",-1))
		if packet<0 or observed_packets.has(packet): continue
		observed_packets[packet]=true
		var portal := _gate(entry)
		if arrived.has(portal) and raid.elapsed-float(arrived[portal])>=WAKE:
			reinforcement_times[portal]=raid.elapsed

func tick() -> void:
	if raid.phase!="wave":
		if not arrived.is_empty() or charge_index>=0: reset()
		return
	_observe_departures()
	charge_index=-1
	var aperture:=0.0
	if raid.spawn_index<raid.opening.queue.size() and raid.enemies.size()<int(raid.opening.cap):
		var next: Dictionary=raid.opening.queue[raid.spawn_index]
		var due:=float(next.startAt)+float(raid.departure_delay)
		var left: float=due-raid.elapsed
		var index:=_gate(next)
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
			if slot.base.visible: slot.base.hide()
			continue
		var reinforcement_age: float=raid.elapsed-float(reinforcement_times.get(i,-100.0))
		var reinforcement:=opened and reinforcement_age<REINFORCEMENT_WAKE
		var aftershock:=1.0-_smooth(reinforcement_age/REINFORCEMENT_WAKE) if reinforcement else 0.0
		var power:=1.0-_smooth(age/WAKE) if crest else aftershock*.68
		var face: ShaderMaterial=slot.face
		face.set_shader_parameter("aperture",1.0 if opened else aperture)
		face.set_shader_parameter("surge",power)
		face.set_shader_parameter("clock_sec",raid.elapsed)
		slot.base.scale.x=1.84 if g.fort_test and g.fort_test.orc_tide else 1.0
		slot.base.show()
		slot.sweep.visible=crest or reinforcement
		if crest or reinforcement:
			var radius:=1.35+(2.55*(1.0-power) if crest else 1.95*(1.0-aftershock))
			slot.sweep.scale=Vector3(radius,.25,radius)
			var color: Color=slot.tint
			slot.glow.albedo_color=Color(color.r,color.g,color.b,.43*power)
