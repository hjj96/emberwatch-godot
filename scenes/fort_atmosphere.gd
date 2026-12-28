extends WorldEnvironment
## Depth haze separates distant spruce ridges from the playable clearing.
## Uses the Compatibility renderer's standard material fog; no extra lights,
## shadow casters, full-screen textures, or per-object work.
const VIDEO = preload("res://scenes/video_options.gd")
const DAY_AIR := Color("#b7b7bf")
const NIGHT_AIR := Color("#536680")
const WARM_AIR := Color("#ccab97")
const DAY_FILL := .66
const NIGHT_FILL := .48

const SUN_SHADOWS := "rendering/lights_and_shadows/directional_shadow/"
var _shadow_view: Viewport
var _render_scale := 0.0
var _atlas_size := 0

var applied_air := Color.TRANSPARENT
var applied_depth := -1.0

func _ready() -> void:
	if RenderingServer.get_current_rendering_method() == "gl_compatibility" and DisplayServer.get_name() != "headless":
		_shadow_view = get_viewport()
		_shadow_view.size_changed.connect(_fit_sun_shadows)
	add_to_group(&"frontier_graphics")
	refresh_graphics()
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_depth_begin = 44.0
	environment.fog_depth_end = 106.0
	environment.fog_depth_curve = 1.15
	environment.fog_sky_affect = 0.0
	environment.fog_aerial_perspective = 0.0
	_process(0.0)

func refresh_graphics() -> void:
	environment.adjustment_enabled = VIDEO.brightness!=100
	environment.adjustment_brightness = VIDEO.brightness*.01
	if _shadow_view: _fit_sun_shadows()

# In Compatibility, parts of an oversized directional atlas can keep depths
# from earlier camera angles. Keep all four cascades inside the rendered area.
# Use the actual 3D extent, excluding black bars and accounting for supersampling.
static func shadow_size(pixels: Vector2i, limit: int) -> int:
	var side := mini(limit,mini(pixels.x,pixels.y))
	if side<=0: return 0
	var result := 1
	while result*2<=side: result*=2
	return result

func _fit_sun_shadows() -> void:
	_render_scale = _shadow_view.scaling_3d_scale
	var extent := _shadow_view.get_visible_rect().size * _shadow_view.get_stretch_transform().get_scale()
	var limit: int = ProjectSettings.get_setting_with_override(SUN_SHADOWS+"size")
	if VIDEO.shadows<2: limit=mini(limit,512)
	var side := shadow_size(Vector2i(extent*_render_scale),limit)
	if side==0 or side==_atlas_size: return
	_atlas_size = side
	RenderingServer.directional_shadow_atlas_set_size(side,ProjectSettings.get_setting_with_override(SUN_SHADOWS+"16_bits"))

static func night_weight(world: Environment) -> float:
	if not is_instance_valid(world): return 0.0
	# Match the shared scene fill, not a second wall-clock or mode-specific timer.
	return clampf(inverse_lerp(DAY_FILL,NIGHT_FILL,world.ambient_light_energy),0.0,1.0)

func _process(_dt: float) -> void:
	if _shadow_view and _render_scale!=_shadow_view.scaling_3d_scale:
		_fit_sun_shadows()
	var night := night_weight(environment)
	var warmth := clampf((environment.background_color.r-environment.background_color.b)*2.1,0.0,.62)
	var color := DAY_AIR.lerp(NIGHT_AIR,night).lerp(WARM_AIR,warmth)
	var depth := lerpf(.38,.41,night)
	if not color.is_equal_approx(applied_air):
		environment.fog_light_color = color
		applied_air = color
	if not is_equal_approx(depth,applied_depth):
		environment.fog_density = depth
		applied_depth = depth
