extends MeshInstance3D
## A single patch under both boots. Also marks the landing point in flight
## on graphics settings where the sun casts no shadows.
const SHADE = preload("res://scenes/hero_footing.gdshader")
const MAIN = preload("res://scenes/main_mode.gd")
var ink := ShaderMaterial.new()

func fit(model: Node3D) -> void:
	name="BootContact"
	model.add_child(self)
	top_level=true
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var patch:=PlaneMesh.new()
	patch.size=Vector2.ONE*3.6
	ink.shader=SHADE
	patch.material=ink
	mesh=patch

func _print_at(foot:Node3D, ground_basis:Basis) -> Vector3:
	var p:=ground_basis.transposed()*(foot.global_position-global_position)/MAIN.ACTOR_SCALE
	return Vector3(p.x,p.z,1.0-smoothstep(.12,.43,p.y))

func follow(game:Node3D, parts:Dictionary, gap:float, terrain:bool) -> void:
	var model:=get_parent() as Node3D
	var pos:=model.global_position
	var at:=Vector2(pos.x,pos.z)
	visible=terrain
	if not terrain: return
	var y:=pos.y-gap
	var slope:=Vector3(game.ground(at+Vector2.LEFT*.5)-game.ground(at+Vector2.RIGHT*.5),
		1.0,game.ground(at+Vector2.UP*.5)-game.ground(at+Vector2.DOWN*.5))
	var right:=slope.cross(Vector3.BACK).normalized()
	var plane:=Basis(right,slope.normalized(),right.cross(slope).normalized())
	global_transform=Transform3D(plane.scaled(Vector3.ONE*MAIN.ACTOR_SCALE),Vector3(pos.x,y+.035,pos.z))
	ink.set_shader_parameter("height",gap)
	ink.set_shader_parameter("left",_print_at(parts.FootL[0],plane))
	ink.set_shader_parameter("right",_print_at(parts.FootR[0],plane))
