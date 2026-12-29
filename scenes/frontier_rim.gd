extends MeshInstance3D
## One outward-facing fan when the hero enters the last metre. The map
## stays open visually even if the player keeps walking against the rim.
const MAIN = preload("res://scenes/main_mode.gd")
const DURATION := .76
const ENTER := 1.08
const RELEASE := 1.84
const COAL := Color("#ff5718")
const LIGHT := Color("#ffcf73")
var armed := true
var started := -DURATION
var _mesh:=ImmediateMesh.new()

func _init() -> void:
	name="FootSparks"
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible=false
	mesh=_mesh
	var ink:=StandardMaterial3D.new()
	ink.vertex_color_use_as_albedo=true
	ink.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.cull_mode=BaseMaterial3D.CULL_DISABLED
	ink.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	material_override=ink

func advance(gap: float, time: float) -> bool:
	if gap>RELEASE:
		armed=true
		started=-DURATION
	elif armed and gap<ENTER:
		started=time
		armed=false
	return time-started<DURATION

func sample(camp: Vector2, feet: Vector3, camera: Camera3D, time: float, alive: bool) -> void:
	var away:=Vector2(feet.x,feet.z)-camp
	var gap:=MAIN.HERO_RADIUS-away.length()
	if not alive:
		armed=true
		started=-DURATION
	visible=alive and advance(gap,time)
	if not visible: return
	global_position=feet+Vector3.UP*.18
	var age:=(time-started)/DURATION
	var alpha:=smoothstep(0.,.075,age)*(1.-smoothstep(.31,1.,age))
	var aim:=away.angle()
	var span:=1.08*smoothstep(-.06,.22,age)
	var radius:=.83+.16*age+.13*clampf(gap,0.,1.)
	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 24:
		var u:=(i-11.5)/12.
		var dir:=Vector2.from_angle(aim+span*u)
		var radial:=Vector3(dir.x,0,dir.y)
		var center:=radial*radius
		var length:=radial.cross(Vector3.UP)*span*radius*.055
		var width:=radial*(.022+.035*(1.-absf(u)))
		var tint:=LIGHT.lerp(COAL,absf(u))
		_kite(center,length,width,Color(tint,alpha*(1.-absf(u*u))))
	for i in 17:
		# Fixed launch phases keep pause and replay deterministic.
		var t:=clampf((age-fposmod(i*.17,.25))/.75,0.,1.)
		if t<=0. or t>=1.: continue
		var u:=(i-8.)/8.
		var dir:=Vector2.from_angle(aim+u*(.79+.4*t))
		var p:=Vector3(dir.x,0,dir.y)*(radius+t*(.12+.24*sin(13.*i)))
		p.y=4.*t*(1.-t)*(.19+.32*absf(cos(i*1.7)))
		var size:=.021+.018*(1.-t)
		_kite(p,camera.global_basis.y*size*2.5,camera.global_basis.x*size,Color(LIGHT.lerp(COAL,t),alpha))
	_mesh.surface_end()

func _kite(p: Vector3, u: Vector3, v: Vector3, tint: Color) -> void:
	_mesh.surface_set_color(tint)
	_mesh.surface_add_vertex(p-u)
	_mesh.surface_add_vertex(p+v)
	_mesh.surface_add_vertex(p+u)
	_mesh.surface_add_vertex(p-u)
	_mesh.surface_add_vertex(p+u)
	_mesh.surface_add_vertex(p-v)
