extends CanvasLayer
## One screen copy under the HUD. Paused menus continue to rack focus, while
## every combat cue runs on simulation time and cannot drift under a card.
const LIGHTS := 3
enum Quality { OFF, CLEAR, CINEMA }
static var quality := Quality.CINEMA
var focus := 0.0
var effect := ShaderMaterial.new()
var atmosphere: MeshInstance3D
var _air := ShaderMaterial.new()
var _game: Node3D
var _impact_at := -5.0
var _lamps:=PackedVector4Array()
var _colors:=PackedVector4Array()
var _count:=0

func setup(game: Node3D) -> void:
	_game=game
	name="FrontierLens"
	layer=-1
	process_mode=PROCESS_MODE_ALWAYS
	var rect:=ColorRect.new()
	rect.mouse_filter=Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.shader=preload("res://scenes/frontier_lens.gdshader")
	rect.material=effect
	add_child(rect)
	if is_instance_valid(game.arcade_horde.lighting.sun):
		var screen:=QuadMesh.new()
		screen.size=Vector2(2.,2.)
		atmosphere=MeshInstance3D.new()
		atmosphere.name="LightShafts"
		atmosphere.mesh=screen
		atmosphere.extra_cull_margin=480.0
		atmosphere.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		atmosphere.ignore_occlusion_culling=true
		_air.shader=preload("res://scenes/frontier_atmosphere.gdshader")
		_air.render_priority=-126
		_air.set_shader_parameter("canopy",preload("res://assets/meadow/brush-field.png"))
		_lamps.resize(LIGHTS)
		_colors.resize(LIGHTS)
		atmosphere.material_override=_air
		game.add_child(atmosphere)
	_process(0.0)

func impact() -> void:
	_impact_at=_game.now

# Scatter just the shared muzzle, impact and sustained spell lights. Use the
# same active clips for camera refraction, never a separate gameplay timer.
func _spells(g:Node3D) -> void:
	var fx:Node3D=g.battle_forge.combat.fx
	var n:=0
	for lamp:OmniLight3D in fx.lights:
		if not lamp.is_visible_in_tree() or n>=LIGHTS: continue
		var p:=lamp.global_position
		var c:=lamp.light_color
		_lamps[n]=Vector4(p.x,p.y,p.z,lamp.omni_range)
		_colors[n]=Vector4(c.r,c.g,c.b,lamp.light_energy)
		n+=1
	if n!=_count:
		_air.set_shader_parameter("light_count",n)
		_count=n
	if n>0:
		_air.set_shader_parameter("lamps",_lamps)
		_air.set_shader_parameter("colors",_colors)
	var hole:Vector4=fx.singularity
	var gravity:=Vector3.ZERO
	if hole.w>.03:
		var camera:Camera3D=g.cam
		var centre:=Vector3(hole.x,hole.y,hole.z)
		if not camera.is_position_behind(centre):
			var size:=get_viewport().get_visible_rect().size
			var point:=camera.unproject_position(centre)/size
			var rim:=camera.unproject_position(centre+camera.global_basis.y*hole.w)/size
			gravity=Vector3(point.x,point.y,minf(.27,absf(rim.y-point.y)))
	effect.set_shader_parameter("gravity",gravity)

func _process(dt: float) -> void:
	var g:=_game
	var wave:Node3D=g.hearth_call
	var age:float=wave.age
	var front:float=wave.front
	var power:float=smoothstep(.0,.08,age)*wave.intensity
	var cinematic:=quality==Quality.CINEMA
	if atmosphere:
		var lighting:RefCounted=g.arcade_horde.lighting
		atmosphere.visible=cinematic and is_instance_valid(lighting.sun)
		if atmosphere.visible:
			_spells(g)
			_air.set_shader_parameter("focus_xz",g.position_xz+g.local_framing)
			_air.set_shader_parameter("sunward",lighting.sun.global_basis.z)
			_air.set_shader_parameter("clock",g.now)
			_air.set_shader_parameter("night",lighting.night)
			_air.set_shader_parameter("dusk",lighting.sunset)
			_air.set_shader_parameter("omen",lighting.omen.phase)
			_air.set_shader_parameter("fire",g.camp_life.strength)
			_air.set_shader_parameter("wave_origin",wave.origin)
			_air.set_shader_parameter("front",front)
			_air.set_shader_parameter("power",power)
	visible=quality!=Quality.OFF
	if not visible: return
	# The fusion picker identifies real emplacements through the gap
	# between its panels. Keep those towers sharp during the pause.
	var show_field: bool = g.battle_forge and g.battle_forge.fusion_open()
	var target:=1.0 if cinematic and get_tree().paused and not show_field else 0.0
	focus=move_toward(focus,target,dt*6.8) if cinematic else 0.0
	var pulse:=0.0
	var centre:=Vector2(.5,.5)
	if cinematic and age>=0.0 and not g.cam.is_position_behind(wave.global_position):
		centre=g.cam.unproject_position(wave.global_position)/get_viewport().get_visible_rect().size
		var distance:=centre.distance_to(Vector2(.5,.5))
		pulse=(1.0-smoothstep(.04,.53,age))*(1.0-smoothstep(.48,.84,distance))
		power*=1.-smoothstep(.72,1.63,distance)
		# Intersect a pixel's ray with the hearth apron in both cameras.
		var camera:Camera3D=g.cam
		var clip_to_world:=Projection(camera.get_camera_transform())*camera.get_camera_projection().inverse()
		effect.set_shader_parameter("clip_to_world",clip_to_world)
		effect.set_shader_parameter("wave_origin",wave.global_position)
	else:
		power=0.
	effect.set_shader_parameter("front",front)
	effect.set_shader_parameter("power",power)
	var hit:=1.0-smoothstep(.0,.32,g.now-g.hit_at)
	if g.hp>0 and g.hp<=30:
		hit=maxf(hit,(1.0-smoothstep(.0,.32,float(g.hp)/g.hero_kit.max_health()))*(.42+.18*cos(g.now*4.4)))
	effect.set_shader_parameter("cinematic",cinematic)
	effect.set_shader_parameter("focus",smoothstep(0.0,1.0,focus))
	effect.set_shader_parameter("night",g.arcade_horde.lighting.night)
	effect.set_shader_parameter("hit",hit)
	effect.set_shader_parameter("flash",1.0-smoothstep(0.0,.13,g.now-_impact_at))
	effect.set_shader_parameter("hearth",centre)
	effect.set_shader_parameter("pulse",pulse)
	effect.set_shader_parameter("fringe",g.overhead and g.build.selected=="" and not g.crew.local_player)
