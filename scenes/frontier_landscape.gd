extends RefCounted
## One wind clock for a whole grove, one grass mesh and one river.
## Sample only simulation time so a draft, pause or restart freezes the scene.
const WATER = preload("res://scenes/frontier_river.gdshader")
const STEPS := 6
const IMPRINT = preload("res://scenes/foundation_imprint.gd")
const SIGHT = preload("res://scenes/hero/occlusion.gd")
const RIM = preload("res://scenes/frontier_rim.gd")
var outlines: Array[SIGHT]=[null,null]
var sparks: Array[RIM]=[null,null]
var trees:Array[ShaderMaterial]=[]
var tips:ShaderMaterial
var flowers:ShaderMaterial
var river:ShaderMaterial
var imprint: IMPRINT
var _bounds:AABB
var _rings:=PackedVector4Array()
var _step:=0
var _previous:=[Vector2.INF,Vector2.INF]
var _last:=[-1.,-1.]

func setup(g:Node3D) -> void:
	var spruce:=g.raid_forest.get_node_or_null("RaidForestSpruce") as MultiMeshInstance3D
	if spruce and spruce.material_override is ShaderMaterial: trees.append(spruce.material_override)
	trees.append(g.raid_forest.timber.stump_ink)
	var tuft:=g.terrain.find_child("Tufts_*",true,false) as MultiMeshInstance3D
	if tuft: tips=tuft.multimesh.mesh.surface_get_material(0) as ShaderMaterial
	var plant:=g.terrain.find_child("Flowers_*",true,false) as MeshInstance3D
	if plant: flowers=plant.get_active_material(0) as ShaderMaterial
	imprint=IMPRINT.new()
	imprint.bind(g.arcade_horde.lighting.soil,tips,flowers)
	var water:=g.terrain.find_child("Reedwater*surface",true,false) as MeshInstance3D
	if not water: return
	river=ShaderMaterial.new()
	river.shader=WATER
	river.set_shader_parameter("brush",preload("res://assets/meadow/brush-field.png"))
	water.material_override=river
	_bounds=(water.global_transform*water.get_aabb()).grow(.6)
	_rings.resize(STEPS)
	_rings.fill(Vector4(0.,0.,-5.,0.))
	river.set_shader_parameter("wake",_rings)

func _hero(g: Node3D, seat: int, model: Node3D, alive: bool) -> void:
	if outlines[seat] and (not is_instance_valid(outlines[seat].actor) or outlines[seat].actor!=model):
		outlines[seat].free()
		sparks[seat].free()
		outlines[seat]=null
		sparks[seat]=null
	if not model: return
	if not outlines[seat]:
		outlines[seat]=SIGHT.new()
		g.terrain.add_child(outlines[seat])
		outlines[seat].setup(model)
		sparks[seat]=RIM.new()
		g.terrain.add_child(sparks[seat])
	outlines[seat].sample(g.cam,g.siege.enemies,alive)
	sparks[seat].sample(g.camp_center,model.global_position,g.cam,g.now,alive and model.is_visible_in_tree())

func sample(g:Node3D, daylight:Vector3, night:float, dusk:float, front:float, power:float) -> void:
	imprint.refresh(g.build)
	_hero(g,0,g.actor,g.hp>0)
	_hero(g,1,g.crew.model if g.crew.local_player else null,g.crew.hp>0)
	var time:float=g.now
	var leaves:ShaderMaterial=g.raid_forest.timber.leaves.material
	if leaves:
		leaves.set_shader_parameter("clock",time)
		leaves.set_shader_parameter("night",night)
		leaves.set_shader_parameter("dusk",dusk)
	var p:Vector3=g.actor.global_position
	var ally:=Vector4.ZERO
	if g.crew.local_player and g.crew.hp>0:
		var q:Vector3=g.crew.model.global_position
		ally=Vector4(q.x,q.y+.97,q.z,1.)
	for mat in trees:
		mat.set_shader_parameter("first_hero",Vector4(p.x,p.y+.97,p.z,float(g.hp>0)))
		mat.set_shader_parameter("second_hero",ally)
		mat.set_shader_parameter("scene_clock",time)
		mat.set_shader_parameter("night",night)
		mat.set_shader_parameter("dusk",dusk)
		mat.set_shader_parameter("sunlight",daylight)
		mat.set_shader_parameter("wave",Vector2(front,power))
		mat.set_shader_parameter("wave_origin",g.hearth_call.origin)
	if tips:
		tips.set_shader_parameter("scene_clock",time)
		tips.set_shader_parameter("hero",Vector3(g.position_xz.x,g.air,g.position_xz.y))
		tips.set_shader_parameter("wave_origin",g.hearth_call.origin)
		tips.set_shader_parameter("front",front)
		tips.set_shader_parameter("power",power)
	if flowers: flowers.set_shader_parameter("scene_clock",time)
	if not river: return
	river.set_shader_parameter("clock",time)
	river.set_shader_parameter("night",night)
	river.set_shader_parameter("dusk",dusk)
	river.set_shader_parameter("omen",g.arcade_horde.lighting.omen.phase)
	river.set_shader_parameter("sunward",daylight)
	if g.hp>0 and g.air<.15 and g.floor_id=="": _step_at(g.actor,0,time)
	if g.crew.local_player and g.crew.hp>0: _step_at(g.crew.model,1,time)

func _step_at(body:Node3D, seat:int, time:float) -> void:
	if not is_instance_valid(body): return
	var pos:=body.global_position
	if not _bounds.has_point(pos) or time-_last[seat]<.19: return
	var at:=Vector2(pos.x,pos.z)
	if at.distance_squared_to(_previous[seat])<.27: return
	_previous[seat]=at
	_last[seat]=time
	_rings[_step]=Vector4(at.x,at.y,time,1.)
	_step=(_step+1)%STEPS
	river.set_shader_parameter("wake",_rings)
