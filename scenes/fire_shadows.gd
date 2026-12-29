extends MultiMeshInstance3D
## Soft local shadows on Frontier's level hearth apron. The overhead sun
## still owns the single shadow map. No per-enemy materials or extra lights.
const LIMIT := 32
var _count := 0
var _power := 0.0
var _flame := Vector2.ZERO

func build() -> void:
	name="FireShadows"
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var patch:=PlaneMesh.new()
	patch.size=Vector2.ONE
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.mesh=patch
	batch.use_custom_data=true
	batch.instance_count=LIMIT
	batch.visible_instance_count=0
	multimesh=batch
	custom_aabb=AABB(Vector3(-12.,-.1,-12.),Vector3(24.,.4,24.))
	var ink:=ShaderMaterial.new()
	ink.shader=preload("res://scenes/fire_shadows.gdshader")
	ink.render_priority=-12
	material_override=ink

func sample(g: Node3D, night: float, sunset: float) -> void:
	_count=0
	var fire:Node3D=g.camp_life
	visible=fire.strength>.035 and g.position_xz.length_squared()<1600.0
	if not visible: return
	var t:float=g.now
	_flame=Vector2(sin(t*4.7),cos(t*3.2))*.129
	_power=(.21+.45*night+.19*sunset)*fire.strength*(.94+.06*sin(t*7.7))
	if g.hp>0: _project(g.position_xz,.54*g.MAIN.ACTOR_SCALE,g.air)
	if g.crew.local_player and g.crew.hp>0: _project(g.crew.at,.54,.0)
	for foe:Dictionary in g.siege.enemies:
		if _count>=LIMIT: break
		if foe.hp<=0 or foe.at.length_squared()>54.: continue
		_project(foe.at,clampf(foe.stats.radius*1.35,.35,.96),foe.lift)
	for key in g.build.records:
		if _count>=LIMIT: break
		var row:Dictionary=g.build.records[key]
		if row.hp<=0: continue
		_project(Vector2(row.x,row.z),.81 if row.has("forge_id") else .51,.0)
	multimesh.visible_instance_count=_count

func _project(at: Vector2, width: float, lift: float) -> void:
	if at.length_squared()>54. or lift>1.3: return
	var out:=at-_flame
	var dist:=out.length()
	var weight:=_power*(1.-smoothstep(2.4,7.25,dist))*(1.-smoothstep(.15,1.3,lift))
	if dist<.2 or weight<.018: return
	var length:=lerpf(4.6,2.,dist/7.25)
	var dir:=Vector3(out.x,0.,out.y)/dist
	var center:=Vector3(at.x,.028,at.y)+dir*(length*.32+lift*.6)
	var frame:=Basis(Vector3.UP.cross(dir)*(width*3.5),Vector3.UP,dir*length)
	multimesh.set_instance_transform(_count,Transform3D(frame,center))
	multimesh.set_instance_custom_data(_count,Color(weight,0.,0.,1.))
	_count+=1
