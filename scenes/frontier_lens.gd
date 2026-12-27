extends CanvasLayer
## One screen copy under the HUD. Paused menus continue to rack focus, while
## every combat cue runs on simulation time and cannot drift under a card.
enum Quality { OFF, CLEAR, CINEMA }
static var quality := Quality.CINEMA
var focus := 0.0
var effect := ShaderMaterial.new()
var _game: Node3D
var _impact_at := -5.0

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
	_process(0.0)

func impact() -> void:
	_impact_at=_game.now

func _process(dt: float) -> void:
	visible=quality!=Quality.OFF
	if not visible: return
	var cinematic:=quality==Quality.CINEMA
	var target:=1.0 if cinematic and get_tree().paused else 0.0
	focus=move_toward(focus,target,dt*6.8) if cinematic else 0.0
	var g:=_game
	var age:float=g.hearth_call.age
	var pulse:=0.0
	var centre:=Vector2(.5,.5)
	if age>=0.0 and age<.61 and not g.cam.is_position_behind(g.camp_life.global_position):
		centre=g.cam.unproject_position(g.camp_life.global_position)/get_viewport().get_visible_rect().size
		pulse=(1.0-smoothstep(.04,.61,age))*(1.0-smoothstep(.48,.84,centre.distance_to(Vector2(.5,.5))))
	var hit:=1.0-smoothstep(.0,.32,g.now-g.hit_at)
	if g.hp>0 and g.hp<=30:
		hit=maxf(hit,(1.0-smoothstep(.0,.32,g.hp/100.0))*(.42+.18*cos(g.now*4.4)))
	effect.set_shader_parameter("cinematic",cinematic)
	effect.set_shader_parameter("focus",smoothstep(0.0,1.0,focus))
	effect.set_shader_parameter("night",g.arcade_horde.lighting.night)
	effect.set_shader_parameter("dusk",g.arcade_horde.lighting.sunset)
	effect.set_shader_parameter("hit",hit)
	effect.set_shader_parameter("flash",1.0-smoothstep(0.0,.13,g.now-_impact_at))
	effect.set_shader_parameter("hearth",centre)
	effect.set_shader_parameter("pulse",pulse)
	effect.set_shader_parameter("fringe",g.overhead and g.build.selected=="" and not g.crew.local_player)
