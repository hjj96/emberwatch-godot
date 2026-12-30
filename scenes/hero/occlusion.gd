extends MeshInstance3D
## Silhouette the current animation, not a static humanoid or the individual
## limbs. One small mask supplies both the constant rim and the occluded edge.
const MAIN=preload("res://scenes/main_mode.gd")
const DAMAGE=preload("res://scenes/damage_type.gd")
const LIMIT:=8
const SPAN:=3.6
const PIECES:=["Body","HeroHelmet","HeroHead","Shorts","HandMesh","FootMesh",
	"RuneMantle","HeroBeltLeather","Nose","Beard"]
var actor: Node3D
var _source: Array[MeshInstance3D]=[]
var _copies: Array[MeshInstance3D]=[]
var _mask:=SubViewport.new()
var _eye:=Camera3D.new()
var _depth:=ShaderMaterial.new()
var _edge:=ShaderMaterial.new()
var _blockers:=PackedVector4Array()
var _heights:=PackedFloat32Array()

# Both characters are in the same GLB. Godot suffixes the guest's
# matching meshes (Body2, HeroHelmetShell_22, etc.) on import.
static func in_mask(label: String) -> bool:
	for prefix: String in PIECES:
		if label.begins_with(prefix): return true
	return false

func setup(model: Node3D) -> void:
	name="HeroSight"
	actor=model
	hide()
	_blockers.resize(LIMIT)
	_heights.resize(LIMIT)
	_mask.size=Vector2i(192,192)
	_mask.transparent_bg=true
	_mask.msaa_3d=Viewport.MSAA_2X
	_mask.own_world_3d=true
	_mask.gui_disable_input=true
	_mask.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(_mask)
	_mask.add_child(_eye)
	_eye.set_orthogonal(SPAN,.05,8.)
	_eye.current=true
	_depth.shader=preload("res://scenes/hero/occlusion_mask.gdshader")
	for part: MeshInstance3D in actor.find_children("*","MeshInstance3D",true,false):
		if not in_mask(part.name): continue
		var proxy:=MeshInstance3D.new()
		proxy.mesh=part.mesh
		proxy.material_override=_depth
		proxy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mask.add_child(proxy)
		_copies.append(proxy)
		_source.append(part)
	mesh=QuadMesh.new()
	extra_cull_margin=3.
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_edge.shader=preload("res://scenes/hero/occlusion_edge.gdshader")
	_edge.set_shader_parameter("silhouette",_mask.get_texture())
	_edge.set_shader_parameter("span",SPAN)
	_edge.render_priority=8
	material_override=_edge

func sample(camera: Camera3D, enemies: Array, alive: bool) -> void:
	var center:=actor.global_position+Vector3.UP*MAIN.HERO_TORSO
	var eye:=camera.global_transform.affine_inverse()
	var focus:=eye*center
	var ortho:=camera.projection==Camera3D.PROJECTION_ORTHOGONAL
	visible=alive and actor.is_visible_in_tree() and focus.z<-.05
	if not visible: return
	var count:=0
	for foe: Dictionary in enemies:
		if foe.hp<=0 or not is_instance_valid(foe.get("node")): continue
		var pos: Vector3=foe.node.global_position
		if pos.distance_squared_to(center)>18.*18. or not foe.node.is_visible_in_tree(): continue
		var base:=eye*pos
		var radius:=float(foe.body_radius)*1.37+.14
		if ortho and absf(base.x-focus.x)>radius+.82: continue
		var height:=DAMAGE.crown(foe)+.12
		if foe.family=="flyer":
			pos.y-=height
			base=eye*pos
			height*=2.
		if not crosses(base,eye.basis.y*height,radius,focus,ortho): continue
		_blockers[count]=Vector4(pos.x,pos.y,pos.z,radius)
		_heights[count]=height
		count+=1
		if count==LIMIT: break
	global_position=center
	_eye.global_transform=Transform3D(camera.global_basis,center+camera.global_basis.z*4.)
	_depth.set_shader_parameter("chase",Vector3.ZERO if ortho else focus)
	for i in _copies.size():
		_copies[i].visible=_source[i].is_visible_in_tree()
		if _copies[i].visible: _copies[i].global_transform=_source[i].global_transform
	_edge.set_shader_parameter("center",center)
	if count>0:
		_edge.set_shader_parameter("blockers",_blockers)
		_edge.set_shader_parameter("heights",_heights)
	_edge.set_shader_parameter("count",count)
	_mask.render_target_update_mode=SubViewport.UPDATE_ONCE

# Conservative projected capsule test. The depth pass rejects empty space
# between the limbs, terrain and enemies that are behind the hero.
static func crosses(base: Vector3, height: Vector3, radius: float, focus: Vector3, ortho: bool) -> bool:
	var top:=base+height
	if maxf(top.z,base.z)+radius<focus.z-.62 or minf(top.z,base.z)>=0.: return false
	var a:=Vector2(base.x,base.y)
	var b:=Vector2(top.x,top.y)
	if not ortho:
		var ratio_a:=focus.z/minf(-.05,base.z)
		var ratio_b:=focus.z/minf(-.05,top.z)
		radius*=maxf(ratio_a,ratio_b)
		a*=ratio_a
		b*=ratio_b
	var point:=Vector2(focus.x,focus.y)
	var closest:=a if a.is_equal_approx(b) else Geometry2D.get_closest_point_to_segment(point,a,b)
	var gap:=(point-closest).abs()
	return gap.x<radius+.67 and gap.y<radius+1.04
