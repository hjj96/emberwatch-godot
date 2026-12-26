extends MultiMeshInstance3D
## A flight belongs to the run, independent of the dead actor and wave FX.
## Only the drawing is optional. Every arrival reaches the progression track.
class Flight:
	var origin: Vector3
	var bend: Vector3
	var life: float
	var age := 0.0
	var amount: int
	var seed: float

	func point(t: float, goal: Vector3) -> Vector3:
		# Pop out of the enemy, then accelerate into the fire.
		return origin.lerp(goal, t*(.16+.84*t)) + bend*(4.0*t*(1.0-t))

var flights: Array[Flight] = []
var hearth: Vector3
var _serial := 0

func setup(live: Node3D) -> void:
	var camp: Dictionary = live.data.meta.camp
	hearth = Vector3(camp.x, live.ground(Vector2(camp.x,camp.z))+.94, camp.z)
	if DisplayServer.get_name()=="headless": return
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = QuadMesh.new()
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://scenes/experience_orb.gdshader")
	material_override = paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 3.0

func launch(origin: Vector3, amount: int) -> void:
	var f := Flight.new()
	f.origin = origin
	f.amount = amount
	_serial += 1
	f.seed = fposmod(_serial*.618034,1.0)
	var span := origin.distance_to(hearth)
	f.life = clampf(.38 + span*.022, .4, .94) + f.seed*.06
	var side := (hearth-origin).cross(Vector3.UP).normalized()
	f.bend = Vector3.UP*(.83 + minf(span*.15, 2.45) + .42*f.seed)
	f.bend += side * ((f.seed-.5)*minf(2.8,.4+span*.23))
	flights.append(f)

func advance(dt: float) -> int:
	if flights.is_empty(): return 0
	if multimesh and multimesh.instance_count < flights.size():
		multimesh.instance_count = maxi(16,nearest_po2(flights.size()))
	var total := 0
	var active := 0
	for f in flights:
		f.age += dt
		if f.age >= f.life:
			total += f.amount
			continue
		flights[active] = f
		if multimesh: _draw_flight(active,f)
		active += 1
	flights.resize(active)
	if multimesh: multimesh.visible_instance_count = active
	return total

func _draw_flight(slot: int, f: Flight) -> void:
	var t := f.age/f.life
	var pos := f.point(t,hearth)
	var tail := pos-f.point(maxf(0.0,t-.145),hearth)
	var radius := (.148 + .00008*f.amount) * (.55+.45*smoothstep(0,.15,t))
	radius *= 1.0-.82*smoothstep(.88,1.0,t)
	multimesh.set_instance_transform(slot, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*radius),pos))
	multimesh.set_instance_custom_data(slot,Color(tail.x,tail.y,tail.z,f.seed+t))

func clear_flights() -> void:
	flights.clear()
	if multimesh: multimesh.visible_instance_count = 0
