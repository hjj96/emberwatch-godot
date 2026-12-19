extends WorldEnvironment
## Depth haze separates distant spruce ridges from the playable clearing.
## Uses the Compatibility renderer's standard material fog; no extra lights,
## shadow casters, full-screen textures, or per-object work.
const DAY_AIR := Color("#a5b8b2")
const NIGHT_AIR := Color("#536680")
const WARM_AIR := Color("#ccab97")
const DAY_FILL := .66
const NIGHT_FILL := .48

var applied_air := Color.TRANSPARENT
var applied_depth := -1.0

func _ready() -> void:
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_depth_begin = 44.0
	environment.fog_depth_end = 122.0
	environment.fog_depth_curve = 1.65
	environment.fog_sky_affect = 0.0
	environment.fog_aerial_perspective = 0.0
	_process(0.0)

static func night_weight(world: Environment) -> float:
	if not is_instance_valid(world): return 0.0
	# Match the shared scene fill, not a second wall-clock or mode-specific timer.
	return clampf(inverse_lerp(DAY_FILL,NIGHT_FILL,world.ambient_light_energy),0.0,1.0)

func _process(_dt: float) -> void:
	var night := night_weight(environment)
	var warmth := clampf((environment.background_color.r-environment.background_color.b)*2.1,0.0,.62)
	var color := DAY_AIR.lerp(NIGHT_AIR,night).lerp(WARM_AIR,warmth)
	var depth := lerpf(.29,.41,night)
	if not color.is_equal_approx(applied_air):
		environment.fog_light_color = color
		applied_air = color
	if not is_equal_approx(depth,applied_depth):
		environment.fog_density = depth
		applied_depth = depth
